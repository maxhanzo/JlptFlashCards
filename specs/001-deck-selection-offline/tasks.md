---

description: "Implementation tasks for JLPT deck selection and offline access"
---

# Tasks: JLPT Deck Selection and Offline Access

**Input**: Design documents from `specs/001-deck-selection-offline/`

**Prerequisites**: `spec.md`, `plan.md`, `data-model.md`, `contracts/`, `research.md`, and `quickstart.md`

**Scope**: This task list implements only deck selection, vocabulary download, saved offline access, and explicit refresh. Practice history and SwiftData begin with Spec 002.

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Establish the package boundary and the required iPhone-only app configuration.

- [X] T001 Inspect the `JlptFlashCards` application target and set `TARGETED_DEVICE_FAMILY` to `1` for Debug and Release in `JlptFlashCards.xcodeproj/project.pbxproj`; verify the effective setting in both configurations and preserve the existing `IPHONEOS_DEPLOYMENT_TARGET` of `27.0` in `JlptFlashCards.xcodeproj/project.pbxproj`
- [X] T002 Create a resolvable local Swift package manifest declaring library products and targets `JLPTDomain` and `JLPTData`, test targets `JLPTDomainTests` and `JLPTDataTests`, and the dependency `JLPTData -> JLPTDomain` in `JLPTCore/Package.swift`
- [X] T003 Resolve and validate the complete `JLPTCore` package, including its test targets, before linking its products into the `JlptFlashCards` application target; then integrate the products without adding another app target in `JlptFlashCards.xcodeproj/project.pbxproj`

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Build the domain/data boundaries, injectable transport, persistence contracts, and shared presentation infrastructure required by every story.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T004 [P] Create the package source and test directory structure from `plan.md` under `JLPTCore/Sources/JLPTDomain/`, `JLPTCore/Sources/JLPTData/`, `JLPTCore/Tests/JLPTDomainTests/`, and `JLPTCore/Tests/JLPTDataTests/`
- [X] T005 Define `JLPTLevel`, `VocabularyWord`, and `SavedDeck` in `JLPTCore/Sources/JLPTDomain/Models/`, resolving the canonical fields in `data-model.md` for `JLPTLevel.wordCount`, `JLPTLevel.availability`, `VocabularyWord.sourceID`, `VocabularyWord.writtenForm`, `VocabularyWord.reading`, `VocabularyWord.englishMeaning`, `SavedDeck.level`, `SavedDeck.words`, `SavedDeck.wordCount`, and `SavedDeck.savedAt`
- [X] T006 Define `RepositoryError` and narrow read, remote, and local-cache write repository protocols in `JLPTCore/Sources/JLPTDomain/Protocols/`; expose every asynchronous repository operation as `AnyPublisher<Output, RepositoryError>`, keep write capability separate from read capability, preserve underlying causes, and model cancellation separately from failure
- [X] T007 Define the deck use-case contracts and `execute` entry points for level metadata, opening a saved deck, downloading, refreshing, and saving the last-selected level in `JLPTCore/Sources/JLPTDomain/UseCases/`; keep the interfaces independent of `JLPTData`, SwiftData, and SwiftUI
- [X] T008 [P] Implement the injectable API client, endpoint definitions for `GET /levels` and `GET /levels/{level}/words`, and typed `NetworkingError` in `JLPTCore/Sources/JLPTData/Networking/APIClient.swift`, `JLPTCore/Sources/JLPTData/Networking/APIEndpoint.swift`, and `JLPTCore/Sources/JLPTData/Networking/NetworkingError.swift` using the base URL from `contracts/api.md`
- [X] T009 [P] Implement `LevelDTO`, `WordDTO`, and `DeckResponseDTO` in `JLPTCore/Sources/JLPTData/DTOs/`; make `WordDTO` `Decodable` with exactly `id: String`, `writtenForm: String`, `reading: String?`, and `meaning: String`, use synthesized decoding, and model the top-level array and deck response shapes from `contracts/api.md`
- [X] T010 Implement DTO-to-domain mappers in `JLPTCore/Sources/JLPTData/Mappers/`; map `WordDTO.id` to `VocabularyWord.sourceID` and `WordDTO.meaning` to `VocabularyWord.englishMeaning`, and pass `writtenForm` and nullable `reading` through unchanged, resolving `data-model.md` fields `VocabularyWord.sourceID`, `VocabularyWord.writtenForm`, `VocabularyWord.reading`, and `VocabularyWord.englishMeaning`
- [X] T011 Add a fixture-based DTO/mapper test in `JLPTCore/Tests/JLPTDataTests/DTOMapperTests.swift` that loads the real `specs/001-deck-selection-offline/contracts/n4-null-reading.json` file as a test resource rather than inline JSON, decodes both records, maps both words, and verifies `かまう` has exact source ID `l%US3Ov|)s` and nil reading while `ごらんになる` has exact source ID `k(j]!OR1gM` and nil reading; preserve both records exactly if the excerpt fixture needs to be made valid JSON for decoding
- [X] T012 Implement the Application Support JSON deck store in `JLPTCore/Sources/JLPTData/LocalStore/DeckFileStore.swift` and its supporting persistence envelope; use `Application Support/JLPTDecks/<level>.json`, require a complete valid deck before exposing it, and own the sole atomic replacement operation, replacing the live file only after a successful full write
- [X] T013 Implement the namespaced last-selection `UserDefaults` store in `JLPTCore/Sources/JLPTData/LocalStore/LastSelectedLevelStore.swift` using the `lastSelectedJLPTLevel` preference, without storing practice history or SwiftData records
- [X] T014 Implement local repository adapters in `JLPTCore/Sources/JLPTData/Repositories/Local/` and remote repository adapters in `JLPTCore/Sources/JLPTData/Repositories/Remote/`; map lower-level networking and file failures to `RepositoryError`, retain causes for diagnostics, and ensure injected transports/repositories can be replaced by deterministic test doubles
- [X] T015 Implement the level-list, open-saved-deck, download, refresh, and last-selection use cases in `JLPTCore/Sources/JLPTDomain/UseCases/`; make each entry point `execute`, return publisher-based results, keep local reads independent of the levels endpoint, and let refresh orchestration delegate atomic replacement exclusively to the local store
- [X] T016 [P] Define the shared four-case `ViewState<Value>` enum and user-safe repository error mappings in `JlptFlashCards/UI/Extensions/ViewState.swift` and `JlptFlashCards/UI/Extensions/UserFacingError.swift`; keep cancellation distinct from failure
- [X] T017 [P] Implement the Combine Coordinator, routes, and explicitly owned navigation subscriptions in `JlptFlashCards/UI/Navigation/Coordinator.swift` and `JlptFlashCards/UI/Navigation/Route.swift`

