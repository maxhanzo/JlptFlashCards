# Feature Specification: Practice Report

**Feature Branch**: `003-practice-report`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Create Spec 003: Practice Report for the iPhone JLPT vocabulary app."

## Clarifications

### Session 2026-12-10

- Q: What daily streak boundary, session-history retention, and active-study-time display should
  Report use? → A: Use the learner's local calendar day and preserve yesterday's streak while
  today is open; keep all session history locally until deletion; display individual sessions as
  m:ss and cumulative active time as h/min, excluding pauses and rounding down only after totals
  are summed.

### Session 2026-12-10 — Mastery Rule

- Q: When does a word become learned? → A: Per JLPT deck and word ID, after five first-attempt
  successes in five distinct rounds. Successful retries record recovery and can pass a round but
  do not increment mastery. A miss preserves qualifying successes, and an “I said this” correction
  to a first attempt counts as one first-attempt success.

### Session 2026-12-10 — Mastery and Current Category

- Q: How should cumulative mastery history differ from a word's current report category? → A: A
  word is mastered after five qualifying first-attempt successes in five distinct rounds, and the
  milestone is preserved. Two misses later move even a mastered word to Needs more practice;
  a successful retry keeps that category, while a later first-attempt success returns it to Words
  learned. Each studied word appears in exactly one current category.

### Session 2026-12-10 — Category After First-Attempt Success

- Q: How should a qualifying first-attempt success change a word already in Needs more practice? →
  A: Increment its qualifying count once for that round, then classify it from the new count:
  below five moves to In progress, five moves to Words learned, and a previously mastered word
  returns to Words learned. A successful retry preserves the count and keeps Needs more practice.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Understand deck vocabulary progress (Priority: P1)

As a learner, I want to see how much of each downloaded JLPT deck I have studied and which
words need more practice so that I know where to focus next.

**Why this priority**: Per-word progress is the core value of the report and depends on the
saved decks from Spec 001 and outcomes from Spec 002.

**Independent Test**: Open Report for a saved deck with no attempts, then with first attempts,
retries, and missed words, and verify distinct-word counts, categories, coverage, and details.

**Acceptance Scenarios**:

1. **Given** a downloaded deck with no recorded attempts, **When** the learner opens Report,
   **Then** the report shows zero words studied, zero learned words, zero words needing more
   practice, zero words in progress, and zero learned percentage.
2. **Given** 1,000 distinct words studied, of which 652 are learned and 210 need more practice,
   **When** the learner opens Report, **Then** the report shows 138 words in progress.
3. **Given** a word receives a first miss followed by a successful retry, **When** the learner
   opens Report, **Then** the word counts once toward words studied, its session outcome is shown
   as recovered, and the retry does not increment the word's cumulative mastery count.
4. **Given** a word has four qualifying first-attempt successes in four distinct rounds, **When**
   a later round has a first miss followed by a successful retry, **Then** the word retains a
   mastery count of four and the session records recovery without moving the word into Words
   learned.
5. **Given** a word has a first miss and its retry was never attempted, **When** the learner
   opens Report, **Then** it counts once as studied and is shown as in progress, distinct from a
   word missed twice.
6. **Given** a word is missed on both first attempt and retry, **When** the learner opens Report,
   **Then** it counts once as studied, is shown as needing more practice, and its two misses are
   visible in recent outcomes.
7. **Given** a word has four qualifying first-attempt successes and later has a first-attempt
   success in a distinct round, **When** the learner opens Report, **Then** its mastery count is
   five and it moves into Words learned.
8. **Given** a mastered N1 word is missed on both its first attempt and retry in one round,
   **When** the learner opens the N1 Report, **Then** learned words decrease by one, words
   needing more practice increase by one, studied words stay unchanged, and the word's earned
   mastery history and attempts remain available.
9. **Given** that word is in Needs more practice, **When** its retry succeeds in a later round,
   **Then** it records a recovery but remains in Needs more practice; **when** its first attempt
   succeeds in a subsequent round, **Then** it returns to Words learned without losing its mastery
   history.
