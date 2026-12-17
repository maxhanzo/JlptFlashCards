import AVFAudio
import Foundation
import Dispatch
#if DEBUG
import os
#endif

protocol JapaneseSpeechPlayback: AnyObject {
    func speak(_ text: String, completion: @escaping () -> Void)
    func stop()
}

/// Produces the learner-only playback view of a retained Fujie WAV. The
/// original data is still passed to recognition; this helper only removes
/// unhelpful leading room noise/silence when there is a confident onset.
struct LearnerRecordingPlayback {
    private static let leadIn: TimeInterval = 0.08
    private static let analysisWindow: TimeInterval = 0.02
    private static let amplitudeThreshold: Int16 = 420

    static func data(from recording: Data) -> Data {
        guard let wav = PCM16WAV(recording), wav.channels == 1 else { return recording }
        let windowSamples = max(1, Int(wav.sampleRate * analysisWindow))
        let sampleCount = wav.pcm.count
        guard sampleCount >= windowSamples * 3 else { return recording }

        var onset: Int?
        var consecutiveSpeechWindows = 0
        var windowStart = 0
        while windowStart + windowSamples <= sampleCount {
            let hasSpeech = wav.pcm[windowStart ..< windowStart + windowSamples]
                .contains { abs(Int($0)) >= Int(amplitudeThreshold) }
            consecutiveSpeechWindows = hasSpeech ? consecutiveSpeechWindows + 1 : 0
            if consecutiveSpeechWindows >= 3 {
                onset = windowStart - (windowSamples * 2)
                break
            }
            windowStart += windowSamples
        }

        guard let onset else { return recording }
        let start = max(0, onset - Int(wav.sampleRate * leadIn))
        guard start >= windowSamples, start < sampleCount else { return recording }
        return wav.data(startingAtSample: start)
    }

    private struct PCM16WAV {
        let sampleRate: Double
        let channels: Int
        let pcm: [Int16]
        let dataOffset: Int
        let source: Data

        init?(_ data: Data) {
            guard data.count >= 44,
                  data.prefix(4) == Data("RIFF".utf8),
                  data.subdata(in: 8 ..< 12) == Data("WAVE".utf8) else { return nil }
            var cursor = 12
            var sampleRate: UInt32?
            var channels: UInt16?
            var bitsPerSample: UInt16?
            var dataOffset: Int?
            var dataSize: Int?
            while cursor + 8 <= data.count {
                let chunkID = data.subdata(in: cursor ..< cursor + 4)
                let size = Int(data.readUInt32LE(at: cursor + 4))
                let payload = cursor + 8
                guard payload <= data.count, size >= 0, payload + size <= data.count else { return nil }
                if chunkID == Data("fmt ".utf8), size >= 16 {
                    guard data.readUInt16LE(at: payload) == 1 else { return nil }
                    channels = data.readUInt16LE(at: payload + 2)
                    sampleRate = data.readUInt32LE(at: payload + 4)
                    bitsPerSample = data.readUInt16LE(at: payload + 14)
                } else if chunkID == Data("data".utf8) {
                    dataOffset = payload
                    dataSize = size
                    break
                }
                cursor = payload + size + (size.isMultiple(of: 2) ? 0 : 1)
            }
            guard let sampleRate, let channels, let bitsPerSample,
                  let dataOffset, let dataSize,
                  channels == 1, bitsPerSample == 16,
                  dataOffset + dataSize <= data.count,
                  dataSize >= 2 else { return nil }
            self.sampleRate = Double(sampleRate)
            self.channels = Int(channels)
            self.dataOffset = dataOffset
            self.source = data
            self.pcm = stride(from: dataOffset, to: dataOffset + dataSize - 1, by: 2).map {
                Int16(bitPattern: data.readUInt16LE(at: $0))
            }
        }

        func data(startingAtSample start: Int) -> Data {
            let pcmStart = dataOffset + start * 2
            let pcmBytes = pcm.count - start
            var output = Data()
            output.appendASCII("RIFF")
            output.appendLittleEndian(UInt32(36 + pcmBytes * 2))
            output.appendASCII("WAVEfmt ")
            output.appendLittleEndian(UInt32(16))
            output.appendLittleEndian(UInt16(1))
            output.appendLittleEndian(UInt16(channels))
            output.appendLittleEndian(UInt32(sampleRate))
            output.appendLittleEndian(UInt32(sampleRate * 2))
            output.appendLittleEndian(UInt16(2))
            output.appendLittleEndian(UInt16(16))
            output.appendASCII("data")
            output.appendLittleEndian(UInt32(pcmBytes * 2))
            // Copying the PCM bytes preserves the original speed and all
            // pauses after the selected playback start.
            output.append(source.subdata(in: pcmStart ..< pcmStart + pcmBytes * 2))
            return output
        }
    }
}

private extension Data {
    func readUInt16LE(at offset: Int) -> UInt16 {
        UInt16(self[offset]) | (UInt16(self[offset + 1]) << 8)
    }