**Checkpoint**: Domain/data contracts, fixture decoding, atomic storage, and shared navigation/presentation infrastructure are ready for story implementation.

---

## Phase 3: User Story 1 - Select and Download a JLPT Deck (Priority: P1) 🎯 MVP

**Goal**: Show N1–N5, display known counts separately from download status, download a selected deck, preserve nullable readings, and remember the selection.

**Independent Test**: With a mock transport and no saved decks, open the picker, verify all five rows and their count/status presentation, download N1, verify it is ready with all words, verify the N4 null reading survives mapping/storage, and relaunch to verify the selected level is restored.

### Tests for User Story 1

- [X] T018 [P] [US1] Add Data transport contract tests for `/levels` and `/levels/{level}/words` that load the real `specs/001-deck-selection-offline/contracts/levels.json` and `specs/001-deck-selection-offline/contracts/jlptn1.json` files, including the complete levels array and deck envelope, in `JLPTCore/Tests/JLPTDataTests/RemoteRepositoryTests.swift`
- [X] T019 [US1] Add Domain tests with repository spies for fresh metadata, first download completion, invalid/empty response rejection, last-selection persistence, typed `RepositoryError` propagation, cancellation separation, and refresh orchestration in `JLPTCore/Tests/JLPTDomainTests/DeckSelectionUseCaseTests.swift`
- [X] T020 [US1] Add app-target tests for user-facing error messages and deck-picker behavior in `JlptFlashCardsTests/UserFacingErrorTests.swift` and `JlptFlashCardsUITests/DeckSelectionUITests.swift`, covering fresh online N1–N5 rows, numeric counts, separate download status, successful first download, ready presentation, and restored last selection
- [X] T021 [US1] Add an automated fresh-install offline UI test with empty Application Support/UserDefaults storage and a transport that cannot reach the API; verify all five levels appear, each shows `—`, and each separately shows `Not downloaded` in `JlptFlashCardsUITests/FreshOfflineDeckSelectionUITests.swift`

### Implementation for User Story 1

- [X] T022 [US1] Implement `DeckSelectionViewModel` under `JlptFlashCards/UI/Views/DeckSelectionView/DeckSelectionViewModel.swift` with `@Published private(set)` main-actor state, canonical N1–N5 rows, local metadata loading, injected use cases, download lifecycle, selection persistence, and user-facing messages without importing `JLPTData` or SwiftData
- [X] T023 [US1] Implement `DeckSelectionView` under `JlptFlashCards/UI/Views/DeckSelectionView/DeckSelectionView.swift` as a SwiftUI list of exactly N1–N5, showing a numeric count or `—` independently from `Not downloaded`/loading/ready/failed status, selection controls, and download progress/error actions
- [X] T024 [US1] Move the entry point and composition root into `JlptFlashCards/App/JlptFlashCardsApp.swift` and construct the concrete API client, repositories, stores, use cases, Coordinator, and injected `DeckSelectionViewModel` there
- [X] T025 [US1] Wire the deck-selection screen into the Coordinator route graph and app root in `JlptFlashCards/UI/Navigation/Coordinator.swift` and `JlptFlashCards/App/JlptFlashCardsApp.swift`, keeping route decisions out of the View

