import Combine
import Foundation
import JLPTDomain
#if DEBUG
import os
#endif

enum PracticeCaptureState: Equatable {
    case ready
    case starting
    case listening
    case interrupted
    case unavailable
}

#if DEBUG
struct PracticeSpeechDiagnostic: Equatable {
    var heard: String = "Waiting for transcript…"
    var evaluated: String?
    var expected: String?
    var decision: String?
}
#endif

protocol PracticeTimerScheduler {
    func schedule(interval: TimeInterval, tick: @escaping () -> Void) -> AnyCancellable
}

final class CombinePracticeTimerScheduler: PracticeTimerScheduler {
    func schedule(interval: TimeInterval, tick: @escaping () -> Void) -> AnyCancellable {
        Timer.publish(every: interval, on: .main, in: .common)
            .autoconnect()
            .sink { _ in tick() }
    }
}

final class RecognitionStartGate {
    private(set) var activeToken: UUID?

    func beginIfNeeded(_ token: UUID) -> Bool {
        guard activeToken != token else { return false }
        activeToken = token
        return true
    }

    func reset() {
        activeToken = nil
    }
}

@MainActor
final class PracticeViewModel: ObservableObject {
    @Published private(set) var state: ViewState<PracticePresentation> = .idle
    @Published private(set) var inputLevel: Float = 0
    @Published private(set) var captureMessage: String?
    @Published private(set) var captureState: PracticeCaptureState = .ready
    @Published private(set) var feedbackRecording: Data?
    private let engine: PracticeRoundEngine
    private let recognizer: JapaneseSpeechRecognizer?
    private let timerScheduler: PracticeTimerScheduler
    private var timer: AnyCancellable?
    private var cancellables = Set<AnyCancellable>()
    private var speechReady = true
    private let recognitionStartGate = RecognitionStartGate()
    private var activeRecognitionToken: UUID?
    private var recordingCardToken: UUID?
    #if DEBUG
    @Published private(set) var speechDiagnostic = PracticeSpeechDiagnostic()
    private var diagnosticAttemptToken: UUID?
    private var latestDiagnosticTranscript: String?
    private var latestDiagnosticTranscriptWasFinal = false
    #endif
    #if DEBUG
    private let logger = Logger(subsystem: "com.uedasoft.JlptFlashCards", category: "practice-view-model")
    private var timerGeneration = 0
    #endif

    @MainActor
    init(
        engine: PracticeRoundEngine,
        recognizer: JapaneseSpeechRecognizer? = nil,
        timerScheduler: PracticeTimerScheduler? = nil
    ) {
        self.engine = engine
        self.recognizer = recognizer
        self.timerScheduler = timerScheduler ?? CombinePracticeTimerScheduler()
        self.speechReady = recognizer == nil
        state = .loaded(engine.state)
        (recognizer as? SystemJapaneseSpeechRecognizer)?.setDiagnosticRoundID(engine.prepared.sessionID)
        engine.stateObserver = { [weak self] next in
            if Thread.isMainThread {
                self?.publish(next)
            } else {
                Task { @MainActor in self?.publish(next) }
            }
        }
        engine.beforePlayback = { [weak self] in
            self?.prepareForPlayback()
        }
        engine.cancelPlayback = { PracticeSpeech.stopFeedbackPlayback() }
        recognizer?.requestReadiness { [weak self] ready in
            guard let self else { return }
            self.speechReady = ready
            self.captureState = ready ? .ready : .unavailable
            if !ready { self.captureMessage = "Japanese speech recognition is unavailable. Retry or exit." }
        }
    }

    func start() {
        guard speechReady else {
            captureMessage = "Microphone or Japanese recognition is unavailable. Retry or exit."
            return
        }
        captureState = .starting
        state = .loaded(engine.start())
        #if DEBUG
        resetSpeechDiagnostic(for: engine.currentAttemptToken)
        #endif
        startRecognition()
        startTimer()
    }

    func retryCapture() {
        captureMessage = nil
        captureState = .starting
        recognizer?.requestReadiness { [weak self] ready in
            guard let self else { return }
            self.speechReady = ready
            self.captureState = ready ? .starting : .unavailable
            if ready, self.engine.state.phase == .interrupted {
                self.publish(self.engine.resume())
                self.startRecognition()
                self.startTimer()
            } else if !ready {
                self.captureMessage = "Microphone or Japanese recognition is unavailable. Retry or exit."
            }
        }
    }

    func tickForTesting() {
        publish(engine.tick())
    }

    private func prepareForPlayback() {
        stopCapture()
        recognitionStartGate.reset()
        inputLevel = 0
        captureState = .ready
    }

