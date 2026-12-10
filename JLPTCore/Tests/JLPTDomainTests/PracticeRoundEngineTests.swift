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

        playbackCompletions.removeFirst()()
        XCTAssertEqual(round.state.word?.sourceID, "word-b")
        XCTAssertEqual(round.state.phase, .listening)

        round.speechFinished(at: 8.1)
        round.transcript("ことばB", at: 8.2)
        XCTAssertEqual(round.state.feedback, .correct)
        playbackCompletions.removeFirst()()

        round.speechFinished(at: 8.3)
        round.transcript("ことばC", at: 8.4)
        playbackCompletions.removeFirst()()

        XCTAssertEqual(round.state.word?.sourceID, "genzo")
        XCTAssertEqual(round.state.phase, .listening)
        XCTAssertEqual(round.attempts.filter { $0.sourceWordID == "genzo" }.count, 1)

        clock.now = 16.4
        round.tick()
        XCTAssertEqual(round.state.feedback, .secondMiss)
        XCTAssertEqual(round.state.progress, 3)
        playbackCompletions.removeFirst()()
        XCTAssertEqual(round.state.result?.numberOfRightAnswers, 2)
        XCTAssertEqual(round.state.phase, .finished)
    }

    func testWrittenFormAndReadingAreBothAcceptedForGenzo() {
        let word = VocabularyWord(sourceID: "genzo", writtenForm: "現像", reading: "げんぞう", englishMeaning: "developing (film)")
        for spokenAnswer in ["現像", "げんぞう"] {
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
    }
}
