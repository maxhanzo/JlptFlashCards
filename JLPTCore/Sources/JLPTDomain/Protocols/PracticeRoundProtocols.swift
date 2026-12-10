import Combine
import Foundation

public protocol PracticeClock: AnyObject {
    var now: TimeInterval { get }
}

public protocol PracticeWordSelector {
    func select(words: [VocabularyWord], target: Int, history: PracticeHistory) -> [VocabularyWord]
}

public protocol PracticeAnswerMatcher {
    func accepts(_ candidate: String, for word: VocabularyWord) -> Bool
    func matchingReading(for candidate: String, in word: VocabularyWord) -> String?
    func defaultReading(for word: VocabularyWord) -> String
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
        for word in difficult + unseen + words where result.count < min(target, words.count) && !result.contains(where: { $0.sourceID == word.sourceID }) {
            result.append(word)
        }
        return result
    }
}

public struct NormalizedAnswerMatcher: PracticeAnswerMatcher {
    public init() {}

    public func accepts(_ candidate: String, for word: VocabularyWord) -> Bool {
        matchingReading(for: candidate, in: word) != nil
    }

    public func matchingReading(for candidate: String, in word: VocabularyWord) -> String? {
        let value = normalize(candidate)
        let readings = readingAlternatives(for: word)
        if readings.contains(where: { normalize($0) == value }) {
            return readings.first(where: { normalize($0) == value })
        }

        let writtenForms = alternatives(word.writtenForm)
        let normalizedWritten = writtenForms.map(normalize)
        guard let writtenIndex = normalizedWritten.firstIndex(of: value) else { return nil }

        if readings.count == 1, writtenForms.count == 1 {
            return readings[0]
        }
        guard readings.count == writtenForms.count else { return nil }
        return readings[writtenIndex]
    }

    public func defaultReading(for word: VocabularyWord) -> String {
        readingAlternatives(for: word).first ?? word.writtenForm
    }

    private func readingAlternatives(for word: VocabularyWord) -> [String] {
        if let reading = word.reading {
            return alternatives(reading)
        }
        let written = alternatives(word.writtenForm)
        return written.allSatisfy(isKanaOnly) ? written : []
    }

    private func alternatives(_ value: String) -> [String] {
        value
            .split(separator: "、", omittingEmptySubsequences: false)
            .map { part in
                var result = String(part).trimmingCharacters(in: .whitespacesAndNewlines)
                if result.first == "～" || result.first == "~" { result.removeFirst() }
                if result.last == "～" || result.last == "~" { result.removeLast() }
                return result.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            .filter { !$0.isEmpty }
    }

    private func normalize(_ value: String) -> String {
        value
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
    }

    private func isKanaOnly(_ value: String) -> Bool {
        value.unicodeScalars.allSatisfy { scalar in
            let code = scalar.value
            return (0x3040...0x30FF).contains(code) || code == 0x30FC || code == 0x30FB
        }
    }
}