10. **Given** a word in Needs more practice has two qualifying first-attempt successes, **When**
   its first attempt succeeds in a later round, **Then** its qualifying count becomes three and
   its current category becomes In progress.
11. **Given** a word in Needs more practice has four qualifying first-attempt successes, **When**
   its first attempt succeeds in a later round, **Then** its qualifying count becomes five and
   its current category becomes Words learned.
12. **Given** a previously mastered word is in Needs more practice after later misses, **When**
   its first attempt succeeds in a later round, **Then** it returns to Words learned while its
   preserved mastery history remains available.
13. **Given** a selected deck has a known size, **When** the learner opens Report, **Then** deck
   coverage is shown as distinct words studied divided by that deck's actual word count, and
   percentage learned is shown as learned words divided by that same deck size.
14. **Given** words need more practice, **When** the learner opens that category, **Then** the
   learner sees each word's written form, reading when available, English meaning, and recent
   outcomes.

---

### User Story 2 - Understand practice activity (Priority: P1)

As a learner, I want to see my practice days, time, streaks, deck tiers, and session history so
that I can understand whether my recall is improving over time.

**Why this priority**: Activity and history connect individual word outcomes to sustained
practice behavior.

**Independent Test**: Create practice attempts across multiple decks and days, including paused
and stopped sessions, then verify activity totals, deck summaries, and session history.

**Acceptance Scenarios**:

1. **Given** the learner has made an attempt in any deck today, **When** the learner opens
   Report, **Then** the report shows that the learner practiced today and counts the day toward
   the daily streak.
2. **Given** a practice session includes paused time, **When** the learner opens Report, **Then**
   active study time excludes the paused interval.
3. **Given** the learner practiced six consecutive local calendar days through yesterday,
   **When** the learner opens Report this morning before another attempt, **Then** the current
   streak is six; **when** the learner makes the first attempt today, **Then** the current streak
   becomes seven, and additional attempts today do not change it.
4. **Given** the learner makes no attempt during today, **When** tomorrow's local calendar day
   begins, **Then** the current streak is zero and the best streak remains preserved.
4. **Given** N1 and N3 have different progression, **When** the learner opens Report, **Then**
   each deck shows its own current practice tier and best Max Combo.
5. **Given** a session finished normally or was stopped early, **When** the learner opens that
   session in history, **Then** it shows the deck, tier, date, active duration, Max Combo, and
   outcome.
6. **Given** a session has any age and the learner has not deleted it, **When** the learner opens
   Report, **Then** the session remains available for review and “I said this” correction.
7. **Given** two sessions each contain 45 active seconds, **When** the learner opens Report,
   **Then** each session duration is shown as 0:45 and their combined total is shown as 1 min.
8. **Given** a deck has been saved and the iPhone is offline after relaunch, **When** the learner
   opens Report, **Then** the report remains available from local data and shows the deck's saved
   progress without requiring a network connection.

---

### User Story 3 - Access and correct the report in context (Priority: P1)

As a learner, I want to open Report from the places I practice and correct recognition errors
so that reviewing progress never disrupts or corrupts an active round.

**Why this priority**: Report is useful only if it is reachable in context and preserves the
round state and accuracy of historical outcomes.

**Independent Test**: Open Report from deck selection, during a round, and after a round; pause
and resume an active round; then correct a historical recognition error and verify all affected
statistics.

**Acceptance Scenarios**:

1. **Given** the learner is at deck selection, **When** the learner opens Report, **Then** the
   selected JLPT deck is shown and the learner can switch to another level.
2. **Given** a round is active on a card, **When** the learner opens Report, **Then** the round
   clock, card timer, microphone, and playback pause; no miss is recorded.
3. **Given** Report was opened during a round, **When** the learner returns to practice, **Then**
   the same card resumes with its remaining time and prior attempt state.
4. **Given** a round has ended, **When** the learner opens Report, **Then** the completed session
   and updated deck progress are available without starting a new round.
