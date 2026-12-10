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

final class SpeechCaptureGenerationGate {
    private(set) var current = 0

    func begin() -> Int {
        current += 1
        return current
    }

    func invalidate() {
        current += 1
    }

    func accepts(_ generation: Int) -> Bool {
        current == generation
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
    func stop()
}

final class SystemJapaneseSpeechRecognizer: NSObject, JapaneseSpeechRecognizer {
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ja-JP"))
    private let audioEngine = AVAudioEngine()
    private let audioSession = AVAudioSession.sharedInstance()
    private var task: SFSpeechRecognitionTask?
    private var interruptionObserver: NSObjectProtocol?
    private let generationGate = SpeechCaptureGenerationGate()

    private(set) var inputBufferCount = 0
    private(set) var captureState = "idle"

    #if DEBUG
    private let logger = Logger(subsystem: "com.uedasoft.JlptFlashCards", category: "speech-capture")
    #endif

    var isReady: Bool {
        recognizer?.isAvailable == true && recognizer?.supportsOnDeviceRecognition == true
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
        cancelCurrentCapture(reason: "new-generation")
        let captureGeneration = generationGate.begin()

        guard let recognizer else {
            fail(.unavailable(stage: "recognizer-missing", domain: nil, code: nil), interruption: interruption, generation: captureGeneration)
            return
        }

        let available = recognizer.isAvailable
        let onDevice = recognizer.supportsOnDeviceRecognition
        debugLog("generation=\(captureGeneration) start auth=authorized jaJPAvailable=\(available) onDevice=\(onDevice)")
        guard available && onDevice else {
            fail(.unavailable(stage: "recognizer-readiness", domain: nil, code: nil), interruption: interruption, generation: captureGeneration)
            return
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        let node = audioEngine.inputNode
        inputBufferCount = 0

        do {
            try audioSession.setCategory(.record, mode: .measurement, options: [.duckOthers, .allowBluetooth])
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
            debugLog("generation=\(captureGeneration) audio-session active")

            node.installTap(onBus: 0, bufferSize: 1024, format: node.outputFormat(forBus: 0)) { [weak self] buffer, _ in
                guard let self, self.generationGate.accepts(captureGeneration) else {
                    return
                }
                request.append(buffer)
                self.inputBufferCount += 1
                if self.inputBufferCount == 1 {
                    self.debugLog("generation=\(captureGeneration) first-input-buffer-reached-request")
                }
                inputLevel(min(1, max(0, buffer.averagePowerApproximation)))
            }

            try audioEngine.start()
            captureState = "listening"
            debugLog("generation=\(captureGeneration) audio-engine started buffers=\(inputBufferCount)")
        } catch {
            fail(.startup(stage: "audio-session-or-engine-start", domain: (error as NSError).domain, code: (error as NSError).code), interruption: interruption, generation: captureGeneration)
            return
        }

        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: audioSession,
            queue: .main
        ) { [weak self] notification in
            guard let self, self.generationGate.accepts(captureGeneration) else { return }
            guard
                let rawType = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                let type = AVAudioSession.InterruptionType(rawValue: rawType)
            else {
                return
            }
            let typeName = type == .began ? "began" : "ended"
            self.debugLog("generation=\(captureGeneration) audio-session-interruption type=\(typeName)")
            guard type == .began else { return }
            self.captureState = "interrupted"
            interruption(.audioSessionInterrupted(type: typeName))
        }

        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self, self.generationGate.accepts(captureGeneration) else {
                self?.debugLog("stale-recognition-callback ignored")
                return
            }
            let now = ProcessInfo.processInfo.systemUptime
            if let result {
                if result.isFinal {
                    finished(token, now)
                }
                transcript(token, result.bestTranscription.formattedString, now, result.isFinal)
            } else if let error {
                self.captureState = "interrupted"
                self.debugLog("generation=\(captureGeneration) recognizer-callback-failure buffers=\(self.inputBufferCount)")
                interruption(.recognition(stage: "recognition-task-callback", domain: (error as NSError).domain, code: (error as NSError).code))
            }
        }
    }

    func stop() {
        cancelCurrentCapture(reason: "intentional-stop")
    }

    private func cancelCurrentCapture(reason: String) {
        let oldGeneration = generationGate.current
        generationGate.invalidate()
        interruptionObserver.map(NotificationCenter.default.removeObserver)
        interruptionObserver = nil
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        task?.cancel()
        task = nil
        try? audioSession.setActive(false, options: .notifyOthersOnDeactivation)
        if captureState == "listening" {
            captureState = "idle"
        }
        debugLog("generation=\(oldGeneration) cancelled reason=\(reason)")
    }

    private func fail(
        _ failure: SpeechCaptureFailure,
        interruption: @escaping (SpeechCaptureFailure) -> Void,
        generation: Int
    ) {
        guard generationGate.accepts(generation) else { return }
        captureState = failure.isUnavailable ? "unavailable" : "interrupted"
        switch failure {
        case let .unavailable(stage, domain, code), let .startup(stage, domain, code), let .recognition(stage, domain, code):
            debugLog("generation=\(generation) failure stage=\(stage) domain=\(domain ?? "none") code=\(code.map(String.init) ?? "none") buffers=\(inputBufferCount)")
        case let .audioSessionInterrupted(type):
            debugLog("generation=\(generation) failure stage=audio-session-interruption type=\(type) buffers=\(inputBufferCount)")
        }
        interruption(failure)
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
