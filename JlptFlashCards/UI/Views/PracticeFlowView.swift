import SwiftUI
import Combine
import JLPTDomain

struct PracticeFlowView: View {
    @StateObject private var preparationViewModel: PracticePreparationViewModel
    @State private var engine: PracticeRoundEngine?
    @State private var practiceViewModel: PracticeViewModel?
    @State private var result: SessionResult?
    @State private var saveMessage: String?
    let save: (SessionResult, [String], [PracticeAttempt], PracticeTierProgress) -> AnyPublisher<Void, RepositoryError>

    init(preparationPublisher: AnyPublisher<PreparedRound, RepositoryError>, save: @escaping (SessionResult, [String], [PracticeAttempt], PracticeTierProgress) -> AnyPublisher<Void, RepositoryError> = { _, _, _, _ in Just(()).setFailureType(to: RepositoryError.self).eraseToAnyPublisher() }) {
        _preparationViewModel = StateObject(wrappedValue: PracticePreparationViewModel(preparedRoundPublisher: preparationPublisher))
        self.save = save
    }

    var body: some View {
        Group {
            if let result {
                PracticeResultView(result: result, saveMessage: saveMessage, onRetry: retrySave, onExit: {}, onClose: { self.result = nil; self.engine = nil; self.practiceViewModel = nil })
            } else if let engine, let practiceViewModel {
                PracticeView(viewModel: practiceViewModel, onStop: { finish(engine.stop(), engine: engine) }, onReport: {}, onResult: { finish($0, engine: engine) })
            } else {
                PracticePreparationView(viewModel: preparationViewModel) {
                    guard let prepared = preparationViewModel.preparedRound else { return }
                    let newEngine = PracticeRoundEngine(prepared: prepared, clock: SystemPracticeClock(), playback: { word, completion in
                        PracticeSpeech.shared.speak(word.reading ?? word.writtenForm, completion: completion)
                    })
                    engine = newEngine
                    practiceViewModel = PracticeViewModel(
                        engine: newEngine,
                        recognizer: ProcessInfo.processInfo.arguments.contains("-uiTestPractice") ? nil : SystemJapaneseSpeechRecognizer()
                    )
                }
            }
        }
    }

    private func finish(_ value: SessionResult, engine: PracticeRoundEngine) {
        guard result == nil else { return }
        result = value
        save(value, engine.prepared.words.map(\.sourceID), engine.attempts, engine.progression)
            .receive(on: DispatchQueue.main)
            .sink(receiveCompletion: { completion in
                if case .failure(let error) = completion { saveMessage = UserFacingError.message(for: error) }
            }, receiveValue: {})
            .store(in: &PracticeSpeech.cancellables)
    }

    private func retrySave() {
        guard let result, let engine else { return }
        saveMessage = nil
        save(result, engine.prepared.words.map(\.sourceID), engine.attempts, engine.progression)
            .receive(on: DispatchQueue.main)
            .sink(receiveCompletion: { completion in
                if case .failure(let error) = completion { saveMessage = UserFacingError.message(for: error) }
            }, receiveValue: {})
            .store(in: &PracticeSpeech.cancellables)
    }
}

private final class SystemPracticeClock: PracticeClock {
    var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
}

private final class PracticeSpeech {
    static let shared = PracticeSpeech()
    static var cancellables = Set<AnyCancellable>()
    private let playback = SystemJapaneseSpeechPlayback()

    func speak(_ text: String, completion: @escaping () -> Void) {
        playback.speak(text, completion: completion)
    }
}
