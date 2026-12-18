---

description: "Implementation tasks for Flashcard Frenzy Practice Rounds"
---

# Tasks: Flashcard Frenzy Practice Rounds

**Input**: Design documents from `specs/002-flashcard-frenzy-rounds/`

**Prerequisites**: `plan.md`, `spec.md`, `research.md`, `data-model.md`, `contracts/`, and
`quickstart.md`.

**Scope**: Spec 002 owns the practice round, session result, and persisted history it produces.
Spec 003 owns the full Report UI; this feature only supplies its repository-readable history and
the Coordinator pause/resume boundary.

## Phase 1: Setup

**Purpose**: Establish package/app locations and framework capabilities without implementing
gameplay.

- [ ] T001 Inspect the existing Xcode app target, JLPTCore package products, iOS 27.0 deployment target, and current DeckSelection Coordinator wiring in `JlptFlashCards.xcodeproj` and `JLPTCore/Package.swift`; document any target-membership changes needed for Spec 002 without editing the project file directly.
- [ ] T002 [P] Create the planned source/test directories under `JLPTCore/Sources/JLPTDomain/`, `JLPTCore/Sources/JLPTData/`, `JLPTCore/Tests/JLPTDomainTests/`, `JLPTCore/Tests/JLPTDataTests/`, `UI/Views/PracticePreparationView/`, `UI/Views/PracticeView/`, `UI/Views/PracticeResultView/`, and `App/` if they do not exist.
- [ ] T003 [P] Add Speech, AVFAudio, and SwiftData capability/usage-description setup in `JlptFlashCards.xcodeproj` and the app target’s generated Info.plist settings, including Japanese speech and microphone permission messages, without logging audio or transcript data.

---

## Phase 2: Foundational

**Purpose**: Implement the pure domain contracts and shared configuration that all user stories
depend on.

**⚠️ CRITICAL**: Complete this phase before story implementation.

- [ ] T004 Define the practice domain value types and enums in `JLPTCore/Sources/JLPTDomain/Models/PracticeModels.swift`, including the `PracticeConfiguration` fields and constraints from `data-model.md` (`PracticeConfiguration.tierTargets`, `PracticeConfiguration.cardResponseTimeout`, `PracticeConfiguration.roundDuration`, `PracticeConfiguration.transcriptGracePeriod`, and `PracticeConfiguration.feedbackDuration`).
- [ ] T005 [P] Define prepared-round, tier-progress, card-attempt, word-outcome, and session-result types in `JLPTCore/Sources/JLPTDomain/Models/PracticeModels.swift`, citing `data-model.md` fields `PreparedRound.actualTarget`, `RoundState.progressSettledCount`, `CardAttempt.kind`, `CardAttempt.missReason`, `WordOutcome`, and `SessionResult.outcome`.
- [ ] T006 [P] Define narrow practice-history and deck-progression repository contracts in `JLPTCore/Sources/JLPTDomain/Protocols/PracticeRepositoryProtocols.swift` using `AnyPublisher<Output, RepositoryError>` for history, scored-attempt recording, idempotent finalization, correction, and per-deck progress reads.
- [ ] T007 Implement a controllable monotonic `PracticeClock` abstraction and priority-aware randomized word-selector/answer-matcher contracts in `JLPTCore/Sources/JLPTDomain/Protocols/PracticeRoundProtocols.swift`; keep all types independent of SwiftUI, Speech, AVFAudio, SwiftData, and DTOs.
- [ ] T008 [P] Add SwiftData persistence models for session, attempt, correction, and deck progression in `JLPTCore/Sources/JLPTData/LocalStore/PracticePersistenceModels.swift`, citing `data-model.md` fields `PracticeSessionRecord.finalizationStatus`, `PracticeAttemptRecord.kind`, `PracticeAttemptRecord.missReason`, `RecognitionCorrectionRecord.correctionVersion`, and `DeckPracticeProgressRecord.lastSuccessfulFinalizationID`.
- [ ] T009 Implement the JLPTData practice-history repository and serialized/idempotent write boundary in `JLPTCore/Sources/JLPTData/Repositories/Local/PracticeRepositories.swift`; map persistence failures to `RepositoryError.persistence`, cancellation to `.cancelled`, preserve causes for diagnostics, and never store audio, transcripts, or recognized strings.
- [ ] T010 [P] Add foundational repository contract tests in `JLPTCore/Tests/JLPTDomainTests/PracticeRepositoryContractTests.swift` for scored first/retry events, unattempted selected IDs, cancellation, and retryable persistence failures.
- [ ] T011 [P] Add SwiftData round-trip tests in `JLPTCore/Tests/JLPTDataTests/PracticeRepositoryTests.swift` for source deck/word IDs, attempt kind/result/miss reason, correction version, finalization version, active duration, Max Combo, and per-deck progression.