    func readUInt32LE(at offset: Int) -> UInt32 {
        UInt32(readUInt16LE(at: offset)) | (UInt32(readUInt16LE(at: offset + 2)) << 16)
    }

    mutating func appendASCII(_ value: String) {
        append(value.data(using: .ascii)!)
    }

    mutating func appendLittleEndian<T: FixedWidthInteger>(_ value: T) {
        var value = value.littleEndian
        Swift.withUnsafeBytes(of: &value) { append(contentsOf: $0) }
    }
}

final class PracticeFeedbackAudio: NSObject, AVAudioPlayerDelegate {
    private let audioCoordinator = PracticeAudioSessionCoordinator.shared
    private var player: AVAudioPlayer?
    private var completion: (() -> Void)?

    func play(named resourceName: String, completion: @escaping () -> Void) {
        finish()
        guard let url = resourceURL(named: resourceName) else {
            completion()
            return
        }

        do {
            try audioCoordinator.sync {
                try audioCoordinator.session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
                try audioCoordinator.session.setActive(true, options: .notifyOthersOnDeactivation)
            }
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            self.player = player
            self.completion = completion
            if !player.play() {
                finish()
            }
        } catch {
            completion()
        }
    }

    func play(data: Data, completion: @escaping () -> Void) {
        finish()
        do {
            try audioCoordinator.sync {
                try audioCoordinator.session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
                try audioCoordinator.session.setActive(true, options: .notifyOthersOnDeactivation)
            }
            let player = try AVAudioPlayer(data: data)
            player.delegate = self
            self.player = player
            self.completion = completion
            if !player.play() { finish() }
        } catch {
            completion()
        }
    }

    func stop() { finish() }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        finish()
    }

    private func finish() {
        player?.stop()
        player = nil
        let completion = self.completion
        self.completion = nil
        completion?()
    }

    private func resourceURL(named resourceName: String) -> URL? {
        let bundle = Bundle.main
        return bundle.url(forResource: resourceName, withExtension: "mp3", subdirectory: "Resources/Audio")
            ?? bundle.url(forResource: resourceName, withExtension: "mp3", subdirectory: "Audio")
            ?? bundle.url(forResource: resourceName, withExtension: "mp3")
    }
}

final class PracticeAudioSessionCoordinator {
    static let shared = PracticeAudioSessionCoordinator()

    let session = AVAudioSession.sharedInstance()
    let queue: DispatchQueue
    private let queueKey = DispatchSpecificKey<UInt8>()
    private var captureLease: (owner: UUID, token: UUID)?
    #if DEBUG
    private let logger = Logger(subsystem: "com.uedasoft.JlptFlashCards", category: "audio-ownership")
    #endif

    private init() {
        queue = DispatchQueue(label: "com.uedasoft.JlptFlashCards.audio-session", qos: .userInitiated)
        queue.setSpecific(key: queueKey, value: 1)
    }

    func sync<T>(_ work: () throws -> T) rethrows -> T {
        if DispatchQueue.getSpecific(key: queueKey) != nil {
            return try work()
        }
        return try queue.sync(execute: work)
    }

    func claimCapture(for owner: UUID, token: UUID) {
        dispatchPrecondition(condition: .onQueue(queue))
        debugLog("capture-claim owner=\(owner.uuidString) token=\(token.uuidString) previousOwner=\(captureLease?.owner.uuidString ?? "none") previousToken=\(captureLease?.token.uuidString ?? "none")")
        captureLease = (owner, token)
    }

    func ownsCapture(_ owner: UUID, token: UUID) -> Bool {
        dispatchPrecondition(condition: .onQueue(queue))
        return captureLease?.owner == owner && captureLease?.token == token
    }

    func releaseCapture(for owner: UUID, token: UUID) {
        dispatchPrecondition(condition: .onQueue(queue))
        guard captureLease?.owner == owner, captureLease?.token == token else {
            debugLog("capture-release-ignored owner=\(owner.uuidString) token=\(token.uuidString) currentOwner=\(captureLease?.owner.uuidString ?? "none") currentToken=\(captureLease?.token.uuidString ?? "none")")
            return
        }
        debugLog("capture-release owner=\(owner.uuidString) token=\(token.uuidString)")
        captureLease = nil
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func debugLog(_ message: String) {
        #if DEBUG
        logger.debug("\(message, privacy: .public)")
        #endif
    }
}

final class SystemJapaneseSpeechPlayback: NSObject, JapaneseSpeechPlayback, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private let audioCoordinator = PracticeAudioSessionCoordinator.shared
    private var audioSession: AVAudioSession { audioCoordinator.session }
    private var completion: (() -> Void)?
    private var utteranceGeneration = 0
    private var diagnosticRoundID: UUID?

    #if DEBUG
    private let logger = Logger(subsystem: "com.uedasoft.JlptFlashCards", category: "speech-playback")
    #endif

