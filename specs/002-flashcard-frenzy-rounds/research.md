# Research: Flashcard Frenzy Practice Rounds

## Decisions

### Speech and pronunciation

Use `SFSpeechRecognizer(locale: Locale(identifier: "ja-JP"))` with an injectable adapter,
`SFSpeechAudioBufferRecognitionRequest`, authorization, `isAvailable`, and
`supportsOnDeviceRecognition`. Prefer `requiresOnDeviceRecognition = true` when supported.
Use `AVSpeechSynthesizer` and a `ja-JP` voice for feedback pronunciation; use `AVAudioSession`
for record/playback and explicit deactivation.

V1 unavailable-on-device policy: explain that Japanese on-device recognition is unavailable and
offer Retry or Exit. Do not silently fall back to network recognition and do not score an
attempt. This policy is consistent across plan, contracts, and quickstart.

### Timing policy

`PracticeConfiguration` contains 13 tier targets, `cardResponseTimeout = 8s`, and
`roundDuration = 120s`. An injected monotonic clock is the authority; display timers are
projections of engine state.

| Phase | Round clock | Card clock | Recognition/playback |
|---|---|---|---|
| Prepared | idle | idle | inactive; first English card visible |
| Listening | runs | runs | capture active; healthy silence consumes 8s |
| Awaiting transcript | runs | remains reserved against its remaining deadline | capture ended; one final result may settle |
| Feedback/playback | runs | stopped for settled card | recognition suspended; playback owns audio |
| Interruption | paused | paused | preserve token/state; resume both remaining times |
| Report pause | paused | paused | capture and playback stopped; resume same card |
| Finished/stopped | stopped | stopped | all resources released |

Feedback has a fixed 1.0-second hold for green/yellow/red visual feedback after pronunciation
finishes. Pronunciation duration may extend the visible feedback, but playback completion starts
the hold rather than advancing immediately. A separate 2.0-second playback-recovery bound handles
a synthesizer that never starts or never reports completion; recovery starts the same hold.
Feedback and its one-second hold do not consume card time or create a new deadline; the round clock remains active
unless the entire feature is paused.
The same active-time accumulator is used by the engine and the result’s “Elapsed Time” value.

### Speech-finished and late transcription

The speech adapter emits `speechFinished(at:)` when the audio-level end-of-speech detector or
recognizer final-segment boundary identifies that the learner stopped speaking. The adapter
must include the current card/attempt token and monotonic timestamp. The engine accepts the
answer if that timestamp is before both the card and round deadlines, even if the final
transcript arrives later.

After speech finishes, the engine enters `awaitingTranscript`, reserves the token, and allows
one final transcript for up to 2.0 seconds from speech finish. At the round deadline, elapsed
time is frozen at exactly 120 seconds and the round closes to new answers, but the reserved
token may settle once during its remaining grace period. The result finalizes when that
transcript arrives or when grace expires. No subsequent card starts while the token is reserved.

If speech finishes just before the round deadline, its pre-deadline timestamp remains eligible.
For example, speech at 119.8s and a correct final transcript at 120.4s earns the answer and can
pass; the result still reports Elapsed Time as 2:00. A grace expiry on the same timeline closes
the reserved attempt according to the healthy-recognition no-final-result policy, then
finalizes. A recognizer interruption/service failure before settlement pauses and preserves the
token rather than converting it to healthy silence; failure does not extend the frozen round
deadline. Duplicate final results and stale tokens are ignored.

### Matching and privacy

Normalize Unicode NFC and whitespace, then compare candidates with written form and optional
whole-word reading through a domain `AnswerMatcher`. Equivalent written representations must be
provided by that matcher. For nil reading, use written form once for display and speech. Never
log or persist audio, transcript text, or recognized strings.

### History, correction, and progression

Every scored record identifies `first` versus `retry`, `correct` versus `missed`, and the miss
reason (`wrongAnswer`, `healthyTimeout`, `unrecognizedAfterGrace`). Interruption, Report pause,
stop, and round deadline do not manufacture a scored attempt for an unanswered card. Selected
words with no scored attempt are explicitly `unattempted` (or derived from selected IDs minus
scored-attempt IDs); they have no miss reason and do not contribute to studied-word or difficulty
statistics. A first miss with a pending retry remains distinct from unattempted.

One recorded first/retry attempt in any deck is sufficient practice activity for Spec 003,
including an early-stopped round; preparation, Report viewing, and an unstarted session are not.
Successful retries count for session passing but not cumulative mastery.

“I said this” is an idempotent correction keyed by attempt ID and correction version. It
recomputes the affected word outcome, pending retry, combo, settled progress, right-answer
count, and pass/perfect result once, then persists the corrected snapshot.

Session finalization is idempotent on session ID. Persist attempts, session result, and tier
progress through one repository operation/transaction where possible. If saving fails, retain
the in-memory result, show a user-safe retry/exit message, and do not advance tier. Retrying the
same finalization uses the same IDs and cannot duplicate attempts or progression.

## Alternatives considered

- Async/await-only repositories conflict with the constitution’s publisher contracts.
- SwiftData for vocabulary conflicts with Spec 001’s JSON ownership.
- Treating recognition failure as silence violates the no-miss interruption rule.
- Finalizing immediately on a late-result boundary risks scoring a stale transcript on the next
  card; the reserved token and grace period prevent that race.

## Product tuning after device testing

The 2-second transcript grace, 1-second visual feedback default, matching breadth, and
on-device recognizer availability message are explicit v1 policies but should be measured on a
physical iPhone with familiar N1 words.