**Checkpoint**: Domain types, repository contracts, and persistence infrastructure are testable
without any screen or live speech service.

---

## Phase 3: User Story 1 — Prepare a practice round (Priority: P1) 🎯 MVP

**Goal**: Prepare a priority-aware randomized round from a ready saved deck, using the selected deck’s
current tier and history, while leaving the first card visible but inactive until Start.

**Independent Test**: Given a ready saved deck, prepare a round and verify loading, selected
distinct words, actual target, per-deck tier, tunable configuration, and idle first-card state.

### Tests for User Story 1

- [ ] T012 [P] [US1] Add preparation tests in `JLPTCore/Tests/JLPTDomainTests/PrepareRoundUseCaseTests.swift` for ready-deck-only input, loading completion, current N1/N3 tier independence, target configuration, history-weighted selection, and short-deck selection of every available source ID once.
- [ ] T013 [P] [US1] Add the prepared-card idle-state test in `JLPTCore/Tests/JLPTDomainTests/PracticeRoundEngineTests.swift`: the first English prompt is visible, microphone is inactive, and both round/card clocks remain idle until Start.

### Implementation for User Story 1

- [ ] T014 [US1] Implement history-aware selection with randomized ordering within priority buckets in `JLPTCore/Sources/JLPTDomain/UseCases/PrepareRoundUseCase.swift`, citing `data-model.md` fields `PreparedRound.selectedWords`, `PreparedRound.configuredTarget`, `PreparedRound.actualTarget`, and `PreparedRound.historySnapshot`; never duplicate a source ID in the initial pass.
- [ ] T015 [US1] Implement per-deck tier progression reads and tunable target lookup in `JLPTCore/Sources/JLPTDomain/UseCases/PrepareRoundUseCase.swift`, citing `data-model.md` fields `PracticeTierProgress.deck`, `PracticeTierProgress.currentTier`, and `PracticeConfiguration.tierTargets`.
- [ ] T016 [US1] Implement the preparation ViewModel in `UI/Views/PracticePreparationView/PracticePreparationViewModel.swift` with `@Published private(set) ViewState<PracticePresentation>`, main-actor state updates, cancellation ownership, and a single Start request published only after preparation succeeds.
- [ ] T017 [US1] Implement the preparation screen in `UI/Views/PracticePreparationView/PracticePreparationView.swift` to show loading, selected deck/tier, the first English prompt, inactive microphone Start control, and user-safe unavailable/error messages without choosing routes.
- [ ] T018 [US1] Extend `UI/Navigation/Route.swift` and `UI/Navigation/Coordinator.swift` to route Ready-deck selection to preparation, retain Refresh as a separate action, own navigation subscriptions explicitly, and publish the practice route from ViewModel requests.
- [ ] T019 [US1] Wire preparation dependencies in `App/JlptFlashCardsApp.swift` using the existing saved-deck repositories plus injected history, progression, clock, selector, and matcher collaborators; keep ViewModels independent of JLPTData and SwiftData.

**Checkpoint**: A Ready deck opens a prepared first card with no active timing or microphone,
and preparation is independently testable.

---

## Phase 4: User Story 2 — Play a hands-free round (Priority: P1)

**Goal**: Run the hands-free prompt/answer loop with healthy silence timeouts, pronunciation
feedback, ordered one-time retries, corrections, interruptions, and deadline-safe transcription.

**Independent Test**: Use simulated speech, clock, playback, and interruption events to verify
correct answers, first/retry misses, progress, combo, stale callbacks, and both deadline paths.

