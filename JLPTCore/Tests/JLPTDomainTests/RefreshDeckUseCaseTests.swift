import Combine
import XCTest
@testable import JLPTDomain

final class RefreshDeckUseCaseTests: XCTestCase {
    private final class RemoteSpy: DeckRemoteRepository {
        let result: Result<SavedDeck, RepositoryError>
        init(result: Result<SavedDeck, RepositoryError>) { self.result = result }
        func fetchDeck(level: JLPTLevelIdentifier) -> AnyPublisher<SavedDeck, RepositoryError> {
            result.publisher.eraseToAnyPublisher()
        }
    }

    private final class WriterSpy: DeckWriteRepository {
        var writes = 0
        func writeDeck(_ deck: SavedDeck) -> AnyPublisher<Void, RepositoryError> {
            writes += 1
            return Just(()).setFailureType(to: RepositoryError.self).eraseToAnyPublisher()
        }
    }

    func testFailedRefreshDoesNotWriteAReplacement() {
        let writer = WriterSpy()
        let useCase = RefreshDeckUseCase(remote: RemoteSpy(result: .failure(.network("offline"))), writer: writer)
        let expectation = expectation(description: "failure")
        let cancellable = useCase.execute(level: .n1).sink(receiveCompletion: { completion in
            if case .failure(.network) = completion { expectation.fulfill() }
        }, receiveValue: { _ in XCTFail("failed refresh must not emit a deck") })
        wait(for: [expectation], timeout: 2)
        withExtendedLifetime(cancellable) {}
        XCTAssertEqual(writer.writes, 0)
    }
}
