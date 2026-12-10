import Combine
import Foundation
import JLPTDomain

@MainActor
final class PracticePreparationViewModel: ObservableObject {
    @Published private(set) var state: ViewState<PracticePresentation> = .idle
    @Published private(set) var preparedRound: PreparedRound?
    let preparedRoundPublisher: AnyPublisher<PreparedRound, RepositoryError>
    private var cancellables = Set<AnyCancellable>()

    init(preparedRoundPublisher: AnyPublisher<PreparedRound, RepositoryError>) {
        self.preparedRoundPublisher = preparedRoundPublisher
    }

    func prepare() {
        state = .loading
        preparedRoundPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case .failure(let error) = completion {
                    self?.state = .failed(UserFacingError.message(for: error))
                }
            } receiveValue: { [weak self] round in
                self?.preparedRound = round
                self?.state = .loaded(PracticePresentation(
                    phase: .prepared,
                    word: round.words.first,
                    feedback: nil,
                    progress: 0,
                    actualTarget: round.actualTarget,
                    roundRemaining: 120,
                    cardRemaining: 8,
                    currentCombo: 0,
                    maxCombo: 0,
                    microphoneReady: true
                ))
            }
            .store(in: &cancellables)
    }
}