### Tests for User Story 2

- [ ] T020 [P] [US2] Add first-answer/retry engine tests in `JLPTCore/Tests/JLPTDomainTests/PracticeRoundEngineTests.swift` for the automatic yellow/red cue and listed-reading playback on entry, manual Next-only advancement for misses, paused clocks/capture throughout review, no third attempt, progress, combo, Max Combo, and kana-only nil-reading display/speech data. Learner-initiated Replay and “Hear my attempt” are covered by the review tests below and are not counted as automatic pronunciation requests.
- [ ] T021 [P] [US2] Add the 12-word scoring tests in `JLPTCore/Tests/JLPTDomainTests/PracticeRoundEngineTests.swift`: 11 first successes plus successful retry yields 12/12, 12 right answers, and pass; failed retry yields 12/12, 11 right answers, needs-practice outcome, and no tier advance.
- [ ] T022 [P] [US2] Add clock/interruption tests in `JLPTCore/Tests/JLPTDomainTests/PracticeRoundEngineTests.swift` for healthy silence timeout, interruption at 40 seconds round/3 seconds card, preservation of attempt/combo/progress/retry queue, and resume from exactly 40/3.
- [ ] T023 [P] [US2] Add late-transcript tests in `JLPTCore/Tests/JLPTDomainTests/PracticeRoundEngineTests.swift`: on the last word speech finishes at 119.8s, the correct final transcript arrives at 120.4s, the learner passes, Elapsed Time is 2:00, and a duplicate callback has no effect; cover the same timeline with two-second grace expiry and healthy no-final-result handling.
- [ ] T024 [P] [US2] Add duplicate/stale callback tests in `JLPTCore/Tests/JLPTDomainTests/PracticeRoundEngineTests.swift` using generation/token IDs to prove a repeated final transcript settles once and a callback from the prior card cannot score the next card.

### Implementation for User Story 2

- [ ] T025 [US2] Implement the pure round engine in `JLPTCore/Sources/JLPTDomain/UseCases/PracticeRoundEngine.swift`, citing `data-model.md` fields `RoundState.currentCardToken`, `RoundState.retryQueue`, `RoundState.roundRemaining`, `RoundState.cardRemaining`, and `RoundState.recognitionGeneration`.
- [ ] T026 [US2] Implement Start/listening/card-timeout transitions in `JLPTCore/Sources/JLPTDomain/UseCases/PracticeRoundEngine.swift`, citing `data-model.md` fields `CardAttempt.kind`, `CardAttempt.result`, `CardAttempt.missReason`, and `WordOutcome.firstMissPendingRetry`; healthy silence creates a scored timeout, while service interruption creates no miss.
- [ ] T027 [US2] Implement the deadline/late-transcript policy in `JLPTCore/Sources/JLPTDomain/UseCases/PracticeRoundEngine.swift`: accept speech finished before both deadlines, reserve its token for two seconds from speech finish, freeze elapsed time at 120 seconds, close to new answers, allow one settlement during grace, and finalize on transcript or grace expiry with duplicate/stale callbacks ignored.
- [ ] T028 [US2] Implement answer matching and correction transitions in `JLPTCore/Sources/JLPTDomain/UseCases/PracticeRoundEngine.swift`, citing `data-model.md` fields `RecognitionCorrectionRecord.correctionVersion`, `SessionResult.numberOfRightAnswers`, and `RoundState.currentCombo`; apply “I said this” once and consistently update outcome, pending retry, combo, progress, and result.
- [ ] T029 [US2] Implement injectable speech capture in `JlptFlashCards/Speech/JapaneseSpeechRecognizer.swift` and the DEBUG Fujie adapter in `JlptFlashCards/Speech/FujieJapaneseSpeechRecognizer.swift`; the Fujie path returns `result.kana` from the Mac service while the Apple Speech path remains a fallback, with no audio/transcript logging.
- [ ] T030 [US2] Implement injectable Japanese playback and audio-session ownership in `JlptFlashCards/Speech/JapaneseSpeechPlayback.swift`; suspend recognition during pronunciation, request one playback per scored attempt according to the feedback policy, and release capture/playback on feedback completion, interruption, stop, Report pause, or teardown.
- [ ] T031 [US2] Implement the v1 unavailable-on-device state in `UI/Extensions/UserFacingError.swift` and the practice ViewModel: explain unavailability and offer Retry or Exit without scoring or converting it to healthy silence.
- [ ] T032 [US2] Implement `UI/Views/PracticeView/PracticeViewModel.swift` to bridge engine state/events, own timers/subscriptions/audio lifecycle, publish `ViewState<PracticePresentation>` on the main actor, and keep Report pause/resume on the same card and remaining times.
- [ ] T033 [US2] Implement `UI/Views/PracticeView/PracticeView.swift` with top settled-progress/active-time indicators, central English/green/yellow/red card states, reading/meaning feedback, listening dots, microphone state, Stop, and Report actions; views forward interactions only.
- [ ] T034 [US2] Add practice navigation routes and Coordinator pause/resume handling in `UI/Navigation/Coordinator.swift` and `UI/Navigation/Route.swift`, including explicit subscriptions for opening/closing the Report placeholder while leaving full Report UI to Spec 003.
- [ ] T035 [US2] Wire speech, playback, audio, engine, and practice repositories in `App/JlptFlashCardsApp.swift`; ensure concrete dependencies are composed once and injected into preparation/practice/result ViewModels.

