# Spec 002 Validation Guide

## Automated validation

1. Build the affected Xcode targets and JLPTCore package with `BuildProject`; preserve the
   existing iOS 27.0 target and run configured lint checks.
2. Domain tests use a controllable monotonic clock, deterministic selector, matcher, playback
   spy, and simulated speech adapter. Verify:
   - prepared first card is visible with microphone inactive and both clocks idle;
   - the first mic tap starts the round/card clocks; later cards auto-listen;
   - yellow first miss/healthy timeout pronounces once and queues one retry; red retry miss
     pronounces once and settles needs-practice;
   - 12-word case A: 11 first successes + successful retry gives 12/12, 12 right answers, pass;
   - 12-word case B: 11 first successes + failed retry gives 12/12, 11 right answers,
     completed-not-passed, and no tier advance;
   - on the last word, speech finishes at 119.8s and the correct final transcript arrives at
     120.4s: the learner passes, Elapsed Time is 2:00, and a duplicate callback has no effect;
   - on the same 119.8s timeline, no final transcript before two seconds from speech finish
     expires the reserved token and finalizes the round according to healthy no-final-result
     policy; no answer after the round deadline can start a new card;
   - duplicate final and stale-card callbacks do not settle twice or score the next card;
   - interruption at 40 seconds round/3 seconds card resumes with 40/3 and no miss;
   - Report pause/resume through Coordinator preserves the same card and remaining values;
   - early stop preserves completed attempts and active duration without manufacturing a miss;
   - with 12 selected words, three correct answers, and a stop before word four, persistence
     contains 12 selected, 3 settled, 3 right answers, 3 scored attempts, and 9 unattempted;
     those nine contribute nothing to studied-word or difficulty statistics;
   - repeated finalization is idempotent;
   - “I said this” updates outcome, pending retry, combo, progress, and result once.
3. Data tests use an in-memory SwiftData container. Verify session result, attempt reasons,
   correction version, active duration, Max Combo, finalization retry, and per-deck progression
   round-trip. Verify one scored attempt is available as Spec 003 practice activity.
4. App tests verify unavailable on-device Japanese recognition explains the state and offers
   Retry or Exit without scoring. Verify user-facing cancellation/persistence messages.
5. UI tests verify Ready deck tap → preparation loading → first prompt → single microphone Start
   → practice → result metrics → sole Close action through the Coordinator. Keep Refresh as a
   separate deck-picker action. Do not make the full Report UI an acceptance gate here.

## Physical iPhone check

Use familiar saved N1 words in a quiet room. Confirm the initial English card appears after
loading with no recording and idle clocks. Tap the microphone once and verify it starts the
round, changes to listening dots, and causes later cards to listen automatically. Produce a
known answer, a healthy silence/wrong first attempt, and a missed retry; confirm yellow and red
feedback each pronounce exactly once and recognition cannot hear playback.

At the result screen verify “Total cards”, “Number of right answers”, and “Elapsed Time” match
the played round, including active time only, and that Close is the sole action. Measure false
misses and speech-finish-to-green-feedback delay for at least 10 familiar words. Test a kana-only
entry with nil reading and confirm its written form is displayed/pronounced once. Do not record
or log audio/transcripts.

## Ownership boundary

Spec 002 verifies its persisted session result through repositories and verifies Report pause/
resume through the Coordinator. Spec 003 owns the Report UI and its end-to-end Report integration
check; that check is intentionally reserved for Spec 003.
