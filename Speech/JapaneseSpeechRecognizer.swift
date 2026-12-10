import Foundation
import Speech
import AVFAudio

protocol JapaneseSpeechRecognizer: AnyObject {
    var isReady: Bool { get }
    func requestReadiness(_ completion: @escaping (Bool) -> Void)
    func start(token: UUID, finished: @escaping (UUID, TimeInterval) -> Void, transcript: @escaping (UUID, String, TimeInterval, Bool) -> Void, interruption: @escaping () -> Void)
    func stop()
}

final class SystemJapaneseSpeechRecognizer: NSObject, JapaneseSpeechRecognizer {
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ja-JP"))
    private let audioEngine = AVAudioEngine()
    private var task: SFSpeechRecognitionTask?

    var isReady: Bool { recognizer?.isAvailable == true }

    func requestReadiness(_ completion: @escaping (Bool) -> Void) {
        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            DispatchQueue.main.async {
                completion(status == .authorized && self?.isReady == true && self?.recognizer?.supportsOnDeviceRecognition == true)
            }
        }
    }

    func start(token: UUID, finished: @escaping (UUID, TimeInterval) -> Void, transcript: @escaping (UUID, String, TimeInterval, Bool) -> Void, interruption: @escaping () -> Void) {
        guard let recognizer, recognizer.isAvailable else { interruption(); return }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        let node = audioEngine.inputNode
        node.installTap(onBus: 0, bufferSize: 1024, format: node.outputFormat(forBus: 0)) { buffer, _ in request.append(buffer) }
        do {
            try AVAudioSession.sharedInstance().setCategory(.record, mode: .measurement, options: .duckOthers)
            try AVAudioSession.sharedInstance().setActive(true, options: .notifyOthersOnDeactivation)
            try audioEngine.start()
        } catch { interruption(); return }
        task = recognizer.recognitionTask(with: request) { result, error in
            if let result {
                let now = ProcessInfo.processInfo.systemUptime
                transcript(token, result.bestTranscription.formattedString, now, result.isFinal)
                if result.isFinal { finished(token, now) }
            } else if error != nil { interruption() }
        }
    }

    func stop() {
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        task?.cancel()
        task = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