**Checkpoint**: Simulated rounds cover the full hands-free loop, pause-safe timers, deadline
grace, interruption/no-miss behavior, correction, and resource cleanup.

---

## Phase 5: User Story 3 — Finish, stop, and preserve progress (Priority: P1)

**Goal**: Produce the session result, persist history and Max Combo, advance only the selected
deck’s tier on pass, and preserve incomplete/unattempted words accurately.

**Independent Test**: Stop, complete, pass, fail, and deadline-end sessions, then reload the
repository and verify result metrics, attempts, unattempted words, progression, and idempotency.

### Tests for User Story 3

- [ ] T036 [P] [US3] Add the early-stop persistence test in `JLPTCore/Tests/JLPTDomainTests/PracticeRoundEngineTests.swift` and `JLPTCore/Tests/JLPTDataTests/PracticeRepositoryTests.swift`: select 12 source IDs, answer three correctly, stop before word four, and persist 12 selected, 3 settled, 3 right answers, 3 scored attempts, and 9 unattempted words with no miss reasons; verify the nine affect neither studied-word nor difficulty statistics.
- [ ] T037 [P] [US3] Add session-result tests in `JLPTCore/Tests/JLPTDomainTests/PracticeRoundEngineTests.swift` for perfect, passed-but-not-perfect, completed-not-passed, timed-out, and stopped-early outcomes, including active duration and Max Combo.
- [ ] T038 [P] [US3] Add finalization retry/idempotency tests in `JLPTCore/Tests/JLPTDataTests/PracticeRepositoryTests.swift`: a failed save does not advance tier, retrying with the same session/finalization IDs persists once, and repeated finalization does not duplicate attempts or progression.
- [ ] T039 [P] [US3] Add per-deck progression tests in `JLPTCore/Tests/JLPTDomainTests/PracticeProgressionTests.swift` for N1/N3 independence, Tier 13 cap, Tier 3 target 14→15 isolation, successful retry pass, and second-miss no-advance behavior.

### Implementation for User Story 3

