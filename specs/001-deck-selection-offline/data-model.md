# Data Model: JLPT Deck Selection and Offline Access

## Domain entities

### JLPTLevel

Represents one picker row and is always one of `N1`, `N2`, `N3`, `N4`, or `N5`.

| Field | Type | Rules |
|---|---|---|
| identifier | JLPTLevelIdentifier | Stable enum/value for N1–N5; used in URLs, filenames, and preferences. |
| wordCount | Int? | Numeric when supplied by `/levels` or a saved deck; nil renders as `—`. |
| availability | DeckAvailability | Presentation-facing status derived from local and request state; not persisted as a partial deck. |

`wordCount` and `availability` are separate concepts. Unknown count never implies not downloaded,
and a failed/unavailable network state never erases a known local count.

### VocabularyWord

Represents one saved vocabulary record.

| Field | Type | Rules |
|---|---|---|
| sourceID | String | Required; preserve the API `id` exactly and use it as the stable word identity. |
| writtenForm | String | Required; preserve Japanese text exactly. |
| reading | String? | Nullable; `null` remains nil and is never fabricated. |
| englishMeaning | String | Required; mapped from API `meaning`. |

### SavedDeck

Represents one complete offline deck.

| Field | Type | Rules |
|---|---|---|
| level | JLPTLevelIdentifier | Must match the file name and response envelope. |
| words | [VocabularyWord] | Must be complete and valid before the deck becomes ready. |
| wordCount | Int | Equals `words.count` for a completed saved deck; the remote level count may be retained as metadata for picker display. |
| savedAt | Date | Updated only after an atomic successful replacement. |

The local store has no usable partial-deck state. A temporary refresh file is implementation
state and is never exposed to Domain or the picker.

## DTOs and mapping

| DTO | JSON shape | Domain mapping |
|---|---|---|
| `LevelDTO` | `{ "level": "N1", "count": 2699 }` | `JLPTLevel(identifier: .n1, wordCount: 2699)` |
| `WordDTO` | `{ "id": "...", "writtenForm": "...", "reading": String?, "meaning": "..." }` | `VocabularyWord(sourceID: id, writtenForm: writtenForm, reading: reading, englishMeaning: meaning)` |
| `DeckResponseDTO` | `{ "level": "N1", "words": [WordDTO] }` | `SavedDeck(level: level, words: mappedWords, ...)` |

DTOs should use explicit `CodingKeys` for `id` → `sourceID` and `meaning` → `englishMeaning`
when those domain-oriented property names are chosen. `reading` must be `String?` in both DTO
and domain mapping.

## Persistence records

- File location: `Application Support/JLPTDecks/<level>.json`.
- File content: a Codable persisted-deck envelope containing the source level, saved timestamp,
  count, and all vocabulary words. Persisted field names should remain stable for this feature.
- Preference key: a namespaced UserDefaults key such as `lastSelectedJLPTLevel`, storing only the
  level identifier.
- SwiftData models are intentionally absent from this feature. Practice sessions and word-attempt
  history begin with Spec 002.

## State transitions

```text
Not downloaded ── successful first download ──> Ready
Not downloaded ── failed/cancelled download ──> Not downloaded / Failed
Ready ── refresh starts ──> Refreshing (old Ready copy remains usable)
Refreshing ── success + atomic replace ──> Ready(new copy)
Refreshing ── failure/cancellation/interruption ──> Ready(old copy)
```

The picker may show `Unavailable` when remote metadata or a requested download cannot be reached,
but a saved deck remains `Ready` and openable offline.
