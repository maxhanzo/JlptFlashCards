# Feature Specification: Flashcard Frenzy Practice Rounds

**Feature Branch**: `002-flashcard-frenzy-rounds`

**Created**: 2026-12-09

**Status**: Draft

**Input**: User description: "Create a new feature specification for 002: Flashcard Frenzy practice rounds."

## Clarifications

### Session 2026-12-09

- Q: What per-card response timeout should the first implementation use? → A: 8 seconds for
  all 13 tiers, including retries; start when the English prompt is visible and the microphone
  is ready, and accept speech finished within that window even if transcription arrives later.

### Session 2026-12-10 — Retry Progress

- Q: When does progress advance for a missed word? → A: Each word is selected once initially; a
  first miss leaves progress unchanged and queues exactly one retry after all first attempts;
  resolving that retry advances progress once.

### Session 2026-12-10 — Silence and Interruption

- Q: How should silence differ from speech-recognition interruption, and how should short decks
  handle retries? → A: Silence through the full 8-second response window is a timeout and follows
  the normal first-miss or retry outcome; an interruption preserves the current card and attempt
  state without a miss; a short deck selects each available word once initially, and a first miss
  still receives exactly one retry.

### Session 2026-12-10 — Interruption Clock Ownership

- Q: What happens to the round and card timers during a recognition interruption? → A: Pause both
  clocks, preserve the current card, attempt count, combo, progress, and retry queue, then resume
  both clocks from their remaining times when recognition is ready; healthy-recognizer silence
  still counts toward the 8-second timeout.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Prepare a practice round (Priority: P1)

As a learner, I want to prepare a round from the ready JLPT deck I selected so that I can
practice words appropriate to my current tier.

**Why this priority**: Preparing the correct set of words and tier is required before the
learner can practice or receive progress.

**Independent Test**: Select a ready saved deck, prepare a round, and verify the selected deck's
current tier, target, word selection, loading state, and Start action.

**Acceptance Scenarios**:

1. **Given** a ready deck is selected, **When** the learner prepares a round, **Then** the app
   shows a loading indicator and enables Start only after the session is ready.
2. **Given** the learner has not started the prepared session, **When** the session is ready,
   **Then** the two-minute round clock has not started.
3. **Given** the selected deck is N1 at Tier 1, **When** the learner starts a round, **Then**
   the session uses N1's current Tier 1 target of 10 cards and the two-minute clock begins at
   the Start action.
4. **Given** a deck has practice history, **When** a session is prepared, **Then** it favors
   difficult words, includes unseen words when available, and reduces the frequency of words
   the learner recalls consistently.
5. **Given** the learner has progression in N1 and a different progression in N3, **When** a
   round is prepared for either deck, **Then** each session uses that deck's own current tier.
6. **Given** the selected deck contains fewer distinct words than the configured tier target,
   **When** the round is prepared, **Then** every available word is selected once for the initial
   pass, the actual target is recorded, and any first miss still receives exactly one retry.

---

### User Story 2 - Play a hands-free round (Priority: P1)

As a learner, I want to answer spoken Japanese prompts hands-free so that I can practice recall
quickly and receive immediate pronunciation support after mistakes.

**Why this priority**: The spoken prompt-and-answer loop is the core practice experience.

**Independent Test**: Run a prepared round with simulated speech events, correct answers, misses,
timeouts, playback, retries, and recognition interruption, then verify each card and session
outcome.

**Acceptance Scenarios**:

1. **Given** a started round, **When** a card is active, **Then** the app shows its English
   prompt and listens for an accepted Japanese answer from the selected deck.
2. **Given** the recognizer chooses an equivalent spoken reading with a different written
   representation, **When** the learner says an accepted equivalent, **Then** the answer is
   judged correct.
3. **Given** the learner speaks before the per-card deadline but transcription completes after
   it, **When** the answer is evaluated, **Then** the deadline is judged by when the learner
   spoke, not when transcription completed.
4. **Given** the English prompt is visible and the microphone is ready, **When** the learner
   speaks and finishes within 8 seconds, **Then** the answer remains eligible even if its
   transcript arrives later, provided it also finishes before the two-minute round deadline; the
   same 8-second limit applies to retries.
5. **Given** a spoken answer is correct, **When** it is accepted, **Then** the card settles as
   correct, the progress bar advances once, and the next card begins automatically.
6. **Given** the learner remains silent for the full 8-second response window while the English
   prompt is visible and the microphone and recognizer are ready, **When** the timeout is settled,
   **Then** a first attempt leaves progress unchanged and queues exactly one retry after all first
   attempts, while a retry settles the word as needing more practice and advances progress once.
7. **Given** the first answer is wrong or the card reaches its 8-second timeout, **When** the miss
   is settled, **Then** the app shows a yellow answer card with the Japanese written form,
   furigana, and English meaning, pronounces the word, suspends recognition during playback, and
   queues the word for exactly one retry after all first attempts in their original order.
   Progress remains unchanged while the retry is pending.
