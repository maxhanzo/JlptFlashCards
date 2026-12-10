import Foundation

public struct VocabularyWord: Codable, Hashable, Sendable {
    public let sourceID: String
    public let writtenForm: String
    public let reading: String?
    public let englishMeaning: String

    public init(sourceID: String, writtenForm: String, reading: String?, englishMeaning: String) {
        self.sourceID = sourceID
        self.writtenForm = writtenForm
        self.reading = reading
        self.englishMeaning = englishMeaning
    }
}
