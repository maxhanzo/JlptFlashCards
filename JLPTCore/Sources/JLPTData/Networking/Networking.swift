import Combine
import Foundation
import JLPTDomain

public enum APIEndpoint: Equatable {
    case levels
    case words(JLPTLevelIdentifier)

    private var path: String {
        switch self {
        case .levels: return "/levels"
        case .words(let level): return "/levels/\(level.rawValue)/words"
        }
    }

    public func request(baseURL: URL) -> URLRequest {
        URLRequest(url: baseURL.appendingPathComponent(path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))))
    }
}

public enum NetworkingError: Error {
    case transport(URLError)
    case server(Int)
    case decoding(Error)
    case cancelled
}

public protocol APIClient {
    func fetch<T: Decodable>(_ type: T.Type, endpoint: APIEndpoint) -> AnyPublisher<T, NetworkingError>
}

public final class URLSessionAPIClient: APIClient {
    public typealias Transport = (URLRequest) -> AnyPublisher<Data, URLError>

    private let baseURL: URL
    private let transport: Transport

    public init(
        baseURL: URL = URL(string: "https://jlpt-vocabulary-api.max-ueda.workers.dev/api/v1")!,
        transport: Transport? = nil
    ) {
        self.baseURL = baseURL
        self.transport = transport ?? { request in
            URLSession.shared.dataTaskPublisher(for: request)
                .map(\.data)
                .eraseToAnyPublisher()
        }
    }

    public func fetch<T: Decodable>(_ type: T.Type, endpoint: APIEndpoint) -> AnyPublisher<T, NetworkingError> {
        transport(endpoint.request(baseURL: baseURL))
            .tryMap { data in
                try JSONDecoder().decode(T.self, from: data)
            }
            .mapError { error in
                if let urlError = error as? URLError, urlError.code == .cancelled { return .cancelled }
                if let urlError = error as? URLError { return .transport(urlError) }
                return .decoding(error)
            }
            .eraseToAnyPublisher()
    }
}
