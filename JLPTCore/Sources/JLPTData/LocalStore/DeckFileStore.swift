import Combine
import Foundation
import JLPTDomain

public final class DeckFileStore: DeckReadRepository, DeckWriteRepository {
    private let fileManager: FileManager
    private let directoryURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(fileManager: FileManager = .default, directoryURL: URL? = nil) {
        self.fileManager = fileManager
        if let directoryURL {
            self.directoryURL = directoryURL
        } else {
            let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? fileManager.temporaryDirectory
            self.directoryURL = support.appendingPathComponent("JLPTDecks", isDirectory: true)
        }
        try? fileManager.createDirectory(at: self.directoryURL, withIntermediateDirectories: true)
        self.encoder = JSONEncoder()
        self.decoder = JSONDecoder()
    }

    public func readDeck(level: JLPTLevelIdentifier) -> AnyPublisher<SavedDeck, RepositoryError> {
        resultPublisher {
            let data = try Data(contentsOf: self.fileURL(for: level))
            let deck = try self.decoder.decode(SavedDeck.self, from: data)
            guard deck.level == level, deck.wordCount == deck.words.count, !deck.words.isEmpty else {
                throw StoreError.invalid
            }
            return deck
        }
    }

    public func writeDeck(_ deck: SavedDeck) -> AnyPublisher<Void, RepositoryError> {
        resultPublisher {
            guard deck.wordCount == deck.words.count, !deck.words.isEmpty else { throw StoreError.invalid }
            let data = try self.encoder.encode(deck)
            let temporaryURL = self.directoryURL.appendingPathComponent(".\(deck.level.rawValue).\(UUID().uuidString).tmp")
            try data.write(to: temporaryURL, options: .atomic)
            let destination = self.fileURL(for: deck.level)
            if self.fileManager.fileExists(atPath: destination.path) {
                _ = try self.fileManager.replaceItemAt(destination, withItemAt: temporaryURL)
            } else {
                try self.fileManager.moveItem(at: temporaryURL, to: destination)
            }
        }
    }

    public func fileURL(for level: JLPTLevelIdentifier) -> URL {
        directoryURL.appendingPathComponent("\(level.rawValue).json")
    }

    private enum StoreError: Error { case invalid }

    private func resultPublisher<T>(_ work: @escaping () throws -> T) -> AnyPublisher<T, RepositoryError> {
        Deferred {
            Future { promise in
                do { promise(.success(try work())) }
                catch let error as RepositoryError { promise(.failure(error)) }
                catch { promise(.failure(.persistence(error.localizedDescription))) }
            }
        }.eraseToAnyPublisher()
    }
}
