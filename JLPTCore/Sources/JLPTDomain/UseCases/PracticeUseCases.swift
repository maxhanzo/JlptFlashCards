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

    public func execute(
        level: JLPTLevelIdentifier,
        preferredSourceIDs: [String] = [],
        excludedSourceIDs: Set<String> = [],
        tierOverride: Int? = nil
    ) -> AnyPublisher<PreparedRound, RepositoryError> {
        deckRepository.readDeck(level: level).flatMap { [historyRepository, progressionRepository, selector, configuration] deck in
            historyRepository.history(deck: level).zip(progressionRepository.progress(deck: level)).map { history, progress in
                let tier = max(1, min(13, tierOverride ?? progress.currentTier))
                let target = configuration.target(for: tier)
                let excluded = Set(excludedSourceIDs)
                let preferred = preferredSourceIDs.compactMap { id in
                    deck.words.first { $0.sourceID == id && !excluded.contains($0.sourceID) }
                }
                let selected = selector.select(words: deck.words.filter { !excluded.contains($0.sourceID) }, target: target, history: history)
                var words: [VocabularyWord] = []
                for word in preferred + selected where words.count < min(target, deck.words.filter { !excluded.contains($0.sourceID) }.count) {
                    guard !words.contains(where: { $0.sourceID == word.sourceID }) else { continue }
                    words.append(word)
                }
                return PreparedRound(deck: level, tier: tier, configuredTarget: target, words: words)
            }
        }.eraseToAnyPublisher()
    }
}