    private func startRecognition() {
        guard let recognizer else { return }
        let token = engine.currentAttemptToken
        guard recognitionStartGate.beginIfNeeded(token) else { return }
        activeRecognitionToken = token
        recognizer.start(
            token: engine.currentAttemptToken,
            finished: { [weak self] token, time in
                Task { @MainActor in
                    guard let self else { return }
                    let before = self.engine.state
                    let next = self.engine.speechFinished(at: time)
                    self.debugLog("t=\(time) recognition-finished token=\(token.uuidString) before=\(String(describing: before.phase)) after=\(String(describing: next.phase))")
                    self.state = .loaded(next)
                }
            },
            transcript: { [weak self] token, text, time, isFinal in
                Task { @MainActor in
                    guard let self else { return }
                    #if DEBUG
                    self.recordDiagnosticTranscript(text, for: token, isFinal: isFinal)
                    #endif
                    let before = self.engine.state
                    let attemptCount = self.engine.attempts.count
                    let next = self.engine.transcript(text, at: time, token: token, isFinal: isFinal)
                    self.debugLog("t=\(time) recognition-candidate token=\(token.uuidString) final=\(isFinal) candidateLength=\(text.count) before=\(String(describing: before.phase)) after=\(String(describing: next.phase)) attemptsDelta=\(self.engine.attempts.count - attemptCount)")
                    // Fujie owns one completed utterance at a time and stops
                    // its audio tap before returning the result. A mismatch
                    // keeps the same card open, so allow that token to start
                    // a fresh capture for the retry.
                    #if DEBUG
                    if isFinal,
                       next.phase == .listening,
                       recognizer is FujieJapaneseSpeechRecognizer {
                        self.recognitionStartGate.reset()
                        self.activeRecognitionToken = nil
                    }
                    #endif
                    self.state = .loaded(next)
                    #if DEBUG
                    self.updateFeedbackDiagnosticIfNeeded(next)
                    #endif
                }
            },
            interruption: { [weak self] failure in
                Task { @MainActor in
                    guard let self else { return }
                    self.recognitionStartGate.reset()
                    self.captureState = failure.isUnavailable ? .unavailable : .interrupted
                    self.captureMessage = failure.isUnavailable
                        ? "Japanese speech recognition is unavailable. Retry or exit."
                        : failure.isFujieNetworkFailure
                            ? "Fujie service could not be reached. Check the Mac IP, Wi-Fi, and server."
                            : "Speech capture was interrupted. Resume when the microphone is available."
                    // A network failure may arrive after the answer window
                    // has already settled into miss review. Keep that review
                    // visible and keep its captured clip playable.
                    if self.engine.state.phase != .feedback {
                        self.state = .loaded(self.engine.interruption())
                    }
                }
            },
            inputLevel: { [weak self] level in
                Task { @MainActor in self?.inputLevel = level }
            }
        )
    }

    private func publish(_ next: PracticePresentation) {
        debugLog("publish phase=\(String(describing: next.phase)) token=\(engine.currentAttemptToken.uuidString) roundRemaining=\(next.roundRemaining) cardRemaining=\(next.cardRemaining)")
        state = .loaded(next)
        if next.phase == .listening, recordingCardToken != engine.currentAttemptToken {
            recordingCardToken = engine.currentAttemptToken
            recognizer?.clearLatestCompletedRecording()
        }
        if next.phase == .feedback, next.feedback != .correct {
            if feedbackReplayToken != engine.currentAttemptToken {
                feedbackReplayToken = engine.currentAttemptToken
                feedbackReplaySlow = true
            }
            feedbackRecording = recognizer?.latestCompletedRecording
        } else if next.phase != .feedback {
            feedbackRecording = nil
        }
        #if DEBUG
        if next.phase == .listening {
            resetSpeechDiagnosticIfNeeded(for: engine.currentAttemptToken)
        }
        updateFeedbackDiagnosticIfNeeded(next)
        #endif
        if next.phase == .listening, recognizer != nil, engine.state.phase == .listening {
            captureState = .listening
            startRecognition()
        } else if next.phase == .feedback {
            // Capture was stopped by the engine's beforePlayback hook, before
            // the shared audio session was handed to speech playback.
            recognitionStartGate.reset()
            inputLevel = 0
            captureState = .ready
        } else if next.phase == .finished || next.phase == .stopped {
            stopCapture()
            recognitionStartGate.reset()
            inputLevel = 0
            captureState = .ready
        }
    }

    #if DEBUG
    private func resetSpeechDiagnostic(for token: UUID) {
        diagnosticAttemptToken = token
        latestDiagnosticTranscript = nil
        latestDiagnosticTranscriptWasFinal = false
        speechDiagnostic = PracticeSpeechDiagnostic()
    }

    private func resetSpeechDiagnosticIfNeeded(for token: UUID) {
        guard diagnosticAttemptToken != token else { return }
        resetSpeechDiagnostic(for: token)
    }

    private func recordDiagnosticTranscript(_ text: String, for token: UUID, isFinal: Bool) {
        guard token == diagnosticAttemptToken, !text.isEmpty else { return }
        latestDiagnosticTranscript = text
        latestDiagnosticTranscriptWasFinal = isFinal
        let callbackKind = isFinal ? "final" : "partial"
        let displayedReading = NormalizedAnswerMatcher().evaluatedReading(for: text) ?? text
        speechDiagnostic.heard = "\(displayedReading) (\(callbackKind))"
    }

