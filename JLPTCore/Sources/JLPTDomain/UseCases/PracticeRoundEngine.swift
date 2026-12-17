import Foundation

public final class PracticeRoundEngine {
    private let clock: PracticeClock
    private let configuration: PracticeConfiguration
    private let matcher: PracticeAnswerMatcher
    private let playback: (VocabularyWord, String, @escaping () -> Void) -> Void
    private let feedbackPlayback: ((VocabularyWord, String, PracticePresentation.Feedback, @escaping () -> Void) -> Void)?
    private(set) public var prepared: PreparedRound
    private(set) public var attempts: [PracticeAttempt] = []
    private(set) public var state: PracticePresentation
    private var index = 0
    private var initialPassComplete = false
    private var currentAttemptKind: PracticeAttemptKind = .first
    private var retryQueue: [Int] = []
    private var settled = Set<String>()
    private var right = Set<String>()
    private var currentCombo = 0
    private var maxCombo = 0
    private var startedAt: TimeInterval?
    private var cardStartedAt: TimeInterval?
    private var pausedAt: TimeInterval?
    private var pauseAccumulated: TimeInterval = 0
    private var token = UUID()
    private var pendingSpeech: (token: UUID, index: Int, kind: PracticeAttemptKind, finishedAt: TimeInterval)?
    private var feedbackStartedAt: TimeInterval?
    private var playbackPending = false
    private var result: SessionResult?
    private var lastEventTime: TimeInterval = 0
    private(set) public var progression: PracticeTierProgress
    public var currentAttemptToken: UUID { token }
    public var stateObserver: ((PracticePresentation) -> Void)?
    public var beforePlayback: (() -> Void)?
    public var cancelPlayback: (() -> Void)?

    public init(
        prepared: PreparedRound,
        configuration: PracticeConfiguration = PracticeConfiguration(),
        clock: PracticeClock,
        matcher: PracticeAnswerMatcher = NormalizedAnswerMatcher(),
        playback: @escaping (VocabularyWord, @escaping () -> Void) -> Void = { _, completion in completion() },
        pronunciation: ((VocabularyWord, String, @escaping () -> Void) -> Void)? = nil,
        feedbackPlayback: ((VocabularyWord, String, PracticePresentation.Feedback, @escaping () -> Void) -> Void)? = nil
    ) {
        self.prepared = prepared
        self.configuration = configuration
        self.clock = clock
        self.matcher = matcher
        self.playback = pronunciation ?? { word, _, completion in playback(word, completion) }
        self.feedbackPlayback = feedbackPlayback
        self.progression = PracticeTierProgress(deck: prepared.deck, currentTier: prepared.tier)
        self.state = PracticePresentation(phase: .prepared, word: prepared.words.first, feedback: nil, progress: 0, actualTarget: prepared.actualTarget, roundRemaining: configuration.roundDuration, cardRemaining: configuration.cardResponseTimeout, currentCombo: 0, maxCombo: 0)
    }

    public func start() -> PracticePresentation {
        guard startedAt == nil else { return state }
        startedAt = clock.now
        cardStartedAt = clock.now
        currentAttemptKind = .first
        state = presentation(phase: .listening, feedback: nil, cardRemaining: configuration.cardResponseTimeout)
        return state
    }

    public func tick() -> PracticePresentation {
        guard let startedAt, pausedAt == nil, result == nil else { return state }
        let elapsed = min(configuration.roundDuration, max(0, clock.now - startedAt - pauseAccumulated))
        let remaining = max(0, configuration.roundDuration - elapsed)
        let cardElapsed = max(0, clock.now - (cardStartedAt ?? clock.now))
        let cardRemaining = max(0, configuration.cardResponseTimeout - cardElapsed)
        if state.phase == .feedback {
            if state.feedback == .correct, let feedbackStartedAt, playbackPending,
               clock.now - feedbackStartedAt >= configuration.playbackRecoveryTimeout {
                // Bounded recovery ends playback, then starts the required visual hold.
                playbackPending = false
                self.feedbackStartedAt = clock.now
                stateObserver?(state)
            } else if state.feedback == .correct, let feedbackStartedAt, !playbackPending,
                      clock.now - feedbackStartedAt >= configuration.feedbackDuration {
                advance(from: index, token: token)
            }
            return state
        }

        if remaining <= 0 {
            // A reserved transcript may still settle after the frozen deadline. An active
            // card with no reserved speech cannot create a new answer at 2:00.
            finalizeDeadline()
        } else if cardRemaining <= 0 && state.phase == .listening {
            _ = timeout()
        } else if state.phase == .listening {
            state = presentation(phase: .listening, feedback: nil, cardRemaining: cardRemaining)
        }
        return state
    }

