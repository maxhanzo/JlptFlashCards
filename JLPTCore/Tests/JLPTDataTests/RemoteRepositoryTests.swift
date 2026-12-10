import Combine
import XCTest
@testable import JLPTData
@testable import JLPTDomain

final class RemoteRepositoryTests: XCTestCase {
    private final class FixtureClient: APIClient {
        let levelsData: Data
        let deckData: Data

        init() throws {
            levelsData = try FixtureSupport.data(named: "levels.json")
            deckData = try FixtureSupport.data(named: "jlptn1.json")
        }

        func fetch<T: Decodable>(_ type: T.Type, endpoint: APIEndpoint) -> AnyPublisher<T, NetworkingError> {
            let data = endpoint == .levels ? levelsData : deckData
            do {
                return Just(try JSONDecoder().decode(T.self, from: data))
                    .setFailureType(to: NetworkingError.self)
                    .eraseToAnyPublisher()
            } catch {
                return Fail(error: .decoding(error)).eraseToAnyPublisher()
            }
        }
    }

    func testRealLevelsAndN1FixturesDecode() throws {
        let client = try FixtureClient()
        let levels = RemoteLevelRepository(client: client)
        let deck = RemoteDeckRepository(client: client)

        let levelsExpectation = expectation(description: "levels")
        var count = 0
        let levelsCancellable = levels.fetchLevels().sink(receiveCompletion: { _ in }, receiveValue: {
            count = $0.count
            levelsExpectation.fulfill()
        })
        wait(for: [levelsExpectation], timeout: 2)
        withExtendedLifetime(levelsCancellable) {}
        XCTAssertEqual(count, 5)

        let deckExpectation = expectation(description: "deck")
        var wordCount = 0
        let deckCancellable = deck.fetchDeck(level: .n1).sink(receiveCompletion: { _ in }, receiveValue: {
            wordCount = $0.words.count
            deckExpectation.fulfill()
        })
        wait(for: [deckExpectation], timeout: 2)
        withExtendedLifetime(deckCancellable) {}
        XCTAssertEqual(wordCount, 2699)
    }
}
