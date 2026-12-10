import Foundation

public struct SavedDeck: Codable, Hashable, Sendable {
    public let level: JLPTLevelIdentifier
    public let words: [VocabularyWord]
    public let wordCount: Int
    public let savedAt: Date

    public init(level: JLPTLevelIdentifier, words: [VocabularyWord], savedAt: Date = Date()) {
        self.level = level
        self.words = words
        self.wordCount = words.count
        self.savedAt = savedAt
    }
}
