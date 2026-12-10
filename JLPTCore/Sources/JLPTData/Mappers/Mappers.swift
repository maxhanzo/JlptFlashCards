import Foundation
import JLPTDomain

public enum DTOMapper {
    public static func level(_ dto: LevelDTO) -> JLPTLevel? {
        guard let identifier = JLPTLevelIdentifier(rawValue: dto.level) else { return nil }
        return JLPTLevel(identifier: identifier, wordCount: dto.count)
    }

    public static func word(_ dto: WordDTO) -> VocabularyWord {
        VocabularyWord(sourceID: dto.id, writtenForm: dto.writtenForm, reading: dto.reading, englishMeaning: dto.meaning)
    }

    public static func deck(_ dto: DeckResponseDTO, savedAt: Date = Date()) -> SavedDeck? {
        guard let level = JLPTLevelIdentifier(rawValue: dto.level), !dto.words.isEmpty else { return nil }
        return SavedDeck(level: level, words: dto.words.map(word), savedAt: savedAt)
    }
}
