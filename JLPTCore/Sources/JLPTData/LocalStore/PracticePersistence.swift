import Combine
import Foundation
import JLPTDomain
import SwiftData

@available(macOS 14, iOS 17, *)
@Model
public final class PracticeSessionRecord {
    @Attribute(.unique) public var sessionID: UUID
    public var deck: String
    public var tier: Int
    public var totalCards: Int
    public var rightAnswers: Int
    public var settledCards: Int
    public var elapsedActiveDuration: Double
    public var maxCombo: Int
    public var outcome: String
    public var selectedSourceIDs: [String]
    public var createdAt: Date

    public init(result: SessionResult, selectedSourceIDs: [String]) {
        sessionID = result.sessionID; deck = result.deck.rawValue; tier = result.tier
        totalCards = result.totalCards; rightAnswers = result.numberOfRightAnswers
        settledCards = result.settledCards; elapsedActiveDuration = result.elapsedActiveDuration
        maxCombo = result.maxCombo; outcome = result.outcome.rawValue
        self.selectedSourceIDs = selectedSourceIDs; createdAt = Date()
    }
}

@available(macOS 14, iOS 17, *)
@Model
public final class PracticeAttemptRecord {
    @Attribute(.unique) public var attemptID: UUID
    public var sessionID: UUID
    public var deck: String
    public var sourceWordID: String
    public var kind: String
    public var result: String
    public var missReason: String?
    public var startedAt: Double

    public init(_ attempt: PracticeAttempt) {
        attemptID = attempt.id; sessionID = attempt.sessionID; deck = attempt.deck.rawValue
        sourceWordID = attempt.sourceWordID; kind = attempt.kind.rawValue
        result = attempt.result.rawValue; missReason = attempt.missReason?.rawValue
        startedAt = attempt.startedAt
    }
}

@available(macOS 14, iOS 17, *)
@Model
public final class DeckPracticeProgressRecord {
    @Attribute(.unique) public var deck: String
    public var currentTier: Int
    public var passedTiers: [Int]
    public var bestMaxCombo: Int

    public init(deck: JLPTLevelIdentifier) { self.deck = deck.rawValue; currentTier = 1; passedTiers = []; bestMaxCombo = 0 }
}

@available(macOS 14, iOS 17, *)
public final class SwiftDataPracticeRepository: PracticeHistoryRepository, DeckPracticeProgressRepository {
    private let context: ModelContext
    // ModelContext is created on the main actor; serialize all access on that queue.
    private let writeQueue = DispatchQueue.main
    public init(container: ModelContainer) { context = ModelContext(container) }

    public static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema([PracticeSessionRecord.self, PracticeAttemptRecord.self, DeckPracticeProgressRecord.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
        return try ModelContainer(for: schema, configurations: configuration)
    }

    public func history(deck: JLPTLevelIdentifier) -> AnyPublisher<PracticeHistory, RepositoryError> {
        publisher {
            let records = try self.context.fetch(FetchDescriptor<PracticeAttemptRecord>())
                .filter { $0.deck == deck.rawValue }
            let attempts = records.compactMap { record -> PracticeAttempt? in
                guard let level = JLPTLevelIdentifier(rawValue: record.deck), let kind = PracticeAttemptKind(rawValue: record.kind), let result = PracticeAttemptResult(rawValue: record.result) else { return nil }
                return PracticeAttempt(id: record.attemptID, sessionID: record.sessionID, deck: level, sourceWordID: record.sourceWordID, kind: kind, result: result, missReason: record.missReason.flatMap(PracticeMissReason.init(rawValue:)), startedAt: record.startedAt)
            }
            return PracticeHistory(attempts: attempts)
        }
    }

    public func recordScoredAttempt(_ attempt: PracticeAttempt) -> AnyPublisher<Void, RepositoryError> {
        publisher { self.context.insert(PracticeAttemptRecord(attempt)); try self.context.save() }
    }

    public func finalize(_ result: SessionResult, selectedSourceIDs: [String], attempts: [PracticeAttempt], progression: PracticeTierProgress) -> AnyPublisher<Void, RepositoryError> {
        publisher {
            let existing = try self.context.fetch(FetchDescriptor<PracticeSessionRecord>()).first { $0.sessionID == result.sessionID }
            if existing == nil {
                self.context.insert(PracticeSessionRecord(result: result, selectedSourceIDs: selectedSourceIDs))
                for attempt in attempts { self.context.insert(PracticeAttemptRecord(attempt)) }
            }
            let existingProgress = try self.context.fetch(FetchDescriptor<DeckPracticeProgressRecord>()).first { $0.deck == progression.deck.rawValue }
            let progress = existingProgress ?? DeckPracticeProgressRecord(deck: progression.deck)
            progress.currentTier = max(progress.currentTier, progression.currentTier)
            progress.passedTiers = Array(Set(progress.passedTiers).union(progression.passedTiers)).sorted()
            progress.bestMaxCombo = max(progress.bestMaxCombo, progression.bestMaxCombo)
            if existingProgress == nil { self.context.insert(progress) }
            try self.context.save()
        }
    }

    public func correct(_ attemptID: UUID, version: Int) -> AnyPublisher<Void, RepositoryError> { publisher { } }

    public func progress(deck: JLPTLevelIdentifier) -> AnyPublisher<PracticeTierProgress, RepositoryError> {
        publisher {
            if let record = try self.context.fetch(FetchDescriptor<DeckPracticeProgressRecord>()).first(where: { $0.deck == deck.rawValue }) {
                return PracticeTierProgress(deck: deck, currentTier: record.currentTier, passedTiers: Set(record.passedTiers), bestMaxCombo: record.bestMaxCombo)
            }
            return PracticeTierProgress(deck: deck)
        }
    }

    private func publisher<T>(_ work: @escaping () throws -> T) -> AnyPublisher<T, RepositoryError> {
        Deferred { [writeQueue] in
            Future { promise in
                writeQueue.async {
                    do { promise(.success(try work())) }
                    catch is CancellationError { promise(.failure(.cancelled)) }
                    catch let error as RepositoryError { promise(.failure(error)) }
                    catch { promise(.failure(.persistence(error.localizedDescription))) }
                }
            }
        }.eraseToAnyPublisher()
    }
}
