import Combine
import Foundation

public final class PreparePracticeRoundUseCase {
    private let deckRepository: DeckReadRepository
    private let historyRepository: PracticeHistoryRepository
    private let progressionRepository: DeckPracticeProgressRepository
    private let selector: PracticeWordSelector
    private let configuration: PracticeConfiguration

    public init(deckRepository: DeckReadRepository, historyRepository: PracticeHistoryRepository, progressionRepository: DeckPracticeProgressRepository, selector: PracticeWordSelector = DefaultPracticeWordSelector(), configuration: PracticeConfiguration = PracticeConfiguration()) {
        self.deckRepository = deckRepository; self.historyRepository = historyRepository; self.progressionRepository = progressionRepository; self.selector = selector; self.configuration = configuration
    }

    public func execute(level: JLPTLevelIdentifier) -> AnyPublisher<PreparedRound, RepositoryError> {
        deckRepository.readDeck(level: level).flatMap { [historyRepository, progressionRepository, selector, configuration] deck in
            historyRepository.history(deck: level).zip(progressionRepository.progress(deck: level)).map { history, progress in
                let selected = selector.select(words: deck.words, target: configuration.target(for: progress.currentTier), history: history)
                return PreparedRound(deck: level, tier: progress.currentTier, configuredTarget: configuration.target(for: progress.currentTier), words: selected)
            }
        }.eraseToAnyPublisher()
    }
}
