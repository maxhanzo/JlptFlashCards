# Spec 002 Validation Guide

## Everyday Fujie Docker restart

The detailed Fujie runbook is [tools/fujie_prototype/README.md](../../tools/fujie_prototype/README.md).
Everyday operation starts from the repository root:

```sh
cd <REPO_ROOT>
open -a Docker                 # only if Docker Desktop is not already running
docker info                    # wait for a Server section
export FUJIE_HF_HUB_DIR="<PERSISTENT_HUGGINGFACE_HUB_DIR>"
export FUJIE_MODEL_REPO="models--fujielab--icefall_asr_csj_cejc_reazon_large_phn_writ_comp_ev_cascade_zipformer_offline_writaux_proncond"
export FUJIE_MODEL_SNAPSHOT="<MODEL_SNAPSHOT_ID>"
docker compose up -d fujie-asr
docker compose ps
docker compose logs --tail=40 fujie-asr
```

The verified Compose mapping is host port 8766 to container port 8765. Readiness is shown by
`Up`, `Application startup complete`, and `Uvicorn running`; the service has no separate
health route. Stop, start, and inspect logs with `docker compose stop fujie-asr`,
`docker compose start fujie-asr`, and `docker compose logs -f fujie-asr`.

For a physical iPhone on the same Wi-Fi, run `ipconfig getifaddr en0` and manually set the
Xcode Run-scheme environment variables to `FUJIE_ASR_RECOGNIZER=fujie` and
`FUJIE_ASR_URL=http://<MAC_LAN_IP>:8766/recognize`. The phone sends a completed WAV, receives
`result.kana`, normalizes and grades it locally, and never sends the expected answer.

## First-time Fujie setup

Use the locally authenticated Hugging Face account to populate a persistent host Hub directory,
then set `FUJIE_HF_HUB_DIR` to its parent (including `blobs`), not only the model repository
directory. Build once with `docker compose build fujie-asr`; weights are mounted read-only and
are not copied into the image. Keep credentials and weights out of git. The exact model ID and
snapshot, project-relative source, legacy native fallback, and the verified native/Docker WAV
comparison are recorded in the [Fujie runbook](../../tools/fujie_prototype/README.md).

The old native Mac setup used `<TEMP_FUJIE_ROOT>/venv312`; the verified temporary root was
`/private/tmp/fujie-asr`. The earlier `/private/tmp/fujie-asr.bDLcho` path is stale. Compose
does not depend on `/private/tmp`.

## Automated validation

1. Build the affected Xcode targets and JLPTCore package with `BuildProject`; preserve the
   existing iOS 27.0 target and run configured lint checks.
2. Domain tests use a controllable monotonic clock, priority-aware randomized selector, matcher, playback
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
   - “I said this” updates outcome, pending retry, combo, progress, and result once;
   - matcher fixtures use the exact JSON examples: `回る、回す / まわる、まわす`, `～君 / ～くん`,
     `踏む / ふむ`, and `かまう / null`; verify katakana normalization, fragment rejection,
     early finalized nonmatch followed by a later complete match in the same eight-second
     window, cumulative alternatives, unambiguous kanji mapping, and duplicate callbacks;
   - green feedback requests its automatic pronunciation and advances after the existing hold;
     yellow/red feedback requests its cue and listed readings once on entry, then waits for Next;
     miss Replay alternates slow/normal and “Hear my attempt” replays the associated recording at
     original speed. Next cancels current/queued audio and advances once; delayed callbacks do not
     advance again. The selected collection title remains visible throughout.
3. Data tests use an in-memory SwiftData container. Verify session result, attempt reasons,
   correction version, active duration, Max Combo, finalization retry, and per-deck progression
   round-trip. Verify one scored attempt is available as Spec 003 practice activity.
4. App tests verify the DEBUG Fujie boundary when `FUJIE_ASR_RECOGNIZER=fujie` and
   `FUJIE_ASR_URL` are configured. The Mac service loads the gated model with the authenticated
   Hugging Face account and returns `result.kana`; the phone normalizes and grades it locally.
   Keep credentials and weights outside git. The Apple Speech unavailable-on-device state remains
   the fallback-path behavior, not proof of Fujie readiness.
5. UI tests verify Ready deck tap → preparation loading → first prompt → single microphone Start
   → practice → saved result metrics → Close plus the outcome-specific Next or Retry action
   through the Coordinator. Verify that Next, Retry, and Close followed by manual selection use
   fresh preparation with a new session ID and idle first card. Keep Refresh separate and do not
   make the full Report UI an acceptance gate here.

6. Domain and data tests verify perfect-pass Close/reopen promotion exactly once, recovery-pass
   Next with the recovered word once, second-miss Retry at the same tier, early-stop unattempted
   IDs, Tier 13 capping, and N1/N5 progression independence. Verify repeated save/retry does not
   duplicate attempts or promotion.

## Physical iPhone check

For the DEBUG prototype, use the Docker restart instructions above (or the legacy native fallback
in the [Fujie runbook](../../tools/fujie_prototype/README.md)), then launch the DEBUG app with
`FUJIE_ASR_RECOGNIZER=fujie` and `FUJIE_ASR_URL` set to the Mac's LAN address. The phone sends
one completed attempt at a time; do not run a second microphone owner. The expected card reading
remains on the phone.

Use familiar saved N1 words in a quiet room. Confirm the initial English card appears after
loading with no recording and idle clocks. Tap the microphone once and verify it starts the
round, changes to listening dots, and causes later cards to listen automatically. Produce a
known answer, a healthy silence/wrong first attempt, and a missed retry; confirm green feedback
keeps its existing cue/playback/hold and automatic advance. Confirm yellow and red review plays
the cue followed by all listed readings, then stays visible with Replay, “Hear my attempt”, “I said
this”, and Next. Verify “Replay slowly” then “Replay at normal speed”, that the automatic reading
does not count as a tap, and that replay taps interrupt and restart audio. Verify the latest
completed attempt clip is shown with its matching Heard result and plays at original speed; with
no clip, “Hear my attempt” is disabled and says “No attempt recorded.” Keep capture and both clocks
paused throughout review. Tap Next during a normal replay and verify audio stops, exactly one next
card appears, and its full eight-second window is available. Recognition cannot hear feedback
playback.

At the result screen verify “Total cards”, “Number of right answers”, and “Elapsed Time” match
the played round, including active time only. Verify Close plus Next or Retry according to the
outcome, then exercise the next Start without relaunching. Measure false misses and
speech-finish-to-green-feedback delay for at least 10 familiar words. Test a kana-only
entry with nil reading and confirm its written form is displayed/pronounced once. Do not record
or log audio/transcripts.

For the playback comparison, run the same missed card once through the automation launch and once
through a normal launch at the same media volume and output route. Use the DEBUG console filter
`subsystem:com.uedasoft.JlptFlashCards category:(speech-playback OR speech-capture)` and compare
the lifecycle-only events `utterance-submitted`, `synthesis-started`, `synthesis-finished` or
`synthesis-cancelled`, `completion-delivered`, capture generation start/stop, and route. The
current `-uiTestPractice` automation launch intentionally injects a no-op pronunciation closure
so UI timing is deterministic; it cannot prove audibility. A normal launch uses the production
`SystemJapaneseSpeechPlayback`; a playback spy proves the requested reading but does not prove
audibility.

## Ownership boundary

Spec 002 verifies its persisted session result through repositories and verifies Report pause/
resume through the Coordinator. Spec 003 owns the Report UI and its end-to-end Report integration
check; that check is intentionally reserved for Spec 003.
