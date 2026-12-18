# Research: Flashcard Frenzy Practice Rounds

## Decisions

### Speech and pronunciation

The DEBUG prototype uses Fujie Lab's `Speech2TextCascadeOffline` through a small Mac LAN
service. The service loads the exact gated model
`fujielab/icefall_asr_csj_cejc_reazon_large_phn_writ_comp_ev_cascade_zipformer_offline_writaux_proncond`
with the locally authenticated Hugging Face account, receives one completed WAV per attempt,
and returns `result.kana`. The phone keeps the card's expected readings and performs grading;
expected answers are never sent to the service. The local Fujie source ZIP and downloaded model
weights remain outside git, as do credentials.

The app selects this path in DEBUG with `FUJIE_ASR_RECOGNIZER=fujie` and
`FUJIE_ASR_URL`. It captures audio on the phone, detects the end of an utterance, and sends the
completed attempt to the Mac. Returned kana is normalized to hiragana before display and
matching. The existing Apple Speech adapter remains available as a fallback/default path, but it
does not guarantee independent kana output and is not the evidence source for the Fujie DEBUG
claims. Native iPhone model conversion is deferred until live accuracy and latency are measured.

Feedback continues to use the existing playback adapter and `AVAudioSession`. Fujie capture is
suspended during all playback; green feedback uses the existing hold, while yellow/red review
keeps capture suspended until learner-controlled Next.

### Timing policy

`PracticeConfiguration` contains 13 tier targets, `cardResponseTimeout = 8s`, and
`roundDuration = 120s`. An injected monotonic clock is the authority; display timers are
projections of engine state.

| Phase | Round clock | Card clock | Recognition/playback |
|---|---|---|---|
| Prepared | idle | idle | inactive; first English card visible |
| Listening | runs | runs | capture active; healthy silence consumes 8s |
| Awaiting transcript | runs | remains reserved against its remaining deadline | capture ended; one final result may settle |
| Green feedback | runs | stopped for settled card | recognition suspended; cue/pronunciation owns audio |
| Yellow/red review | paused | paused | capture suspended; automatic cue/readings and learner playback own audio |
| Interruption | paused | paused | preserve token/state; resume both remaining times |
| Report pause | paused | paused | capture and playback stopped; resume same card |
| Finished/stopped | stopped | stopped | all resources released |

Green feedback retains the fixed 1.0-second hold after cue/pronunciation finishes; a separate
2.0-second recovery bound handles a synthesizer that never starts or reports completion. Yellow
and red review has no automatic advance timer: both clocks remain paused and capture remains
suspended until Next or “I said this”. Finishing or cancelling miss-review audio leaves the card
visible. Next cancels current and queued audio and advances once.
The same active-time accumulator is used by the engine and the result’s “Elapsed Time” value.

### Speech-finished and late transcription

The speech adapter emits `speechFinished(at:)` when the audio-level end-of-speech detector or
recognizer final-segment boundary identifies that the learner stopped speaking. The adapter
must include the current card/attempt token and monotonic timestamp. The engine accepts the
answer if that timestamp is before both the card and round deadlines, even if the final
transcript arrives later.

After speech finishes, the engine enters `awaitingTranscript`, reserves the token, and allows
one final transcript for up to 2.0 seconds from speech finish. A complete finalized nonmatch is
not a miss: the reservation is released and the same card remains listening until its original
eight-second deadline. At the round deadline, elapsed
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

### Recognition findings

Occasional `うう` or unrelated Heard values are consistent with the recognizer producing a
best-effort result for a short, quiet, noisy, or trailing-silence segment; the current DEBUG
boundary has no confidence threshold that can prove such a result is meaningful. Early finalized
nonmatches remain listening until the original deadline. A delayed result from an old attempt was
also able to overwrite the diagnostic Heard field; the app now guards that field with the active
attempt token, so stale results cannot alter the next card.

### Matching findings

The matcher now splits accepted readings on Japanese comma, ASCII semicolon, and full-width
semicolon; removes explanatory parenthetical text for comparison; strips edge `～`/`〜`/`~`
placeholders; normalizes katakana to hiragana; and expands `ー` according to the preceding kana's
vowel row. For example, `すくう（みずを〜）` accepts `すくう`, `やはり; やっぱり` accepts
either reading, and `〜区` accepts `く` or `ク`. Small `っ`, voicing, and other meaningful
differences remain significant.

### Selection and feedback findings

