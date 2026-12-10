# Quickstart Validation: JLPT Deck Selection and Offline Access

This guide validates Spec 001 after implementation. It assumes the active Xcode scheme is
`JlptFlashCards` and the iPhone deployment target remains iOS 27.0.

## Fixture checks

1. Decode `contracts/levels.json` and assert a top-level array containing N1–N5 with counts
   2699, 1905, 2140, 668, and 718.
2. Decode `contracts/jlptn1.json` and assert the `N1` envelope contains 2,699 words with stable,
   unique source IDs.
3. Normalize the two sample records in `contracts/n4-null-reading.json` into valid JSON test
   input if necessary; assert `かまう.reading == nil` and `ごらんになる.reading == nil`. Do not
   treat the literal `...` markers in the checked-in excerpt as production JSON.

## Automated validation

Run the affected package and app tests from Xcode or the command line after implementation:

```sh
xcodebuild -scheme JlptFlashCards -destination 'platform=iOS Simulator,name=iPhone' test
```

Expected coverage includes:

- DTO decoding and `CodingKeys` for both API envelopes.
- Mapping that preserves source IDs, written forms, meanings, and nil readings.
- Local JSON write/read for one deck per level and last-selected-level UserDefaults behavior.
- Atomic refresh behavior: injected failure or cancellation leaves the previous file readable and
  ready; successful refresh replaces it only after complete validation.
- Cold launch with a saved deck and a transport that fails if called: the saved deck opens without
  a network request.
- Fresh offline launch with no saved data: all five picker rows appear with `—` counts and
  separate `Not downloaded` statuses.

## Manual/UI acceptance flow

1. Launch with empty Application Support/UserDefaults and a mock or reachable service. Verify N1–N5,
   numeric counts, separate status, and the proposed picker layout: a navigation title, five
   level rows, count/status metadata, and a trailing Download/Refresh action.
2. Select N1, complete the download, and open it. Verify all fixture words are available.
3. On an actual iPhone, close the app, open Control Center, turn on Airplane Mode, relaunch the
   app, and open N1. Verify no network request is made, the selected level is restored, and words
   remain available. Turn Airplane Mode off after this manual check.
4. Download N2 and switch between N1 and N2. Verify each deck keeps its own words and status.
5. Start an N1 refresh, force a failure or cancellation, and verify the old N1 deck remains ready
   and openable offline. Then complete a successful refresh and verify replacement occurs only
   after completion.
6. Open the N4 nullable-reading test data and verify `かまう` and `ごらんになる` retain nil
   readings and remain available.

## Cold-launch behavior

The composition root should create the local deck reader before any remote metadata request. The
deck-selection ViewModel loads the canonical five rows, restores the UserDefaults level, and reads
saved deck files locally. A levels request may update counts/status later, but it is never required
to open a saved deck. On failure, the local ready state and saved words remain the displayed source
of truth.