8. **Given** a queued retry is answered correctly within its 8-second timeout, **When** the answer is accepted, **Then** the
   word settles as recovered, the progress bar advances once for that word, and the current combo
   can start or extend from the successful retry.
9. **Given** a queued retry is wrong or reaches its 8-second timeout, **When** the miss is settled, **Then** the
   word settles as needing more practice, the progress bar advances once for that word, and the
   word is flagged for practice.
10. **Given** recognition is interrupted during an active attempt with 40 seconds left in the
   round and 3 seconds left on the card, **When** the interruption is reported, **Then** both
   clocks pause, the current card and attempt count are preserved, no miss is recorded, and combo,
   progress, and retry queue remain unchanged; **when** recognition is ready and the attempt
   resumes, **Then** the round has 40 seconds and the card has 3 seconds remaining.
11. **Given** a card is missed, **When** the miss is settled, **Then** the current combo resets;
   correct answers afterward contribute to a new combo, and the highest combo remains recorded.
12. **Given** the recognizer misrecognized an answer, **When** the learner uses “I said this”
    to correct the attempt, **Then** the corrected attempt updates the card result, combo,
    progress, and retry queue consistently as if the corrected recognition had been evaluated.

---

### User Story 3 - Finish, stop, and preserve progress (Priority: P1)

As a learner, I want the round to distinguish completion from passing and preserve my outcomes
so that I can progress by deck without losing useful practice history.

**Why this priority**: Clear outcomes and durable progress make the practice loop meaningful and
allow later reports to explain what happened.

**Independent Test**: Complete rounds with first-try successes, recovered words, second misses,
stopping, pausing for Report, and tier changes; verify finish status, progression, saved attempts,
and preserved details.

**Acceptance Scenarios**:

1. **Given** a 12-card round, **When** 11 words are correct on the first try and the remaining
   word is pending retry, **Then** progress is 11/12; **when** that word is answered correctly
   on retry before the two-minute deadline, **Then** progress reaches 12/12, the round passes,
   and the next tier unlocks for that JLPT deck.
2. **Given** a 12-card round, **When** 11 words are correct on the first try and the remaining
   word is pending retry, **Then** progress is 11/12; **when** that retry is missed, **Then**
   progress reaches 12/12, the round finishes but does not pass, the learner remains at the same
   tier, and the missed word is flagged for practice.
3. **Given** a round is completed with every word correct on its first attempt, **When** the
   outcome is shown, **Then** it is identified as a perfect round separately from a passing
   round.
4. **Given** a started round, **When** the learner stops at any time, **Then** completed
   attempts and Max Combo are saved, the interrupted card earns no additional miss, and unseen
   words remain unattempted.
5. **Given** a round is in progress, **When** the learner opens Report, **Then** the round,
   microphone, and playback pause; **when** the learner returns, **Then** the same card and its
   attempt state resume. The full Report UI is outside this feature.
6. **Given** a tier is passed, **When** the learner prepares the next round for the same deck,
   **Then** the next tier is used, up to Tier 13; passing a tier in one JLPT deck does not change
   the tier of another deck.
7. **Given** Tier 3's target is changed from 14 to 15, **When** the next Tier 3 round is
   prepared, **Then** it uses 15 cards without changing any other tier target or earned progress.

### Edge Cases

- The selected deck is not ready or has no saved words. The learner cannot start a practice
  round and receives a user-facing explanation.
- The deck contains fewer distinct words than the current tier target. The session selects every
  available distinct word once for the initial pass, records the actual target used, never
  duplicates a word in that pass, and still gives each first miss exactly one retry.
- The learner remains silent for the full 8-second response window while the prompt, microphone,
  and recognizer are ready. This records a timeout: a first attempt queues one retry without
  advancing progress, while a retry settles the word as needing more practice and advances
  progress once.
- The recognition service is interrupted before a response deadline. The current card and
  attempt count remain unchanged; both the round clock and card response timer pause, the
  interruption records no miss and leaves combo, progress, and retry queue unchanged, and both
  clocks resume from their remaining times when recognition is available. Silence while the
  recognizer is healthy continues to count toward the card timeout.
- The learner reaches the two-minute round deadline while a card is active. The round finishes
  according to the current card's last spoken event; no answer spoken after the round deadline
  counts, even if that card's 8-second response window has not expired.
- The English prompt is visible and the microphone is ready, but the two-minute round deadline
  arrives before the card's 8-second response timeout. The round limit takes precedence and the
  card cannot produce a new eligible answer afterward.
- A first miss occurs near the round deadline. The app does not begin a retry that cannot be
  evaluated within the round deadline, and it preserves the completed attempts.