History priority is preserved, but words are shuffled within the difficult, unseen, and fallback
selection buckets. This prevents kana-ordered decks from producing long runs beginning with あ
without changing retry priority or allowing duplicate initial source IDs. DEBUG feedback uses the
bundled RightAnswer/WrongYellow/WrongRed audio; correct feedback does not read the result, while
first and second misses read all listed readings after their audio cue. The display timer is
held during feedback and the synthesis rate is slower than the default.

### Verification record — 2026-12-12

- Automated: the affected Xcode build succeeded, all 27 available tests passed after the matcher
  and stale-diagnostic fixes, and the DEBUG app launched on the active physical iPhone target.
- Physical iPhone: the reported device checks covered normal Fujie answers, retry behavior,
  feedback audio, consecutive rounds, and representative parenthetical/multiple-reading cases.
  These observations support the prototype behavior but are not a formal latency or exhaustive
  acceptance matrix.
- Recorded files: the local recording harness exists and produces expected/actual/normalized/match
  rows, but a retained labeled-recording report is not present in the current evidence. Recorded
  file verification therefore remains open rather than being marked complete.
- Native on-device inference, formal speech-finish-to-feedback latency measurements, and exhaustive
  physical scenarios remain follow-up work.

### 2026-12-17 — Fujie miss-review clip retention

The affected path is `FujieJapaneseSpeechRecognizer.stop(token:)` during timeout settlement.
Before the fix, `cancelCapture` cancelled the trailing-silence work item and cleared `samples`
without first creating a WAV. The review state could therefore be visible while
`latestCompletedRecording` was still nil. The fix preserves a WAV from any captured speech before
cleanup, publishes it to the already-open miss review after the serialized stop completes, and
ignores a late Fujie recognition failure once the engine is in feedback. The view model clears the
recognizer’s retained clip at each new card token, preserving the latest completed utterance within
the card while preventing reuse on a silent card.

The regression test is
`timeoutKeepsLatestFujieRecordingForMissReviewAndDoesNotReuseItOnSilentNextCard`. The build passed
and the active Xcode test plan passed 29/29. The three physical-iPhone playback checks were not
completed because Xcode reported that the available device-interaction destination is unsupported.

### 2026-12-17 — Fujie Docker deployment

The exact model used was
`fujielab/icefall_asr_csj_cejc_reazon_large_phn_writ_comp_ev_cascade_zipformer_offline_writaux_proncond`,
snapshot `90674f6e6d626fc8bad8f26ad01ccf74118f0c6f`. The project-relative Fujie source is
`tools/fujie_prototype/fujielab-asr-main`. The native Mac environment that was actually used
was Python 3.12 under a temporary `/private/tmp/fujie-asr` path; that path is a legacy fallback,
not a Compose dependency. An earlier `/private/tmp/fujie-asr.bDLcho` path was stale.

Docker Desktop was started manually with `open -a Docker` and verified with `docker info`.
The tested host was Apple Silicon Docker Desktop LinuxKit, aarch64, 16 CPUs, and approximately
7.747 GiB available memory. The model cache was mounted as the persistent Hugging Face Hub
parent read-only, because snapshot links refer to the shared `blobs` directory. The first
attempt to install the full optional Fujie extras pulled an unnecessary `pyworld` build and
failed without a compiler; the image was then made reproducible with the direct runtime
dependencies required by this service.

I built the image, started it on host port 8766, stopped it, started it again, and sent the same
`AKI.wav` through both the native service on 8765 and the container. Both returned
`kana: "ウ アキ"` and normalized hiragana `うあき`. Measured warm HTTP/model times were about
0.124/0.102 seconds native and 0.606/0.582 seconds in Docker. These timings were run locally on
the Mac, not on a Linux PC or through the physical iPhone.

The user manually obtained the LAN address with `ipconfig getifaddr en0` and manually updated
the Xcode Run scheme with `FUJIE_ASR_RECOGNIZER=fujie` and
`FUJIE_ASR_URL=http://<MAC_LAN_IP>:8766/recognize`. The user subsequently verified the
Docker-backed physical-iPhone path after stopping the native Python service and checking Docker
Desktop activity. Each spoken attempt reached the Compose container; Docker Desktop showed the
`jlptflashcards` container CPU rising above 100% during recognition. This is consistent with
multi-core CPU accounting and confirms active container inference, but no formal iPhone latency
measurement was recorded. Linux-PC portability remains unverified. Detailed commands are centralized in
[`tools/fujie_prototype/README.md`](../../tools/fujie_prototype/README.md).

## Product tuning after device testing

The 2-second transcript grace, 1-second visual feedback default, matching breadth, and
on-device recognizer availability message are explicit v1 policies but should be measured on a
physical iPhone with familiar N1 words.
