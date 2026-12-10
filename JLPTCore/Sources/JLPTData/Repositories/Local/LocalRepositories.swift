import Combine
import Foundation
import JLPTDomain

public final class LocalDeckRepository: DeckReadRepository, DeckWriteRepository {
    private let store: DeckFileStore

    public init(store: DeckFileStore) { self.store = store }

    public func readDeck(level: JLPTLevelIdentifier) -> AnyPublisher<SavedDeck, RepositoryError> {
        store.readDeck(level: level)
    }

    public func writeDeck(_ deck: SavedDeck) -> AnyPublisher<Void, RepositoryError> {
        store.writeDeck(deck)
    }
}
