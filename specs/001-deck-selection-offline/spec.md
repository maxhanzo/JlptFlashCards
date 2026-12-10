# Feature Specification: JLPT Deck Selection and Offline Access

**Feature Branch**: `001-deck-selection-offline`

**Created**: 2026-12-09

**Status**: Draft

**Input**: User description: "Specify the first feature for JlptFlashCards: JLPT deck selection and offline access."

## Clarifications

### Session 2026-12-10

- Q: How should unknown word counts and download status appear for a fresh offline install? →
  A: Show N1 through N5, use an em dash (—) for each unknown count, and show a separate “Not
  downloaded” status. Show a numeric count whenever it is known from the API or local data.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Select and download a JLPT deck (Priority: P1)

As a learner, I want to see the N1 through N5 decks, choose one, and download its vocabulary so
that I can begin with a known JLPT level and see when it is ready.

**Why this priority**: A learner needs a usable vocabulary deck before any later practice
feature can provide value.

**Independent Test**: Start with no saved decks, choose a level, complete a successful download,
and verify that the deck is marked ready and its words are available.

**Acceptance Scenarios**:

1. **Given** a fresh install and an available vocabulary service, **When** the learner opens deck
   selection, **Then** N1 through N5 are listed with each level's word count and download status.
2. **Given** a fresh install with no saved copy for N1, **When** the learner selects N1 and the
   download succeeds, **Then** the app saves the N1 vocabulary, marks N1 ready, and shows when
   the deck is ready.
3. **Given** a word in the service response has a null reading, **When** its deck is saved and
   opened, **Then** the word remains available and its reading remains absent rather than being
   replaced with incorrect text.
4. **Given** the learner selects N1, **When** the selection is saved and the app is closed and
   reopened, **Then** N1 is remembered as the last selected level.
5. **Given** a fresh install has no saved decks or cached metadata and the iPhone is in Airplane
   Mode, **When** the learner opens deck selection, **Then** N1 through N5 are visible, each
   shows an em dash (—) for its unknown word count, and each separately shows “Not downloaded”.

---

### User Story 2 - Reopen saved decks offline (Priority: P1)

As a learner, I want to reopen a downloaded deck after closing the app, including while my
iPhone is offline, so that I can rely on vocabulary I already downloaded.

**Why this priority**: Offline access is the defining value of the feature and must not depend on
the availability of the vocabulary service.

**Independent Test**: Save a deck, close the app, enable Airplane Mode, reopen the app, and open
the saved deck while observing that the words are available and no network request is needed.

**Acceptance Scenarios**:

1. **Given** a saved N1 deck, **When** the learner closes the app, enables Airplane Mode, and
   reopens the app, **Then** the saved N1 deck remains reachable and its words are available
   without a network request.
2. **Given** a saved N1 deck and an unavailable levels service, **When** the learner reopens the
   app offline, **Then** the saved N1 deck remains reachable even though the levels service
   cannot be contacted.
3. **Given** N1 is saved and N2 is not saved, **When** the learner downloads N2 and then opens
   either N1 or N2, **Then** both saved decks are available with their own vocabulary and status.

---

### User Story 3 - Refresh a deck without losing the usable copy (Priority: P2)

As a learner, I want to explicitly refresh a saved deck so that I can obtain updated vocabulary
without losing the copy that already works if the refresh fails or is interrupted.

**Why this priority**: Refresh supports current content while preserving trust in offline access.

**Independent Test**: Save a deck, start an explicit refresh, force the refresh to fail or be
interrupted, and verify that the previous deck remains available and unchanged as the usable
copy.

**Acceptance Scenarios**:

1. **Given** a previously downloaded N1 deck, **When** the learner explicitly refreshes it and
   the refresh fails, **Then** the last usable N1 copy remains available and the learner sees a
   user-facing failure message.
2. **Given** a previously downloaded N1 deck, **When** its refresh is interrupted, **Then** the
   last usable N1 copy remains available and the incomplete refresh is not presented as ready.
3. **Given** a previously downloaded N1 deck, **When** its refresh succeeds, **Then** the new
   N1 vocabulary replaces the old copy only after the new deck is complete and is marked ready.

### Edge Cases

- The levels service is unavailable while one or more saved decks exist. Saved decks remain
  reachable; unsaved levels show an unavailable or not-downloaded status rather than blocking
  access to saved levels.
- The vocabulary download fails before any complete copy exists. The level remains not ready,
  no partial deck is offered as usable, and the learner can retry.
- A first download is interrupted or cancelled. The level remains not ready, and a later retry
  can start without treating partial data as a saved deck.
- A refresh fails after a saved deck already exists. The previous complete copy remains the
  active copy and its words remain available offline.
- The service returns an empty vocabulary list or malformed level data. The app does not mark
  the deck ready and presents a user-facing failure message.