    public func speechFinished(at time: TimeInterval) -> PracticePresentation {
        guard state.phase == .listening, let startedAt, let cardStartedAt else { return state }
        lastEventTime = max(lastEventTime, time)
        let roundElapsed = time - startedAt - pauseAccumulated
        let cardElapsed = time - cardStartedAt
        guard roundElapsed <= configuration.roundDuration,
              cardElapsed <= configuration.cardResponseTimeout else { return state }
        pendingSpeech = (token, index, currentAttemptKind, time)
        state = presentation(phase: .awaitingTranscript, feedback: nil, cardRemaining: state.cardRemaining)
        return state
    }

    public func transcript(_ value: String, at time: TimeInterval, token callbackToken: UUID? = nil, isFinal: Bool = true) -> PracticePresentation {
        if !isFinal {
            guard state.phase == .listening else { return state }
            guard callbackToken == nil || callbackToken == token else { return state }
            guard let startedAt, let cardStartedAt else { return state }
            let roundElapsed = time - startedAt - pauseAccumulated
            let cardElapsed = time - cardStartedAt
            guard roundElapsed <= configuration.roundDuration,
                  cardElapsed <= configuration.cardResponseTimeout else { return state }
            // Partial recognition is only provisional. In particular, a short
            // prefix such as あし must not score before the learner finishes
            // saying あした. The final result is evaluated as a complete word.
            return state
        }

        guard let pending = pendingSpeech, callbackToken == nil || callbackToken == pending.token else { return state }
        lastEventTime = max(lastEventTime, time)
        guard time - pending.finishedAt <= configuration.transcriptGracePeriod else {
            pendingSpeech = nil
            return presentation(phase: .listening, feedback: nil, cardRemaining: currentCardRemaining())
        }
        pendingSpeech = nil
        if let reading = matcher.matchingReading(for: value, in: prepared.words[pending.index]) {
            settleCorrect(kind: pending.kind, reading: reading, at: time)
        } else {
            // A finalized wrong utterance is not silence and is not yet a miss.
            // Keep the same attempt open until its original eight-second
            // deadline so the learner can speak again without tapping.
            state = presentation(phase: .listening, feedback: nil, cardRemaining: currentCardRemaining())
        }
        return state
    }

    public func transcriptGraceExpired(at time: TimeInterval) -> PracticePresentation {
        guard let pending = pendingSpeech, time - pending.finishedAt >= configuration.transcriptGracePeriod else { return state }
        return settlePendingAsGraceMiss()
    }

    public func timeout() -> PracticePresentation {
        guard result == nil, pendingSpeech == nil else { return state }
        settleMiss(kind: currentAttemptKind, reason: .healthyTimeout, at: clock.now)
        return state
    }

    public func interruption() -> PracticePresentation { pausedAt = clock.now; state = presentation(phase: .interrupted, feedback: nil, cardRemaining: currentCardRemaining()); return state }
    public func resume() -> PracticePresentation { if let pausedAt { pauseAccumulated += clock.now - pausedAt }; self.pausedAt = nil; cardStartedAt = clock.now - (configuration.cardResponseTimeout - state.cardRemaining); state = presentation(phase: .listening, feedback: nil, cardRemaining: currentCardRemaining()); return state }
    public func pauseForReport() -> PracticePresentation { pausedAt = clock.now; state = presentation(phase: .reportPaused, feedback: nil, cardRemaining: currentCardRemaining()); return state }
    public func resumeFromReport() -> PracticePresentation { return resume() }

