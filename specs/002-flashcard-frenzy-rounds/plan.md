# Implementation Plan: Flashcard Frenzy Practice Rounds

**Branch**: `002-flashcard-frenzy-rounds` | **Date**: 2026-12-10 | **Spec**: [spec.md](spec.md)

## Summary

Implement a two-minute, hands-free practice round from a ready Spec 001 deck. Domain owns a
priority-aware randomized round engine, selection, matching, timing, scoring, and per-deck tier progression.
JLPTData owns SwiftData session history and progression repositories. The app owns the Combine
Coordinator routes, ViewModels, Swift Speech/AVFAudio adapters, and result presentation.

The progress bar is `settled distinct words / actual selected target`. Prompt presentations,
settled words, and right answers remain separate metrics. A first miss queues one ordered retry
without advancing progress; resolving that retry advances progress exactly once.

The selected vocabulary collection is the practice navigation title (for example, `JLPT N1`)
through preparation, listening, feedback, and retries; the title is independent of per-deck tier
progression. Spoken grading is whole-word reading matching: split Japanese-comma alternatives,
trim and strip edge placeholders, normalize katakana to hiragana, preserve meaningful small っ,
voicing, and vowel length, and use only unambiguous written-form/reading mappings for kanji
candidates. Green feedback plays its cue and existing pronunciation, then advances automatically
after the existing one-second hold. Yellow/red feedback plays its automatic miss cue followed by
all listed readings, then remains on the card until learner-controlled Next. Furigana Replay is
learner-initiated and alternates slow, normal, slow; “Hear my attempt” plays the associated latest
recording at original speed. Both clocks and capture remain paused throughout miss review. Next
cancels any current or queued audio and advances exactly once, including after delayed callbacks;
the next card's response timer starts only when that card is visible and speech ready. Candidate
timing is evaluated against the current card's own eight-second window, not the round start.

## Design references

The screenshots are interaction-state references only; prompts come from the selected saved
deck and the result screen follows the approved Spec 002 scope.

- [Design01.PNG](design/Design01.PNG) — Prepared: show the first English prompt after loading.
  The microphone is the single Start action; recording and both clocks remain idle while the
  learner studies the card.
- [Design02.PNG](design/Design02.PNG) — Listening: after permission and recognition readiness,
  the microphone tap starts the round and first response window, then shows listening dots.
  Subsequent cards listen automatically. “Catch” is illustrative.
- [Design03.PNG](design/Design03.PNG) — Correct answer: briefly show the accepted Japanese
  answer on green, then advance automatically.
- [Design04.PNG](design/Design04.PNG) — First attempt: show the English “hairstyle” prompt and
  listen for Japanese.
- [Design05.PNG](design/Design05.PNG) — First miss or healthy timeout: yellow feedback reveals
  written form, available furigana, and English meaning; pronounce once and queue one ordered
  retry after initial attempts.
- [Design06.PNG](design/Design06.PNG) — Retry: show “hairstyle” in English again and listen for
  the second attempt.
- [Design07.PNG](design/Design07.PNG) — Second miss or healthy timeout: red feedback reveals the
  answer, pronounces once, settles needs-practice, and exhausts the two attempts.
- [Design08.PNG](design/Design08.PNG) — Session result: show “Total cards” for actual distinct
  selection, “Number of right answers” for distinct correct words including recoveries, and
  “Elapsed Time” with clock icon for active time. Show Close beside Next for perfect or recovery
  passes, and Close beside Retry for incomplete or unsuccessful rounds. Omit mascot, XP, and
  share/download controls. Retain Max Combo.

For `reading == nil` (for example a kana-only word), display and pronounce the written form
once. Recognition must be stopped or suspended during pronunciation so it cannot hear itself.

## Implemented DEBUG prototype and evidence

The DEBUG Fujie path runs `Speech2TextCascadeOffline.from_pretrained(...)` on the Mac with the
exact gated Hugging Face model
`fujielab/icefall_asr_csj_cejc_reazon_large_phn_writ_comp_ev_cascade_zipformer_offline_writaux_proncond`.
The phone sends each completed WAV to the local-network service and grades the returned
`result.kana` locally against the current card. The phone normalizes katakana to hiragana and
does not send expected readings to the server. The source ZIP, Hugging Face credentials, and
weights are excluded from git. Native model conversion is deferred.

### Fujie Docker deployment — 2026-12-17

The reproducible deployment is a Docker Compose service built from the project-relative
`tools/fujie_prototype/fujielab-asr-main` source. Inference runs on the Mac inside a CPU
container using `Speech2TextCascadeOffline.from_pretrained(...)`. The host's persistent
Hugging Face Hub parent directory is mounted read-only at `/models/huggingface/hub`; model
weights and credentials are not copied into the image. Compose publishes container port 8765 as
host port 8766, leaving the legacy native service on 8765 available for comparison.

