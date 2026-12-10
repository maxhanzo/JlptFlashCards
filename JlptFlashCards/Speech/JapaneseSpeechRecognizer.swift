import Foundation
import Speech
import AVFAudio
#if DEBUG
import os
#endif

enum SpeechCaptureFailure: Equatable {
    case unavailable(stage: String, domain: String?, code: Int?)
    case startup(stage: String, domain: String?, code: Int?)
    case recognition(stage: String, domain: String?, code: Int?)
    case audioSessionInterrupted(type: String)

    var isUnavailable: Bool {
        if case .unavailable = self { return true }
        return false
    }
}

struct AudioInputFormatValidity {
    static func isValid(sampleRate: Double, channelCount: UInt32) -> Bool {
        sampleRate > 0 && channelCount > 0
    }
}

final class SpeechCaptureGenerationGate {
    private(set) var current = 0
    private let lock = NSLock()

    func begin() -> Int {
        lock.lock()
        defer { lock.unlock() }
        current += 1
        return current
    }

    func invalidate() {
        lock.lock()
        defer { lock.unlock() }
        current += 1
    }

    func accepts(_ generation: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return current == generation
    }

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return current
    }
}

protocol JapaneseSpeechRecognizer: AnyObject {
    var isReady: Bool { get }
    func requestReadiness(_ completion: @escaping (Bool) -> Void)
    func start(
        token: UUID,
        finished: @escaping (UUID, TimeInterval) -> Void,
        transcript: @escaping (UUID, String, TimeInterval, Bool) -> Void,
        interruption: @escaping (SpeechCaptureFailure) -> Void,
        inputLevel: @escaping (Float) -> Void
    )
    func stop(token: UUID?, completion: @escaping () -> Void)
}

final class SystemJapaneseSpeechRecognizer: NSObject, JapaneseSpeechRecognizer {
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ja-JP"))
    private let audioEngine = AVAudioEngine()
    private let audioCoordinator = PracticeAudioSessionCoordinator.shared
    private let captureOwnerID = UUID()
    private var audioSession: AVAudioSession { audioCoordinator.session }
    private var task: SFSpeechRecognitionTask?
    private var interruptionObserver: NSObjectProtocol?
    private let generationGate = SpeechCaptureGenerationGate()
    private var tapInstalled = false
    private var sessionOwned = false
    private var activeCaptureGeneration: Int?
    private var activeCaptureToken: UUID?
    private var diagnosticRoundID: UUID?

    private let stateLock = NSLock()
    private var inputBufferCountValue = 0
    private var captureStateValue = "idle"

    private(set) var inputBufferCount: Int {
        get {
            stateLock.lock()
            defer { stateLock.unlock() }
            return inputBufferCountValue
        }
        set {
            stateLock.lock()
            inputBufferCountValue = newValue
            stateLock.unlock()
        }
    }

    private(set) var captureState: String {
        get {
            stateLock.lock()
            defer { stateLock.unlock() }
            return captureStateValue
        }
        set {
            stateLock.lock()
            captureStateValue = newValue
            stateLock.unlock()
        }
    }

    #if DEBUG
    private let logger = Logger(subsystem: "com.uedasoft.JlptFlashCards", category: "speech-capture")
    #endif

    var isReady: Bool {
        recognizer?.isAvailable == true && recognizer?.supportsOnDeviceRecognition == true
    }

    func setDiagnosticRoundID(_ roundID: UUID) {
        audioCoordinator.queue.async { [weak self] in
            self?.diagnosticRoundID = roundID
        }
    }