    public func correctCurrentMiss(at time: TimeInterval = 0) -> PracticePresentation {
        guard let last = attempts.last, last.result == .missed else { return state }
        cancelPlayback?()
        endFeedbackPause()
        var corrected = last
        corrected.result = .correct
        corrected.missReason = nil
        attempts[attempts.count - 1] = corrected
        settled.insert(corrected.sourceWordID); right.insert(corrected.sourceWordID)
        retryQueue.removeAll { $0 == index }
        currentCombo += 1; maxCombo = max(maxCombo, currentCombo)
        advance(from: index, token: token)
        return state
    }

    /// Leaves a yellow or red review card exactly once. Audio completion is
    /// deliberately not part of this transition; the learner owns Next.
    public func next() -> PracticePresentation {
        guard result == nil, state.phase == .feedback,
              state.feedback == .firstMiss || state.feedback == .secondMiss else { return state }
        cancelPlayback?()
        endFeedbackPause()
        let cardIndex = index
        let cardToken = token
        advance(from: cardIndex, token: cardToken)
        return state
    }

    public func stop() -> SessionResult { if result == nil { finalize(outcome: .stoppedEarly) }; return result! }

    public func finishIfComplete() -> SessionResult? {
        guard settled.count == prepared.actualTarget else { return result }

        let passed = right.count == prepared.actualTarget
        let perfect = passed && attempts.filter {
            $0.kind == .first && $0.result == .correct
        }.count == prepared.actualTarget

        let outcome: PracticeSessionOutcome = if perfect {
            .perfect
        } else if passed {
            .passed
        } else {
            .completedNotPassed
        }
        finalize(outcome: outcome)
        return result
    }

    private func settlePendingAsGraceMiss() -> PracticePresentation { guard let pending = pendingSpeech else { return state }; pendingSpeech = nil; settleMiss(kind: pending.kind, reason: .unrecognizedAfterGrace, at: pending.finishedAt + configuration.transcriptGracePeriod); return state }

    private func settleCorrect(kind: PracticeAttemptKind, reading: String?, at time: TimeInterval) {
        let word = prepared.words[index]
        var attempt = PracticeAttempt(sessionID: prepared.sessionID, deck: prepared.deck, sourceWordID: word.sourceID, kind: kind, result: .correct, startedAt: time)
        attempt.speechFinishedAt = time; attempt.transcriptReceivedAt = time
        attempts.append(attempt); settled.insert(word.sourceID); right.insert(word.sourceID); currentCombo += 1; maxCombo = max(maxCombo, currentCombo)
        state = presentation(phase: .feedback, feedback: .correct, cardRemaining: 0)
        feedbackStartedAt = clock.now
        playbackPending = true
        let cardIndex = index
        let cardToken = token
        beforePlayback?()
        playFeedback(word, reading ?? matcher.defaultReading(for: word), .correct, cardIndex: cardIndex, cardToken: cardToken)
    }

    private func settleMiss(kind: PracticeAttemptKind, reason: PracticeMissReason, at time: TimeInterval) {
        let word = prepared.words[index]
        var attempt = PracticeAttempt(sessionID: prepared.sessionID, deck: prepared.deck, sourceWordID: word.sourceID, kind: kind, result: .missed, missReason: reason, startedAt: time)
        attempt.speechFinishedAt = time
        attempts.append(attempt); currentCombo = 0
        if kind == .first { retryQueue.append(index); state = presentation(phase: .feedback, feedback: .firstMiss, cardRemaining: 0) }
        else { settled.insert(word.sourceID); state = presentation(phase: .feedback, feedback: .secondMiss, cardRemaining: 0) }
        let cardIndex = index
        let cardToken = token
        feedbackStartedAt = clock.now
        playbackPending = true
        pausedAt = clock.now
        beforePlayback?()
        playFeedback(word, matcher.defaultReading(for: word), kind == .first ? .firstMiss : .secondMiss, cardIndex: cardIndex, cardToken: cardToken)
    }

