import Foundation

public enum PracticeAttemptKind: String, Codable, Sendable {
    case first
    case retry
}

public enum PracticeAttemptResult: String, Codable, Sendable {
    case correct
    case missed
}

public enum PracticeMissReason: String, Codable, Sendable {
    case wrongAnswer
    case healthyTimeout
    case unrecognizedAfterGrace
}

public enum WordOutcome: String, Codable, Sendable {
    case unattempted
    case correctFirstTry
    case firstMissPendingRetry
    case recoveredOnRetry
    case needsMorePractice
    case inProgress
}

public enum PracticeSessionOutcome: String, Codable, Sendable {
    case passed
    case perfect
    case completedNotPassed
    case timedOut
    case stoppedEarly
}

public struct PracticeConfiguration: Codable, Equatable, Sendable {
    public var tierTargets: [Int]
    public var cardResponseTimeout: TimeInterval
    public var roundDuration: TimeInterval
    public var transcriptGracePeriod: TimeInterval
    public var feedbackDuration: TimeInterval
    public var playbackRecoveryTimeout: TimeInterval

    public init(
        tierTargets: [Int] = Array(stride(from: 10, through: 34, by: 2)),
        cardResponseTimeout: TimeInterval = 8,
        roundDuration: TimeInterval = 120,
        transcriptGracePeriod: TimeInterval = 2,
        feedbackDuration: TimeInterval = 1,
        playbackRecoveryTimeout: TimeInterval = 2
    ) {
        precondition(tierTargets.count == 13)
        self.tierTargets = tierTargets
        self.cardResponseTimeout = cardResponseTimeout
        self.roundDuration = roundDuration
        self.transcriptGracePeriod = transcriptGracePeriod
        self.feedbackDuration = feedbackDuration
        self.playbackRecoveryTimeout = playbackRecoveryTimeout
    }

    public func target(for tier: Int) -> Int { tierTargets[max(0, min(12, tier - 1))] }
}

public struct PracticeTierProgress: Codable, Equatable, Sendable {
    public let deck: JLPTLevelIdentifier
    public var currentTier: Int
    public var passedTiers: Set<Int>
    public var bestMaxCombo: Int

    public init(deck: JLPTLevelIdentifier, currentTier: Int = 1, passedTiers: Set<Int> = [], bestMaxCombo: Int = 0) {
        self.deck = deck
        self.currentTier = min(13, max(1, currentTier))
        self.passedTiers = passedTiers
        self.bestMaxCombo = bestMaxCombo
    }
}

public struct PracticeAttempt: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let sessionID: UUID
    public let deck: JLPTLevelIdentifier
    public let sourceWordID: String
    public let kind: PracticeAttemptKind
    public var result: PracticeAttemptResult
    public var missReason: PracticeMissReason?
    public let startedAt: TimeInterval
    public var speechFinishedAt: TimeInterval?
    public var transcriptReceivedAt: TimeInterval?

    public init(id: UUID = UUID(), sessionID: UUID, deck: JLPTLevelIdentifier, sourceWordID: String, kind: PracticeAttemptKind, result: PracticeAttemptResult = .missed, missReason: PracticeMissReason? = nil, startedAt: TimeInterval) {
        self.id = id
        self.sessionID = sessionID
        self.deck = deck
        self.sourceWordID = sourceWordID
        self.kind = kind
        self.result = result
        self.missReason = missReason
        self.startedAt = startedAt
    }
}

public struct PreparedRound: Equatable, Sendable {
    public let sessionID: UUID
    public let deck: JLPTLevelIdentifier
    public let tier: Int
    public let configuredTarget: Int
    public let actualTarget: Int
    public let words: [VocabularyWord]

    public init(sessionID: UUID = UUID(), deck: JLPTLevelIdentifier, tier: Int, configuredTarget: Int, words: [VocabularyWord]) {
        self.sessionID = sessionID
        self.deck = deck
        self.tier = tier
        self.configuredTarget = configuredTarget
        self.actualTarget = words.count
        self.words = words
    }
}

public struct SessionResult: Codable, Equatable, Sendable {
    public let sessionID: UUID
    public let deck: JLPTLevelIdentifier
    public let tier: Int
    public let totalCards: Int
    public let numberOfRightAnswers: Int
    public let settledCards: Int
    public let elapsedActiveDuration: TimeInterval
    public let maxCombo: Int
    public let outcome: PracticeSessionOutcome

    public init(sessionID: UUID, deck: JLPTLevelIdentifier, tier: Int, totalCards: Int, numberOfRightAnswers: Int, settledCards: Int, elapsedActiveDuration: TimeInterval, maxCombo: Int, outcome: PracticeSessionOutcome) {
        self.sessionID = sessionID
        self.deck = deck
        self.tier = tier
        self.totalCards = totalCards
        self.numberOfRightAnswers = numberOfRightAnswers
        self.settledCards = settledCards
        self.elapsedActiveDuration = elapsedActiveDuration
        self.maxCombo = maxCombo
        self.outcome = outcome
    }
}

public struct PracticeHistory: Sendable {
    public let attempts: [PracticeAttempt]
    public init(attempts: [PracticeAttempt] = []) { self.attempts = attempts }
}

public struct PracticePresentation: Equatable, Sendable {
    public enum Phase: Equatable, Sendable { case prepared, listening, awaitingTranscript, feedback, interrupted, reportPaused, finished, stopped }
    public enum Feedback: Equatable, Sendable { case correct, firstMiss, secondMiss }
    public let phase: Phase
    public let word: VocabularyWord?
    public let feedback: Feedback?
    public let progress: Int
    public let actualTarget: Int
    public let roundRemaining: TimeInterval
    public let cardRemaining: TimeInterval
    public let currentCombo: Int
    public let maxCombo: Int
    public let result: SessionResult?
    public let microphoneReady: Bool

    public init(phase: Phase, word: VocabularyWord?, feedback: Feedback?, progress: Int, actualTarget: Int, roundRemaining: TimeInterval, cardRemaining: TimeInterval, currentCombo: Int, maxCombo: Int, result: SessionResult? = nil, microphoneReady: Bool = false) {
        self.phase = phase; self.word = word; self.feedback = feedback; self.progress = progress; self.actualTarget = actualTarget; self.roundRemaining = roundRemaining; self.cardRemaining = cardRemaining; self.currentCombo = currentCombo; self.maxCombo = maxCombo; self.result = result; self.microphoneReady = microphoneReady
    }
}