- A saved deck contains a nullable reading. The saved word keeps its written form, meaning, and
  absent reading.
- The learner has saved multiple levels. Selecting one level does not overwrite another level's
  saved vocabulary or download status.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The app MUST list exactly the five JLPT levels N1, N2, N3, N4, and N5 in the deck
  selection experience.
- **FR-002**: Each listed level MUST show a numeric word count whenever the count is known from
  the API or local data; when unknown, it MUST show an em dash (—). Each level MUST separately
  show a download or connectivity status that distinguishes not downloaded, downloading, ready,
  refreshing, and unavailable or failed states. The unknown-count dash MUST NOT imply a download
  status.
- **FR-003**: The app MUST remember the learner's last selected level and restore that selection
  after the app is reopened.
- **FR-004**: When a learner selects a level without a complete saved copy, the app MUST obtain
  that level's vocabulary and MUST show a ready indication only after the complete deck is
  saved.
- **FR-005**: When a learner selects a level with a complete saved copy, the app MUST use the
  saved copy immediately and MUST NOT require the levels service to be reachable.
- **FR-006**: The app MUST allow the learner to explicitly refresh a level that has a saved copy.
- **FR-007**: A failed, cancelled, or interrupted first download MUST NOT be presented as a
  ready deck, and the learner MUST be able to retry it.
- **FR-008**: A failed, cancelled, or interrupted refresh MUST preserve the last complete usable
  copy and MUST keep that copy available for offline access.
- **FR-009**: A successful refresh MUST replace the previous saved copy only after the refreshed
  vocabulary is complete and valid.
- **FR-010**: Saved decks MUST be available after the app is closed and reopened without a network
  connection, including when the levels service is unavailable.
- **FR-011**: The app MUST preserve each vocabulary word's source ID, written form, nullable
  reading, and English meaning in the saved deck.
- **FR-012**: The app MUST provide user-facing messages for download, refresh, unavailable
  network access, cancellation, and failure outcomes without exposing lower-level diagnostics.
- **FR-013**: The feature MUST remain limited to deck selection, vocabulary download, saved offline
  access, and explicit refresh. Timed rounds, speech, learning history, reports, and reminders
  are out of scope.

### External Vocabulary Service Contract

The feature consumes the existing read-only vocabulary service:

- The levels resource returns an array of levels and their word counts.
- The words resource returns a level and its words. Each word has an ID, written form, nullable
  reading, and English meaning.
- A saved deck MUST retain the source level and the source word data needed to satisfy FR-011.

## Key Entities *(include if data involved)*

- **JLPT Level**: One of N1 through N5, with its service-provided word count and current local
  download status.
- **Vocabulary Word**: A word belonging to a level, identified by its source ID and containing
  written form, optional reading, and English meaning.
- **Saved Deck**: A complete locally available vocabulary collection for one JLPT level, with
  enough metadata to identify its level, word count, readiness, and last successful save.
- **Deck Selection**: The learner's last selected level, restored on the next app launch.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: In acceptance testing, 100% of fresh-install runs that receive a valid response
  show N1 through N5 with word counts and download statuses.
- **SC-002**: In acceptance testing, 100% of successfully completed first downloads show the
  selected deck as ready and expose all returned vocabulary words.
- **SC-003**: In acceptance testing, 100% of saved decks opened after relaunch in Airplane Mode
  remain reachable without a network request, including when the levels service is unavailable.
- **SC-004**: In acceptance testing, saving a second level leaves 100% of previously saved levels
  available with their own vocabulary and statuses.
- **SC-005**: In acceptance testing, 100% of failed or interrupted refreshes preserve the prior
  complete deck as the usable copy, with zero partial refreshes presented as ready.
- **SC-006**: In acceptance testing, 100% of saved words preserve their source IDs and Japanese
  text, and words with null readings remain available with no fabricated reading.
- **SC-007**: A learner can identify each level's numeric word count when known, an em dash (—)
  when unknown, its separate download or connectivity status, and the next available action from
  the deck selection experience without opening another feature; this remains true on a fresh
  offline install with no saved decks or cached metadata.

## Assumptions

- The vocabulary service is read-only and does not require authentication.
- The service's level identifiers are N1, N2, N3, N4, and N5, and its word counts describe the
  vocabulary returned for each level.
- A complete saved deck is the minimum unit of offline access; partial downloads are never
  usable decks.
- The learner can retry a failed first download or refresh from the deck selection experience.
- The last selected level is a small preference and does not require network access to restore.
- The app may show cached metadata for saved levels when the levels service is unavailable; it
  does not need to invent word counts for levels that have never been received or saved.
- The project's constitution governs the architecture and lifecycle used to implement this
  feature; this specification defines user-visible behavior and acceptance only.

## Out of Scope

- Timed practice rounds or gameplay rules.
- Speech capture, speech playback, or pronunciation scoring.
- Learning history, progress reports, analytics, or reminders.
