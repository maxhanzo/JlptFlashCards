import Combine
import Foundation

public enum RepositoryError: Error, Equatable, Sendable {
    case unavailable
    case invalidData(String)
    case network(String)
    case decoding(String)
    case persistence(String)
    case cancelled
}

public protocol LevelRepository {
    func fetchLevels() -> AnyPublisher<[JLPTLevel], RepositoryError>
}

public protocol DeckRemoteRepository {
    func fetchDeck(level: JLPTLevelIdentifier) -> AnyPublisher<SavedDeck, RepositoryError>
}

public protocol DeckReadRepository {
    func readDeck(level: JLPTLevelIdentifier) -> AnyPublisher<SavedDeck, RepositoryError>
}

public protocol DeckWriteRepository {
    func writeDeck(_ deck: SavedDeck) -> AnyPublisher<Void, RepositoryError>
}

public protocol LastSelectedLevelStore {
    func read() -> JLPTLevelIdentifier?
    func write(_ level: JLPTLevelIdentifier)
}
