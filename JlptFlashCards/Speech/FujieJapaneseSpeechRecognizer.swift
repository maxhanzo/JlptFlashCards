import Foundation
import AVFAudio

#if DEBUG
/// DEBUG-only recognizer that owns the microphone for one round, then sends the
/// completed WAV utterance to the Mac Fujie Lab service.
final class FujieJapaneseSpeechRecognizer: NSObject, JapaneseSpeechRecognizer {
    private let audioCoordinator = PracticeAudioSessionCoordinator.shared
    private let audioEngine = AVAudioEngine()
    private let captureOwnerID = UUID()
    private var audioSession: AVAudioSession { audioCoordinator.session }
    private let generationGate = SpeechCaptureGenerationGate()
    private var tapInstalled = false
    private var sessionOwned = false
    private var activeToken: UUID?
    private var silenceWorkItem: DispatchWorkItem?
    private var samples = [Float]()
    private var sampleRate: Double = 16_000
    private var hasSpeech = false
    private var lastActivity: TimeInterval?
    private var diagnosticRoundID: UUID?
    private(set) var latestCompletedRecording: Data?

    private var endpoint: URL? {
        guard let raw = ProcessInfo.processInfo.environment["FUJIE_ASR_URL"],
              let url = URL(string: raw) else { return nil }
        return url
    }

    private var endpointToken: String? {
        ProcessInfo.processInfo.environment["FUJIE_ASR_TOKEN"]
    }

    var isReady: Bool { endpoint != nil }

    func clearLatestCompletedRecording() {
        audioCoordinator.queue.async { [weak self] in
            self?.latestCompletedRecording = nil
        }
    }

    func setDiagnosticRoundID(_ roundID: UUID) {
        audioCoordinator.queue.async { [weak self] in self?.diagnosticRoundID = roundID }
    }

    func requestReadiness(_ completion: @escaping (Bool) -> Void) {
        AVAudioApplication.requestRecordPermission { [weak self] granted in
            DispatchQueue.main.async { completion(granted && self?.isReady == true) }
        }
    }