- [ ] T040 [US3] Implement result aggregation and idempotent finalization in `JLPTCore/Sources/JLPTDomain/UseCases/PracticeRoundEngine.swift`, citing `data-model.md` fields `SessionResult.totalCards`, `SessionResult.numberOfRightAnswers`, `SessionResult.settledCards`, `SessionResult.elapsedActiveDuration`, and `SessionResult.maxCombo`; freeze deadline results at 2:00.
- [ ] T041 [US3] Implement selected-ID minus scored-attempt-ID derivation in `JLPTCore/Sources/JLPTDomain/Models/PracticeModels.swift` or the history use case, citing `data-model.md` `WordOutcome.unattempted` and `PreparedRound.selectedWords`; keep pending first misses distinct from unattempted words and reserve miss reasons for scored misses.
- [ ] T042 [US3] Implement session finalization, correction persistence, and per-deck progression update in `JLPTCore/Sources/JLPTData/Repositories/Local/PracticeRepositories.swift`, citing `data-model.md` fields `PracticeSessionRecord.selectedSourceIDs`, `PracticeSessionRecord.finalizationStatus`, `PracticeSessionRecord.resultOutcome`, and `DeckPracticeProgressRecord.currentTier`; use one serialized transaction or equivalent and do not advance tier when saving fails.
- [X] T043 [US3] Implement `UI/Views/PracticeResultView/PracticeResultViewModel.swift` to render the saved result state and user-safe save errors while retaining Max Combo/history data for Spec 003.
- [X] T044 [US3] Implement `UI/Views/PracticeResultView/PracticeResultView.swift` with the exact result metrics, Close plus outcome-specific Next or Retry, save-failure Retry/Exit recovery, and no mascot, XP, or share/download controls.
- [X] T045 [US3] Complete result routing and Close behavior so finalization succeeds before normal result navigation and Close returns to deck selection; keep full Report UI outside Spec 003.

**Checkpoint**: Spec 002 owns a durable, reloadable session result and history, while Spec 003
can consume the records without requiring its Report UI to exist.

---

## Phase 6: Polish and Cross-Cutting Verification

- [ ] T046 [P] Add app unit tests in `JlptFlashCardsTests/PracticePresentationTests.swift` for user-facing cancellation, persistence failure, unavailable recognition Retry/Exit, result formatting, and nil-reading presentation.
- [ ] T047 [P] Add UI tests in `JlptFlashCardsUITests/PracticeFlowUITests.swift` for Ready deck → preparation → first prompt → microphone Start → practice → saved result → Close plus Next or Retry, while verifying Refresh remains separate and Report pause/resume is Coordinator-owned.
- [ ] T048 [P] Audit `JlptFlashCards/Speech/`, `JLPTCore/Sources/`, and practice ViewModels for microphone/transcript logging, explicit cancellation ownership, stale subscriptions, and resource release on every terminal path.
- [X] T049 Run the affected Xcode build/tests, JLPTCore compilation, UI tests, and configured lint checks; record any unavailable physical-device or on-device-recognition verification in the implementation handoff.
- [ ] T050 Run the physical-iPhone checks documented in `specs/002-flashcard-frenzy-rounds/quickstart.md` with familiar N1 words, measuring false misses and speech-finish-to-green-feedback delay without recording or logging speech data.

---

## Dependencies & Execution Order

### Phase dependencies

- Setup (Phase 1) has no feature dependencies.
- Foundational (Phase 2) depends on Setup and blocks all story work.
- US1 depends on Foundational and establishes prepared-round input.
- US2 depends on Foundational and the prepared-round contracts from US1.
- US3 depends on the engine and persistence behavior from US2, then owns result/history delivery.
- Polish depends on all required story phases.

### User story dependencies

- **US1 (P1)** → **US2 (P1)** → **US3 (P1)** is the recommended order.
- Preparation can be tested independently after Foundational; US2 cannot start a real flow until
  it can consume `PreparedRound`.
- US3 can develop repository tests in parallel with US2 once the foundational persistence models
  exist, but result integration depends on the engine finalization contract.

### Parallel opportunities

- T002, T003, T004, T005, T006, T007, and T008 can be split by file after target setup.
- T010 and T011 can run in parallel.
- Within US1, T012/T013 and then T016/T017 can be parallelized where files do not overlap.
- Within US2, T020–T024 are independent test cases; T029/T030 can proceed in parallel with pure
  engine work after their protocols exist.
- Within US3, T036–T039 are independent test groups; T043/T044 can proceed once result shape is
  stable.
- T046–T048 are independent polish audits.

## Implementation Strategy

### MVP first

1. Complete Setup and Foundational.
2. Complete US1: prepare a ready deck and show an idle first card.
3. Validate US1 independently.
4. Complete US2’s domain engine and simulated tests before live speech adapters.
5. Complete US3 result persistence and validate the durable session result.

### Incremental delivery

