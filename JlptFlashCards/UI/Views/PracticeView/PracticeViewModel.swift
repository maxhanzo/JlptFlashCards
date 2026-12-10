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
    private let engine: PracticeRoundEngine
    private let recognizer: JapaneseSpeechRecognizer?
    private let timerScheduler: PracticeTimerScheduler
    private var timer: AnyCancellable?
    private var cancellables = Set<AnyCancellable>()
    private var speechReady = true
    private let recognitionStartGate = RecognitionStartGate()
    private var activeRecognitionToken: UUID?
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
                    let before = self.engine.state
                    let attemptCount = self.engine.attempts.count
                    let next = self.engine.transcript(text, at: time, token: token, isFinal: isFinal)
                    self.debugLog("t=\(time) recognition-candidate token=\(token.uuidString) final=\(isFinal) candidateLength=\(text.count) before=\(String(describing: before.phase)) after=\(String(describing: next.phase)) attemptsDelta=\(self.engine.attempts.count - attemptCount)")
                    self.state = .loaded(next)
                }
            },
            interruption: { [weak self] failure in
                Task { @MainActor in
                    guard let self else { return }
                    self.recognitionStartGate.reset()
                    self.captureState = failure.isUnavailable ? .unavailable : .interrupted
                    self.captureMessage = failure.isUnavailable
                        ? "Japanese speech recognition is unavailable. Retry or exit."
                        : "Speech capture was interrupted. Resume when the microphone is available."
                    self.state = .loaded(self.engine.interruption())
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
    func saidThis() { publish(engine.correctCurrentMiss()) }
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
                completion()
            }
        }
    }
}
