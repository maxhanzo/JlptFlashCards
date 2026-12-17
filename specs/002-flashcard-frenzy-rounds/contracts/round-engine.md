# Round Engine Contract

The `JLPTDomain` engine is pure and imports no SwiftUI, SwiftData, Speech, AVFAudio, or DTOs.
It receives a prepared round, configuration, monotonic `PracticeClock`, priority-aware randomized selector,
`AnswerMatcher`, and adapter events. The app ViewModel projects engine state into ViewState.

## Events

- `start`: only after the first card is visible and readiness is true; starts round/card clocks.
- `speechFinished(token, at)`: marks a candidate attempt as awaiting a final transcript.
- `transcript(token, candidate, at, isFinal)`: evaluates only its token. Partial candidates are
  provisional and never settle a card. A complete finalized nonmatch clears the reserved speech
  token and returns to the same listening window; only a complete match settles the attempt.
  Cumulative alternatives are evaluated as independent complete candidates, and only one final
  result can settle the attempt.
- `cardTimeout(token)`: healthy silence; first attempt queues retry, retry settles needs-practice.
- `recognitionInterrupted` / `recognitionReady`: pause/resume both clocks with all state intact.
- `playbackFinished`, `pauseForReport`, `resumeFromReport`, `stop`, `roundTimeout`, and
  `correctRecognition(token, correctionVersion)`.

The matcher also returns the normalized reading that matched a candidate. On a miss it returns
the first listed normalized reading as the pronunciation default. Playback receives that selected
reading, not merely the word object, and its completion is associated with the feedback card
token.

Green feedback uses the existing cue/pronunciation lifecycle: playback completion or bounded
recovery starts the one-second hold, then the engine advances once and invalidates the callback
token. Yellow/red feedback is a manual review state: the miss cue and automatic listed-reading
playback are distinct from learner-initiated Furigana Replay and “Hear my attempt” playback.
Miss review keeps both clocks paused and capture suspended until Next. Replay alternates slow and
normal reading playback; “Hear my attempt” plays the latest associated attempt recording at its
original speed. Finishing or cancelling miss-review audio leaves the card visible. Next cancels
current and queued audio, advances exactly once, and invalidates the review token; delayed or
duplicate callbacks cannot advance again. On the final card, Next opens the round result.

## Clock contract

Listening consumes both deadlines. Awaiting transcript keeps the current token reserved for up
to two seconds from speech finish. When the round reaches 120 seconds, elapsed time freezes at
2:00 and the round closes to new answers; the reserved token may settle once during its
remaining grace. Green feedback/playback and its one-second hold do not consume card time; the
round remains active unless explicitly paused. Yellow/red review also consumes no card time, but
pauses both clocks for the entire review, including silent decision time, until Next. Interruption
and Report pause freeze both remaining values. Stop, finish, and timeout stop all clocks.

## Finalization contract

`finalize(sessionID, reason)` is idempotent. It runs after the reserved transcript settles or its
two-second grace expires, emits one result snapshot and one persistence event, and freezes
Elapsed Time at 2:00 when the round deadline caused finalization. The snapshot includes actual
target, settled count, distinct right answers, active duration, Max Combo, and
pass/perfect/timeout/early-stop outcome plus the selected source IDs and first/retry outcomes.
The persistence boundary commits the session and applies promotion exactly once for the selected
deck before exposing result navigation. Repeated finalization returns the existing snapshot and
never duplicates attempts or tier advancement. A saved perfect or recovery pass exposes Next;
an incomplete or unsuccessful result exposes Retry; all results expose Close.

Next and Retry create a new session ID through the same preparation flow. Next advances the
selected deck's tier, capped at Tier 13; Retry retains the current tier. Missed source IDs are
preferred once, then the selector fills the configured target with fresh distinct IDs. A perfect
Next excludes the previous selection when the deck permits. The previous round releases capture,
playback, timers, and subscriptions before the new round acquires them; stale callbacks are
ignored by session and generation checks.

## Invariants

1. Initial words occur once; retries preserve first-miss order.
2. First miss leaves progress unchanged; retry resolution advances it once.
3. Healthy silence is a timeout; recognizer interruption is not a miss.
4. Pre-deadline speech remains eligible for a late final transcript, but its token blocks the
   next card until finalization or grace expiry.
5. Duplicate/stale callbacks are ignored by token and generation.
6. Playback suspends recognition. Green feedback requests its automatic pronunciation once and
   advances after its existing hold. Each miss requests its automatic cue and listed readings once
   on entry, then permits learner-initiated Replay and “Hear my attempt” playback without changing
   scoring. Miss review remains until Next; Next cancels audio and advances once, and late or
   duplicate callbacks cannot advance twice.
7. Stop/deadline do not invent a miss for an unanswered card.
8. Selected IDs without scored attempts are `unattempted`, have no miss reason, and do not count
   toward studied words or difficulty statistics; a pending first miss remains distinct.