    private func updateFeedbackDiagnosticIfNeeded(_ presentation: PracticePresentation) {
        guard presentation.feedback != nil, let word = presentation.word else { return }
        let latest = latestDiagnosticTranscript
        if latest == nil {
            speechDiagnostic.heard = "No transcript received"
        }
        let attempt = engine.attempts.last
        let evaluatedReading = latestDiagnosticTranscriptWasFinal
            ? latest.flatMap { NormalizedAnswerMatcher().evaluatedReading(for: $0) }
            : nil
        speechDiagnostic.evaluated = evaluatedReading ?? "Reading unresolved"
        speechDiagnostic.expected = expectedReadings(for: word)
        if attempt?.result == .correct {
            speechDiagnostic.decision = "Matched"
        } else if let reason = attempt?.missReason {
            switch reason {
            case .wrongAnswer:
                speechDiagnostic.decision = "Not matched"
            case .healthyTimeout:
                speechDiagnostic.decision = "Timed out"
            case .unrecognizedAfterGrace:
                speechDiagnostic.decision = "No final transcript before grace period"
            }
        } else {
            speechDiagnostic.decision = "No transcript received"
        }
    }

    private func expectedReadings(for word: VocabularyWord) -> String {
        NormalizedAnswerMatcher()
            .normalizedExpectedReadings(for: word)
            .joined(separator: " / ")
    }
    #endif

    private func startTimer() {
        timer?.cancel()
        #if DEBUG
        timerGeneration += 1
        let generation = timerGeneration
        debugLog("timer-scheduled generation=\(generation) token=\(engine.currentAttemptToken.uuidString) phase=\(String(describing: engine.state.phase))")
        #endif
        timer = timerScheduler.schedule(interval: 0.1) { [weak self] in
            guard let self else { return }
            let before = self.engine.state
            let next = self.engine.tick()
            self.debugLog("timer-fired generation=\(self.debugTimerGeneration) token=\(self.engine.currentAttemptToken.uuidString) before=\(String(describing: before.phase)) after=\(String(describing: next.phase)) roundRemaining=\(next.roundRemaining) cardRemaining=\(next.cardRemaining)")
            self.publish(next)
        }
    }

    #if DEBUG
    private var debugTimerGeneration: Int { timerGeneration }

    private func debugLog(_ message: String) {
        logger.debug("\(message, privacy: .public)")
    }
    #else
    private func debugLog(_ message: String) {}
    #endif

    func stop() {
        debugLog("timer-cancelled reason=stop")
        timer?.cancel()
        stopCapture()
        PracticeSpeech.stopFeedbackPlayback()
        recognitionStartGate.reset()
        captureState = .ready
        publish(engine.state)
    }

    /// Releases capture before this round is removed so a following round can
    /// acquire the shared audio session without inheriting stale callbacks.
    func endCapture(completion: @escaping @MainActor () -> Void = {}) {
        timer?.cancel()
        timer = nil
        recognitionStartGate.reset()
        inputLevel = 0
        captureState = .ready
        stopCapture {
            Task { @MainActor in completion() }
        }
    }

    func said(_ text: String) { publish(engine.transcript(text, at: engine.state.roundRemaining)) }
    func saidThis() {
        PracticeSpeech.stopFeedbackPlayback()
        publish(engine.correctCurrentMiss())
    }
    func nextFeedback() {
        PracticeSpeech.stopFeedbackPlayback()
        publish(engine.next())
    }
    func replayFeedback() {
        guard let word = engine.state.word,
              engine.state.feedback == .firstMiss || engine.state.feedback == .secondMiss else { return }
        let slow = feedbackReplaySlow
        feedbackReplaySlow.toggle()
        PracticeSpeech.shared.playReadings(for: word, slow: slow)
    }
    func hearAttempt() {
        guard let recording = feedbackRecording else { return }
        PracticeSpeech.shared.playAttempt(recording)
    }
    var feedbackReplayLabel: String { feedbackReplaySlow ? "Replay slowly" : "Replay at normal speed" }
    private var feedbackReplaySlow = true
    private var feedbackReplayToken: UUID?
    func pauseForReport() {
        debugLog("timer-cancelled reason=report-pause")
        timer?.cancel()
        stopCapture()
        recognitionStartGate.reset()
        captureState = .ready
        publish(engine.pauseForReport())
    }
    func resumeFromReport() { publish(engine.resumeFromReport()); startRecognition(); startTimer() }

    deinit {
        timer?.cancel()
        cancellables.removeAll()
        recognizer?.stop(token: activeRecognitionToken, completion: {})
    }

    private func stopCapture(completion: @escaping () -> Void = {}) {
        guard let recognizer, let token = activeRecognitionToken else {
            completion()
            return
        }
        recognizer.stop(token: token) { [weak self] in
            Task { @MainActor in
                self?.activeRecognitionToken = nil
                if self?.engine.state.phase == .feedback {
                    self?.feedbackRecording = self?.recognizer?.latestCompletedRecording
                }
                completion()
            }
        }
    }
}