1. Add priority-aware randomized preparation and selection.
2. Add simulated hands-free engine and scoring.
3. Add live Japanese speech/playback adapters and lifecycle handling.
4. Add SwiftData finalization, corrections, and tier progression.
5. Add result UI, Coordinator integration, and physical-device validation.

## Traceability notes

- FR-001–FR-009: T012–T019.
- FR-010–FR-017: T020–T035, including deadline/grace tests T023–T024.
- FR-018–FR-026: T036–T045, including unattempted derivation T036/T041 and idempotent save T038/T042.
- The full Report UI and end-to-end Report integration remain Spec 003 responsibilities.

## Clarified-spec reconciliation tasks

These tasks supersede only the affected matching, feedback, title, and playback verification
details above; they reuse the existing prepared-round, retry-queue, and persistence work.

- [X] T051 Reconcile `plan.md`, `contracts/round-engine.md`, `quickstart.md`, and this task list
  with the clarified navigation-title, whole-word reading, per-attempt pronunciation, and
  playback-before-next-card requirements; preserve the existing retry, progression, and
  persistence behavior.
- [X] T052 Add deterministic JLPTDomain matcher tests for the exact examples `回る、回す / まわる、
  まわす`, `～君 / ～くん`, `踏む / ふむ`, and `かまう / null`, covering katakana normalization,
  placeholder stripping, meaningful small っ/voicing/vowel length, fragment rejection,
  unambiguous kanji mapping, early nonmatch followed by a match, and duplicate callbacks.
- [X] T053 Implement the clarified whole-word matcher and return the matched pronunciation reading
  to the round engine; keep written-form fallback limited to unambiguous mappings and kana-only
  null-reading entries.
- [X] T054 Update the round engine and PracticeViewModel boundary so each scored attempt requests
  its automatic feedback playback according to the color-specific policy; learner-initiated
  Replay and “Hear my attempt” are additional playback controls, not scoring events. Preserve
  late/duplicate callback protection. The old “every scored attempt advances after playback” portion
  is superseded by T082–T084.
- [X] T055 Pass the selected JLPT collection title through preparation and practice presentation;
  verify it remains `JLPT N1`/`JLPT N3` through feedback and retries without coupling it to tier
  progression.
- [X] T056 Add production speech-adapter boundary tests for alternative candidates, an early
  nonmatch followed by a match, duplicate callbacks, one automatic pronunciation sequence per
  scored result, and playback completion before the next listening window. Learner replay controls
  are separate from the automatic sequence; the old all-colors auto-advance interpretation is
  superseded by T082–T084. Keep diagnostics lifecycle-only.
- [X] T057 [US2] **Partially superseded**: the completed green feedback portion remains valid, but
  the old rule that every color advances after playback/one-second hold is obsolete. Yellow/red
  review now waits for Next, pauses clocks/capture, supports replay and attempt playback, and
  cancels audio on Next. The replacement coverage is T082–T085.
- [ ] T058 [US2] Compare automation and normal-launch playback diagnostics on the connected iPhone
  using route and synthesis lifecycle events, verify Silent Mode on/off at the same volume and
  route, and report audible playback separately from the playback-spy assertion. Automation's
  `-uiTestPractice` path is intentionally no-audio; normal launch uses the production adapter.
- [X] T061 [US2] Keep normal phone-output playback audible when the active route is the built-in
  receiver by requesting the speaker only when no headphones or Bluetooth output is active;
  preserve external routes and the existing feedback hold/recovery behavior.
- [X] T062 [US2] Serialize shared audio-session capture/playback handoff, make capture teardown
  generation-owned and idempotent, validate hardware/tap formats before `installTap`, and cover
  invalid input plus repeated stale teardown. Tag production diagnostics with round ID and capture
  generation. Physical second-round crash, warning, and audibility verification remain pending
  when the connected device is unavailable to Device Interaction.
- [X] T063 [US2] Add coordinator-level capture ownership so an old recognizer instance cannot
  deactivate a newer round's shared audio session; release ownership only for the current owner
  and stop recognizers when their PracticeViewModel is deallocated.
