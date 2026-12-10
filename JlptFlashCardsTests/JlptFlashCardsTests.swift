//
//  JlptFlashCardsTests.swift
//  JlptFlashCardsTests
//
//  Created by Max Ueda on 09/12/26.
//

import Combine
import Foundation
import Testing
@testable import JlptFlashCards
import JLPTDomain

struct JlptFlashCardsTests {

    @Test func example() async throws {
        // Write your test here and use APIs like `#expect(...)` to check expected conditions.
        // Swift Testing Documentation
        // https://developer.apple.com/documentation/testing
    }

    @Test func userFacingCancellationMessageIsSafe() {
        #expect(UserFacingError.message(for: .cancelled).contains("cancelled"))
        #expect(!UserFacingError.message(for: .network("private diagnostic")).contains("private diagnostic"))
    }

    @Test func staleCaptureGenerationCannotInterruptFreshRetry() {
        let generations = SpeechCaptureGenerationGate()
        let first = generations.begin()

        generations.invalidate()
        let retry = generations.begin()

        #expect(!generations.accepts(first))
        #expect(generations.accepts(retry))
    }

    @Test func listeningAttemptStartsRecognitionOnlyOncePerToken() {
        let gate = RecognitionStartGate()
        let token = UUID()

        #expect(gate.beginIfNeeded(token))
        #expect(!gate.beginIfNeeded(token))

        gate.reset()

        #expect(gate.beginIfNeeded(token))
    }

    @Test @MainActor
    func firstMissPlaybackCompletionAdvancesViewModelToNextPrompt() {
        let clock = ViewModelPlaybackTestClock()
        let playback = ViewModelPlaybackSpy()
        let engine = PracticeRoundEngine(
            prepared: PreparedRound(
                deck: .n1,
                tier: 1,
                configuredTarget: 3,
                words: [
                    VocabularyWord(sourceID: "A", writtenForm: "現像", reading: "げんぞう", englishMeaning: "developing (film)"),
                    VocabularyWord(sourceID: "B", writtenForm: "言葉B", reading: "ことばB", englishMeaning: "word B"),
                    VocabularyWord(sourceID: "C", writtenForm: "言葉C", reading: "ことばC", englishMeaning: "word C")
                ]
            ),
            clock: clock,
            playback: playback.request
        )
        let viewModel = PracticeViewModel(engine: engine)

        viewModel.start()
        clock.now = 8
        viewModel.tickForTesting()

        guard case .loaded(let feedback) = viewModel.state else {
            Issue.record("Expected yellow first-miss feedback")
            return
        }
        #expect(feedback.feedback == .firstMiss)
        #expect(feedback.word?.sourceID == "A")
        #expect(feedback.progress == 0)
        #expect(playback.texts == ["げんぞう"])

        playback.completions[0]()

        guard case .loaded(let next) = viewModel.state else {
            Issue.record("Expected the next prompt after playback completion")
            return
        }
        #expect(next.word?.sourceID == "B")
        #expect(next.phase == .listening)
        #expect(next.progress == 0)
    }

    @Test @MainActor
    func failedPlaybackFallsBackAndLateCompletionCannotSkipNextPrompt() {
        let clock = ViewModelPlaybackTestClock()
        let playback = ViewModelPlaybackSpy()
        let engine = PracticeRoundEngine(
            prepared: PreparedRound(
                deck: .n1,
                tier: 1,
                configuredTarget: 3,
                words: [
                    VocabularyWord(sourceID: "A", writtenForm: "現像", reading: "げんぞう", englishMeaning: "developing (film)"),
                    VocabularyWord(sourceID: "B", writtenForm: "言葉B", reading: "ことばB", englishMeaning: "word B"),
                    VocabularyWord(sourceID: "C", writtenForm: "言葉C", reading: "ことばC", englishMeaning: "word C")
                ]
            ),
            clock: clock,
            playback: playback.request
        )
        let viewModel = PracticeViewModel(engine: engine)

        viewModel.start()
        clock.now = 8
        viewModel.tickForTesting()
        clock.now = 9
        viewModel.tickForTesting()

        guard case .loaded(let recovered) = viewModel.state else {
            Issue.record("Expected bounded playback recovery")
            return
        }
        #expect(recovered.word?.sourceID == "B")
        #expect(recovered.progress == 0)

        playback.completions[0]()

        guard case .loaded(let afterLateCallback) = viewModel.state else {
            Issue.record("Expected the current prompt after a late callback")
            return
        }
        #expect(afterLateCallback.word?.sourceID == "B")
        #expect(afterLateCallback.progress == 0)
    }