The iPhone owns microphone capture and sends one completed WAV attempt to `POST /recognize`.
The service returns Fujie `result.kana`, normalized hiragana, and measured service latency; it
does not receive the card's expected answer. The phone pairs the response with its card/attempt,
normalizes kana, and performs all grading locally. The exact command, host-cache variables,
Docker Desktop startup, LAN address lookup, and Xcode scheme configuration are in the
[Fujie runbook](../../tools/fujie_prototype/README.md).

An optional private Cloudflare deployment is prepared in
[cloudflare/fujie-asr](../../cloudflare/fujie-asr/README.md). It uses the same Dockerfile and
build context, downloads the pinned model revision at container startup using a runtime secret,
protects the Worker with a bearer token, and routes all authenticated requests to one named
Durable Object Container instance. Local Compose remains the comparison path.

Matching and feedback decisions are documented in [research.md](research.md): semicolon and
Japanese-comma alternatives, parenthetical annotations, edge placeholders, long-vowel expansion,
and bundled correct/yellow/red audio are implemented. Words are shuffled within history-priority
buckets, and stale diagnostic results are rejected by attempt token.

Verification is specific but incomplete: the affected build succeeded, 29 tests passed, the app
launched on the physical iPhone, and the reported device checks covered normal answers, retries,
feedback audio, consecutive rounds, and representative multiple-reading cases. No retained
labeled-recording report, formal latency measurement, exhaustive device matrix, or native
on-device inference result is available yet.

### Miss-review recording retention fix — 2026-12-17

The physical symptom “No attempt recorded” after a spoken timeout was traced to the Fujie DEBUG
adapter’s cleanup order. The eight-second timeout stopped capture before the 0.45-second trailing-
silence work item could call `makeWAV()`, and the view model published miss review before the
asynchronous stop callback exposed a completed recording. The adapter now promotes accumulated
speech to its latest WAV during preserving teardown, and the view model refreshes the review clip
when that teardown completes. A late empty/failed Fujie response no longer replaces an already-
visible miss review. Retained audio is cleared when a new card token starts, so a silent card cannot
replay the previous card’s clip; a second utterance overwrites the retained clip when it completes.

Automated regression coverage verifies timeout retention and silent-next-card isolation. Physical
iPhone playback of the three requested scenarios remains unverified in this run because the
available Xcode device-interaction target does not support the connected destination.

## Technical Context

**Language/Version**: Swift 5.9; SwiftUI and Combine; iOS 27.0.

**Dependencies**: Local `JLPTCore` package (`JLPTDomain`, `JLPTData`), Speech, AVFAudio,
SwiftData, Foundation; no third-party dependencies.

**Storage**: Spec 001 JSON deck files remain vocabulary source. SwiftData stores sessions,
attempts, corrections, and per-deck progression.

**Testing**: Swift Testing/XCTest package tests, app unit tests, and XCUITest with injected
clock, selectors, speech events, playback, repositories, and persistence.

**Target**: One iPhone app target, existing iOS 27.0 deployment target.

**Constraints**: Deck input remains local; DEBUG recognition runs on the Mac over the local
network; microphone/transcripts never logged; healthy silence is a timeout, recognizer failure is
not; timers and audio resources have explicit lifetimes.

## Constitution Check

*GATE: PASS before and after design.*

- Domain remains independent of SwiftUI, SwiftData, Speech, AVFAudio, DTOs, and implementations.
- Combine Coordinator owns route decisions and explicit subscription lifetimes.
- Practice ViewModel exposes `@Published private(set) ViewState<PracticePresentation>` on the
  main actor; user-facing mappings stay in app extensions.
- Async repository/use-case contracts use `AnyPublisher<Output, RepositoryError>`; SwiftData
  implementations remain in JLPTData and dependencies are composed in App.
- Timers, subscriptions, capture, and playback stop on stop, Report pause, completion,
  cancellation, or teardown; no sensitive logs.
- Verification includes build, affected tests, and configured lint checks.

## Project Structure

```text
specs/002-flashcard-frenzy-rounds/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
└── contracts/
    ├── round-engine.md
    └── persistence.md

App/                                      # composition root
UI/Navigation/Coordinator.swift           # prepare/practice/result/report routes
UI/Views/PracticePreparationView/
UI/Views/PracticeView/
UI/Views/PracticeResultView/
JLPTCore/Sources/JLPTDomain/              # models, contracts, use cases, engine
JLPTCore/Sources/JLPTData/LocalStore/     # SwiftData models
JLPTCore/Sources/JLPTData/Repositories/Local/
JLPTCore/Tests/JLPTDomainTests/
JLPTCore/Tests/JLPTDataTests/
JlptFlashCardsTests/
JlptFlashCardsUITests/
```

The full result and history are owned by Spec 002. Finalization saves the result and attempt
outcomes before result navigation; promotion is idempotent per session and independent per deck.
Next, Retry, and manual deck selection share fresh-round preparation. Spec 003 consumes the
persisted records and owns the Report UI; its end-to-end Report check is not duplicated here.

## Complexity Tracking

No constitution violations. Speech/audio adapters are separated from the pure engine to meet
testability, privacy, and lifecycle requirements.
