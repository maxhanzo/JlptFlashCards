import Combine
import Foundation

public final class FetchLevelsUseCase {
    private let repository: LevelRepository

    public init(repository: LevelRepository) { self.repository = repository }

    public func execute() -> AnyPublisher<[JLPTLevel], RepositoryError> {
        repository.fetchLevels()
    }
}

public final class OpenSavedDeckUseCase {
    private let repository: DeckReadRepository

    public init(repository: DeckReadRepository) { self.repository = repository }

    public func execute(level: JLPTLevelIdentifier) -> AnyPublisher<SavedDeck, RepositoryError> {
        repository.readDeck(level: level)
    }
}

public final class DownloadDeckUseCase {
    private let remote: DeckRemoteRepository
    private let writer: DeckWriteRepository

    public init(remote: DeckRemoteRepository, writer: DeckWriteRepository) {
        self.remote = remote
        self.writer = writer
    }

    public func execute(level: JLPTLevelIdentifier) -> AnyPublisher<SavedDeck, RepositoryError> {
        remote.fetchDeck(level: level)
            .flatMap { [writer] deck in
                writer.writeDeck(deck).map { deck }
            }
            .eraseToAnyPublisher()
    }
}

public final class RefreshDeckUseCase {
    private let remote: DeckRemoteRepository
    private let writer: DeckWriteRepository

    public init(remote: DeckRemoteRepository, writer: DeckWriteRepository) {
        self.remote = remote
        self.writer = writer
    }

    public func execute(level: JLPTLevelIdentifier) -> AnyPublisher<SavedDeck, RepositoryError> {
        remote.fetchDeck(level: level)
            .tryMap { deck in
                guard deck.level == level, !deck.words.isEmpty else {
                    throw RepositoryError.invalidData("The vocabulary deck was incomplete.")
                }
                return deck
            }
            .mapError { error in
                (error as? RepositoryError) ?? .invalidData(error.localizedDescription)
            }
            .flatMap { [writer] deck in
                writer.writeDeck(deck).map { deck }
            }
            .eraseToAnyPublisher()
    }
}