**Checkpoint**: A fresh install can select and save a deck, the picker distinguishes count from status, and the feature is independently testable with fixtures and a mock transport.

---

## Phase 4: User Story 2 - Reopen Saved Decks Offline (Priority: P1)

**Goal**: Restore saved decks from Application Support on cold launch without a network request, even when the levels endpoint is unavailable, while keeping multiple levels independent.

**Independent Test**: Save N1, terminate and relaunch with a transport that fails every request, verify N1 opens from local storage, then save N2 and verify N1 and N2 retain independent words, counts, and statuses.

### Tests for User Story 2

- [X] T026 [US2] Add Data store tests that load the real `specs/001-deck-selection-offline/contracts/n4-null-reading.json` fixture, decode and map both words, save the complete deck, reload it from `Application Support/JLPTDecks/N4.json`, and verify both exact source IDs (`l%US3Ov|)s` and `k(j]!OR1gM`) and nil readings survive the full decode/map/save/reload path in `JLPTCore/Tests/JLPTDataTests/DeckFileStoreTests.swift`
- [X] T027 [P] [US2] Add Domain offline use-case tests with repository spies, proving a saved deck opens without calling `/levels` or `/levels/{level}/words` and remains available when level metadata is unavailable in `JLPTCore/Tests/JLPTDomainTests/OfflineDeckUseCaseTests.swift`
- [X] T028 [P] [US2] Add UI tests for cold relaunch in Airplane Mode, saved N1 availability with an unavailable levels service, and independent saved N1/N2 picker state in `JlptFlashCardsUITests/OfflineDeckUITests.swift`

### Implementation for User Story 2

- [X] T029 [US2] Implement the saved-deck-first launch and selection flow in `JlptFlashCards/UI/Views/DeckSelectionView/DeckSelectionViewModel.swift` and `JLPTCore/Sources/JLPTDomain/UseCases/OpenSavedDeckUseCase.swift`, restoring the last-selected level locally before attempting optional remote metadata
- [X] T030 [US2] Ensure local repository reads expose each complete deck independently and never block on the levels endpoint in `JLPTCore/Sources/JLPTData/Repositories/Local/DeckLocalRepository.swift` and `JLPTCore/Sources/JLPTData/Repositories/Remote/LevelRemoteRepository.swift`
- [X] T031 [US2] Render known local counts and ready/openable status when remote metadata is unavailable, while retaining `—` and `Not downloaded` for unknown unsaved levels, in `JlptFlashCards/UI/Views/DeckSelectionView/DeckSelectionView.swift`

**Checkpoint**: Saved decks are usable after relaunch offline, and the levels endpoint is not a prerequisite for opening local vocabulary.

---

## Phase 5: User Story 3 - Refresh Without Losing the Usable Copy (Priority: P2)

**Goal**: Let the learner explicitly refresh a saved deck while preserving the last complete copy through failures, cancellation, or interruption.

**Independent Test**: Save N1, start a refresh that fails or is cancelled, verify the original words remain openable and ready offline, then run a successful refresh and verify replacement occurs only after the new complete deck is validated.

### Tests for User Story 3

- [X] T032 [US3] Add Data transport/repository tests for malformed/empty/mismatched responses, cancellation, and atomic store replacement in `JLPTCore/Tests/JLPTDataTests/RefreshRepositoryTests.swift`
- [X] T033 [US3] Add Domain repository-spy tests for refresh orchestration, typed errors, cancellation separation, and preservation of the prior usable result in `JLPTCore/Tests/JLPTDomainTests/RefreshDeckUseCaseTests.swift`
- [X] T034 [P] [US3] Add UI tests for explicit refresh, refreshing status, user-safe failure feedback, preserved ready copy, and successful replacement in `JlptFlashCardsUITests/DeckRefreshUITests.swift`

### Implementation for User Story 3