- [X] T060 [US3] Correct completed-round outcome classification so a fully settled round with
  any red second misses stores the actual right-answer count, remains at the current tier, and
  is not reported as passed; add twelve-card recovery and second-miss regression coverage.
- [X] T059 Run the affected app tests and Xcode build (including JLPTDomain compilation); record automated and physical
  verification separately in the handoff.

### Latest result-navigation reconciliation

- [X] T064 Reconcile `plan.md`, `contracts/round-engine.md`, `quickstart.md`, and this task list
  with save-before-navigation, outcome-specific result actions, independent per-deck progression,
  and shared fresh-round preparation.
- [X] T065 Extend `PreparePracticeRoundUseCase` with preferred missed source IDs, exclusions, and
  an optional tier override while preserving configured target size and distinct initial IDs.
- [X] T066 Make finalization idempotent at the repository boundary: persist selected IDs and all
  attempt kinds/results before exposing the result, apply promotion only on the first successful
  session save, and preserve existing save-failure recovery.
- [X] T067 Implement Close, Next, and Retry result actions and route all follow-up rounds through
  one preparation flow with new session IDs, idle first cards, and Start-gated capture.
- [X] T068 Release the prior PracticeViewModel capture before replacing a round and preserve
  generation checks so late callbacks cannot interrupt the next round.
- [X] T069 Add deterministic preparation tests for recovered-word carry-forward, perfect-pass
  exclusions, target sizing, and duplicate-free initial selection; run the affected app/package
  and UI tests.
- [ ] T070 Run the three consecutive-round paths on the connected physical iPhone and record
  microphone acquisition, first-card spoken credit, and final-card audibility separately.
- [X] T071 Make Stop/Close teardown completion-owned: retain the recognizer through serialized
  cleanup, wait for the prior capture to release before preparing the next round, add pending-
  teardown coverage, and log capture owner/token mismatches without audio or transcript data.
- [X] T072 [US2] Preserve the eight-second attempt after finalized nonmatches: evaluate only
  complete candidates, handle cumulative recognition alternatives, support `〜` placeholder
  stripping and kana-only null-reading fallback, and add regressions for wrong-then-correct
  speech, cumulative transcripts, the `あし`/`あした` prefix case, and duplicate callbacks.
- [X] T073 [US2] Add a temporary DEBUG-only, in-memory speech diagnostic to the practice screen:
  preserve raw partial/final transcript text through feedback, expose evaluated/expected/
  decision values from the existing grading result, clear it per attempt, and verify timeout
  transition coverage without logging or persisting transcript data.
- [X] T074 [US2] Implement independent recognition-reading evaluation and card-specific matching:
  keep kanji-only results unresolved, use independent kana alternatives for 秋/青い, normalize
  katakana, support the entry-specific あぁ/ああ alias with canonical ああ playback, and preserve
  the original window for あした→あし self-correction. Add invariance, unresolved-kanji, alias,
  and production-boundary regression coverage. Physical scenarios 23 and 25 remain pending.
- [X] T075 [US2] Close the production utterance handoff for partial-only recognition: detect a
  stable candidate after audio silence, reserve the attempt with its monotonic speech-finish time,
  deliver the completed candidate through the existing coordinator/grace path, ignore duplicate or
  stale callbacks, and retain the partial-prefix guard. Add an あちら coordinator regression that
  exercises completion before timeout and verifies one green result and one pronunciation. Physical
  iPhone verification remains pending.

### Documentation reconciliation — 2026-12-12

The following status is authoritative for the current DEBUG prototype. Earlier generated tasks
that say “deterministic” or refer to `App/Speech` are superseded by the implementation paths and
decisions recorded in `spec.md`, `plan.md`, and `research.md`.

- [X] T076 Record the exact Fujie source/model/runtime boundary: local Fujie source, gated
  Hugging Face model loaded with `Speech2TextCascadeOffline.from_pretrained(...)` on the Mac,
  `result.kana` returned to the phone, and credentials/weights excluded from git.
- [X] T077 Add and verify matcher regressions for katakana, long-vowel `ー`, parenthetical
  annotations, `、`/`;`/`；` alternatives, `〜区`, `すくう（みずを〜）`, and
  `やはり; やっぱり`; preserve small `っ`, voicing, and exact whole-word matching.
