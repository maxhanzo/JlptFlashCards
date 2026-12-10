# Round Engine Contract

The `JLPTDomain` engine is pure and imports no SwiftUI, SwiftData, Speech, AVFAudio, or DTOs.
It receives a prepared round, configuration, monotonic `PracticeClock`, deterministic selector,
`AnswerMatcher`, and adapter events. The app ViewModel projects engine state into ViewState.

## Events

- `start`: only after the first card is visible and readiness is true; starts round/card clocks.
- `speechFinished(token, at)`: marks a candidate attempt as awaiting a final transcript.
- `transcript(token, candidate, at, isFinal)`: evaluates only its token; only one final result
  can settle it.
- `cardTimeout(token)`: healthy silence; first attempt queues retry, retry settles needs-practice.
- `recognitionInterrupted` / `recognitionReady`: pause/resume both clocks with all state intact.
- `playbackFinished`, `pauseForReport`, `resumeFromReport`, `stop`, `roundTimeout`, and
  `correctRecognition(token, correctionVersion)`.

## Clock contract

Listening consumes both deadlines. Awaiting transcript keeps the current token reserved for up
to two seconds from speech finish. When the round reaches 120 seconds, elapsed time freezes at
2:00 and the round closes to new answers; the reserved token may settle once during its
remaining grace. Feedback/playback does not consume card time; the round remains active unless
explicitly paused. Interruption and Report pause freeze both remaining values. Stop, finish,
and timeout stop all clocks.

## Finalization contract

`finalize(sessionID, reason)` is idempotent. It runs after the reserved transcript settles or its
two-second grace expires, emits one result snapshot and one persistence event, and freezes
Elapsed Time at 2:00 when the round deadline caused finalization. The snapshot includes actual
target, settled count, distinct right answers, active duration, Max Combo, and
pass/perfect/timeout/early-stop outcome. Repeated finalization returns the existing snapshot and
never duplicates attempts or tier advancement.

## Invariants

1. Initial words occur once; retries preserve first-miss order.
2. First miss leaves progress unchanged; retry resolution advances it once.
3. Healthy silence is a timeout; recognizer interruption is not a miss.
4. Pre-deadline speech remains eligible for a late final transcript, but its token blocks the
   next card until finalization or grace expiry.
5. Duplicate/stale callbacks are ignored by token and generation.
6. Playback suspends recognition and is requested exactly once per miss feedback.
7. Stop/deadline do not invent a miss for an unanswered card.
8. Selected IDs without scored attempts are `unattempted`, have no miss reason, and do not count
   toward studied words or difficulty statistics; a pending first miss remains distinct.