5. **Given** a historical attempt contains a recognition error, **When** the learner uses “I said
   this” to correct it, **Then** the affected word category, attempt outcome, combo record, and
   any related session totals are recalculated consistently; if it corrects a first attempt to a
   success, it adds exactly one qualifying mastery success.

### Edge Cases

- A deck has been downloaded but no attempts exist. All study and learned counts are zero, and
  coverage is zero even though the deck has a nonzero size.
- A deck's word count is unavailable or changes after a refresh. Report uses the selected deck's
  current actual word count and does not substitute an unrelated deck size.
- A word has a null reading. The word remains listed with its written form and English meaning,
  while the reading is omitted.
- A first miss has no retry because the learner stopped, the round ended, or the card was
  interrupted. The word remains in progress and does not receive an additional miss.
- A previously mastered word is missed on both its first attempt and retry. Its current category
  changes from Words learned to Needs more practice, but its qualifying first-attempt successes
  and mastery milestone remain in history. A successful retry while in that category records
  recovery without changing the category; a later first-attempt success changes it back to Words
  learned.
- A session contains a corrected recognition attempt. The report does not double-count the word,
  attempt, progress event, or combo change.
- A word has both a cumulative mastery milestone and a current struggling status. The word is
  counted in exactly one current category, never both Words learned and Needs more practice.
- The learner switches levels while viewing Report. All displayed vocabulary and percentages
  update to the newly selected deck without changing the prior deck's progress.
- The learner opens Report repeatedly during one active card. Paused time is not counted more
  than once, and returning always resumes the same card state.
- A saved report is opened offline after relaunch. Previously recorded outcomes remain visible;
  unavailable network access does not erase or block local report data.
- The learner practiced through yesterday but has not practiced today. The current streak keeps
  yesterday's value while today is open, then becomes zero when the next local calendar day
  begins without a new attempt.
- A stopped-early session remains in history under the same retention rule as a completed session
  and can still receive an “I said this” correction.
- Cumulative active time contains seconds that do not make a whole minute. The total is summed
  using underlying durations and rounded down only for the hours-and-minutes display.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Report MUST be accessible from deck selection, during practice, and after a round.
- **FR-002**: Report MUST show the selected JLPT deck and allow the learner to switch between
  downloaded JLPT levels without changing any deck's stored progress.
- **FR-003**: Opening Report during a round MUST pause the round clock, card timer, microphone,
  and playback. It MUST record no miss. Returning MUST resume the same card with its remaining
  time and attempt state.
- **FR-004**: Report MUST count a word as studied once it has at least one recorded attempt.
  Repeated attempts on the same word MUST count once toward words studied.
- **FR-005**: Report MUST classify every studied word as exactly one of learned, needs more
  practice, or in progress, and those three categories MUST sum to words studied.
- **FR-006**: Report MUST track mastery independently for each JLPT deck and word ID. A word
  MUST become learned only after five first-attempt successes in five distinct rounds. The five
  qualifying successes MAY occur on the same day and need not be consecutive. A miss MUST
  preserve qualifying successes already earned.
- **FR-006a**: A successful retry MUST record a recovery and count toward passing that session,
  but MUST NOT increment the word's mastery count. An “I said this” correction to a first attempt
  MUST count as one first-attempt success exactly once.
- **FR-006b**: A word missed twice MUST be classified as needing more practice, and a first miss
  whose retry was never attempted MUST be classified as in progress. This current category rule
  also applies to a previously mastered word: two later misses move it to Needs more practice
  while preserving its qualifying first-attempt successes and mastery milestone. A successful
  retry while it is in Needs more practice records recovery, preserves the qualifying count, and
  keeps that category. When a word in Needs more practice receives a qualifying first-attempt
  success, Report MUST increment its qualifying count exactly once for that round before
  determining its current category: a count below five moves it to In progress, a count of five
  moves it to Words learned, and a previously mastered word returns to Words learned.
- **FR-007**: Report MUST show distinct words studied, learned, needing more practice, and in
  progress for the selected deck.
- **FR-008**: Report MUST show deck coverage as distinct words studied divided by the selected
  deck's actual word count, and percentage learned as learned words divided by that same count.
