import Combine
import XCTest
@testable import JLPTDomain

final class PracticePreparationTests: XCTestCase {
    private final class Decks: DeckReadRepository, PracticeHistoryRepository, DeckPracticeProgressRepository {
        let deck: SavedDeck
        var progressValue: PracticeTierProgress

        init(deck: SavedDeck, progress: PracticeTierProgress) {
            self.deck = deck
            self.progressValue = progress
        }

        func readDeck(level: JLPTLevelIdentifier) -> AnyPublisher<SavedDeck, RepositoryError> {
            Just(deck).setFailureType(to: RepositoryError.self).eraseToAnyPublisher()
        }

        func history(deck: JLPTLevelIdentifier) -> AnyPublisher<PracticeHistory, RepositoryError> {
            Just(PracticeHistory()).setFailureType(to: RepositoryError.self).eraseToAnyPublisher()
        }

        func progress(deck: JLPTLevelIdentifier) -> AnyPublisher<PracticeTierProgress, RepositoryError> {
            Just(progressValue).setFailureType(to: RepositoryError.self).eraseToAnyPublisher()
        }

        func recordScoredAttempt(_ attempt: PracticeAttempt) -> AnyPublisher<Void, RepositoryError> {
            Just(()).setFailureType(to: RepositoryError.self).eraseToAnyPublisher()
        }

        func finalize(_ result: SessionResult, selectedSourceIDs: [String], attempts: [PracticeAttempt], progression: PracticeTierProgress) -> AnyPublisher<Void, RepositoryError> {
            Just(()).setFailureType(to: RepositoryError.self).eraseToAnyPublisher()
        }

        func correct(_ attemptID: UUID, version: Int) -> AnyPublisher<Void, RepositoryError> {
            Just(()).setFailureType(to: RepositoryError.self).eraseToAnyPublisher()
        }
    }

    func testNextSelectionCarriesRecoveredWordOnceAndUsesNextTier() {
        let words = (0..<6).map { VocabularyWord(sourceID: "id-\($0)", writtenForm: "語\($0)", reading: "ご\($0)", englishMeaning: "word") }
        let repositories = Decks(deck: SavedDeck(level: .n5, words: words), progress: PracticeTierProgress(deck: .n5, currentTier: 2))
        let useCase = PreparePracticeRoundUseCase(deckRepository: repositories, historyRepository: repositories, progressionRepository: repositories)
        let expectation = expectation(description: "prepared")
        var prepared: PreparedRound?

        useCase.execute(level: .n5, preferredSourceIDs: ["id-2", "id-2"], tierOverride: 3)
            .sink(receiveCompletion: { _ in expectation.fulfill() }, receiveValue: { prepared = $0 })
            .store(in: &cancellables)

        waitForExpectations(timeout: 1)
        XCTAssertEqual(prepared?.tier, 3)
        XCTAssertEqual(prepared?.words.filter { $0.sourceID == "id-2" }.count, 1)
        XCTAssertEqual(Set(prepared?.words.map(\.sourceID) ?? []).count, prepared?.words.count)
    }

    func testPerfectPassExclusionNeverDuplicatesInitialSelection() {
        let words = (0..<20).map { VocabularyWord(sourceID: "id-\($0)", writtenForm: "語\($0)", reading: "ご\($0)", englishMeaning: "word") }
        let repositories = Decks(deck: SavedDeck(level: .n5, words: words), progress: PracticeTierProgress(deck: .n5, currentTier: 2))
        let useCase = PreparePracticeRoundUseCase(deckRepository: repositories, historyRepository: repositories, progressionRepository: repositories)
        let expectation = expectation(description: "prepared")
        var prepared: PreparedRound?

        useCase.execute(level: .n5, excludedSourceIDs: Set(["id-0", "id-1", "id-2"]), tierOverride: 3)
            .sink(receiveCompletion: { _ in expectation.fulfill() }, receiveValue: { prepared = $0 })
            .store(in: &cancellables)

        waitForExpectations(timeout: 1)
        XCTAssertFalse(prepared?.words.contains(where: { ["id-0", "id-1", "id-2"].contains($0.sourceID) }) ?? true)
        XCTAssertEqual(Set(prepared?.words.map(\.sourceID) ?? []).count, prepared?.words.count)
    }

    private var cancellables = Set<AnyCancellable>()
}