    override init() {
        super.init()
        synthesizer.delegate = self
        // Keep synthesis on the same explicitly owned session as capture. The
        // capture adapter deactivates its record session before this adapter is
        // called; using one handoff makes the output route and completion order
        // deterministic instead of letting AVSpeechSynthesizer race teardown.
        synthesizer.usesApplicationAudioSession = true
        debugLog("initialized usesApplicationAudioSession=true")
    }

    func setDiagnosticRoundID(_ roundID: UUID) {
        diagnosticRoundID = roundID
    }

    func speak(_ text: String, completion: @escaping () -> Void) {
        speak(text, rateMultiplier: nil, completion: completion)
    }

    func speak(_ text: String, rateMultiplier: Float?, completion: @escaping () -> Void) {
        utteranceGeneration += 1
        let generation = utteranceGeneration
        self.completion = completion
        let voice = AVSpeechSynthesisVoice(language: "ja-JP")
        let activationError = audioCoordinator.sync { () -> Error? in
            do {
                // `.playback` already routes to the device's normal output.
                // `.defaultToSpeaker` is only valid for play-and-record
                // sessions and causes AVAudioSession activation to fail.
                try audioSession.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
                try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
                routeNormalPhoneOutputIfNeeded()
                debugLog("t=\(uptime()) round=\(diagnosticRoundID?.uuidString ?? "none") audio-session playback-active generation=\(generation) route=\(routeSummary()) category=\(audioSession.category.rawValue) mode=\(audioSession.mode.rawValue)")
                return nil
            } catch {
                return error
            }
        }
        if let activationError {
            debugLog("t=\(uptime()) audio-session playback-failed generation=\(generation) domain=\((activationError as NSError).domain) code=\((activationError as NSError).code)")
            complete(reason: "audio-session-failure")
            return
        }
        debugLog("t=\(uptime()) round=\(diagnosticRoundID?.uuidString ?? "none") generation=\(generation) utterance-submitted characterCount=\(text.count) voiceAvailable=\(voice != nil) route=\(routeSummary())")

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = max(AVSpeechUtteranceMinimumSpeechRate, AVSpeechUtteranceDefaultSpeechRate * (rateMultiplier ?? 0.85))
        utterance.volume = 1
        synthesizer.speak(utterance)
    }

    func stop() {
        guard completion != nil else { return }
        debugLog("t=\(uptime()) round=\(diagnosticRoundID?.uuidString ?? "none") generation=\(utteranceGeneration) stop-requested route=\(routeSummary())")
        synthesizer.stopSpeaking(at: .immediate)
        complete(reason: "stop")
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        debugLog("t=\(uptime()) round=\(diagnosticRoundID?.uuidString ?? "none") generation=\(utteranceGeneration) synthesis-started route=\(routeSummary())")
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        debugLog("t=\(uptime()) round=\(diagnosticRoundID?.uuidString ?? "none") generation=\(utteranceGeneration) synthesis-finished route=\(routeSummary())")
        complete(reason: "finish")
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        debugLog("t=\(uptime()) round=\(diagnosticRoundID?.uuidString ?? "none") generation=\(utteranceGeneration) synthesis-cancelled route=\(routeSummary())")
        complete(reason: "cancel")
    }

    private func complete(reason: String) {
        guard let completion else {
            debugLog("t=\(uptime()) generation=\(utteranceGeneration) duplicate-completion reason=\(reason) route=\(routeSummary())")
            return
        }
        self.completion = nil
        audioCoordinator.sync {
            try? audioSession.setActive(false, options: .notifyOthersOnDeactivation)
        }

        debugLog("t=\(uptime()) generation=\(utteranceGeneration) completion-delivered reason=\(reason) route=\(routeSummary())")
        // The synthesizer owns its playback session. Completion is delivered
        // only after synthesis ends, before the engine starts the next capture.
        completion()
    }

    private func uptime() -> TimeInterval {
        ProcessInfo.processInfo.systemUptime
    }

    private func routeSummary() -> String {
        audioSession.currentRoute.outputs.map { "\($0.portType.rawValue):\($0.portName)" }.joined(separator: ",")
    }

    private func routeNormalPhoneOutputIfNeeded() {
        let outputs = audioSession.currentRoute.outputs
        let hasExternalOutput = outputs.contains { output in
            switch output.portType {
            case .headphones, .bluetoothA2DP, .bluetoothHFP, .bluetoothLE:
                return true
            default:
                return false
            }
        }
        guard !hasExternalOutput,
              outputs.contains(where: { $0.portType == .builtInReceiver }) else { return }

        do {
            try audioSession.overrideOutputAudioPort(.speaker)
            debugLog("t=\(uptime()) output-overridden-to-speaker route=\(routeSummary())")
        } catch {
            debugLog("t=\(uptime()) output-speaker-override-failed domain=\((error as NSError).domain) code=\((error as NSError).code) route=\(routeSummary())")
        }
    }

    private func debugLog(_ message: String) {
        #if DEBUG
        logger.debug("\(message, privacy: .public)")
        #endif
    }
}
