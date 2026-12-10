import Combine
import XCTest
@testable import JLPTDomain

final class DeckSelectionUseCaseTests: XCTestCase {
    private final class RemoteSpy: DeckRemoteRepository {
        let deck: SavedDeck
        init(deck: SavedDeck) { self.deck = deck }
        func fetchDeck(level: JLPTLevelIdentifier) -> AnyPublisher<SavedDeck, RepositoryError> {
            Just(deck).setFailureType(to: RepositoryError.self).eraseToAnyPublisher()
        }
    }

    private final class WriterSpy: DeckWriteRepository {
        var saved: SavedDeck?
        func writeDeck(_ deck: SavedDeck) -> AnyPublisher<Void, RepositoryError> {
            saved = deck
            return Just(()).setFailureType(to: RepositoryError.self).eraseToAnyPublisher()
        }
    }

    func testDownloadPublishesOnlyAfterTheRepositoryWriterAcceptsTheDeck() {
        let deck = SavedDeck(level: .n1, words: [VocabularyWord(sourceID: "1", writtenForm: "一", reading: nil, englishMeaning: "one")])
        let writer = WriterSpy()
        let useCase = DownloadDeckUseCase(remote: RemoteSpy(deck: deck), writer: writer)
        let expectation = expectation(description: "download")
        var result: SavedDeck?
        let cancellable = useCase.execute(level: .n1).sink(receiveCompletion: { _ in }, receiveValue: {
            result = $0
            expectation.fulfill()
        })
        wait(for: [expectation], timeout: 2)
        withExtendedLifetime(cancellable) {}
        XCTAssertEqual(result, deck)
        XCTAssertEqual(writer.saved, deck)
    }
}