- Playback is interrupted or unavailable after a miss. The miss remains settled, recognition
  remains suspended only while playback is active, and the learner can continue once playback
  ends or is dismissed.
- A learner finishes speaking before both the 8-second response window and the two-minute round
  deadline, but recognition delivers the transcript later. The answer remains eligible based on
  the speech-finished time.
- A correction changes a previously recorded first-try result. The saved attempt history and
  derived combo, progress, and retry state reflect the corrected result exactly once.
- The learner stops while playback is active or while a card is awaiting recognition. The
  resource stops, the active card earns no additional miss, and completed outcomes remain saved.
- A round ends with no passed tier. The daily practice streak can still count the completed
  practice according to the shared streak rules, but deck progression remains unchanged.
- Tier 13 is passed. The deck remains at Tier 13 and cannot unlock a Tier 14.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The app MUST accept only a ready locally saved deck from Spec 001 as round input.
- **FR-002**: The app MUST prepare a session for the selected deck's current practice tier and
  show a loading state until preparation completes.
- **FR-003**: The app MUST keep the round clock stopped until the learner taps Start, then MUST
  enforce a two-minute duration for every tier.
- **FR-004**: The app MUST track the current practice tier independently for each JLPT deck N1
  through N5, with tiers numbered 1 through 13.
- **FR-005**: The app MUST use these initial tier targets: Tier 1 = 10 cards, increasing by two
  cards per tier through Tier 13 = 34 cards.
- **FR-006**: All tier targets and the per-card response timeout MUST be represented as local
  configuration that can be tuned without changing the round rules. Each tier target MUST be
  independently adjustable.
- **FR-007**: The initial per-card response timeout MUST be 8 seconds for every tier and every
  retry. The timeout MUST start when the English prompt is visible and the microphone and
  recognizer are ready. If the learner remains silent through the full window, the app MUST
  record a timeout. Speech finished within 8 seconds and before the two-minute round deadline
  MUST remain eligible even if transcription arrives later.
- **FR-008**: The app MUST select each distinct word from the chosen deck once in the initial
  card selection and MUST NOT repeat it there. A first miss MUST leave the progress bar
  unchanged and queue that word for exactly one retry after all first attempts. Resolving the
  retry MUST advance the progress bar once for that word.
- **FR-009**: Word selection MUST use practice history to favor difficult words, include unseen
  words when available, and reduce the frequency of consistently recalled words.
- **FR-010**: The app MUST show an English prompt and accept an equivalent spoken Japanese
  reading from the selected deck.
- **FR-011**: The app MUST evaluate the deadline from the learner's speech time rather than
  transcription completion time. The two-minute round deadline takes precedence over the
  per-card timeout.
- **FR-012**: A correct first answer MUST settle the card and advance automatically. A first
  wrong answer or timeout MUST reveal the written form, furigana, and English meaning, pronounce
  the word, suspend recognition during playback, and queue exactly one retry after all first
  attempts in their original order.
- **FR-013**: A successful retry MUST settle the word as recovered. A second wrong answer or
  retry timeout MUST settle it as needing more practice.
- **FR-014**: Each distinct word MUST advance the progress bar exactly once when its final result
  is settled, regardless of whether it was correct first try, recovered, or missed twice.
- **FR-015**: The app MUST track current combo and highest combo for each session. Any miss MUST
  break current combo; a subsequent correct answer or retry can start or extend a new combo.
- **FR-016**: The app MUST provide an “I said this” correction for a misrecognized answer, and
  the correction MUST update the attempt result, combo, progress, and retry queue exactly once.
- **FR-017**: A recognition-service interruption before either deadline MUST preserve the current
  card and attempt count, MUST pause both the round clock and card response timer, MUST NOT count
  as a miss, and MUST leave combo, progress, and retry queue unchanged. When recognition becomes
  available, the learner MUST be able to resume that attempt and both clocks MUST continue from
  their remaining times. Silence while recognition is healthy MUST continue to count toward the
  8-second timeout.
- **FR-018**: A round MUST be considered finished when every distinct word has a settled result
  or the two-minute duration ends. A round MUST pass only when every distinct word was answered
  correctly within two minutes, including successful retries.
- **FR-019**: A perfect round MUST be identified separately and MUST require every distinct word
  to be correct on its first attempt.
- **FR-020**: Passing MUST unlock only the next tier for the selected JLPT deck, up to Tier 13;
  finishing without passing MUST leave that deck's tier unchanged.
- **FR-021**: The app MUST allow the learner to stop at any time. It MUST save completed
  attempts and Max Combo; an interrupted card MUST earn no additional miss and unseen words MUST
  remain unattempted.
- **FR-022**: Opening Report during a round MUST pause the round, microphone, and playback;
  returning MUST resume the same card and attempt state. The full Report UI MUST be deferred to
  Spec 003.
