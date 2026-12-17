import XCTest
@testable import JLPTDomain

final class PracticeRoundEngineTests: XCTestCase {
    final class TestClock: PracticeClock {
        var now: TimeInterval = 0
    }

    private func words(_ count: Int) -> [VocabularyWord] {
        (0..<count).map { VocabularyWord(sourceID: "id-\($0)", writtenForm: "語\($0)", reading: "ご\($0)", englishMeaning: "word \($0)") }
    }

    private func engine(wordCount: Int, clock: TestClock) -> PracticeRoundEngine {
        let selected = words(wordCount)
        return PracticeRoundEngine(
            prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: wordCount, words: selected),
            clock: clock,
            playback: { _, completion in completion() }
        )
    }

    func testPreparedCardDoesNotStartUntilStart() {
        let clock = TestClock()
        let round = engine(wordCount: 1, clock: clock)
        XCTAssertEqual(round.state.phase, .prepared)
        XCTAssertEqual(round.state.roundRemaining, 120)
        XCTAssertEqual(round.state.cardRemaining, 8)
        XCTAssertFalse(round.state.microphoneReady)
        round.start()
        XCTAssertEqual(round.state.phase, .listening)
        XCTAssertTrue(round.state.microphoneReady)
    }

    func testPartialReadingDoesNotSettleBeforeACompleteFinalTranscript() {
        let clock = TestClock()
        let word = VocabularyWord(sourceID: "踏む", writtenForm: "踏む", reading: "ふむ", englishMeaning: "to step on")
        let round = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: 1, words: [word]),
            clock: clock,
            playback: { _, _ in }
        )

        round.start()
        let token = round.currentAttemptToken
        let presentation = round.transcript("ふ", at: 1, token: token, isFinal: false)

        XCTAssertNil(presentation.feedback)
        XCTAssertEqual(round.attempts.count, 0)
        round.speechFinished(at: 1.5)
        round.transcript("ふむ", at: 1.6, token: token, isFinal: true)
        XCTAssertEqual(round.attempts.count, 1)
        XCTAssertEqual(round.attempts.first?.result, .correct)
    }

    func testLastWordCanSettleAfterDeadlineAndDuplicateIsIgnored() {
        let clock = TestClock()
        let round = engine(wordCount: 1, clock: clock)
        round.start()
        round.speechFinished(at: 119.8)
        round.transcript("ご0", at: 120.4)
        let result = try! XCTUnwrap(round.finishIfComplete())
        XCTAssertTrue(result.outcome == .passed || result.outcome == .perfect)
        XCTAssertEqual(result.elapsedActiveDuration, 120)
        XCTAssertEqual(round.attempts.count, 1)
        round.transcript("ご0", at: 120.5)
        XCTAssertEqual(round.attempts.count, 1)
    }

    func testGraceExpirySettlesOnceWithoutFinalTranscript() {
        let clock = TestClock()
        let round = engine(wordCount: 1, clock: clock)
        round.start()
        round.speechFinished(at: 119.8)
        round.transcriptGraceExpired(at: 121.8)
        XCTAssertEqual(round.attempts.count, 1)
        XCTAssertEqual(round.attempts[0].missReason, .unrecognizedAfterGrace)
        round.transcriptGraceExpired(at: 121.9)
        XCTAssertEqual(round.attempts.count, 1)
    }

    func testStoppingAfterThreeCorrectWordsDerivesNineUnattemptedWords() {
        let clock = TestClock()
        let allWords = words(12)
        let round = PracticeRoundEngine(prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: 12, words: allWords), clock: clock, playback: { _, completion in completion() })
        round.start()
        for index in 0..<3 {
            round.speechFinished(at: Double(index + 1))
            round.transcript("ご\(index)", at: Double(index + 1) + 0.1)
        }
        let result = round.stop()
        let scoredIDs = Set(round.attempts.map(\.sourceWordID))
        let selectedIDs = Set(allWords.map(\.sourceID))
        XCTAssertEqual(selectedIDs.subtracting(scoredIDs).count, 9)
        XCTAssertEqual(result.totalCards, 12)
        XCTAssertEqual(result.settledCards, 3)
        XCTAssertEqual(result.numberOfRightAnswers, 3)
        XCTAssertEqual(round.attempts.count, 3)
    }

    func testFirstMissAdvancesThroughInitialPassBeforeReturningOnceForRetry() {
        let clock = TestClock()
        let fixture = [
            VocabularyWord(sourceID: "genzo", writtenForm: "現像", reading: "げんぞう", englishMeaning: "developing (film)"),
            VocabularyWord(sourceID: "word-b", writtenForm: "言葉B", reading: "ことばB", englishMeaning: "word B"),
            VocabularyWord(sourceID: "word-c", writtenForm: "言葉C", reading: "ことばC", englishMeaning: "word C")
        ]
        var playbackCompletions: [() -> Void] = []
        let round = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: 3, words: fixture),
            clock: clock,
            playback: { _, completion in playbackCompletions.append(completion) }
        )

        round.start()
        clock.now = 8
        round.tick()
        XCTAssertEqual(round.state.feedback, .firstMiss)
        XCTAssertEqual(round.state.progress, 0)
        XCTAssertEqual(playbackCompletions.count, 1)

        round.next()
        XCTAssertEqual(round.state.word?.sourceID, "word-b")
        XCTAssertEqual(round.state.phase, .listening)

        round.speechFinished(at: 8.1)
        round.transcript("ことばB", at: 8.2)
        XCTAssertEqual(round.state.feedback, .correct)
        playbackCompletions.removeFirst()()
        clock.now = 10.2
        round.tick()

        round.speechFinished(at: 8.3)
        round.transcript("ことばC", at: 8.4)
        playbackCompletions.removeFirst()()
        clock.now = 11.3
        round.tick()

        XCTAssertEqual(round.state.word?.sourceID, "genzo")
        XCTAssertEqual(round.state.phase, .listening)
        XCTAssertEqual(round.attempts.filter { $0.sourceWordID == "genzo" }.count, 1)

        clock.now = 20.4
        round.tick()
        XCTAssertEqual(round.state.feedback, .secondMiss)
        XCTAssertEqual(round.state.progress, 3)
        round.next()
        XCTAssertEqual(round.state.result?.numberOfRightAnswers, 2)
        XCTAssertEqual(round.state.phase, .finished)
    }

    func testKanjiAloneIsUnresolvedButIndependentReadingEvidenceCreditsGenzo() {
        let word = VocabularyWord(sourceID: "genzo", writtenForm: "現像", reading: "げんぞう", englishMeaning: "developing (film)")
        for spokenAnswer in ["現像 げんぞう", "げんぞう"] {
            let clock = TestClock()
            let round = PracticeRoundEngine(
                prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: 1, words: [word]),
                clock: clock,
                playback: { _, completion in completion() }
            )
            round.start()
            round.speechFinished(at: 1)
            round.transcript(spokenAnswer, at: 1.1)
            XCTAssertEqual(round.attempts.first?.result, .correct, "Expected \(spokenAnswer) to be accepted")
        }
        XCTAssertNil(NormalizedAnswerMatcher().evaluatedReading(for: "現像"))
    }

    func testClarifiedWholeWordReadingExamples() {
        let matcher = NormalizedAnswerMatcher()

        let alternatives = VocabularyWord(sourceID: "1", writtenForm: "回る、回す", reading: "まわる、まわす", englishMeaning: "turn")
        XCTAssertEqual(matcher.defaultReading(for: alternatives), "まわる、まわす")
        XCTAssertTrue(matcher.accepts("まわる", for: alternatives))
        XCTAssertTrue(matcher.accepts("マワス", for: alternatives))
        XCTAssertNil(matcher.matchingReading(for: "回す", in: alternatives))
        XCTAssertEqual(matcher.matchingReading(for: "回す まわす", in: alternatives), "まわす")
        XCTAssertFalse(matcher.accepts("まわ", for: alternatives))

        let suffix = VocabularyWord(sourceID: "2", writtenForm: "～君", reading: "～くん", englishMeaning: "Mr.")
        XCTAssertTrue(matcher.accepts("クン", for: suffix))
        XCTAssertFalse(matcher.accepts("くんれん", for: suffix))

        let kanaOnly = VocabularyWord(sourceID: "3", writtenForm: "かまう", reading: nil, englishMeaning: "to mind")
        XCTAssertEqual(matcher.matchingReading(for: "カマウ", in: kanaOnly), "かまう")

        let meaningfulKana = VocabularyWord(sourceID: "4", writtenForm: "がっき", reading: "がっき", englishMeaning: "instrument")
        XCTAssertTrue(matcher.accepts("ガッキ", for: meaningfulKana))
        XCTAssertFalse(matcher.accepts("かつき", for: meaningfulKana))
    }

    func testEveryCompleteListedReadingPassesAndShorterReadingDoesNot() {
        let matcher = NormalizedAnswerMatcher()
        let yaha = VocabularyWord(
            sourceID: "yaha",
            writtenForm: "やはり",
            reading: "やはり、やっぱり",
            englishMeaning: "as expected"
        )
        XCTAssertTrue(matcher.accepts("やはり", for: yaha))
        XCTAssertTrue(matcher.accepts("やっぱり", for: yaha))

        let tomorrow = VocabularyWord(
            sourceID: "tomorrow",
            writtenForm: "明日",
            reading: "あした、あす",
            englishMeaning: "tomorrow"
        )
        XCTAssertTrue(matcher.accepts("あした", for: tomorrow))
        XCTAssertTrue(matcher.accepts("あす", for: tomorrow))
        XCTAssertFalse(matcher.accepts("あし", for: tomorrow))
    }

    func testLaterListedReadingCanScoreAfterAnEarlierNonmatchingUtterance() {
        let clock = TestClock()
        let word = VocabularyWord(
            sourceID: "tomorrow",
            writtenForm: "明日",
            reading: "あした、あす",
            englishMeaning: "tomorrow"
        )
        var spoken: [String] = []
        let round = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: 1, words: [word]),
            clock: clock,
            pronunciation: { _, reading, completion in
                spoken.append(reading)
                completion()
            }
        )

        round.start()
        let token = round.currentAttemptToken
        XCTAssertNil(round.transcript("あし", at: 2, token: token, isFinal: true).feedback)
        XCTAssertEqual(round.transcript("あす", at: 6, token: token, isFinal: true).feedback, .correct)
        XCTAssertEqual(round.attempts.count, 1)
        XCTAssertEqual(round.attempts.first?.result, .correct)
        XCTAssertEqual(spoken, ["あす"])
    }

    func testEarlyNonmatchKeepsWindowOpenThenAReadingMatchCreditsOnce() {
        let clock = TestClock()
        let word = VocabularyWord(sourceID: "踏む", writtenForm: "踏む", reading: "ふむ", englishMeaning: "to step on")
        var spoken: [String] = []
        let round = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: 1, words: [word]),
            clock: clock,
            pronunciation: { _, reading, completion in spoken.append(reading); completion() }
        )

        round.start()
        let token = round.currentAttemptToken
        XCTAssertEqual(round.transcript("まわ", at: 1, token: token, isFinal: true).phase, .listening)
        round.speechFinished(at: 6)
        XCTAssertEqual(round.transcript("フム", at: 6.1, token: token, isFinal: true).feedback, .correct)

        XCTAssertEqual(round.attempts.count, 1)
        XCTAssertEqual(round.attempts.first?.result, .correct)
        XCTAssertEqual(spoken, ["ふむ"])
    }

    func testFinalizedWrongUtteranceThenLaterCorrectUtteranceUsesOneAttempt() {
        let clock = TestClock()
        let word = VocabularyWord(sourceID: "tomorrow", writtenForm: "明日", reading: "あす、あした", englishMeaning: "tomorrow")
        var spoken: [String] = []
        let round = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: 1, words: [word]),
            clock: clock,
            pronunciation: { _, reading, completion in spoken.append(reading); completion() }
        )

        round.start()
        let token = round.currentAttemptToken
        round.speechFinished(at: 2)
        XCTAssertEqual(round.transcript("まわ", at: 2.1, token: token, isFinal: true).phase, .listening)
        round.speechFinished(at: 6)
        XCTAssertEqual(round.transcript("あした", at: 6.1, token: token, isFinal: true).feedback, .correct)
        round.transcript("あした", at: 6.2, token: token, isFinal: true)

        XCTAssertEqual(round.attempts.count, 1)
        XCTAssertEqual(round.attempts.first?.result, .correct)
        XCTAssertEqual(spoken, ["あした"])
    }

    func testCumulativeTranscriptEvaluatesCompleteUtterancesAndRejectsPrefix() {
        let matcher = NormalizedAnswerMatcher()
        let tomorrow = VocabularyWord(sourceID: "tomorrow", writtenForm: "明日", reading: "あす、あした", englishMeaning: "tomorrow")
        XCTAssertEqual(matcher.matchingReading(for: "あさ あした", in: tomorrow), "あした")
        XCTAssertNil(matcher.matchingReading(for: "明日", in: tomorrow))

        let scoop = VocabularyWord(sourceID: "scoop", writtenForm: "掬う", reading: "すくう（みずを〜）", englishMeaning: "to scoop")
        XCTAssertEqual(matcher.matchingReading(for: "すくう", in: scoop), "すくう")

        let thought = VocabularyWord(sourceID: "thought", writtenForm: "やはり", reading: "やはり; やっぱり", englishMeaning: "as I thought")
        XCTAssertEqual(matcher.matchingReading(for: "やはり", in: thought), "やはり")
        XCTAssertEqual(matcher.matchingReading(for: "やっぱり", in: thought), "やっぱり")

        let short = VocabularyWord(sourceID: "foot", writtenForm: "足", reading: "あし", englishMeaning: "foot")
        XCTAssertNil(matcher.matchingReading(for: "あした", in: short))
        XCTAssertEqual(matcher.matchingReading(for: "あし", in: short), "あし")
    }

    func testKatakanaVariantAndWaveDashFallbackAreNormalized() {
        let matcher = NormalizedAnswerMatcher()
        let suffix = VocabularyWord(sourceID: "ward", writtenForm: "～区", reading: "〜く", englishMeaning: "ward")
        XCTAssertEqual(matcher.matchingReading(for: "ク", in: suffix), "く")
        XCTAssertEqual(matcher.matchingReading(for: "く", in: suffix), "く")
        let kanaOnly = VocabularyWord(sourceID: "mind", writtenForm: "かまう", reading: nil, englishMeaning: "to mind")
        XCTAssertEqual(matcher.defaultReading(for: kanaOnly), "かまう")
        XCTAssertTrue(matcher.accepts("カマウ", for: kanaOnly))

        let longMarkExamples = [
            ("ああ", "あー"),
            ("いい", "イー"),
            ("うう", "ウー"),
            ("ええ", "エー"),
            ("おお", "オー"),
            ("かあ", "カー")
        ]
        for (expected, candidate) in longMarkExamples {
            let word = VocabularyWord(sourceID: expected, writtenForm: expected, reading: expected, englishMeaning: "test")
            XCTAssertTrue(matcher.accepts(candidate, for: word), "(candidate) should match (expected)")
        }

        let smallTsu = VocabularyWord(sourceID: "instrument", writtenForm: "楽器", reading: "がっき", englishMeaning: "instrument")
        XCTAssertFalse(matcher.accepts("がーき", for: smallTsu))
    }

    func testEvaluatedReadingIsIndependentOfActiveCard() {
        let matcher = NormalizedAnswerMatcher()
        let autumn = VocabularyWord(sourceID: "autumn", writtenForm: "秋", reading: "あき", englishMeaning: "autumn")
        let blue = VocabularyWord(sourceID: "blue", writtenForm: "青い", reading: "あおい", englishMeaning: "blue")
        let candidate = "秋 あき"

        let evaluatedForAutumn = matcher.evaluatedReading(for: candidate)
        let evaluatedForBlue = matcher.evaluatedReading(for: candidate)
        XCTAssertEqual(evaluatedForAutumn, "あき")
        XCTAssertEqual(evaluatedForAutumn, evaluatedForBlue)
        XCTAssertTrue(matcher.accepts(candidate, for: autumn))
        XCTAssertFalse(matcher.accepts(candidate, for: blue))
    }

    func testRawKanjiRecognitionRemainsUnresolvedUntilIndependentKanaEvidenceArrives() {
        let matcher = NormalizedAnswerMatcher()
        XCTAssertNil(matcher.evaluatedReading(for: "秋"))
        XCTAssertNil(matcher.evaluatedReading(for: "青い"))
        XCTAssertEqual(matcher.evaluatedReading(for: "秋 あき"), "あき")
        XCTAssertEqual(matcher.evaluatedReading(for: "青い アオイ"), "あおい")
    }

    func testAhOhAliasIsEntrySpecificAndUsesCanonicalPlayback() {
        let matcher = NormalizedAnswerMatcher()
        let ahOh = VocabularyWord(sourceID: "ah-oh", writtenForm: "ああ", reading: "ああ", englishMeaning: "Ah!, Oh!")
        let ordinary = VocabularyWord(sourceID: "ordinary", writtenForm: "ああ", reading: "ああ", englishMeaning: "ordinary")

        XCTAssertEqual(matcher.matchingReading(for: "あぁ", in: ahOh), "ああ")
        XCTAssertEqual(matcher.matchingReading(for: "ああ", in: ahOh), "ああ")
        XCTAssertFalse(matcher.accepts("あぁ", for: ordinary))
        XCTAssertEqual(matcher.defaultReading(for: ahOh), "ああ")
    }

    func testShortWordSelfCorrectionScoresOnceAfterLongerNonmatch() {
        let clock = TestClock()
        let word = VocabularyWord(sourceID: "foot", writtenForm: "足", reading: "あし", englishMeaning: "foot")
        var spoken: [String] = []
        let round = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: 1, words: [word]),
            clock: clock,
            pronunciation: { _, reading, completion in spoken.append(reading); completion() }
        )
        round.start()
        let token = round.currentAttemptToken
        round.speechFinished(at: 1)
        XCTAssertNil(round.transcript("あした", at: 1.1, token: token, isFinal: true).feedback)
        round.speechFinished(at: 2)
        XCTAssertEqual(round.transcript("あし", at: 2.1, token: token, isFinal: true).feedback, .correct)
        XCTAssertEqual(round.attempts.count, 1)
        XCTAssertEqual(spoken, ["あし"])
    }

    func testSpokenCandidateUsesTheCurrentCardsEightSecondWindow() {
        let clock = TestClock()
        let words = [
            VocabularyWord(sourceID: "A", writtenForm: "現像", reading: "げんぞう", englishMeaning: "developing"),
            VocabularyWord(sourceID: "B", writtenForm: "言葉", reading: "ことば", englishMeaning: "word")
        ]
        var completions: [() -> Void] = []
        let round = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: 2, words: words),
            clock: clock,
            pronunciation: { _, _, completion in completions.append(completion) }
        )

        round.start()
        round.speechFinished(at: 1)
        round.transcript("げんぞう", at: 1.1)
        completions.removeFirst()()
        clock.now = 2.1
        round.tick()

        let secondToken = round.currentAttemptToken
        let presentation = round.transcript("コトバ", at: 3, token: secondToken, isFinal: false)

        XCTAssertEqual(presentation.feedback, .correct)
        XCTAssertEqual(round.attempts.filter { $0.sourceWordID == "B" }.count, 1)
    }

    func testEveryScoredAttemptUsesOnePronunciationBeforeNextListening() {
        let clock = TestClock()
        let words = [
            VocabularyWord(sourceID: "A", writtenForm: "踏む", reading: "ふむ", englishMeaning: "step"),
            VocabularyWord(sourceID: "B", writtenForm: "かまう", reading: nil, englishMeaning: "mind")
        ]
        var completions: [() -> Void] = []
        var spoken: [String] = []
        let round = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: 2, words: words),
            clock: clock,
            pronunciation: { _, reading, completion in
                spoken.append(reading)
                completions.append(completion)
            }
        )

        round.start()
        clock.now = 8
        round.tick()
        XCTAssertEqual(round.state.phase, .feedback)
        XCTAssertEqual(spoken, ["ふむ"])
        XCTAssertEqual(round.state.word?.sourceID, "A")
        XCTAssertEqual(completions.count, 1)

        round.next()
        XCTAssertEqual(round.state.word?.sourceID, "B")
        XCTAssertEqual(round.state.phase, .listening)
        XCTAssertEqual(round.state.cardRemaining, 8)

        clock.now = 16
        round.tick()
        XCTAssertEqual(spoken, ["ふむ", "かまう"])
        round.next()
        XCTAssertEqual(round.state.word?.sourceID, "A")
        completions.first?()
        XCTAssertEqual(round.state.word?.sourceID, "A")
    }

    func testFinalRedNextIsIdempotentWhenCancelledAudioCallsBackLate() {
        let clock = TestClock()
        let word = VocabularyWord(sourceID: "A", writtenForm: "語", reading: "ご", englishMeaning: "word")
        var completion: (() -> Void)?
        var cancelCount = 0
        let round = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: 1, words: [word]),
            clock: clock,
            playback: { _, callback in completion = callback }
        )
        round.cancelPlayback = { cancelCount += 1 }
        round.start()
        clock.now = 8
        round.tick()
        XCTAssertEqual(round.state.feedback, .firstMiss)

        round.next()
        XCTAssertEqual(round.state.phase, .listening)
        clock.now = 16
        round.tick()
        XCTAssertEqual(round.state.feedback, .secondMiss)
        XCTAssertEqual(round.attempts.count, 2)

        round.next()
        XCTAssertEqual(round.state.phase, .finished)
        XCTAssertEqual(round.state.result?.numberOfRightAnswers, 0)
        XCTAssertEqual(cancelCount, 2)
        completion?()
        round.next()
        XCTAssertEqual(round.state.phase, .finished)
        XCTAssertEqual(round.attempts.count, 2)
        XCTAssertEqual(round.state.result?.numberOfRightAnswers, 0)
    }
}