    @Test @MainActor
    func timeoutFeedbackAutomaticallyAdvancesAThroughBThroughCWithFreshDeadlines() {
        let clock = ViewModelPlaybackTestClock()
        let playback = ViewModelPlaybackSpy()
        let recognizer = ViewModelRecognizerSpy()
        let words = [
            VocabularyWord(sourceID: "A", writtenForm: "現像", reading: "げんぞう", englishMeaning: "developing (film)"),
            VocabularyWord(sourceID: "B", writtenForm: "言葉B", reading: "ことばB", englishMeaning: "word B"),
            VocabularyWord(sourceID: "C", writtenForm: "言葉C", reading: "ことばC", englishMeaning: "word C")
        ]
        let engine = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: 3, words: words),
            clock: clock,
            playback: playback.request
        )
        let viewModel = PracticeViewModel(engine: engine, recognizer: recognizer)

        viewModel.start()
        let aToken = engine.currentAttemptToken
        clock.now = 8
        viewModel.tickForTesting()

        #expect(playback.texts == ["げんぞう"])
        #expect(recognizer.stopCount == 1)
        #expect(engine.state.feedback == .firstMiss)
        #expect(engine.state.progress == 0)

        playback.completions[0]()
        #expect(engine.state.word?.sourceID == "B")
        #expect(engine.state.phase == .listening)
        #expect(engine.state.cardRemaining == 8)
        #expect(engine.currentAttemptToken != aToken)
        #expect(recognizer.startCount == 2)

        clock.now = 16
        viewModel.tickForTesting()
        #expect(playback.texts == ["げんぞう", "ことばB"])
        #expect(engine.state.feedback == .firstMiss)
        #expect(engine.state.word?.sourceID == "B")
        #expect(engine.state.progress == 0)

        playback.completions[1]()
        #expect(engine.state.word?.sourceID == "C")
        #expect(engine.state.phase == .listening)
        #expect(engine.state.cardRemaining == 8)
        #expect(engine.state.progress == 0)

        clock.now = 24
        viewModel.tickForTesting()
        #expect(playback.texts.count == 3)
        #expect(engine.state.feedback == .firstMiss)
        #expect(engine.state.word?.sourceID == "C")
        #expect(engine.state.progress == 0)

        playback.completions[2]()
        #expect(engine.state.word?.sourceID == "A")
        #expect(engine.state.phase == .listening)
        #expect(engine.state.progress == 0)
    }

    @Test @MainActor
    func fallbackAdvancementIgnoresLateACompletionWhileBIsActive() {
        let clock = ViewModelPlaybackTestClock()
        let playback = ViewModelPlaybackSpy()
        let recognizer = ViewModelRecognizerSpy()
        let words = [
            VocabularyWord(sourceID: "A", writtenForm: "現像", reading: "げんぞう", englishMeaning: "developing (film)"),
            VocabularyWord(sourceID: "B", writtenForm: "言葉B", reading: "ことばB", englishMeaning: "word B"),
            VocabularyWord(sourceID: "C", writtenForm: "言葉C", reading: "ことばC", englishMeaning: "word C")
        ]
        let engine = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: 3, words: words),
            clock: clock,
            playback: playback.request
        )
        let viewModel = PracticeViewModel(engine: engine, recognizer: recognizer)

        viewModel.start()
        clock.now = 8
        viewModel.tickForTesting()
        clock.now = 9
        viewModel.tickForTesting()

        #expect(engine.state.word?.sourceID == "B")
        #expect(engine.state.phase == .listening)
        #expect(engine.state.cardRemaining == 8)
        #expect(engine.state.progress == 0)

        playback.completions[0]()
        #expect(engine.state.word?.sourceID == "B")
        #expect(engine.state.phase == .listening)
        #expect(engine.state.cardRemaining == 8)

        clock.now = 17
        viewModel.tickForTesting()
        #expect(engine.state.word?.sourceID == "B")
        #expect(engine.state.feedback == .firstMiss)
        #expect(engine.state.progress == 0)
    }

    @Test @MainActor
    func scheduledTimersAdvanceTwoSilentCardsAndPublishCountdown() {
        let clock = ViewModelPlaybackTestClock()
        let playback = ViewModelPlaybackSpy()
        let recognizer = ViewModelRecognizerSpy()
        let scheduler = ViewModelTimerScheduler()
        let words = [
            VocabularyWord(sourceID: "A", writtenForm: "踏む", reading: "ふむ", englishMeaning: "to step on"),
            VocabularyWord(sourceID: "B", writtenForm: "言葉B", reading: "ことばB", englishMeaning: "word B"),
            VocabularyWord(sourceID: "C", writtenForm: "言葉C", reading: "ことばC", englishMeaning: "word C")
        ]
        let engine = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: 3, words: words),
            clock: clock,
            playback: playback.request
        )
        let viewModel = PracticeViewModel(
            engine: engine,
            recognizer: recognizer,
            timerScheduler: scheduler
        )

        viewModel.start()
        #expect(scheduler.scheduleCount == 1)

        clock.now = 8
        scheduler.fire()
        #expect(engine.state.word?.sourceID == "A")
        #expect(engine.state.feedback == .firstMiss)
        #expect(playback.texts == ["ふむ"])
        playback.completions[0]()
        #expect(engine.state.word?.sourceID == "B")
        #expect(engine.state.phase == .listening)

        clock.now = 9
        scheduler.fire()
        guard case .loaded(let bListening) = viewModel.state else {
            Issue.record("Expected B to be published as listening")
            return
        }
        #expect(bListening.word?.sourceID == "B")
        #expect(bListening.cardRemaining == 7)
        #expect(bListening.roundRemaining == 111)

        clock.now = 17
        scheduler.fire()
        #expect(engine.state.word?.sourceID == "B")
        #expect(engine.state.feedback == .firstMiss)
        #expect(engine.state.progress == 0)
        #expect(playback.texts == ["ふむ", "ことばB"])
        playback.completions[1]()
        #expect(engine.state.word?.sourceID == "C")
        #expect(engine.state.phase == .listening)
        #expect(engine.state.cardRemaining == 8)

        clock.now = 18
        scheduler.fire()
        #expect(engine.state.cardRemaining == 7)
        #expect(engine.state.word?.sourceID == "C")
    }

    private final class ViewModelRecognizerSpy: JapaneseSpeechRecognizer {
        var isReady = true
        var startCount = 0
        var stopCount = 0

        func requestReadiness(_ completion: @escaping (Bool) -> Void) {
            completion(true)
        }

        func start(
            token: UUID,
            finished: @escaping (UUID, TimeInterval) -> Void,
            transcript: @escaping (UUID, String, TimeInterval, Bool) -> Void,
            interruption: @escaping (SpeechCaptureFailure) -> Void,
            inputLevel: @escaping (Float) -> Void
        ) {
            startCount += 1
        }

        func stop() {
            stopCount += 1
        }
    }

private final class ViewModelPlaybackTestClock: PracticeClock {
    var now: TimeInterval = 0
}

private final class ViewModelPlaybackSpy {
    var texts: [String] = []
    var completions: [() -> Void] = []

    func request(_ word: VocabularyWord, completion: @escaping () -> Void) {
        texts.append(word.reading ?? word.writtenForm)
        completions.append(completion)
    }
}

private final class ViewModelTimerScheduler: PracticeTimerScheduler {
    var scheduleCount = 0
    private var tick: (() -> Void)?

    func schedule(interval: TimeInterval, tick: @escaping () -> Void) -> AnyCancellable {
        scheduleCount += 1
        self.tick = tick
        return AnyCancellable { [weak self] in
            self?.tick = nil
        }
    }

    func fire() {
        tick?()
    }
}

}