    func start(
        token: UUID,
        finished: @escaping (UUID, TimeInterval) -> Void,
        transcript: @escaping (UUID, String, TimeInterval, Bool) -> Void,
        interruption: @escaping (SpeechCaptureFailure) -> Void,
        inputLevel: @escaping (Float) -> Void
    ) {
        let generation = generationGate.begin()
        audioCoordinator.queue.async { [weak self] in
            guard let self else { return }
            self.cancelCapture(invalidate: false, expectedToken: nil, preserveRecording: false)
            guard self.endpoint != nil else {
                interruption(.unavailable(stage: "fujie-endpoint", domain: nil, code: nil))
                return
            }
            self.samples.removeAll(keepingCapacity: true)
            self.hasSpeech = false
            self.lastActivity = nil
            self.activeToken = token
            do {
                try self.audioSession.setCategory(.record, mode: .measurement, options: [.duckOthers, .allowBluetoothHFP])
                try self.audioSession.setPreferredSampleRate(16_000)
                try self.audioSession.setActive(true, options: .notifyOthersOnDeactivation)
                self.audioCoordinator.claimCapture(for: self.captureOwnerID, token: token)
                self.sessionOwned = true

                let node = self.audioEngine.inputNode
                let format = node.outputFormat(forBus: 0)
                guard format.sampleRate > 0, format.channelCount > 0 else {
                    throw NSError(domain: "FujiePrototype", code: 1)
                }
                self.sampleRate = format.sampleRate
                node.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
                    guard let self, self.generationGate.accepts(generation) else { return }
                    self.audioCoordinator.queue.async {
                        guard self.generationGate.accepts(generation) else { return }
                        self.append(buffer)
                        let level = buffer.fujieAveragePower
                        inputLevel(level)
                        let now = ProcessInfo.processInfo.systemUptime
                        if level >= 0.01 {
                            self.hasSpeech = true
                            self.lastActivity = now
                            self.silenceWorkItem?.cancel()
                        } else {
                            self.scheduleCompletionIfReady(
                                token: token,
                                finished: finished,
                                transcript: transcript,
                                interruption: interruption,
                                generation: generation
                            )
                        }
                    }
                }
                self.tapInstalled = true
                try self.audioEngine.start()
            } catch {
                self.cancelCapture(invalidate: false, expectedToken: token, preserveRecording: true)
                interruption(.startup(stage: "fujie-audio-start", domain: (error as NSError).domain, code: (error as NSError).code))
            }
        }
    }

    func stop(token: UUID?, completion: @escaping () -> Void) {
        audioCoordinator.queue.async { [weak self] in
            guard let self else { completion(); return }
            self.cancelCapture(invalidate: true, expectedToken: token, preserveRecording: true)
            completion()
        }
    }

    private func append(_ buffer: AVAudioPCMBuffer) {
        guard let channelData = buffer.floatChannelData?[0] else { return }
        samples.append(contentsOf: UnsafeBufferPointer(start: channelData, count: Int(buffer.frameLength)))
    }

    private func scheduleCompletionIfReady(
        token: UUID,
        finished: @escaping (UUID, TimeInterval) -> Void,
        transcript: @escaping (UUID, String, TimeInterval, Bool) -> Void,
        interruption: @escaping (SpeechCaptureFailure) -> Void,
        generation: Int
    ) {
        guard hasSpeech, let lastActivity else { return }
        silenceWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.generationGate.accepts(generation),
                  let activity = self.lastActivity,
                  ProcessInfo.processInfo.systemUptime - activity >= 0.45 else { return }
            self.silenceWorkItem = nil
            let wav = self.makeWAV()
            self.latestCompletedRecording = wav
            self.stopHardwareOnly()
            finished(token, activity)
            self.send(wav, token: token, transcript: transcript, interruption: interruption)
        }
        silenceWorkItem = work
        audioCoordinator.queue.asyncAfter(deadline: .now() + max(0, 0.45 - (ProcessInfo.processInfo.systemUptime - lastActivity)), execute: work)
    }

    private func send(
        _ wav: Data,
        token: UUID,
        transcript: @escaping (UUID, String, TimeInterval, Bool) -> Void,
        interruption: @escaping (SpeechCaptureFailure) -> Void
    ) {
        guard let endpoint else { return }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 5
        request.setValue("audio/wav", forHTTPHeaderField: "Content-Type")
        if let endpointToken, !endpointToken.isEmpty {
            request.setValue("Bearer \(endpointToken)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = wav
        URLSession.shared.dataTask(with: request) { data, response, error in
            guard error == nil,
                  let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  let data,
                  let object = try? JSONSerialization.jsonObject(with: data),
                  let payload = object as? [String: Any],
                  let kana = payload["kana"] as? String,
                  !kana.isEmpty else {
                let nsError = error as NSError?
                interruption(.recognition(
                    stage: "fujie-network-response",
                    domain: nsError?.domain ?? "HTTP",
                    code: nsError?.code ?? (response as? HTTPURLResponse)?.statusCode
                ))
                return
            }
            transcript(token, kana, ProcessInfo.processInfo.systemUptime, true)
        }.resume()
    }

    private func makeWAV() -> Data {
        let pcm: [Int16] = samples.map { Int16(max(-1, min(1, $0)) * Float(Int16.max)) }
        var data = Data()
        data.appendASCII("RIFF")
        data.appendLittleEndian(UInt32(36 + pcm.count * 2))
        data.appendASCII("WAVEfmt ")
        data.appendLittleEndian(UInt32(16))
        data.appendLittleEndian(UInt16(1))
        data.appendLittleEndian(UInt16(1))
        data.appendLittleEndian(UInt32(sampleRate))
        data.appendLittleEndian(UInt32(sampleRate * 2))
        data.appendLittleEndian(UInt16(2))
        data.appendLittleEndian(UInt16(16))
        data.appendASCII("data")
        data.appendLittleEndian(UInt32(pcm.count * 2))
        pcm.forEach { data.appendLittleEndian(UInt16(bitPattern: $0)) }
        return data
    }

    private func stopHardwareOnly() {
        audioEngine.stop()
        if tapInstalled { audioEngine.inputNode.removeTap(onBus: 0); tapInstalled = false }
        if sessionOwned {
            if let activeToken { audioCoordinator.releaseCapture(for: captureOwnerID, token: activeToken) }
            sessionOwned = false
        }
    }

    private func cancelCapture(invalidate: Bool, expectedToken: UUID?, preserveRecording: Bool) {
        guard expectedToken == nil || expectedToken == activeToken else { return }
        if preserveRecording {
            preserveCurrentRecordingIfNeeded()
        }
        if invalidate { generationGate.invalidate() }
        silenceWorkItem?.cancel()
        silenceWorkItem = nil
        stopHardwareOnly()
        activeToken = nil
        samples.removeAll(keepingCapacity: true)
        hasSpeech = false
        lastActivity = nil
    }

    /// Timeout and interruption can arrive before the trailing-silence work
    /// item has emitted an utterance. Preserve the PCM accumulated so far
    /// before cleanup clears the capture buffer.
    private func preserveCurrentRecordingIfNeeded() {
        guard hasSpeech, !samples.isEmpty else { return }
        latestCompletedRecording = makeWAV()
    }
}

private extension Data {
    mutating func appendASCII(_ value: String) { append(value.data(using: .ascii)!) }
    mutating func appendLittleEndian<T: FixedWidthInteger>(_ value: T) {
        var value = value.littleEndian
        Swift.withUnsafeBytes(of: &value) { append(contentsOf: $0) }
    }
}

private extension AVAudioPCMBuffer {
    var fujieAveragePower: Float {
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
#endif
