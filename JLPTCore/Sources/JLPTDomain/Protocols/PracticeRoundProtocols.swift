import Combine
import Foundation

public protocol PracticeClock: AnyObject {
    var now: TimeInterval { get }
}

public protocol PracticeWordSelector {
    func select(words: [VocabularyWord], target: Int, history: PracticeHistory) -> [VocabularyWord]
}

public protocol PracticeAnswerMatcher {
    /// Derives a reading from the recognition result alone. The active card
    /// must not be used to invent or disambiguate this value.
    func evaluatedReading(for candidate: String) -> String?
    func accepts(_ candidate: String, for word: VocabularyWord) -> Bool
    func matchingReading(for candidate: String, in word: VocabularyWord) -> String?
    func defaultReading(for word: VocabularyWord) -> String
}

public extension PracticeAnswerMatcher {
    func evaluatedReading(for candidate: String) -> String? { nil }
}

public protocol PracticeHistoryRepository {
    func history(deck: JLPTLevelIdentifier) -> AnyPublisher<PracticeHistory, RepositoryError>
    func recordScoredAttempt(_ attempt: PracticeAttempt) -> AnyPublisher<Void, RepositoryError>
    func finalize(_ result: SessionResult, selectedSourceIDs: [String], attempts: [PracticeAttempt], progression: PracticeTierProgress) -> AnyPublisher<Void, RepositoryError>
    func correct(_ attemptID: UUID, version: Int) -> AnyPublisher<Void, RepositoryError>
}

public protocol DeckPracticeProgressRepository {
    func progress(deck: JLPTLevelIdentifier) -> AnyPublisher<PracticeTierProgress, RepositoryError>
}

public struct DefaultPracticeWordSelector: PracticeWordSelector {
    public init() {}
    public func select(words: [VocabularyWord], target: Int, history: PracticeHistory) -> [VocabularyWord] {
        let missed = Set(history.attempts.filter { $0.result == .missed }.map(\.sourceWordID))
        let attemptedIDs = Set(history.attempts.map(\.sourceWordID))
        let unseen = words.filter { !attemptedIDs.contains($0.sourceID) }
        let difficult = words.filter { missed.contains($0.sourceID) }
        var result: [VocabularyWord] = []
        // Keep missed words first for deliberate review, but randomize each
        // priority bucket so a deck ordered by kana does not produce runs of
        // words beginning with the same sound (especially あ).
        let candidates = difficult.shuffled() + unseen.shuffled() + words.shuffled()
        for word in candidates where result.count < min(target, words.count) && !result.contains(where: { $0.sourceID == word.sourceID }) {
            result.append(word)
        }
        return result
    }
}

public struct NormalizedAnswerMatcher: PracticeAnswerMatcher {
    public init() {}

    public func evaluatedReading(for candidate: String) -> String? {
        // Kana is independently usable evidence. Kanji-only output remains
        // unresolved rather than borrowing a pronunciation from the card.
        candidateAlternatives(candidate)
            .first(where: isKanaOnly)
            .map(normalize)
    }

    public func accepts(_ candidate: String, for word: VocabularyWord) -> Bool {
        matchingReading(for: candidate, in: word) != nil
    }

    public func matchingReading(for candidate: String, in word: VocabularyWord) -> String? {
        let readings = matchingReadingAlternatives(for: word)
        guard let evaluated = evaluatedReading(for: candidate) else { return nil }
        if isAhOhEntry(word), evaluated == "あぁ" || evaluated == "ああ" { return "ああ" }
        return readings.first(where: { normalize($0) == evaluated })
    }

    public func defaultReading(for word: VocabularyWord) -> String {
        if isAhOhEntry(word) { return "ああ" }
        let readings = readingAlternatives(for: word)
        return readings.isEmpty ? word.writtenForm : readings.joined(separator: "、")
    }

    public func normalizedExpectedReadings(for word: VocabularyWord) -> [String] {
        readingAlternatives(for: word).map(normalize)
    }