- **FR-009**: The learner MUST be able to open Needs more practice and see each included word's
  written form, reading when available, English meaning, and recent outcomes.
- **FR-010**: Report MUST show days practiced, active study time, current daily streak, best
  daily streak, and whether the learner has practiced today. An attempt in any deck MUST count
  toward the learner's local calendar day. The current streak MUST preserve yesterday's value
  while today is still open, extend by one on the first attempt today, and remain unchanged for
  additional attempts that day. If today ends without an attempt, the current streak MUST be zero
  on the next local calendar day; the best streak MUST remain preserved. Paused time MUST be
  excluded from active study time.
- **FR-011**: For each downloaded deck, Report MUST show current practice tier and best Max Combo.
- **FR-012**: For each recorded session, Report MUST show deck, tier, date, active duration, Max
  Combo, and outcome, including sessions stopped early. Individual session durations MUST be
  displayed as minutes and seconds, such as 1:47.
- **FR-013**: Unseen words and interrupted cards MUST receive no additional miss in Report.
- **FR-014**: The learner MUST be able to correct a recognition error from session history using
  “I said this.” The correction MUST keep word categories, attempt outcomes, combo records, and
  session totals consistent with the corrected attempt.
- **FR-015**: Report MUST remain usable offline after relaunch for downloaded decks and locally
  recorded outcomes.
- **FR-016**: Report MUST preserve the distinction between first-try success, successful retry,
  two misses, and a first miss whose retry was never attempted.
- **FR-016a**: Session outcomes MUST remain distinct from cumulative word mastery. A session may
  pass because a retry succeeds even when that retry does not move the word into Words learned.
- **FR-016b**: Every studied word MUST appear in exactly one current report category: Words
  learned, Needs more practice, or In progress. Cumulative mastery history MUST be retained
  separately from that current category.
- **FR-017**: Report MUST use the current saved deck size for percentages and coverage and MUST
  show zero studied and zero learned for a downloaded deck with no attempts.
- **FR-018**: Daily reminder scheduling MUST remain out of scope for this feature and MUST be
  specified in Spec 004.
- **FR-019**: Report MUST retain all session history locally, including sessions stopped early,
  until the learner deletes it. The same retention rule MUST apply regardless of session age,
  and retained sessions MUST remain available for review and “I said this” correction.
- **FR-020**: Report MUST display cumulative active study time in hours and minutes, such as
  3 h 24 min. It MUST retain underlying durations, sum them before display rounding, and round
  down only for the cumulative display.
- **FR-021**: Report MUST preserve underlying active durations for individual sessions and the
  cumulative total; individual displays MUST use minutes and seconds while cumulative displays
  MUST use hours and minutes.

### Key Entities *(include if data involved)*

- **Deck Report**: Progress and activity summary for one downloaded JLPT deck, including deck
  size, studied count, category counts, coverage, learned percentage, tier, and best Max Combo.
- **Word Progress**: The distinct-word state and recent outcomes for one word in a deck,
  including first-try success, recovered retry, two misses, or unattempted retry after a first
  miss, its current report category, and its preserved count and milestone of qualifying
  first-attempt successes across distinct rounds.
- **Practice Attempt**: A recorded answer attempt associated with one word and session,
  retaining whether it was first try or retry, its outcome, and correction information.
- **Practice Session History**: A saved session summary containing deck, tier, date, active
  duration, Max Combo, outcome, and the attempt details needed for review and correction.
- **Practice Activity**: Cross-deck days practiced, active study time, current streak, best
  streak, and practiced-today status.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: In acceptance testing, a downloaded deck with no attempts shows zero studied,
  learned, needing-more-practice, and in-progress words, and zero learned percentage.
- **SC-002**: In acceptance testing, for 1,000 studied words with 652 learned and 210 needing
  more practice, Report shows exactly 138 in progress and category totals equal 1,000.