    func requestReadiness(_ completion: @escaping (Bool) -> Void) {
        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            self?.debugLog("readiness authorization=\(status.rawValue)")
            self?.audioSession.requestRecordPermission { [weak self] microphoneGranted in
                DispatchQueue.main.async {
                    let available = self?.recognizer?.isAvailable == true
                    let onDevice = self?.recognizer?.supportsOnDeviceRecognition == true
                    let ready = status == .authorized && microphoneGranted && available && onDevice
                    self?.captureState = ready ? "ready" : "unavailable"
                    self?.debugLog("readiness microphone=\(microphoneGranted) jaJPAvailable=\(available) onDevice=\(onDevice)")
                    completion(ready)
                }
            }
        }
    }

    func start(
        token: UUID,
        finished: @escaping (UUID, TimeInterval) -> Void,
        transcript: @escaping (UUID, String, TimeInterval, Bool) -> Void,
        interruption: @escaping (SpeechCaptureFailure) -> Void,
        inputLevel: @escaping (Float) -> Void
    ) {
        let captureGeneration = generationGate.begin()
        audioCoordinator.queue.async { [weak self] in
            guard let self else { return }
            self.cancelCurrentCapture(reason: "new-generation", invalidate: false, expectedToken: nil)
            self.startCapture(
                token: token,
                finished: finished,
                transcript: transcript,
                interruption: interruption,
                inputLevel: inputLevel,
                generation: captureGeneration
            )
        }
    }

    private func startCapture(
        token: UUID,
        finished: @escaping (UUID, TimeInterval) -> Void,
        transcript: @escaping (UUID, String, TimeInterval, Bool) -> Void,
        interruption: @escaping (SpeechCaptureFailure) -> Void,
        inputLevel: @escaping (Float) -> Void,
        generation: Int
    ) {
        dispatchPrecondition(condition: .onQueue(audioCoordinator.queue))

        guard let recognizer else {
            fail(.unavailable(stage: "recognizer-missing", domain: nil, code: nil), interruption: interruption, generation: generation, token: token)
            return
        }

        let available = recognizer.isAvailable
        let onDevice = recognizer.supportsOnDeviceRecognition
        debugLog("round=\(diagnosticRoundID?.uuidString ?? "none") generation=\(generation) start auth=authorized jaJPAvailable=\(available) onDevice=\(onDevice)")
        guard available && onDevice else {
            fail(.unavailable(stage: "recognizer-readiness", domain: nil, code: nil), interruption: interruption, generation: generation, token: token)
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        let node = audioEngine.inputNode
        inputBufferCount = 0

        do {
            activeCaptureGeneration = generation
            activeCaptureToken = token
            try audioSession.setCategory(.record, mode: .measurement, options: [.duckOthers, .allowBluetooth])
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
            audioCoordinator.claimCapture(for: captureOwnerID, token: token)
            sessionOwned = true

            let route = audioSession.currentRoute
            let hardwareFormat = node.inputFormat(forBus: 0)
            let tapFormat = node.outputFormat(forBus: 0)
            debugLog("round=\(diagnosticRoundID?.uuidString ?? "none") generation=\(generation) input-route=\(routeSummary(route)) hardware-sample-rate=\(hardwareFormat.sampleRate) hardware-channels=\(hardwareFormat.channelCount) tap-sample-rate=\(tapFormat.sampleRate) tap-channels=\(tapFormat.channelCount)")
            guard AudioInputFormatValidity.isValid(sampleRate: hardwareFormat.sampleRate, channelCount: hardwareFormat.channelCount),
                  AudioInputFormatValidity.isValid(sampleRate: tapFormat.sampleRate, channelCount: tapFormat.channelCount) else {
                fail(.startup(stage: "invalid-input-format", domain: nil, code: nil), interruption: interruption, generation: generation, token: token)
                return
            }

            node.installTap(onBus: 0, bufferSize: 1024, format: tapFormat) { [weak self] buffer, _ in
                guard let self, self.generationGate.accepts(generation) else {
                    return
                }
                request.append(buffer)
                self.inputBufferCount += 1
                if self.inputBufferCount == 1 {
                    self.debugLog("round=\(self.diagnosticRoundID?.uuidString ?? "none") generation=\(generation) first-input-buffer-reached-request")
                }
                inputLevel(min(1, max(0, buffer.averagePowerApproximation)))
            }
            tapInstalled = true

            try audioEngine.start()
            captureState = "listening"
            debugLog("round=\(diagnosticRoundID?.uuidString ?? "none") generation=\(generation) audio-engine started buffers=\(inputBufferCount)")
        } catch {
            fail(.startup(stage: "audio-session-or-engine-start", domain: (error as NSError).domain, code: (error as NSError).code), interruption: interruption, generation: generation, token: token)
            return
        }

        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: audioSession,
            queue: .main
        ) { [weak self] notification in
            guard let self, self.generationGate.accepts(generation) else { return }
            guard
                let rawType = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                let type = AVAudioSession.InterruptionType(rawValue: rawType)
            else {
                return
            }
            let typeName = type == .began ? "began" : "ended"
            self.debugLog("round=\(self.diagnosticRoundID?.uuidString ?? "none") generation=\(generation) audio-session-interruption type=\(typeName)")
            guard type == .began else { return }
            self.captureState = "interrupted"
            interruption(.audioSessionInterrupted(type: typeName))
        }

        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self, self.generationGate.accepts(generation) else {
                self?.debugLog("stale-recognition-callback ignored")
                return
            }
            let now = ProcessInfo.processInfo.systemUptime
            if let result {
                self.debugLog("t=\(now) round=\(self.diagnosticRoundID?.uuidString ?? "none") generation=\(generation) recognition-result final=\(result.isFinal) candidateLength=\(result.bestTranscription.formattedString.count) buffers=\(self.inputBufferCount)")
                if result.isFinal {
                    finished(token, now)
                }
                transcript(token, result.bestTranscription.formattedString, now, result.isFinal)
            } else if let error {
                self.captureState = "interrupted"
                self.debugLog("round=\(self.diagnosticRoundID?.uuidString ?? "none") generation=\(generation) recognizer-callback-failure buffers=\(self.inputBufferCount) domain=\((error as NSError).domain) code=\((error as NSError).code)")
                interruption(.recognition(stage: "recognition-task-callback", domain: (error as NSError).domain, code: (error as NSError).code))
            }
        }
    }

    func stop(token: UUID?, completion: @escaping () -> Void) {
        guard let token else {
            completion()
            return
        }
        // Retain the recognizer until the serialized teardown has completed.
        // A ViewModel may be released immediately after Stop/Close, but its
        // audio resources must still be removed before the next round starts.
        audioCoordinator.queue.async { [self] in
            guard self.activeCaptureToken == token else {
                self.debugLog("stale-stop-ignored requestedToken=\(token.uuidString) activeToken=\(self.activeCaptureToken?.uuidString ?? "none") generation=\(self.activeCaptureGeneration ?? 0)")
                completion()
                return
            }
            self.cancelCurrentCapture(reason: "intentional-stop", invalidate: true, expectedToken: token)
            completion()
        }
    }

    private func cancelCurrentCapture(reason: String, invalidate: Bool, expectedToken: UUID?) {
        dispatchPrecondition(condition: .onQueue(audioCoordinator.queue))
        guard expectedToken == nil || activeCaptureToken == expectedToken else {
            debugLog("stale-teardown-ignored reason=\(reason) requestedToken=\(expectedToken?.uuidString ?? "none") activeToken=\(activeCaptureToken?.uuidString ?? "none") generation=\(activeCaptureGeneration ?? 0)")
            return
        }
        let oldGeneration = generationGate.value
        if invalidate { generationGate.invalidate() }
        interruptionObserver.map(NotificationCenter.default.removeObserver)
        interruptionObserver = nil
        audioEngine.stop()
        if tapInstalled {
            audioEngine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        task?.cancel()
        task = nil
        if sessionOwned {
            if let activeCaptureToken {
                audioCoordinator.releaseCapture(for: captureOwnerID, token: activeCaptureToken)
            }
            sessionOwned = false
        }
        activeCaptureGeneration = nil
        activeCaptureToken = nil
        if captureState == "listening" {
            captureState = "idle"
        }
        debugLog("round=\(diagnosticRoundID?.uuidString ?? "none") generation=\(oldGeneration) cancelled reason=\(reason) tapInstalled=\(tapInstalled) sessionOwned=\(sessionOwned)")
    }

    private func fail(
        _ failure: SpeechCaptureFailure,
        interruption: @escaping (SpeechCaptureFailure) -> Void,
        generation: Int,
        token: UUID
    ) {
        guard generationGate.accepts(generation) else { return }
        captureState = failure.isUnavailable ? "unavailable" : "interrupted"
        switch failure {
        case let .unavailable(stage, domain, code), let .startup(stage, domain, code), let .recognition(stage, domain, code):
            debugLog("round=\(diagnosticRoundID?.uuidString ?? "none") generation=\(generation) failure stage=\(stage) domain=\(domain ?? "none") code=\(code.map(String.init) ?? "none") buffers=\(inputBufferCount)")
        case let .audioSessionInterrupted(type):
            debugLog("round=\(diagnosticRoundID?.uuidString ?? "none") generation=\(generation) failure stage=audio-session-interruption type=\(type) buffers=\(inputBufferCount)")
        }
        cancelCurrentCapture(reason: "startup-failure", invalidate: false, expectedToken: token)
        interruption(failure)
    }

    private func routeSummary(_ route: AVAudioSessionRouteDescription) -> String {
        route.inputs.map { "\($0.portType.rawValue):\($0.portName)" }.joined(separator: ",")
    }

    private func debugLog(_ message: String) {
        #if DEBUG
        logger.debug("\(message, privacy: .public)")
        #endif
    }
}

private extension AVAudioPCMBuffer {
    var averagePowerApproximation: Float {
        guard let channelData = floatChannelData?[0] else { return 0 }
        let count = Int(frameLength)
        guard count > 0 else { return 0 }
        var sum: Float = 0
        for index in Swift.stride(from: 0, to: count, by: Swift.max(1, count / 64)) {
            sum += abs(channelData[index])
        }
        return min(1, sum / 64 * 4)
    }
}
