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

    @Test
    func learnerAttemptPlaybackTrimsConfidentLeadingSilenceButKeepsSpeechLeadIn() {
        let recording = makePCM16WAV(samples: Array(repeating: Int16(0), count: 3_200)
            + Array(repeating: Int16(1_200), count: 3_200))
        let playable = LearnerRecordingPlayback.data(from: recording)

        #expect(playable.count < recording.count)
        #expect(playable.count > 3_200)
    }

    @Test
    func learnerAttemptPlaybackLeavesSpeechAtClipStartUntouched() {
        let recording = makePCM16WAV(samples: Array(repeating: Int16(1_200), count: 3_200)
            + Array(repeating: Int16(0), count: 3_200))

        #expect(LearnerRecordingPlayback.data(from: recording) == recording)
    }

    @Test func example() async throws {
        // Write your test here and use APIs like `#expect(...)` to check expected conditions.
        // Swift Testing Documentation
        // https://developer.apple.com/documentation/testing
    }

    private func makePCM16WAV(samples: [Int16], sampleRate: Int = 16_000) -> Data {
        var data = Data()
        data.append(contentsOf: Data("RIFF".utf8))
        data.appendLittleEndianForTest(UInt32(36 + samples.count * 2))
        data.append(contentsOf: Data("WAVEfmt ".utf8))
        data.appendLittleEndianForTest(UInt32(16))
        data.appendLittleEndianForTest(UInt16(1))
        data.appendLittleEndianForTest(UInt16(1))
        data.appendLittleEndianForTest(UInt32(sampleRate))
        data.appendLittleEndianForTest(UInt32(sampleRate * 2))
        data.appendLittleEndianForTest(UInt16(2))
        data.appendLittleEndianForTest(UInt16(16))
        data.append(contentsOf: Data("data".utf8))
        data.appendLittleEndianForTest(UInt32(samples.count * 2))
        for sample in samples { data.appendLittleEndianForTest(UInt16(bitPattern: sample)) }
        return data
    }

    @Test func matchingCompleteRecognitionCreditsTheCurrentAttempt() {
        let clock = ViewModelPlaybackTestClock()
        let word = VocabularyWord(sourceID: "踏む", writtenForm: "踏む", reading: "ふむ", englishMeaning: "to step on")
        let engine = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: 1, words: [word]),
            clock: clock,
            playback: { _, _ in }
        )

        engine.start()
        let token = engine.currentAttemptToken
        engine.speechFinished(at: 1)
        let presentation = engine.transcript("ふむ", at: 1.1, token: token, isFinal: true)

        #expect(presentation.feedback == .correct)
        #expect(engine.attempts.count == 1)
        #expect(engine.attempts.first?.result == .correct)
    }

    @Test @MainActor
    func productionSpeechAdapterBoundaryMatchesAlternativesAndIgnoresDuplicateCallbacks() async {
        let clock = ViewModelPlaybackTestClock()
        let recognizer = BoundaryRecognizerSpy()
        let playback = ViewModelPlaybackSpy()
        let word = VocabularyWord(sourceID: "turn", writtenForm: "回る、回す", reading: "まわる、まわす", englishMeaning: "turn")
        let engine = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: 1, words: [word]),
            clock: clock,
            pronunciation: { _, reading, completion in
                playback.texts.append(reading)
                playback.completions.append(completion)
            }
        )
        let viewModel = PracticeViewModel(engine: engine, recognizer: recognizer)

        viewModel.start()
        let token = engine.currentAttemptToken
        recognizer.emitTranscript(token: token, value: "まわ", time: 1, isFinal: true)
        await Task.yield()
        #expect(engine.state.phase == .listening)
        recognizer.emitSpeechFinished(token: token, time: 2)
        recognizer.emitTranscript(token: token, value: "マワス", time: 2.1, isFinal: true)
        await Task.yield()
        #expect(engine.state.feedback == .correct)
        #expect(playback.texts == ["まわす"])

        recognizer.emitTranscript(token: token, value: "マワス", time: 2.1, isFinal: true)
        await Task.yield()
        #expect(engine.attempts.count == 1)
        playback.completions[0]()
        clock.now = 0.9
        viewModel.tickForTesting()
        #expect(engine.state.word?.sourceID == "turn")
        #expect(engine.state.phase == .feedback)
        clock.now = 1.0
        viewModel.tickForTesting()
        #expect(engine.state.phase == .finished)
    }

    @Test @MainActor
    func productionBoundaryUsesIndependentAutumnAndBlueReadings() async {
        func makeRound(
            word: VocabularyWord,
            recognizer: BoundaryRecognizerSpy,
            playback: ViewModelPlaybackSpy,
            clock: ViewModelPlaybackTestClock
        ) -> (PracticeRoundEngine, PracticeViewModel) {
            let engine = PracticeRoundEngine(
                prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: 1, words: [word]),
                clock: clock,
                pronunciation: { _, reading, completion in
                    playback.texts.append(reading)
                    playback.completions.append(completion)
                }
            )
            return (engine, PracticeViewModel(engine: engine, recognizer: recognizer))
        }

        let autumnClock = ViewModelPlaybackTestClock()
        let autumnRecognizer = BoundaryRecognizerSpy()
        let autumnPlayback = ViewModelPlaybackSpy()
        let autumnWord = VocabularyWord(sourceID: "autumn", writtenForm: "秋", reading: "あき", englishMeaning: "autumn")
        let (autumnEngine, autumnViewModel) = makeRound(
            word: autumnWord, recognizer: autumnRecognizer, playback: autumnPlayback, clock: autumnClock
        )
        autumnViewModel.start()
        let autumnToken = autumnEngine.currentAttemptToken
        autumnRecognizer.emitTranscript(token: autumnToken, value: "秋", time: 1, isFinal: false)
        autumnRecognizer.emitSpeechFinished(token: autumnToken, time: 2)
        autumnRecognizer.emitTranscript(token: autumnToken, value: "秋 あき", time: 2.1, isFinal: true)
        await Task.yield()
        #expect(autumnEngine.state.feedback == .correct)
        #expect(autumnPlayback.texts == ["あき"])

        let blueClock = ViewModelPlaybackTestClock()
        let blueRecognizer = BoundaryRecognizerSpy()
        let bluePlayback = ViewModelPlaybackSpy()
        let blueWord = VocabularyWord(sourceID: "blue", writtenForm: "青い", reading: "あおい", englishMeaning: "blue")
        let (blueEngine, blueViewModel) = makeRound(
            word: blueWord, recognizer: blueRecognizer, playback: bluePlayback, clock: blueClock
        )
        blueViewModel.start()
        let blueToken = blueEngine.currentAttemptToken
        blueRecognizer.emitSpeechFinished(token: blueToken, time: 2)
        blueRecognizer.emitTranscript(token: blueToken, value: "青い あおい", time: 2.1, isFinal: true)
        await Task.yield()
        #expect(blueEngine.state.feedback == .correct)
        #expect(bluePlayback.texts == ["あおい"])

        let unresolvedClock = ViewModelPlaybackTestClock()
        let unresolvedRecognizer = BoundaryRecognizerSpy()
        let unresolvedPlayback = ViewModelPlaybackSpy()
        let tomorrow = VocabularyWord(sourceID: "tomorrow", writtenForm: "明日", reading: "あす、あした", englishMeaning: "tomorrow")
        let (unresolvedEngine, unresolvedViewModel) = makeRound(
            word: tomorrow, recognizer: unresolvedRecognizer, playback: unresolvedPlayback, clock: unresolvedClock
        )
        unresolvedViewModel.start()
        let unresolvedToken = unresolvedEngine.currentAttemptToken
        unresolvedRecognizer.emitSpeechFinished(token: unresolvedToken, time: 2)
        unresolvedRecognizer.emitTranscript(token: unresolvedToken, value: "明日", time: 2.1, isFinal: true)
        await Task.yield()
        #expect(unresolvedEngine.state.phase == .listening)
        #expect(unresolvedEngine.attempts.isEmpty)
        #expect(unresolvedPlayback.texts.isEmpty)
    }

    @Test @MainActor
    func productionCoordinatorScoresAchiraWhenSilenceCompletesCandidateBeforeTimeout() async {
        let clock = ViewModelPlaybackTestClock()
        let recognizer = BoundaryRecognizerSpy()
        let playback = ViewModelPlaybackSpy()
        let word = VocabularyWord(sourceID: "achira", writtenForm: "あちら", reading: "あちら", englishMeaning: "this way")
        let engine = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n5, tier: 1, configuredTarget: 1, words: [word]),
            clock: clock,
            pronunciation: { _, reading, completion in
                playback.texts.append(reading)
                playback.completions.append(completion)
            }
        )
        let viewModel = PracticeViewModel(engine: engine, recognizer: recognizer)

        viewModel.start()
        let token = engine.currentAttemptToken
        recognizer.emitTranscript(token: token, value: "あちら", time: 2, isFinal: false)
        await Task.yield()

        var endDetector = SpeechEndDetector()
        endDetector.observeInput(level: 0.5, at: 2)
        endDetector.observeCandidate(at: 2)
        #expect(!endDetector.isReadyToComplete(at: 2.4))
        #expect(endDetector.isReadyToComplete(at: 2.46))
        endDetector.markCompleted()

        // This is the same completion ordering used by the production adapter:
        // reserve the attempt first, then deliver the completed candidate.
        recognizer.emitSpeechFinished(token: token, time: 2)
        recognizer.emitTranscript(token: token, value: "あちら", time: 2.46, isFinal: true)
        await Task.yield()

        #expect(engine.state.feedback == .correct)
        #expect(engine.attempts.count == 1)
        #expect(engine.attempts.first?.result == .correct)
        #expect(playback.texts == ["あちら"])

        clock.now = 8
        viewModel.tickForTesting()
        #expect(engine.attempts.count == 1)
        #expect(engine.state.feedback == .correct)
    }

    @Test @MainActor
    func debugSpeechDiagnosticPreservesTranscriptThroughTimeoutFeedback() async {
        let clock = ViewModelPlaybackTestClock()
        let recognizer = BoundaryRecognizerSpy()
        let word = VocabularyWord(sourceID: "tomorrow", writtenForm: "明日", reading: "あす、あした", englishMeaning: "tomorrow")
        let engine = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: 1, words: [word]),
            clock: clock,
            playback: { _, completion in completion() }
        )
        let viewModel = PracticeViewModel(engine: engine, recognizer: recognizer)

        viewModel.start()
        let token = engine.currentAttemptToken
        recognizer.emitTranscript(token: token, value: "明日", time: 1, isFinal: false)
        await Task.yield()
        #if DEBUG
        #expect(viewModel.speechDiagnostic.heard == "明日 (partial)")
        #expect(viewModel.speechDiagnostic.expected == nil)
        #endif

        clock.now = 8
        viewModel.tickForTesting()
        #if DEBUG
        #expect(viewModel.speechDiagnostic.heard == "明日 (partial)")
        #expect(viewModel.speechDiagnostic.evaluated == "Reading unresolved")
        #expect(viewModel.speechDiagnostic.expected == "あす / あした")
        #expect(viewModel.speechDiagnostic.decision == "Timed out")
        #endif
    }

    @Test @MainActor
    func staleTranscriptCannotOverwriteTheNextCardsHeardDiagnostic() async {
        let clock = ViewModelPlaybackTestClock()
        let recognizer = BoundaryRecognizerSpy()
        var playbackCompletions: [() -> Void] = []
        let words = [
            VocabularyWord(sourceID: "first", writtenForm: "秋", reading: "あき", englishMeaning: "autumn"),
            VocabularyWord(sourceID: "second", writtenForm: "青い", reading: "あおい", englishMeaning: "blue")
        ]
        let engine = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n5, tier: 1, configuredTarget: 2, words: words),
            clock: clock,
            pronunciation: { _, _, completion in playbackCompletions.append(completion) }
        )
        let viewModel = PracticeViewModel(engine: engine, recognizer: recognizer)

        viewModel.start()
        let firstToken = engine.currentAttemptToken
        recognizer.emitSpeechFinished(token: firstToken, time: 1)
        recognizer.emitTranscript(token: firstToken, value: "あき", time: 1.1, isFinal: true)
        await Task.yield()
        #expect(engine.state.feedback == .correct)

        playbackCompletions.removeFirst()()
        clock.now = 1.1
        viewModel.tickForTesting()
        #expect(engine.state.word?.sourceID == "second")
        #expect(viewModel.speechDiagnostic.heard == "Waiting for transcript…")

        recognizer.emitDelayedTranscript(value: "うう", time: 1.2, isFinal: true)
        await Task.yield()
        #expect(viewModel.speechDiagnostic.heard == "Waiting for transcript…")
    }

    @Test
    func suffixReadingUsesSpokenTextWithoutPlaceholder() {
        let clock = ViewModelPlaybackTestClock()
        var spokenReadings: [String] = []
        let word = VocabularyWord(sourceID: "ward", writtenForm: "～区", reading: "～く", englishMeaning: "district")
        let engine = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n4, tier: 1, configuredTarget: 1, words: [word]),
            clock: clock,
            pronunciation: { _, reading, completion in
                spokenReadings.append(reading)
                completion()
            }
        )

        engine.start()
        engine.speechFinished(at: 1)
        engine.transcript("ク", at: 1.1, isFinal: true)

        #expect(engine.state.feedback == .correct)
        #expect(spokenReadings == ["く"])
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

    @Test func invalidInputFormatsAreRejectedBeforeAudioTapInstallation() {
        #expect(!AudioInputFormatValidity.isValid(sampleRate: 0, channelCount: 1))
        #expect(!AudioInputFormatValidity.isValid(sampleRate: 44_100, channelCount: 0))
        #expect(!AudioInputFormatValidity.isValid(sampleRate: 0, channelCount: 0))
        #expect(AudioInputFormatValidity.isValid(sampleRate: 44_100, channelCount: 1))
    }

    @Test func repeatedCaptureTeardownInvalidatesEveryOlderGeneration() {
        let generations = SpeechCaptureGenerationGate()
        let first = generations.begin()
        generations.invalidate()
        generations.invalidate()
        let second = generations.begin()

        #expect(!generations.accepts(first))
        #expect(!generations.accepts(second - 1))
        #expect(generations.accepts(second))
    }

    @Test
    func delayedTeardownFromCaptureACannotReleaseCaptureB() {
        let coordinator = PracticeAudioSessionCoordinator.shared
        let owner = UUID()

        coordinator.sync {
            let firstToken = UUID()
            let secondToken = UUID()
            coordinator.claimCapture(for: owner, token: firstToken)
            coordinator.claimCapture(for: owner, token: secondToken)
            coordinator.releaseCapture(for: owner, token: firstToken)
            #expect(coordinator.ownsCapture(owner, token: secondToken))
            coordinator.releaseCapture(for: owner, token: secondToken)
        }
    }

    @Test @MainActor
    func nextCaptureStartsOnlyAfterPreviousTeardownCompletes() async {
        let recognizer = ViewModelRecognizerSpy()
        recognizer.deferStop = true
        let word = VocabularyWord(sourceID: "A", writtenForm: "現像", reading: "げんぞう", englishMeaning: "developing")
        let firstEngine = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n5, tier: 1, configuredTarget: 1, words: [word]),
            clock: ViewModelPlaybackTestClock(),
            playback: { _, _ in }
        )
        let firstViewModel = PracticeViewModel(engine: firstEngine, recognizer: recognizer)
        firstViewModel.start()

        var secondStarted = false
        var secondViewModel: PracticeViewModel?
        firstViewModel.endCapture {
            let secondEngine = PracticeRoundEngine(
                prepared: PreparedRound(deck: .n5, tier: 1, configuredTarget: 1, words: [word]),
                clock: ViewModelPlaybackTestClock(),
                playback: { _, _ in }
            )
            let next = PracticeViewModel(engine: secondEngine, recognizer: recognizer)
            secondViewModel = next
            next.start()
            secondStarted = true
        }

        #expect(!secondStarted)
        recognizer.finishDeferredStop()
        for _ in 0..<3 { await Task.yield() }
        #expect(secondStarted)
        #expect(recognizer.startCount == 2)
        #expect(secondViewModel != nil)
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
    func firstMissWaitsForNextAfterPlaybackCompletion() {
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
        viewModel.tickForTesting()
        guard case .loaded(let stillReviewing) = viewModel.state else {
            Issue.record("Expected the miss review to remain visible")
            return
        }
        #expect(stillReviewing.word?.sourceID == "A")
        viewModel.nextFeedback()

        guard case .loaded(let next) = viewModel.state else {
            Issue.record("Expected the next prompt after playback completion")
            return
        }
        #expect(next.word?.sourceID == "B")
        #expect(next.phase == .listening)
        #expect(next.progress == 0)
    }

    @Test @MainActor
    func finalRedNextIgnoresCancelledPlaybackCallbackAndReplayDoesNotChangeScore() {
        let clock = ViewModelPlaybackTestClock()
        let playback = ViewModelPlaybackSpy()
        let engine = PracticeRoundEngine(
            prepared: PreparedRound(
                deck: .n1,
                tier: 1,
                configuredTarget: 1,
                words: [VocabularyWord(sourceID: "A", writtenForm: "語", reading: "ご", englishMeaning: "word")]
            ),
            clock: clock,
            playback: playback.request
        )
        let recognizer = ViewModelRecognizerSpy()
        recognizer.latestCompletedRecording = Data()
        let viewModel = PracticeViewModel(engine: engine, recognizer: recognizer)
        viewModel.start()

        clock.now = 8
        viewModel.tickForTesting()
        let attemptsAfterFirstMiss = engine.attempts.count
        #expect(viewModel.feedbackReplayLabel == "Replay slowly")
        viewModel.replayFeedback()
        #expect(viewModel.feedbackReplayLabel == "Replay at normal speed")
        viewModel.replayFeedback()
        #expect(viewModel.feedbackReplayLabel == "Replay slowly")
        viewModel.hearAttempt()
        #expect(engine.attempts.count == attemptsAfterFirstMiss)
        viewModel.nextFeedback()

        clock.now = 16
        viewModel.tickForTesting()
        #expect(engine.state.feedback == .secondMiss)
        let cancelledCompletion = playback.completions.last
        viewModel.nextFeedback()
        cancelledCompletion?()
        viewModel.nextFeedback()

        #expect(engine.state.phase == .finished)
        #expect(engine.state.result?.numberOfRightAnswers == 0)
        #expect(engine.attempts.count == 2)
    }

    @Test @MainActor
    func timeoutKeepsLatestFujieRecordingForMissReviewAndDoesNotReuseItOnSilentNextCard() {
        let clock = ViewModelPlaybackTestClock()
        let playback = ViewModelPlaybackSpy()
        let engine = PracticeRoundEngine(
            prepared: PreparedRound(
                deck: .n4,
                tier: 4,
                configuredTarget: 2,
                words: [
                    VocabularyWord(sourceID: "A", writtenForm: "開く", reading: "あく", englishMeaning: "to open"),
                    VocabularyWord(sourceID: "B", writtenForm: "開ける", reading: "あける", englishMeaning: "to open (something)")
                ]
            ),
            clock: clock,
            playback: playback.request
        )
        let recognizer = ViewModelRecognizerSpy()
        let firstClip = Data([0x01, 0x02])
        recognizer.latestCompletedRecording = firstClip
        let viewModel = PracticeViewModel(engine: engine, recognizer: recognizer)

        viewModel.start()
        clock.now = 8
        viewModel.tickForTesting()

        #expect(viewModel.feedbackRecording == firstClip)
        viewModel.nextFeedback()
        #expect(recognizer.latestCompletedRecording == nil)

        clock.now = 16
        viewModel.tickForTesting()

        #expect(viewModel.feedbackRecording == nil)
        #expect(viewModel.feedbackRecording != firstClip)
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
        clock.now = 10
        viewModel.tickForTesting()

        guard case .loaded(let recovered) = viewModel.state else {
            Issue.record("Expected bounded playback recovery")
            return
        }
        #expect(recovered.word?.sourceID == "A")
        #expect(recovered.phase == .feedback)
        #expect(recovered.progress == 0)

        viewModel.nextFeedback()
        playback.completions[0]()
        #expect(engine.state.word?.sourceID == "B")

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

        viewModel.nextFeedback()
        #expect(engine.state.word?.sourceID == "B")
        #expect(engine.state.phase == .listening)
        #expect(engine.state.cardRemaining == 8)
        #expect(engine.currentAttemptToken != aToken)
        #expect(recognizer.startCount == 2)

        clock.now = 17
        viewModel.tickForTesting()
        #expect(playback.texts == ["げんぞう", "ことばB"])
        #expect(engine.state.feedback == .firstMiss)
        #expect(engine.state.word?.sourceID == "B")
        #expect(engine.state.progress == 0)

        viewModel.nextFeedback()
        #expect(engine.state.word?.sourceID == "C")
        #expect(engine.state.phase == .listening)
        #expect(engine.state.cardRemaining == 8)
        #expect(engine.state.progress == 0)

        clock.now = 26
        viewModel.tickForTesting()
        #expect(playback.texts.count == 3)
        #expect(engine.state.feedback == .firstMiss)
        #expect(engine.state.word?.sourceID == "C")
        #expect(engine.state.progress == 0)

        viewModel.nextFeedback()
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
        clock.now = 10
        viewModel.tickForTesting()

        #expect(engine.state.word?.sourceID == "A")
        #expect(engine.state.phase == .feedback)
        #expect(engine.state.cardRemaining == 0)
        #expect(engine.state.progress == 0)

        viewModel.nextFeedback()
        playback.completions[0]()
        #expect(engine.state.word?.sourceID == "B")
        #expect(engine.state.phase == .listening)
        #expect(engine.state.cardRemaining == 8)

        clock.now = 19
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
        viewModel.nextFeedback()
        scheduler.fire()
        #expect(engine.state.word?.sourceID == "B")
        #expect(engine.state.phase == .listening)

        clock.now = 10
        scheduler.fire()
        guard case .loaded(let bListening) = viewModel.state else {
            Issue.record("Expected B to be published as listening")
            return
        }
        #expect(bListening.word?.sourceID == "B")
        #expect(bListening.cardRemaining == 6)
        #expect(bListening.roundRemaining == 110)

        clock.now = 17
        scheduler.fire()
        #expect(engine.state.word?.sourceID == "B")
        #expect(engine.state.feedback == .firstMiss)
        #expect(engine.state.progress == 0)
        #expect(playback.texts == ["ふむ", "ことばB"])
        viewModel.nextFeedback()
        scheduler.fire()
        #expect(engine.state.word?.sourceID == "C")
        #expect(engine.state.phase == .listening)
        #expect(engine.state.cardRemaining == 8)

        clock.now = 19
        scheduler.fire()
        #expect(engine.state.cardRemaining == 6)
        #expect(engine.state.word?.sourceID == "C")
    }

    @Test @MainActor
    func everyFeedbackColorPronouncesOnceAndHoldsBeforeAdvancing() {
        let clock = ViewModelPlaybackTestClock()
        let playback = ViewModelPlaybackSpy()
        let words = [
            VocabularyWord(sourceID: "A", writtenForm: "現像", reading: "げんぞう", englishMeaning: "developing"),
            VocabularyWord(sourceID: "B", writtenForm: "言葉B", reading: "ことばB", englishMeaning: "word B"),
            VocabularyWord(sourceID: "C", writtenForm: "言葉C", reading: "ことばC", englishMeaning: "word C")
        ]
        let engine = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: 3, words: words),
            clock: clock,
            playback: playback.request
        )
        let viewModel = PracticeViewModel(engine: engine)

        viewModel.start()
        clock.now = 1
        engine.speechFinished(at: 1)
        engine.transcript("げんぞう", at: 1.1)
        #expect(engine.state.feedback == .correct)
        playback.completions[0]()
        clock.now = 1.9
        viewModel.tickForTesting()
        #expect(engine.state.word?.sourceID == "A")
        clock.now = 2
        viewModel.tickForTesting()
        #expect(engine.state.word?.sourceID == "B")

        clock.now = 10
        viewModel.tickForTesting()
        #expect(engine.state.feedback == .firstMiss)
        viewModel.nextFeedback()
        #expect(engine.state.word?.sourceID == "C")

        clock.now = 19
        viewModel.tickForTesting()
        #expect(engine.state.feedback == .firstMiss)
        viewModel.nextFeedback()
        #expect(engine.state.word?.sourceID == "B")

        clock.now = 28
        viewModel.tickForTesting()
        #expect(engine.state.feedback == .secondMiss)
        #expect(playback.texts == ["げんぞう", "ことばB", "ことばC", "ことばB"])
        viewModel.nextFeedback()
        #expect(engine.state.word?.sourceID == "C")
        #expect(engine.state.phase == .listening)
        clock.now = 37
        viewModel.tickForTesting()
        viewModel.nextFeedback()
        #expect(engine.state.phase == .finished)
    }

    @Test @MainActor
    func eightFirstTrySuccessesAndFourSuccessfulRetriesPassWithTwelveRightAnswers() {
        let clock = ViewModelPlaybackTestClock()
        let playback = ViewModelPlaybackSpy()
        let words = (0..<12).map {
            VocabularyWord(sourceID: "word-\($0)", writtenForm: "語\($0)", reading: "ご\($0)", englishMeaning: "word \($0)")
        }
        let engine = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: 12, words: words),
            clock: clock,
            playback: playback.request
        )
        let viewModel = PracticeViewModel(engine: engine)

        viewModel.start()
        for index in 0..<8 {
            clock.now += 1
            engine.speechFinished(at: clock.now)
            engine.transcript("ご\(index)", at: clock.now)
            finishFeedback(clock: clock, playback: playback, viewModel: viewModel)
        }
        for _ in 0..<4 {
            clock.now += 8
            viewModel.tickForTesting()
            finishFeedback(clock: clock, playback: playback, viewModel: viewModel)
        }
        for index in 8..<12 {
            clock.now += 1
            engine.speechFinished(at: clock.now)
            engine.transcript("ご\(index)", at: clock.now)
            finishFeedback(clock: clock, playback: playback, viewModel: viewModel)
        }

        guard let result = engine.state.result else {
            Issue.record("Expected the completed retry round to have a result")
            return
        }
        #expect(result.totalCards == 12)
        #expect(result.numberOfRightAnswers == 12)
        #expect(result.outcome == .passed)
        #expect(engine.progression.currentTier == 2)
    }

    @Test @MainActor
    func eightSuccessesAndFourSecondMissesShowEightRightAnswersAndKeepTier() {
        let clock = ViewModelPlaybackTestClock()
        let playback = ViewModelPlaybackSpy()
        let words = (0..<12).map {
            VocabularyWord(sourceID: "word-\($0)", writtenForm: "語\($0)", reading: "ご\($0)", englishMeaning: "word \($0)")
        }
        let engine = PracticeRoundEngine(
            prepared: PreparedRound(deck: .n1, tier: 1, configuredTarget: 12, words: words),
            clock: clock,
            playback: playback.request
        )
        let viewModel = PracticeViewModel(engine: engine)

        viewModel.start()
        for index in 0..<8 {
            clock.now += 1
            engine.speechFinished(at: clock.now)
            engine.transcript("ご\(index)", at: clock.now)
            finishFeedback(clock: clock, playback: playback, viewModel: viewModel)
        }
        for _ in 0..<4 {
            clock.now += 8
            viewModel.tickForTesting()
            finishFeedback(clock: clock, playback: playback, viewModel: viewModel)
        }
        for _ in 0..<4 {
            clock.now += 8
            viewModel.tickForTesting()
            finishFeedback(clock: clock, playback: playback, viewModel: viewModel)
        }

        guard let result = engine.state.result else {
            Issue.record("Expected the completed retry round to have a result")
            return
        }
        #expect(result.totalCards == 12)
        #expect(result.numberOfRightAnswers == 8)
        #expect(result.settledCards == 12)
        #expect(result.outcome == .completedNotPassed)
        #expect(engine.progression.currentTier == 1)
    }

    @MainActor
    private func finishFeedback(
        clock: ViewModelPlaybackTestClock,
        playback: ViewModelPlaybackSpy,
        viewModel: PracticeViewModel
    ) {
        guard let completion = playback.completions.last else {
            Issue.record("Expected one pronunciation request for the scored attempt")
            return
        }
        completion()
        if case .loaded(let presentation) = viewModel.state,
           presentation.feedback == .firstMiss || presentation.feedback == .secondMiss {
            viewModel.nextFeedback()
        } else {
            clock.now += 1
            viewModel.tickForTesting()
        }
    }

    private final class ViewModelRecognizerSpy: JapaneseSpeechRecognizer {
        var isReady = true
        var latestCompletedRecording: Data?
        var startCount = 0
        var stopCount = 0
        var deferStop = false
        private var deferredStop: (() -> Void)?

        func clearLatestCompletedRecording() {
            latestCompletedRecording = nil
        }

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

        func stop(token: UUID?, completion: @escaping () -> Void) {
            stopCount += 1
            if deferStop {
                deferredStop = completion
            } else {
                completion()
            }
        }

        func finishDeferredStop() {
            let completion = deferredStop
            deferredStop = nil
            completion?()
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

private final class BoundaryRecognizerSpy: JapaneseSpeechRecognizer {
    var isReady = true
    private var finishedHandler: ((UUID, TimeInterval) -> Void)?
    private var transcriptHandler: ((UUID, String, TimeInterval, Bool) -> Void)?
    private var stoppedTranscriptHandler: ((UUID, String, TimeInterval, Bool) -> Void)?
    private var interruptionHandler: ((SpeechCaptureFailure) -> Void)?

    func requestReadiness(_ completion: @escaping (Bool) -> Void) { completion(true) }

    func start(
        token: UUID,
        finished: @escaping (UUID, TimeInterval) -> Void,
        transcript: @escaping (UUID, String, TimeInterval, Bool) -> Void,
        interruption: @escaping (SpeechCaptureFailure) -> Void,
        inputLevel: @escaping (Float) -> Void
    ) {
        finishedHandler = finished
        transcriptHandler = transcript
        interruptionHandler = interruption
    }

    func stop(token: UUID?, completion: @escaping () -> Void) {
        stoppedTranscriptHandler = transcriptHandler
        transcriptHandler = nil
        interruptionHandler = nil
        completion()
    }

    func emitTranscript(token: UUID, value: String, time: TimeInterval, isFinal: Bool) {
        transcriptHandler?(token, value, time, isFinal)
    }

    func emitSpeechFinished(token: UUID, time: TimeInterval) {
        finishedHandler?(token, time)
    }

    func emitDelayedTranscript(value: String, time: TimeInterval, isFinal: Bool) {
        stoppedTranscriptHandler?(UUID(), value, time, isFinal)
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

private extension Data {
    mutating func appendLittleEndianForTest<T: FixedWidthInteger>(_ value: T) {
        var value = value.littleEndian
        Swift.withUnsafeBytes(of: &value) { append(contentsOf: $0) }
    }
}