- **SC-003**: In acceptance testing, a first miss followed by a successful retry contributes one
  distinct studied word, records a recovered session outcome, counts toward passing that round,
  and does not increment cumulative mastery. Given four qualifying first-attempt successes, that
  miss and recovery leaves mastery at four; a first-attempt success in a later distinct round
  raises mastery to five and moves the word into Words learned.
- **SC-004**: In acceptance testing, a first miss without a retry is shown as in progress, while
  two misses are shown as needing more practice, with no duplicate word counts. For a previously
  mastered word, two later misses reduce learned by one and increase Needs more practice by one
  without changing studied or erasing mastery history. A qualifying first-attempt success from a
  count of two moves the word to count three and In progress; from four it moves to count five
  and Words learned; and for a previously mastered word it returns the word to Words learned.
- **SC-005**: In acceptance testing, Report shows coverage and learned percentage using the
  selected deck's actual word count for every downloaded deck.
- **SC-006**: In acceptance testing, opening Report pauses all active round resources without a
  miss, and returning resumes the same card with its remaining time in 100% of tested cases.
- **SC-007**: In acceptance testing, paused intervals are excluded from active study time and an
  attempt in any deck marks the learner's local calendar day as practiced and contributes to the
  daily streak. Yesterday's streak remains visible while today is open, the first attempt today
  extends it by one, and a day without an attempt resets the current streak on the next day.
- **SC-008**: In acceptance testing, every saved session displays deck, tier, date, active
  duration, Max Combo, and outcome, including stopped sessions.
- **SC-009**: In acceptance testing, correcting a historical recognition error updates affected
  word statistics and combo records once, without duplicate attempts or progress events.
- **SC-010**: In acceptance testing, a report opened after relaunch in Airplane Mode remains
  available for downloaded decks and local outcomes without a network request.
- **SC-011**: In acceptance testing, all sessions, including stopped-early sessions, remain
  reviewable and correctable until deleted, regardless of session age.
- **SC-012**: In acceptance testing, individual sessions display active duration as m:ss and
  cumulative totals display h/min after summing underlying durations and rounding down; two
  45-second sessions display as 0:45 each and 1 min in total.

## Assumptions

- Spec 001 supplies the selected deck's current saved vocabulary and actual word count.
- Spec 002 supplies recorded attempts, word outcomes, combo data, session timing, tier, and
  correction information needed by Report.
- A word becomes learned per JLPT deck and word ID after five first-attempt successes in five
  distinct rounds. The successes may occur on the same day and need not be consecutive; misses
  preserve qualifying successes already earned.
- A successful retry records recovery and may pass its session but never increments cumulative
  mastery. A correction of a first attempt to success contributes exactly once to mastery.
- A word with a first miss and no attempted retry is in progress; a word missed twice needs more
  practice even if its existing cumulative mastery qualifies it as learned. A successful retry
  while in Needs more practice records recovery, preserves the qualifying count, and keeps the
  current category. A qualifying first-attempt success increments the count once, then moves the
  word to In progress when the new count is below five, to Words learned at five, or back to
  Words learned when the word was previously mastered. Current categories are mutually exclusive
  and cover every studied word exactly once.
- An attempt in any JLPT deck is sufficient for the day to count as practiced.
- Session history and report outcomes are available offline after they have been recorded.
- Session history remains available locally until the learner deletes it, including stopped-early
  sessions.
- Active study time is measured from round activity and excludes every interval while Report is
  open or the round is otherwise paused. Individual durations display as m:ss; cumulative totals
  display as h/min after summing underlying durations and rounding down.
- Daily streaks use the learner's local calendar day, preserve yesterday's value while today is
  open, extend on the first attempt today, and reset to zero on the next day if today had no
  attempt.
- The project constitution governs architecture, lifecycle, privacy, and persistence boundaries;
  this specification defines report behavior and acceptance.

## Out of Scope

- Daily reminder scheduling, which belongs to Spec 004.
- Creating, downloading, or refreshing decks, which belongs to Spec 001.
- Running practice rounds, speech recognition, pronunciation playback, and attempt generation,
  which belong to Spec 002.
- New learning algorithms or changes to how practice history selects words.
