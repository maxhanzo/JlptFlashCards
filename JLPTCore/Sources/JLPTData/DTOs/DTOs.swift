import Foundation

public struct LevelDTO: Decodable {
    public let level: String
    public let count: Int
}

public struct WordDTO: Decodable {
    public let id: String
    public let writtenForm: String
    public let reading: String?
    public let meaning: String
}

public struct DeckResponseDTO: Decodable {
    public let level: String
    public let words: [WordDTO]
}
