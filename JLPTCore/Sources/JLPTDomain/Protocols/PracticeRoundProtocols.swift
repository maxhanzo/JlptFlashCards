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
        let normalize: (String) -> String = { $0.precomposedStringWithCanonicalMapping.trimmingCharacters(in: .whitespacesAndNewlines) }
        let value = normalize(candidate)
        return value == normalize(word.writtenForm) || (word.reading.map(normalize) == value)
    }
}
