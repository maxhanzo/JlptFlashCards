import AVFAudio
import Foundation
#if DEBUG
import os
#endif

protocol JapaneseSpeechPlayback: AnyObject {
    func speak(_ text: String, completion: @escaping () -> Void)
    func stop()
}

final class SystemJapaneseSpeechPlayback: NSObject, JapaneseSpeechPlayback, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private let audioSession = AVAudioSession.sharedInstance()
    private var completion: (() -> Void)?
    private var utteranceGeneration = 0

    #if DEBUG
    private let logger = Logger(subsystem: "com.uedasoft.JlptFlashCards", category: "speech-playback")
    #endif

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func speak(_ text: String, completion: @escaping () -> Void) {
        utteranceGeneration += 1
        let generation = utteranceGeneration
        self.completion = completion
        debugLog("generation=\(generation) utterance-submitted characterCount=\(text.count)")

        do {
            try audioSession.setCategory(.playback, mode: .spokenAudio)
            debugLog("generation=\(generation) audio-session category=playback")
            try audioSession.setActive(true)
            debugLog("generation=\(generation) audio-session activated route=\(routeSummary())")
        } catch {
            debugLog("generation=\(generation) audio-session activation-failed domain=\((error as NSError).domain) code=\((error as NSError).code)")
        }

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "ja-JP")
        synthesizer.speak(utterance)
    }

    func stop() {
        guard completion != nil else { return }
        debugLog("generation=\(utteranceGeneration) stop-requested")
        synthesizer.stopSpeaking(at: .immediate)
        complete(reason: "stop")
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        debugLog("generation=\(utteranceGeneration) synthesis-started route=\(routeSummary())")
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        debugLog("generation=\(utteranceGeneration) synthesis-finished")
        complete(reason: "finish")
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        debugLog("generation=\(utteranceGeneration) synthesis-cancelled")
        complete(reason: "cancel")
    }

    private func complete(reason: String) {
        guard let completion else {
            debugLog("generation=\(utteranceGeneration) duplicate-completion reason=\(reason)")
            return
        }
        self.completion = nil

        do {
            try audioSession.setActive(false, options: .notifyOthersOnDeactivation)
            debugLog("generation=\(utteranceGeneration) audio-session deactivated reason=\(reason)")
        } catch {
            debugLog("generation=\(utteranceGeneration) audio-session deactivation-failed domain=\((error as NSError).domain) code=\((error as NSError).code)")
        }

        // Deactivate before advancing the engine. The next prompt may activate
        // the capture session synchronously from the completion callback.
        completion()
    }

    private func routeSummary() -> String {
        audioSession.currentRoute.outputs.map { "\($0.portType.rawValue):\($0.portName)" }.joined(separator: ",")
    }

    private func debugLog(_ message: String) {
        #if DEBUG
        logger.debug("\(message, privacy: .public)")
        #endif
    }
}