    private func readingAlternatives(for word: VocabularyWord) -> [String] {
        if let reading = word.reading {
            return alternatives(reading)
        }
        let written = alternatives(word.writtenForm)
        return written.allSatisfy(isKanaOnly) ? written : []
    }

    private func matchingReadingAlternatives(for word: VocabularyWord) -> [String] {
        readingAlternatives(for: word).compactMap { reading in
            let base = reading
                .split(maxSplits: 1, omittingEmptySubsequences: true, whereSeparator: { $0 == "（" || $0 == "(" })
                .first
                .map(String.init)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return base?.isEmpty == false ? base : nil
        }
    }

    private func alternatives(_ value: String) -> [String] {
        value
            .split(whereSeparator: { character in
                character == "、" || character == ";" || character == "；"
            })
            .map { part in
                var result = String(part).trimmingCharacters(in: .whitespacesAndNewlines)
                if result.first == "～" || result.first == "〜" || result.first == "~" { result.removeFirst() }
                if result.last == "～" || result.last == "〜" || result.last == "~" { result.removeLast() }
                return result.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty }
    }

    private func normalize(_ value: String) -> String {
        let hiragana = value
            .precomposedStringWithCanonicalMapping
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .map { character in
                let scalar = character.unicodeScalars.first?.value ?? 0
                if (0x30A1...0x30F6).contains(scalar), let hiragana = UnicodeScalar(scalar - 0x60) {
                    return Character(String(hiragana))
                }
                return character
            }
            .reduce(into: "") { $0.append($1) }

        return expandLongVowels(in: hiragana)
    }

    private func expandLongVowels(in value: String) -> String {
        var result = ""

        for character in value {
            if character == "ー",
               let previous = result.last,
               let vowel = vowelForLongMark(after: previous) {
                result.append(vowel)
            } else {
                result.append(character)
            }
        }

        return result
    }

    private func vowelForLongMark(after character: Character) -> Character? {
        switch character {
        case "ぁ", "あ", "か", "が", "さ", "ざ", "た", "だ", "な", "は", "ば", "ぱ", "ま", "ゃ", "や", "ら", "わ", "ゎ":
            return "あ"
        case "ぃ", "い", "き", "ぎ", "し", "じ", "ち", "ぢ", "に", "ひ", "び", "ぴ", "み", "り", "ゐ":
            return "い"
        case "ぅ", "う", "く", "ぐ", "す", "ず", "つ", "づ", "ぬ", "ふ", "ぶ", "ぷ", "む", "ゅ", "ゆ", "る", "ゔ":
            return "う"
        case "ぇ", "え", "け", "げ", "せ", "ぜ", "て", "で", "ね", "へ", "べ", "ぺ", "め", "れ", "ゑ":
            return "え"
        case "ぉ", "お", "こ", "ご", "そ", "ぞ", "と", "ど", "の", "ほ", "ぼ", "ぽ", "も", "ょ", "よ", "ろ", "を":
            return "お"
        default:
            return nil
        }
    }

    private func isKanaOnly(_ value: String) -> Bool {
        let containsKana = value.unicodeScalars.contains { scalar in
            let code = scalar.value
            return (0x3040...0x30FF).contains(code)
        }
        return containsKana && value.unicodeScalars.allSatisfy { scalar in
            let code = scalar.value
            return (0x3040...0x30FF).contains(code)
                || code == 0x30FC
                || code == 0x30FB
                || (0x30...0x39).contains(code)
        }
    }

    private func isAhOhEntry(_ word: VocabularyWord) -> Bool {
        word.englishMeaning.trimmingCharacters(in: .whitespacesAndNewlines) == "Ah!, Oh!"
    }

    private func candidateAlternatives(_ value: String) -> [String] {
        value.split { character in
            character.isWhitespace || character == "、" || character == ","
        }.map(String.init).filter { !$0.isEmpty }
    }
}
