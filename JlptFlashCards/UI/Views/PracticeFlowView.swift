import SwiftUI
import Combine
import JLPTData
import JLPTDomain

private struct PracticePreparationContainer: View {
    @StateObject private var viewModel: PracticePreparationViewModel
    let collectionTitle: String
    let onPrepared: (PreparedRound) -> Void

    init(publisher: AnyPublisher<PreparedRound, RepositoryError>, collectionTitle: String, onPrepared: @escaping (PreparedRound) -> Void) {
        _viewModel = StateObject(wrappedValue: PracticePreparationViewModel(preparedRoundPublisher: publisher))
        self.collectionTitle = collectionTitle
        self.onPrepared = onPrepared
    }

    var body: some View {
        PracticePreparationView(viewModel: viewModel, collectionTitle: collectionTitle) {
            if let preparedRound = viewModel.preparedRound { onPrepared(preparedRound) }
        }
    }
}

struct PracticeFlowView: View {
    @State private var preparationPublisher: AnyPublisher<PreparedRound, RepositoryError>
    @State private var preparationID = UUID()
    @State private var engine: PracticeRoundEngine?
    @State private var practiceViewModel: PracticeViewModel?
    @State private var result: SessionResult?
    @State private var pendingSaveResult: SessionResult?
    @State private var saveMessage: String?
    @State private var saving = false

    let deck: JLPTLevelIdentifier
    let prepare: (JLPTLevelIdentifier, [String], Set<String>, Int?) -> AnyPublisher<PreparedRound, RepositoryError>
    let save: (SessionResult, [String], [PracticeAttempt], PracticeTierProgress) -> AnyPublisher<Void, RepositoryError>
    let onClose: () -> Void

    init(
        preparationPublisher: AnyPublisher<PreparedRound, RepositoryError>,
        deck: JLPTLevelIdentifier = .n1,
        prepare: @escaping (JLPTLevelIdentifier, [String], Set<String>, Int?) -> AnyPublisher<PreparedRound, RepositoryError> = { _, _, _, _ in Empty().eraseToAnyPublisher() },
        save: @escaping (SessionResult, [String], [PracticeAttempt], PracticeTierProgress) -> AnyPublisher<Void, RepositoryError> = { _, _, _, _ in Just(()).setFailureType(to: RepositoryError.self).eraseToAnyPublisher() },
        onClose: @escaping () -> Void = {}
    ) {
        _preparationPublisher = State(initialValue: preparationPublisher)
        self.deck = deck
        self.prepare = prepare
        self.save = save
        self.onClose = onClose
    }

    var body: some View {
        Group {
            if let result {
                PracticeResultView(result: result, onPrimary: { primaryAction(for: result) }, saveMessage: saveMessage, onRetry: retrySave, onExit: close, onClose: close)
            } else if let pendingSaveResult {
                if saving {
                    ProgressView("Saving result…")
                } else {
                    PracticeResultView(result: pendingSaveResult, onPrimary: {}, saveMessage: saveMessage, onRetry: retrySave, onExit: close, onClose: close)
                }
            } else if let engine, let practiceViewModel {
                PracticeView(viewModel: practiceViewModel, collectionTitle: collectionTitle, onStop: { finish(engine.stop(), engine: engine) }, onReport: {}, onResult: { finish($0, engine: engine) })
            } else {
                PracticePreparationContainer(publisher: preparationPublisher, collectionTitle: collectionTitle, onPrepared: beginPractice)
                    .id(preparationID)
            }
        }
        .navigationTitle(collectionTitle)
    }

    private var collectionTitle: String { "JLPT \(deck.rawValue)" }

    private func beginPractice(_ prepared: PreparedRound) {
        guard engine == nil else { return }
        PracticeSpeech.shared.setDiagnosticRoundID(prepared.sessionID)
        let feedbackDuration = ProcessInfo.processInfo.arguments.contains("-uiTestPractice") ? 1.0 : 0.2
        let newEngine = PracticeRoundEngine(
            prepared: prepared,
            configuration: PracticeConfiguration(feedbackDuration: feedbackDuration),
            clock: SystemPracticeClock(),
            pronunciation: { word, reading, completion in
                if ProcessInfo.processInfo.arguments.contains("-uiTestPractice") { return }
                PracticeSpeech.shared.speak(reading.isEmpty ? (word.reading ?? word.writtenForm) : reading, completion: completion)
            },
            feedbackPlayback: { word, reading, feedback, completion in
                if ProcessInfo.processInfo.arguments.contains("-uiTestPractice") {
                    completion()
                    return
                }
                PracticeSpeech.shared.playFeedback(word: word, reading: reading, feedback: feedback, completion: completion)
            })
        engine = newEngine
        practiceViewModel = PracticeViewModel(
            engine: newEngine,
            recognizer: makeSpeechRecognizer()
        )
    }

    private func makeSpeechRecognizer() -> JapaneseSpeechRecognizer? {
        if ProcessInfo.processInfo.arguments.contains("-uiTestPractice") { return nil }
        #if DEBUG
        if ProcessInfo.processInfo.environment["FUJIE_ASR_RECOGNIZER"] == "fujie" {
            return FujieJapaneseSpeechRecognizer()
        }
        #endif
        return SystemJapaneseSpeechRecognizer()
    }

