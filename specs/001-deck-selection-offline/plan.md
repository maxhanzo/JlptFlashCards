# Implementation Plan: JLPT Deck Selection and Offline Access

**Branch**: `001-deck-selection-offline` | **Date**: 2026-12-10 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/001-deck-selection-offline/spec.md`

**Note**: This template is filled in by the `$speckit-plan` command; its definition describes the execution workflow.

## Summary

Build the first deck-selection flow for the iPhone app: display N1–N5, download complete
vocabulary decks from the read-only service, persist complete decks as JSON in Application
Support, restore saved decks offline without contacting the levels endpoint, and preserve the
previous copy when a refresh fails or is interrupted. The design follows the constitution's
JLPTCore package boundary: domain models and narrow publisher-based contracts in JLPTDomain;
network DTOs, mappers, local JSON storage, and repository implementations in JLPTData; SwiftUI
screen state and composition in the app target.

## Technical Context

<!--
  Planning context is filled below.
  for the project. The structure here is presented in advisory capacity to guide
  the iteration process.
-->

**Language/Version**: Swift 5, as configured by the existing Xcode target

**Primary Dependencies**: SwiftUI and Combine; Foundation URLSession, JSONDecoder/Encoder,
FileManager, and UserDefaults; local Swift package JLPTCore with JLPTDomain and JLPTData

**Storage**: Complete deck JSON files in Application Support; last-selected JLPT level in
UserDefaults; SwiftData deliberately deferred to Spec 002 practice history

**Testing**: Swift Testing/XCTest unit and integration coverage for DTO decoding, mapping,
repository behavior, atomic refresh replacement, offline cold launch, and UI acceptance flows;
existing UI test target for deck-picker flows

**Target Platform**: iPhone-only, iOS 27.0 (confirmed from Xcode build settings)

**Project Type**: SwiftUI iPhone mobile app with a local Swift package

**Performance Goals**: Show saved decks immediately on cold launch; never make saved-deck access
  wait for the network. Download completion is user-visible and must not mark a deck ready until
  the full response is decoded, mapped, and persisted.

**Constraints**: Offline-first saved-deck access; exactly five picker levels; complete-copy-only
  persistence; nullable readings remain nil; no network request is required to open a saved deck;
  failed refreshes must not replace the active copy; source IDs and Japanese text are preserved.

**Scale/Scope**: Five JLPT levels; fixture sizes include N1 with 2,699 words and full N4 with
668 words. One deck file per level and one last-selected-level preference.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Gate | Result | Evidence / plan |
|---|---|---|
| One iPhone app target plus JLPTCore with JLPTDomain and JLPTData | PASS for design; baseline migration required | Xcode currently has one application target and two test targets; no local package exists yet. The implementation plan adds JLPTCore with the two required library products. |
| Domain independence | PASS | Domain models and repository contracts contain no SwiftUI, SwiftData, DTO, or concrete repository dependency. |
| Combine/MVVM and composition root | PASS | Repository/use-case publishers are injected from `App/` into the deck-picker ViewModel; Coordinator remains under `UI/Navigation/`. |
| Local persistence boundary | PASS | Deck JSON storage is a JLPTData local repository; SwiftData is explicitly deferred to Spec 002. |
| iPhone-only deployment target | PASS for design; baseline setting follow-up required | Xcode reports iOS 27.0; the existing project reports device family `1,2`, so implementation must align the app target with the constitutional iPhone-only requirement. |
| Cancellation, error mapping, privacy, and verification | PASS | Refresh cancellation is separate from failure, lower-level causes map to RepositoryError, and tests cover failure preservation; no microphone/transcript data is in this feature. |

## Project Structure

### Documentation (this feature)

```text
specs/001-deck-selection-offline/
├── plan.md              # This file ($speckit-plan command output)
├── research.md          # Phase 0 output ($speckit-plan command)
├── data-model.md        # Phase 1 output ($speckit-plan command)
├── quickstart.md        # Phase 1 output ($speckit-plan command)
├── contracts/           # Phase 1 output ($speckit-plan command)
└── tasks.md             # Phase 2 output ($speckit-tasks command - NOT created by $speckit-plan)
```

### Source Code (repository root)
<!--
  The concrete layout for this feature is shown below.
  for this feature. Delete unused options and expand the chosen structure with
  real paths (e.g., apps/admin, packages/something). The delivered plan must
  not include Option labels.
-->

```text
JlptFlashCards.xcodeproj/
JlptFlashCards/
├── App/
│   └── <entry point and composition root>
└── UI/
    ├── Navigation/
    ├── Extensions/
    └── Views/
        └── DeckSelectionView/
            ├── DeckSelectionView.swift
            └── DeckSelectionViewModel.swift
JlptFlashCardsTests/
JlptFlashCardsUITests/
JLPTCore/
├── Package.swift
├── Sources/
│   ├── JLPTDomain/
│   │   ├── Models/
│   │   ├── Protocols/
│   │   └── UseCases/
│   └── JLPTData/
│       ├── Networking/
│       ├── DTOs/
│       ├── Mappers/
│       ├── LocalStore/
│       └── Repositories/
│           ├── Local/
│           └── Remote/
└── Tests/
    ├── JLPTDomainTests/
    └── JLPTDataTests/
```

**Structure Decision**: Use the existing iPhone app target as the composition and presentation
host, move the app entry point under `App/`, and add the constitutional local `JLPTCore` package.
The first screen remains together under `UI/Views/DeckSelectionView/`. JLPTDomain owns
`JLPTLevel`, `VocabularyWord`, `SavedDeck`, and narrow contracts; JLPTData owns the API client,
DTOs, mappers, Application Support JSON store, and local/remote repository implementations.
The existing flat `ContentView` shell is the baseline to replace during implementation.

## Complexity Tracking

> **Fill ONLY if Constitution Check has violations that must be justified**

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| None | The plan satisfies the constitution without adding a project or target beyond JLPTCore's two library products and the existing app/test targets. | N/A |