- [X] T078 Add and verify DEBUG deck-bucket shuffling, stale-Heard token protection, bundled
  RightAnswer/WrongYellow/WrongRed feedback, all-reading miss playback, timer freeze during
  feedback, and slower synthesis.
- [ ] T079 Run the labeled recording harness and retain its expected/actual/normalized/match row
  report in the handoff. The harness exists, but a verified report is not present in the current
  evidence.
- [ ] T080 Complete the physical-iPhone acceptance matrix and record speech-finish-to-visible-
  feedback latency, false misses, timeout, retry, consecutive-round, and audibility results
  separately from recorded-file results.
- [ ] T081 Investigate native iPhone model conversion after live accuracy and latency evidence;
  this is explicitly deferred by the current research prototype.

### Miss-review audio reconciliation — 2026-12-17

- [X] T082 [US2] Implement explicit green-versus-miss feedback transitions in the practice
  engine/ViewModel: green cue and existing one-second hold advance automatically; yellow/red cue
  plus automatic listed readings enter a manual review state, keep both clocks paused and capture
  suspended, and wait for Next even on the final card.
- [X] T083 [US2] Implement miss-review audio controls: furigana Replay alternates slow, normal,
  slow and labels the next speed; “Hear my attempt” plays the latest completed attempt recording
  associated with the displayed Heard value at original speed, remains available repeatedly, and
  shows disabled “No attempt recorded” when no clip exists. Keep the automatic cue/reading separate
  from learner-initiated playback.
- [X] T084 [US2] Implement idempotent miss-review Next handling: cancel current and queued cue,
  automatic-reading, Replay, and attempt audio; advance exactly once; ignore delayed or duplicate
  playback callbacks; open the round result when the missed card is final. Finishing or cancelling
  audio without Next leaves the miss card visible.
- [X] T085 [US2] Add regression tests for the complete miss-review sequence: automatic reading does
  not consume the first Replay tap; Replay is slow then normal then slow; attempt playback uses
  original speed and the matching Heard result; “I said this” changes scoring while Hear remains
  playback-only; Next during halfway-through normal replay stops audio and produces exactly one
  next card with a fresh full eight-second window. Include the あき→pause→あく missed-card case.

### Current verification status

Implementation-backed automated verification includes a successful affected build and 29 passing
tests. The DEBUG app was launched on the active physical iPhone, and user-reported device checks
covered normal answers, retries, feedback audio, consecutive rounds, and representative
multiple-reading cards. Formal latency measurements, exhaustive physical coverage, and a retained
recorded-file report remain open.

### Miss-review recording retention — 2026-12-17

- [X] T086 [US2] Preserve a Fujie WAV when timeout or microphone teardown arrives before trailing
  silence completes, expose it after asynchronous stop cleanup, ignore late network failures during
  an already-visible miss review, and clear retained audio only when the next card token begins.
- [X] T087 [US2] Add regression coverage for timeout-retained miss audio and silent-card isolation;
  verify the current build and active test plan (29 passing tests).
- [ ] T088 [US2] Run the three physical-iPhone playback checks: timeout after あき on あく, latest
  clip after あき then あけ, and a silent following card with disabled “No attempt recorded.”

### Fujie Docker deployment documentation and verification — 2026-12-17

- [X] T089 Document the reproducible Docker Compose service, project-relative Fujie source,
  read-only persistent Hugging Face Hub mount, ports, startup/readiness/log/stop commands,
  Docker Desktop recovery, LAN address lookup, and manual Xcode scheme configuration. Keep
  credentials, weights, and machine-specific paths out of examples.
- [X] T090 Build and restart the Compose service, compare the same `AKI.wav` with the native
  service, and record the matching kana plus warm response timings. Confirm the API route is
  `POST /recognize` and that Compose has no hidden dependency on `/private/tmp`.
- [X] T091 Verify the documented container setup on the physical iPhone using the Docker port;
  stop the competing native Python service and confirm Docker Desktop activity during speech.
  The user observed the `jlptflashcards` container exceeding 100% CPU during recognition.
  Formal latency measurement and Linux-PC portability remain open.
