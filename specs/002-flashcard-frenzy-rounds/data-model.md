# Data Model: Flashcard Frenzy Practice Rounds

## Domain entities

### PracticeConfiguration

- `tierTargets`: 13 independent values, initially `[10,12,14,16,18,20,22,24,26,28,30,32,34]`.
- `cardResponseTimeout`: 8 seconds for first attempts and retries.
- `roundDuration`: 120 seconds at every tier.
- `transcriptGracePeriod`: 2 seconds from speech-finished; at 120 seconds elapsed time freezes,
  new answers close, and a reserved token may settle once during its remaining grace.
- `feedbackDuration`: 1 second default hold after pronunciation completion or bounded recovery;
  pronunciation may extend the visible feedback without consuming card time.
- `playbackRecoveryTimeout`: 2 seconds default upper bound for a playback request that never
  starts or never reports completion; a real completion advances earlier, and late callbacks are
  ignored.

### PreparedRound

`sessionID`, deck, tier, configured target, actual target, selected distinct words, and history
snapshot. Selection contains each source word once initially, favors difficult/unseen words,
and records actual target when the deck is shorter than the configured target.

### RoundState

Stores phase, current card token, attempt kind, initial index, ordered retry queue, settled word
IDs, progress settled/actual target, distinct right-word IDs, current/max combo, remaining round
and card times, and a recognition generation. Phases are prepared, listening, awaitingTranscript,
feedback, interrupted, reportPaused, finished, and stopped.

### CardAttempt

- identity: session ID, deck, stable source word ID, ordinal, `first` or `retry`
- timing: started, speechFinished, transcriptReceived, resolved timestamps on the monotonic
  clock plus persisted wall-clock timestamps for history
- result: correct or missed
- miss reason for scored misses only: wrongAnswer, healthyTimeout, or unrecognizedAfterGrace
- correction ID/version and original/corrected result

Interruption, pause, stop, and deadline are lifecycle events, not scored misses. A first miss
can remain pending if its retry never begins.

### WordOutcome

Exactly one per selected word: unattempted, correctFirstTry, firstMissPendingRetry,
recoveredOnRetry, needsMorePractice, or inProgress (first miss whose retry was never attempted).
`unattempted` is selected-ID minus scored-attempt-ID and has no miss reason. `settled` is true
for correctFirstTry, recoveredOnRetry, and needsMorePractice; a pending first miss and an
unattempted word are both unsettled but are not interchangeable.

### SessionResult

Stores `totalCards` (actual distinct selection), `numberOfRightAnswers` (distinct words correct
first try or on retry), `settledCards`, `elapsedActiveDuration`, Max Combo, and outcome:
passed, perfect, completedNotPassed, timedOut, or stoppedEarly. Passed means all selected words
were correct within the active round deadline. Perfect additionally requires all first attempts
correct.

## SwiftData records in JLPTData

### PracticeSessionRecord

Stable session ID, deck, tier, configuration snapshot, selected source IDs, timestamps, active
duration, result metrics/outcome, Max Combo, finalization status/version, and relationships to
attempts and corrections.

### PracticeAttemptRecord

Session/deck/source-word identity, ordinal, first/retry kind, scored result, miss reason, timing,
settled/right flags, and correction linkage. No audio or transcript text.

### RecognitionCorrectionRecord

Attempt ID, correction version, original/corrected result and miss reason, correction timestamp,
and the derived snapshot version used to update combo, queue, progress, and result.

### DeckPracticeProgressRecord

One row per JLPT deck: current tier, passed tiers, best Max Combo, and the session ID of the
last successful finalization as the logical promotion idempotency key. A failed save never
advances this record. The persisted session record remains the source of the previous result
when the learner later reopens the deck.

## State and persistence invariants

- A selected word is initially presented once and queued for at most one retry.
- Progress is settled distinct words over actual target. In a 12-word round, 11 first successes
  plus one pending retry displays 11/12; a successful retry displays 12/12 and passes; a failed
  retry displays 12/12, finishes without passing, and flags the word for practice.
- Prompt presentations, settled words, and right answers are never substituted for one another.
- `rightAnswers <= actualTarget`, `settledCards <= actualTarget`, and Max Combo is monotonic.
- Stopping/deadline/interruption never creates a scored attempt for an unanswered card. A
  selected 12-word round stopped after three correct answers therefore stores 12 selected,
  3 settled, 3 right answers, 3 scored attempts, and 9 unattempted words. Those nine contribute
  nothing to studied-word or difficulty statistics.
- Miss reasons are reserved for actual scored misses: wrongAnswer, healthyTimeout, or
  unrecognizedAfterGrace. Unattempted and interrupted lifecycle states have no miss reason.
- When speech finishes before both deadlines, its token is reserved for up to two seconds from
  speech finish. At 120 seconds, elapsed time freezes at 2:00 and new answers close; the token
  can settle once before grace expires, after which finalization occurs.
- Finalization and correction are idempotent by stable IDs/version.
- Spec 003 can derive practiced-day activity from any recorded scored first/retry attempt,
  including an early-stopped session; it must ignore preparation and unstarted cards.