- **FR-023**: The app MUST persist completed-round outcomes needed by Spec 003, including card
  attempts, first-try versus retry result, correction details, timestamps or deadline context,
  final word outcome, current and highest combo, selected deck, tier, target, and finish/pass/
  perfect status.
- **FR-024**: Microphone audio and speech transcripts MUST NOT be written to logs. Timers,
  recognition, playback, and Combine subscriptions MUST stop or cancel when the round ends,
  stops, or is otherwise abandoned.
- **FR-025**: Changing one tier target MUST affect only future rounds at that tier and MUST NOT
  alter other tier targets, completed attempts, earned progress, or the current tier.
- **FR-026**: A completed round without a passed tier MUST remain eligible to contribute to the
  shared daily practice streak, while progression remains independent per JLPT deck.

### Key Entities *(include if data involved)*

- **Practice Tier**: One of 13 ordered tiers belonging independently to one JLPT deck, with an
  independently tunable card target.
- **Practice Session**: A prepared or started round for one deck and tier, with a distinct word
  set, two-minute deadline, lifecycle state, and finish outcome.
- **Card Attempt**: A first attempt or one retry for a word, including the spoken-answer result,
  whether it was corrected, the timing context, and the resulting word status.
- **Word Outcome**: The final result for one distinct word: correct first try, recovered on
  retry, or needing more practice after a second miss.
- **Practice Progress**: The deck-specific current tier, earned tier progression, completed
  session history, and shared daily streak contribution.
- **Session Result**: The completed, passed, perfect, stopped, or deadline-ended status plus
  saved attempts and Max Combo needed by later reporting.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: In acceptance testing, 100% of prepared rounds use the selected deck's current
  tier, select distinct words, show preparation progress, and keep the clock stopped until Start.
- **SC-002**: In acceptance testing, all 13 tiers use the configured initial targets from 10 to
  34 cards, and changing only Tier 3 from 14 to 15 changes only future Tier 3 sessions.
- **SC-003**: In acceptance testing, 100% of first wrong answers and silent 8-second timeouts
  leave progress unchanged and produce exactly one ordered retry; resolving each retry advances
  progress exactly once, including a retry timeout that settles the word as needing more practice.
- **SC-004**: In acceptance testing, a 12-card session with 11 first-try successes and one
  pending retry shows 11/12 progress; a successful retry before the deadline reaches 12/12 and
  passes, while a missed retry reaches 12/12 without passing and flags the word for practice.
- **SC-005**: In acceptance testing, 100% of recognition interruptions preserve the current card
  and attempt count, pause and resume both clocks from their remaining times, produce no miss,
  and leave combo, progress, and retry queue unchanged until resume; 100% of correction actions
  produce one consistent card, combo, progress, and queue result.
- **SC-006**: In acceptance testing, 100% of stopped, paused, and completed sessions preserve
  the required attempt and combo outcomes without counting an interrupted card as a miss.
- **SC-007**: In acceptance testing, progression for N1 and N3 can differ simultaneously, and
  passing one deck never changes the current tier of another deck.
- **SC-008**: In acceptance testing, a passed round unlocks exactly the next deck tier unless
  the deck is already at Tier 13; a finished but unpassed round unlocks no tier.
- **SC-009**: In acceptance testing, every tier and retry uses the configured initial 8-second
  response timeout from prompt visibility and microphone readiness, accepts speech finished
  within that window and before the two-minute round deadline despite later transcription, and
  rejects new answers after the two-minute round deadline.

## Assumptions

- Spec 001 supplies a complete locally saved deck containing written form, nullable reading,
  furigana where available, English meaning, and stable source IDs.
- A practice session initially contains at most the configured tier target and never duplicates a
  word in its initial selection; a missed word may appear once more as its sole retry.
- “Within two minutes” includes accepted first answers and successful retries whose speech event
  occurred before the round deadline.
- A first miss means a wrong accepted answer or silence through the full card timeout;
  recognition-service interruption is a recoverable non-miss that preserves the current attempt
  state and pauses both clocks until recovery.
- A correction is available only while the relevant attempt can still be changed and does not
  create a second progress event for the same word.
- The shared daily practice streak rules will be defined by a later feature, but this feature
  records whether a completed round may contribute to that streak.
- The initial per-card response timeout is 8 seconds for all tiers and retries, and remains in
  the same local configuration as the independently adjustable tier targets for later iPhone
  tuning.
- The project's constitution governs the architecture and resource ownership used to implement
  this feature; this specification defines user-visible behavior and acceptance.

## Out of Scope

- The full Report UI; only pausing, resuming, and report-required persisted outcomes are included.
- Deck download, deck refresh, or offline deck storage, which belong to Spec 001.
- Daily streak rules beyond recording completed-round contribution data.
- Reports, analytics presentation, reminders, and broader learning-history screens.
