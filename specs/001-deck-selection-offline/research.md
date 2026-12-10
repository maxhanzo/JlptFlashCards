# Phase 0 Research: JLPT Deck Selection and Offline Access

## Decisions

### Use the constitution's JLPTCore split

- **Decision**: Put domain entities, repository contracts, and use cases in `JLPTDomain`; put
  URLSession networking, DTOs, mappers, JSON local storage, and repository implementations in
  `JLPTData`; construct them in the app composition root.
- **Rationale**: This preserves the required dependency direction and keeps ViewModels independent
  of DTOs and persistence details. The existing project has one application target and two test
  targets, but no local package yet, so package creation is an implementation prerequisite.
- **Alternatives considered**: Keeping all code in the app target was rejected because it violates
  the constitution and makes domain tests depend on infrastructure.

### Model the API envelope as DTOs and map to value-oriented domain models

- **Decision**: Decode `LevelDTO` from each object in the `/levels` array and decode
  `DeckResponseDTO` with `level` and `words`, where each `WordDTO` decodes `id`, `writtenForm`,
  nullable `reading`, and `meaning`. Map these to `JLPTLevel`, `VocabularyWord`, and `SavedDeck`.
  Use explicit `CodingKeys` for domain-oriented names such as `sourceID`, `writtenForm`, and
  `englishMeaning`.
- **Rationale**: The fixture contract requires source IDs, Japanese text, and nil readings to
  survive decoding and persistence. Mapping prevents network naming and envelope details from
  leaking into Domain.
- **Alternatives considered**: Reusing DTOs as domain entities was rejected because Domain must
  remain independent of network transfer objects.

### Store complete decks as one JSON file per level

- **Decision**: Use one file per JLPT level under Application Support, written only after the full
  response has decoded and mapped. Replace an existing file atomically through a temporary file
  in the same directory followed by replacement. Keep the old file untouched until the new file
  is complete and valid.
- **Rationale**: A complete-copy boundary directly satisfies offline access and failed-refresh
  preservation. One file per level prevents N2 writes from changing N1 and makes cold-launch reads
  deterministic.
- **Alternatives considered**: SwiftData is deferred to Spec 002 for sessions and word-attempt
  history; a shared database for decks would add unnecessary migration and partial-write states.

### Restore the selected level without a network request

- **Decision**: Store the last-selected level identifier in UserDefaults. On cold launch, load the
  static N1–N5 picker rows, restore the preference, and read any saved deck files locally. Do not
  block saved-deck opening on `/levels`; any remote metadata refresh is optional and must not
  replace known local counts with unknown values.
- **Rationale**: The saved deck is the source of truth for offline access. Fresh offline installs
  still need all five rows, with an em dash for unknown counts and a separate Not downloaded
  status.
- **Alternatives considered**: Fetching `/levels` before rendering was rejected because it breaks
  cold-launch offline access and the fresh-install Airplane Mode scenario.

### Use Combine publishers for cancellable repository and use-case work

- **Decision**: Expose asynchronous repository and use-case operations as
  `AnyPublisher<Output, RepositoryError>`. Keep the API client injectable and map transport,
  decoding, filesystem, and cancellation outcomes at the repository boundary.
- **Rationale**: This is required by the constitution and gives refresh cancellation explicit
  ownership in the ViewModel/use-case subscription lifecycle.
- **Alternatives considered**: async/await-only interfaces were rejected for this project because
  the constitution requires Combine publisher contracts and explicit Combine subscription
  ownership.

## Fixture Findings

- `levels.json` is valid JSON with an array of five levels: N1 2,699, N2 1,905, N3 2,140, N4
  668, and N5 718.
- `jlptn1.json` is valid JSON with the expected object envelope (`level: "N1"`, `words`) and
  2,699 unique source IDs. Its words use `writtenForm`, `reading`, and `meaning`.
- `n4-null-reading.json` contains the requested `かまう` and `ごらんになる` records with
  `reading: null`, but the checked-in file uses literal `...` markers around the sample entries,
  so it is not directly parseable JSON. The implementation/test plan must normalize or extract
  those two records into a valid test fixture before passing the file to JSONDecoder. The domain
  and mapper contract remains `String?`, and the full N4 count remains 668 from the user-provided
  contract.

## Apple/Xcode Findings

- Xcode reports the active `JlptFlashCards` scheme and one application target, plus
  `JlptFlashCardsTests` and `JlptFlashCardsUITests`.
- The app target is configured for iOS 27.0 and Swift 5. The existing target currently reports
  device family `1,2`; implementation must align the target with the constitution's iPhone-only
  requirement.
- The app currently has only `JlptFlashCardsApp` and a placeholder `ContentView`, so the deck
  picker and composition root are new feature work.

## Sources Consulted

- Existing project constitution: `.specify/memory/constitution.md`.
- Feature contract fixtures: `specs/001-deck-selection-offline/contracts/`.
- Apple Developer Documentation search: URLSession data-task publishers and cancellation/suspend
  behavior; SwiftUI list/navigation patterns; Foundation JSON/file/preferences APIs.