- [X] T035 [US3] Implement refresh orchestration only in `JLPTCore/Sources/JLPTDomain/UseCases/RefreshDeckUseCase.swift`, validating level, non-empty words, complete decoding, and cancellation before asking the local write capability to replace the deck
- [X] T036 [US3] Implement the sole atomic temporary-file and replacement behavior in `JLPTCore/Sources/JLPTData/LocalStore/DeckFileStore.swift` so failed, cancelled, or interrupted refreshes cannot expose partial data or delete the prior usable deck
- [X] T037 [US3] Add refresh controls, status transitions, retry behavior, and user-facing failure presentation to `JlptFlashCards/UI/Views/DeckSelectionView/DeckSelectionViewModel.swift` and `JlptFlashCards/UI/Views/DeckSelectionView/DeckSelectionView.swift`

**Checkpoint**: Refresh is explicit, safe, retryable, and never sacrifices the last complete offline deck.

---

## Phase 6: Polish & Cross-Cutting Concerns

**Purpose**: Verify the complete feature against the plan, constitution, fixtures, target configuration, and project quality gates.

- [X] T038 [P] Add focused app-target tests for user-facing error strings, cancellation presentation, and Combine subscription ownership in `JlptFlashCardsTests/UserFacingErrorTests.swift` and `JlptFlashCardsTests/NavigationLifetimeTests.swift`; keep typed-error/repository-spy coverage in `JLPTCore/Tests/JLPTDomainTests/`
- [X] T039 [P] Review `JlptFlashCards/App/`, `JlptFlashCards/UI/`, and `JLPTCore/Sources/` for constitution compliance: Domain independence, ViewModel independence from `JLPTData`/SwiftData, explicit resource lifetimes, and required feature folder naming
- [X] T040 Run the scenarios in `specs/001-deck-selection-offline/quickstart.md`, build and test the affected Xcode targets, run configured lint checks, and record any unverified assumption or failure in `specs/001-deck-selection-offline/quickstart.md`
- [X] T041 Verify effective `TARGETED_DEVICE_FAMILY=1` for Debug and Release and unchanged `IPHONEOS_DEPLOYMENT_TARGET=27.0` for the `JlptFlashCards` target in `JlptFlashCards.xcodeproj/project.pbxproj`

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: T001–T003 establish the app target and package boundary; T003 depends on T002.
- **Foundational (Phase 2)**: T004 must establish directories before source files; T005–T007 establish Domain types before T010 and T014–T015; T008–T009 establish Data primitives before T010–T014; T012 must own storage replacement before T015 and T035–T036.
- **User Stories**: US1 and US2 are both P1 and depend on Phase 2. US2 can reuse US1’s saved-deck behavior but must retain its independent offline tests. US3 depends on the storage and repository foundation and integrates with the US1 picker.
- **Polish (Phase 6)**: T038–T040 depend on the stories being implemented; T041 can run independently after T001.

### User Story Dependencies

- **US1 (P1)**: Starts after Phase 2 and is the MVP increment.
- **US2 (P1)**: Starts after Phase 2; depends behaviorally on the saved-deck and selection components from US1, but its local/offline tests are independently runnable.
- **US3 (P2)**: Starts after Phase 2; depends on the local store and picker integration and extends US1’s deck lifecycle.

### Parallel Opportunities

- In Phase 2, T008, T009, T016, and T017 can proceed in parallel after T004; T005–T007, T010–T015, and T011–T012 must follow their Domain/Data type dependencies.
- In US1, T018 can proceed in parallel with T019, while T020–T021 remain app-test work; implementation tasks T022–T025 follow the test seams and injected use cases.
- In US2, T027 and T028 can proceed in parallel after the local store contract; T026 must follow T011–T012 because it exercises the full fixture persistence path.
- In US3, T032 and T033 can be written in parallel, T034 is app-only UI testing, and T035 must precede T036 so refresh orchestration calls the store’s sole atomic replacement owner.

## Parallel Example: User Story 1

```text
Task: T018 — Data transport tests loading levels.json and jlptn1.json
Task: T019 — Domain repository-spy and typed-error tests
Task: T020 — app-target user-facing message and deck-picker tests
```

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Complete Phase 1 and Phase 2.
2. Complete US1 tests and implementation.
3. Run the independent US1 test criteria with `levels.json`, `jlptn1.json`, and the N4 null-reading fixture.
4. Stop for validation/demo before adding offline relaunch and refresh enhancements.

### Incremental Delivery

1. Add US2 and validate cold-launch offline behavior with no network requests.
2. Add US3 and validate atomic refresh preservation and retry behavior.
3. Run Phase 6 build, test, lint, fixture, and target-setting checks.

## Completion Criteria

- Every task uses the required `- [ ] T###` checklist format; story-phase tasks include exactly one `[US#]` label and implementation paths.
- The fixture test proves nullable N4 readings remain nil and source IDs remain exact.
- The app target is verified as iPhone-only in Debug and Release without changing the existing iOS deployment target.
- US1 independently proves first download and picker behavior; US2 independently proves offline reopen; US3 independently proves failed-refresh preservation.