    private func playFeedback(
        _ word: VocabularyWord,
        _ reading: String,
        _ feedback: PracticePresentation.Feedback,
        cardIndex: Int,
        cardToken: UUID
    ) {
        let completion = { [weak self] in
            guard let self, self.index == cardIndex, self.token == cardToken, self.result == nil else { return }
            self.playbackPending = false
            self.feedbackStartedAt = self.clock.now
            self.stateObserver?(self.state)
        }
        if let feedbackPlayback {
            feedbackPlayback(word, reading, feedback, completion)
        } else {
            playback(word, reading, completion)
        }
    }

    private func advance(from cardIndex: Int, token callbackToken: UUID) {
        guard result == nil else { return }
        guard cardIndex == index, callbackToken == token else { return }
        endFeedbackPause()
        playbackPending = false
        feedbackStartedAt = nil

        if let startedAt, clock.now - startedAt - pauseAccumulated >= configuration.roundDuration {
            finalizeDeadline()
            return
        }
        if !initialPassComplete {
            if index + 1 < prepared.words.count {
                index += 1
                currentAttemptKind = .first
            } else {
                initialPassComplete = true
                if let retryIndex = retryQueue.first {
                    index = retryIndex
                    retryQueue.removeFirst()
                    currentAttemptKind = .retry
                } else if settled.count == prepared.actualTarget {
                    _ = finishIfComplete()
                }
            }
        } else if let retryIndex = retryQueue.first {
            index = retryIndex
            retryQueue.removeFirst()
            currentAttemptKind = .retry
        } else if settled.count == prepared.actualTarget {
            _ = finishIfComplete()
        }
        token = UUID()
        if result == nil { cardStartedAt = clock.now; state = presentation(phase: .listening, feedback: nil, cardRemaining: configuration.cardResponseTimeout) }
        stateObserver?(state)
    }

    private func finalizeDeadline() { if pendingSpeech != nil { return }; finalize(outcome: .timedOut) }

    private func endFeedbackPause() {
        guard let pausedAt else { return }
        pauseAccumulated += max(0, clock.now - pausedAt)
        self.pausedAt = nil
    }
    private func finalize(outcome: PracticeSessionOutcome) {
        endFeedbackPause()
        let elapsed = outcome == .timedOut ? configuration.roundDuration : min(configuration.roundDuration, max(0, (max(clock.now, lastEventTime) - (startedAt ?? clock.now)) - pauseAccumulated))
        result = SessionResult(sessionID: prepared.sessionID, deck: prepared.deck, tier: prepared.tier, totalCards: prepared.actualTarget, numberOfRightAnswers: right.count, settledCards: settled.count, elapsedActiveDuration: elapsed, maxCombo: maxCombo, outcome: outcome)
        progression = PracticeTierProgress(deck: prepared.deck, currentTier: outcome == .passed || outcome == .perfect ? min(13, prepared.tier + 1) : prepared.tier, passedTiers: outcome == .passed || outcome == .perfect ? [prepared.tier] : [], bestMaxCombo: maxCombo)
        state = presentation(phase: outcome == .stoppedEarly ? .stopped : .finished, feedback: nil, cardRemaining: 0)
    }

    private func currentCardRemaining() -> TimeInterval {
        guard let cardStartedAt else { return state.cardRemaining }
        return max(0, configuration.cardResponseTimeout - max(0, clock.now - cardStartedAt))
    }

    private func presentation(phase: PracticePresentation.Phase, feedback: PracticePresentation.Feedback?, cardRemaining: TimeInterval) -> PracticePresentation {
        let remaining = result?.elapsedActiveDuration == configuration.roundDuration ? 0 : max(0, configuration.roundDuration - ((clock.now - (startedAt ?? clock.now)) - pauseAccumulated))
        return PracticePresentation(phase: phase, word: prepared.words.indices.contains(index) ? prepared.words[index] : nil, feedback: feedback, progress: settled.count, actualTarget: prepared.actualTarget, roundRemaining: remaining, cardRemaining: cardRemaining, currentCombo: currentCombo, maxCombo: maxCombo, result: result, microphoneReady: phase == .listening)
    }
}
