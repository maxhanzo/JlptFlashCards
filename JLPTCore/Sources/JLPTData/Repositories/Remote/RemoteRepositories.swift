import Combine
import Foundation
import JLPTDomain

public final class RemoteLevelRepository: LevelRepository {
    private let client: APIClient

    public init(client: APIClient) { self.client = client }

    public func fetchLevels() -> AnyPublisher<[JLPTLevel], RepositoryError> {
        client.fetch([LevelDTO].self, endpoint: .levels)
            .map { $0.compactMap(DTOMapper.level) }
            .mapError(Self.map)
            .eraseToAnyPublisher()
    }

    private static func map(_ error: NetworkingError) -> RepositoryError {
        switch error {
        case .cancelled: return .cancelled
        case .transport(let error): return .network(error.localizedDescription)
        case .server(let code): return .network("Server returned status \(code).")
        case .decoding(let error): return .decoding(error.localizedDescription)
        }
    }
}

public final class RemoteDeckRepository: DeckRemoteRepository {
    private let client: APIClient

    public init(client: APIClient) { self.client = client }

    public func fetchDeck(level: JLPTLevelIdentifier) -> AnyPublisher<SavedDeck, RepositoryError> {
        client.fetch(DeckResponseDTO.self, endpoint: .words(level))
            .tryMap { dto in
                guard let deck = DTOMapper.deck(dto), deck.level == level else {
                    throw RepositoryError.invalidData("The vocabulary response did not match the selected level.")
                }
                return deck
            }
            .mapError { error in
                if let repositoryError = error as? RepositoryError { return repositoryError }
                if let networkingError = error as? NetworkingError {
                    switch networkingError {
                    case .cancelled: return .cancelled
                    case .transport(let value): return .network(value.localizedDescription)
                    case .server(let code): return .network("Server returned status \(code).")
                    case .decoding(let value): return .decoding(value.localizedDescription)
                    }
                }
                return .invalidData(error.localizedDescription)
            }
            .eraseToAnyPublisher()
    }
}
