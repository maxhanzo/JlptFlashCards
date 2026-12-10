import Foundation

public enum JLPTLevelIdentifier: String, CaseIterable, Codable, Hashable, Sendable {
    case n1 = "N1"
    case n2 = "N2"
    case n3 = "N3"
    case n4 = "N4"
    case n5 = "N5"
}

public enum DeckAvailability: String, Codable, Hashable, Sendable {
    case notDownloaded
    case downloading
    case ready
    case refreshing
    case unavailable
    case failed
}

public struct JLPTLevel: Codable, Hashable, Sendable {
    public let identifier: JLPTLevelIdentifier
    public var wordCount: Int?
    public var availability: DeckAvailability

    public init(identifier: JLPTLevelIdentifier, wordCount: Int? = nil, availability: DeckAvailability = .notDownloaded) {
        self.identifier = identifier
        self.wordCount = wordCount
        self.availability = availability
    }
}