    private func finish(_ value: SessionResult, engine: PracticeRoundEngine) {
        guard result == nil, pendingSaveResult == nil else { return }
        pendingSaveResult = value
        saveMessage = nil
        saveResult(value, engine: engine)
    }

    private func saveResult(_ value: SessionResult, engine: PracticeRoundEngine) {
        saving = true
        save(value, engine.prepared.words.map(\.sourceID), engine.attempts, engine.progression)
            .receive(on: DispatchQueue.main)
            .sink(receiveCompletion: { completion in
                saving = false
                if case .failure(let error) = completion {
                    saveMessage = UserFacingError.message(for: error)
                } else {
                    result = value
                    pendingSaveResult = nil
                }
            }, receiveValue: {})
            .store(in: &PracticeSpeech.cancellables)
    }

    private func retrySave() {
        guard let pendingSaveResult, let engine else { return }
        saveMessage = nil
        saveResult(pendingSaveResult, engine: engine)
    }

    private func primaryAction(for value: SessionResult) {
        guard let engine else { return }
        let missed = missedSourceIDs(in: engine.attempts)
        let preferred = value.outcome == .perfect || value.outcome == .passed ? missed : missed
        let excluded = value.outcome == .perfect ? Set(engine.prepared.words.map(\.sourceID)) : []
        let nextTier = value.outcome == .perfect || value.outcome == .passed ? min(13, value.tier + 1) : value.tier
        beginNewRound(preferred: preferred, excluded: excluded, tier: nextTier)
    }

    private func missedSourceIDs(in attempts: [PracticeAttempt]) -> [String] {
        var ids: [String] = []
        for attempt in attempts where attempt.result == .missed {
            guard !ids.contains(attempt.sourceWordID) else { continue }
            ids.append(attempt.sourceWordID)
        }
        return ids
    }

    private func beginNewRound(preferred: [String], excluded: Set<String>, tier: Int) {
        let release = { [self] in
            self.engine = nil
            self.practiceViewModel = nil
            self.result = nil
            self.pendingSaveResult = nil
            self.saveMessage = nil
            self.saving = false
            self.preparationPublisher = self.prepare(self.deck, preferred, excluded, tier)
            self.preparationID = UUID()
        }
        if let practiceViewModel {
            practiceViewModel.endCapture(completion: release)
        } else {
            release()
        }
    }

    private func close() {
        let release = { [self] in
            self.engine = nil
            self.practiceViewModel = nil
            self.result = nil
            self.pendingSaveResult = nil
            self.onClose()
        }
        if let practiceViewModel {
            practiceViewModel.endCapture(completion: release)
        } else {
            release()
        }
    }
}

private final class SystemPracticeClock: PracticeClock {
    var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
}

final class PracticeSpeech {
    static let shared = PracticeSpeech()
    static var cancellables = Set<AnyCancellable>()
    private let playback = SystemJapaneseSpeechPlayback()
    private let feedbackAudio = PracticeFeedbackAudio()
    private var playbackGeneration = 0

    func setDiagnosticRoundID(_ roundID: UUID) { playback.setDiagnosticRoundID(roundID) }
    func speak(_ text: String, completion: @escaping () -> Void) { playback.speak(text, completion: completion) }

    static func stopFeedbackPlayback() { shared.stopAll() }

    private func stopAll() {
        playbackGeneration += 1
        feedbackAudio.stop()
        playback.stop()
    }

    func playReadings(for word: VocabularyWord, slow: Bool) {
        let readings = NormalizedAnswerMatcher().normalizedExpectedReadings(for: word)
        playReadings(readings.isEmpty ? [NormalizedAnswerMatcher().defaultReading(for: word)] : readings, slow: slow)
    }

    private func playReadings(_ readings: [String], slow: Bool) {
        stopAll()
        playbackGeneration += 1
        let generation = playbackGeneration
        func speakNext(_ index: Int) {
            guard generation == self.playbackGeneration, index < readings.count else { return }
            self.playback.speak(readings[index], rateMultiplier: slow ? 0.65 : 1.0) {
                guard generation == self.playbackGeneration else { return }
                speakNext(index + 1)
            }
        }
        speakNext(0)
    }

    func playAttempt(_ data: Data) {
        stopAll()
        playbackGeneration += 1
        let generation = playbackGeneration
        feedbackAudio.play(data: LearnerRecordingPlayback.data(from: data)) { [weak self] in
            guard let self, generation == self.playbackGeneration else { return }
        }
    }

    func playFeedback(word: VocabularyWord, reading: String, feedback: PracticePresentation.Feedback, completion: @escaping () -> Void) {
        stopAll()
        playbackGeneration += 1
        let generation = playbackGeneration
        let soundName: String
        switch feedback {
        case .correct:
            soundName = "RightAnswer"
        case .firstMiss:
            soundName = "WrongYellow"
        case .secondMiss:
            soundName = "WrongRed"
        }
        feedbackAudio.play(named: soundName) { [weak self] in
            guard let self else {
                completion()
                return
            }
            guard generation == self.playbackGeneration else { return }
            if feedback == .correct {
                completion()
            } else {
                self.playReadings(for: word, slow: false)
                // Miss review is intentionally manual. The engine uses this
                // callback only to observe that automatic audio completed.
                completion()
            }
        }
    }
}
