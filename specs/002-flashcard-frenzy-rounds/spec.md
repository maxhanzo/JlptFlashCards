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

### Session 2026-12-10 — Navigation, Reading Matching, and Feedback

- Q: What title and start behavior should practice use? → A: Use the selected vocabulary
  collection as the title throughout preparation, listening, feedback, and retries, such as
  “JLPT N1” or “JLPT N3”; this title does not represent or control practice tier progression.
  Show the first English prompt with one microphone Start action while both clocks and capture are
  idle. Once capture is ready, that tap starts listening, the two-minute round, and the first
  eight-second response window. Every later prompt starts its own response window automatically
  only after it is visible and ready for speech.
- Q: How should spoken answers be graded? → A: Build accepted whole-word Japanese readings from
  the current card's reading, splitting alternatives on `、`, trimming whitespace, removing an
  edge `～` or `~` placeholder, and normalizing katakana to hiragana. If reading is null and the
  written form is kana, use the written form. Apply the same normalization to recognition
  candidates and use exact set membership, including available transcription alternatives.
  Preserve small っ, voicing, and vowel length. An unambiguous writtenForm/reading pair can map a
  kanji candidate; corresponding alternative lists may be paired in order only when unambiguous.
  Several readings alone do not establish which reading a kanji spelling represents. Early
  nonmatches leave the response open, while repeated callbacks can credit an attempt only once.
- Q: What feedback should follow a scored attempt? → A: Every scored attempt shows feedback and
  pronounces the Japanese reading exactly once: green for correct, yellow for a first miss, and
  red for a second miss. Feedback shows the written form, available furigana, and English meaning,
  remains visible until pronunciation finishes or bounded recovery runs, then holds for one full
  second before advancing automatically. A successful multiple-reading answer uses the matched
  reading; a miss uses the first listed reading and displays all accepted readings. Capture is
  suspended during playback and the hold, and the next card starts listening only when it is ready.
- Q: How should retry and deadline completion behave with feedback? → A: First misses remain
  pending until their ordered retry. A correct retry or second miss settles the word once. At
  2:00 the round closes to new answers and freezes elapsed time, then resolves any eligible
  transcript and completes the final scored card's pronunciation before showing the result.
  Playback callbacks, including late or duplicate callbacks, must not advance twice; Stop remains
  available throughout.

### Session 2026-12-10 — Exact Retry Timing and Feedback Hold

- Q: How should repeated speech, scored feedback, and automatic advancement behave? → A: Keep an
  early nonmatch within the same attempt eligible for another answer during the full eight-second
  window. For every scored attempt, reveal the answer, pronounce exactly once, and keep the green,
  yellow, or red feedback visible until pronunciation finishes or bounded recovery occurs; then
  hold that feedback for one full second before advancing. This applies to the final card as well.
  Capture is suspended during pronunciation and the hold, and the next card receives a fresh full
  eight-second window only when it is visible and capture-ready.

### Session 2026-12-10 — Result Navigation and Consecutive Rounds

- Q: What actions and progression should follow round finalization? → A: Save the session result,
  every word's first-attempt and retry outcomes, and earned progression for the selected deck;
  apply promotion exactly once independently of the result action. Show Close beside Next for a
  perfect pass or pass with recovery, and beside Retry for an incomplete or unsuccessful round.
  Next advances one tier (capped at Tier 13); Retry keeps the same tier. Next uses missed words
  first after a recovery pass, while Retry uses missed words first, then fills with fresh words;
  a perfect pass uses fresh words excluding the previous round when the deck permits. Close
  returns to deck selection, and reopening a deck uses its saved progression and result. Next,
  Retry, and manual deck selection share one fresh-round preparation flow with a new round ID,
  distinct initial IDs, an idle first card, and Start. The prior round releases all capture,
  playback, timer, and subscription resources before the next round acquires them, and stale
  callbacks cannot affect the new round.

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
   **Then** the navigation title uses the selected collection name, such as “JLPT N1”, and the
   first English prompt and one microphone Start action are visible while capture, the two-minute
   clock, and the card clock remain idle.
3. **Given** the selected deck is N1 at Tier 1, **When** the learner starts a round, **Then**
   the session uses N1's current Tier 1 target of 10 cards and, once capture is ready, one tap on
   Start begins listening, the two-minute clock, and the first eight-second response window.
4. **Given** a deck has practice history, **When** a session is prepared, **Then** it favors
   difficult words, includes unseen words when available, and reduces the frequency of words
   the learner recalls consistently.
5. **Given** the learner has progression in N1 and a different progression in N3, **When** a
   round is prepared for either deck, **Then** each session uses that deck's own current tier.
6. **Given** the selected deck contains fewer distinct words than the configured tier target,
   **When** the round is prepared, **Then** every available word is selected once for the initial
   pass, the actual target is recorded, and any first miss still receives exactly one retry.
7. **Given** the learner changes from an N1 round to an N3 round, **When** preparation,
   listening, feedback, or a retry is shown, **Then** the navigation title remains the selected
   collection name (“JLPT N1” or “JLPT N3”), and changing that title does not change either deck's
   independent practice tier.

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
5. **Given** a spoken answer is correct, **When** it is accepted, **Then** the app shows green
   feedback, pronounces the accepted Japanese reading once, holds the feedback for one full second
   after pronunciation finishes, and the next card begins automatically without another microphone
   tap.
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
13. **Given** the current card's reading contains alternatives, **When** the learner provides a
    whole-word accepted reading, **Then** matching uses exact normalized set membership. For
    `回る、回す / まわる、まわす`, まわる, まわす, and マワス are accepted and the candidate 回す
    maps to まわす; the fragment まわ is rejected. For `～君 / ～くん`, くん and クン are accepted
    but くんれん is rejected.
14. **Given** the card is 踏む / ふむ, **When** an early candidate is not accepted and the
    learner says フム at second six, **Then** the early nonmatch leaves the window open, the later
    normalized reading earns one correct answer, no retry is queued, and green feedback pronounces
    ふむ once. For かまう with a null reading, かまう is the expected reading and is pronounced
    once when feedback is shown.
15. **Given** a first attempt, retry, or corrected attempt is scored, **When** its feedback is
   displayed, **Then** green, yellow, or red feedback shows the written form, available furigana,
   and English meaning, pronounces the applicable Japanese reading exactly once, and remains
   visible through pronunciation. **When** pronunciation completes or bounded playback recovery
   occurs, **Then** a one-second hold begins; the next ready prompt appears exactly once after the
   hold, without another microphone tap, and receives a fresh full eight-second response window.
16. **Given** a card is 踏む / ふむ and the microphone is healthy, **When** an early candidate is
   rejected and the learner says フム at second six, **Then** the response window remains open,
   the later reading is accepted once, green feedback pronounces ふむ once, and no retry is
   queued.
17. **Given** two consecutive initial cards are visible with capture ready, **When** the learner
   remains silent through each eight-second window, **Then** each card times out exactly once,
   shows yellow feedback, pronounces its miss reading once, and advances automatically after its
   pronunciation and one-second hold. The second card gets its own full eight-second window
   without another microphone tap, and progress remains 0/2 while both retries are pending.
18. **Given** one scored card is correct, one is a first miss, and one is a retry miss, **When**
   each result is shown, **Then** green, yellow, and red feedback each reveal the answer and
   pronounce the applicable reading exactly once, including the final red card. With a
   controllable clock, feedback remains visible 0.9 seconds after playback completion and
   advances once at 1.0 second; a late or duplicate callback does not advance it again.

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
8. **Given** a round contains cards that produce a correct first attempt, a first miss, and a
   second miss on the retry, **When** the learner starts once and lets each feedback state finish,
   **Then** green feedback is followed by yellow feedback and then red retry feedback, the next
   card listens automatically after each pronunciation, and no microphone tap is needed between
   cards. The round finishes without passing if the red word is settled.
9. **Given** a round is finalized, **When** its result is saved, **Then** the session result,
   every selected word's first-attempt and retry outcomes, and the selected deck's earned tier
   progression are persisted before result navigation is offered. Promotion is applied exactly
   once regardless of whether the learner taps Next or Close, and the existing Retry or Exit
   recovery remains available if saving fails.
10. **Given** every selected word is correct on its first attempt, **When** the result is shown,
    **Then** it is a perfect pass with Close and Next actions. **When** Next is tapped, the next
    tier is prepared with fresh words and excludes the prior round's words when the deck permits.
11. **Given** every selected word is correct and at least one was recovered on retry, **When**
    the result is shown, **Then** it is a pass with recovery with Close and Next actions. **When**
    Next is tapped, the next tier is prepared with words missed on the first attempt first, then
    fresh words. **Given** a round is incomplete or unsuccessful, including Stop or timeout,
    **When** the result is shown, **Then** it has Close and Retry actions; Retry prepares the
    same tier with missed words first, then fresh words, and unattempted words have no miss.
12. **Given** a pass occurs at Tier 13, **When** the result is shown, **Then** Next prepares
    another Tier 13 round rather than unlocking Tier 14. **Given** N5 Tier 2 is passed perfectly
    and the learner taps Close, **When** N5 is reopened, **Then** Tier 3 is ready with fresh
    words. **Given** N5 Tier 2 is passed after recovering one word and the learner taps Next,
    **Then** Tier 3 includes that missed word once. **Given** a word is missed twice and Retry
    is tapped, **Then** the same tier includes that missed word once.
13. **Given** the learner uses Next, Retry, or manually selects the same deck after Close,
    **When** preparation completes, **Then** the shared preparation flow creates a new round ID,
    a distinct initial selection with no duplicate source IDs, an idle first card, and one
    microphone Start action. Capture begins only on Start, after the preceding round has released
    capture, playback, timers, and subscriptions; late callbacks from the preceding round cannot
    interrupt the new round. On a physical iPhone, each consecutive round acquires the microphone
    and accepts a spoken first-card answer without relaunching.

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
- An early nonmatch is not a miss. The learner may speak again during the same attempt until the
  eight-second response window or round deadline, and only an accepted answer, healthy silence,
  or an actual scored failure settles the attempt.
- The learner reaches the two-minute round deadline while a card is active. The round finishes
  according to the current card's last spoken event; no answer spoken after the round deadline
  counts, even if that card's 8-second response window has not expired. Elapsed time freezes at
  2:00, eligible outstanding transcription is resolved, and the final scored card's feedback
  pronunciation completes, its one-second feedback hold elapses, and the result is shown.
- The English prompt is visible and the microphone is ready, but the two-minute round deadline
  arrives before the card's 8-second response timeout. The round limit takes precedence and the
  card cannot produce a new eligible answer afterward.
- A first miss occurs near the round deadline. The app does not begin a retry that cannot be
  evaluated within the round deadline, and it preserves the completed attempts.
- Playback is interrupted or unavailable after a scored attempt. The result remains settled,
  recognition remains suspended while playback is active, and bounded recovery lets the learner
  continue if playback cannot start or complete. Bounded recovery starts the one-second hold;
  a late or duplicate completion callback cannot advance the round twice.
- A result action is tapped more than once or a late callback repeats finalization. The saved
  session and deck promotion are idempotent: promotion occurs at most once, and only one Next or
  Retry round is prepared.
- The learner taps Close, Next, Retry, or selects a deck immediately after a result. The prior
  round must finish releasing its resources before the new preparation owns them; its late
  callbacks cannot change the new round's state or microphone availability.
- A perfect pass, a recovery pass, an unsuccessful round, and a Tier 13 pass have different
  result actions and preparation rules as described in User Story 3. Close returns to deck
  selection; reopening a deck restores that deck's progression and previous result.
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
  show a loading state until preparation completes. The selected vocabulary collection MUST be
  the navigation title throughout preparation, listening, feedback, and retries; this title MUST
  not determine practice tier progression.
- **FR-003**: The app MUST keep the round clock stopped until the learner taps Start, then MUST
  enforce a two-minute duration for every tier. The first English prompt and the single
  microphone Start action MUST be visible while capture and both clocks are idle. Once capture is
  ready, that tap MUST start listening, the round clock, and the first card's response window;
  each subsequent prompt MUST listen automatically only after it is visible and speech-ready.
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
  MUST remain eligible even if transcription arrives later. An early nonmatch MUST leave the
  attempt open so the learner can speak again during the same response window; it MUST NOT score
  a miss.
- **FR-008**: The app MUST select each distinct word from the chosen deck once in the initial
  card selection and MUST NOT repeat it there. A first miss MUST leave the progress bar
  unchanged and queue that word for exactly one retry after all first attempts. Resolving the
  retry MUST advance the progress bar once for that word.
- **FR-009**: Word selection MUST use practice history to favor difficult words, include unseen
  words when available, and reduce the frequency of consistently recalled words.
- **FR-010**: The app MUST show an English prompt and accept an equivalent whole-word Japanese
  reading from the selected deck. It MUST construct accepted readings by splitting the current
  JSON reading on `、`, trimming whitespace, stripping an edge `～` or `~`, and normalizing
  katakana to hiragana. If reading is null and writtenForm is kana, writtenForm MUST be used.
  Recognition candidates MUST receive the same normalization, and available alternatives MUST be
  evaluated with exact set membership. Small っ, voicing, and vowel length MUST remain meaningful.
  An unambiguous writtenForm/reading pair MAY map a kanji candidate; alternative fields MAY be
  paired in order only when unambiguous. A multi-reading kanji spelling without such evidence MUST
  NOT be accepted as a chosen reading. An early nonmatch MUST leave the response window open, and
  an attempt MUST be credited at most once across candidates and callbacks.
- **FR-011**: The app MUST evaluate the deadline from the learner's speech time rather than
  transcription completion time. The two-minute round deadline takes precedence over the
  per-card timeout.
- **FR-012**: Every scored attempt MUST show feedback: green for correct, yellow for a first
  miss, and red for a second miss. Feedback MUST reveal the written form, available furigana,
  and English meaning and MUST pronounce the Japanese reading exactly once. For multiple readings,
  a successful answer MUST use the matched reading; a miss MUST use the first listed reading and
  display all accepted readings. For a kana-only entry with null reading, the written form MUST
  be used. Recognition MUST be suspended during playback. Feedback MUST remain visible until
  pronunciation finishes or bounded recovery runs. The app MUST then hold the feedback for one
  full second before showing the next prompt; this applies to green, yellow, red, and the final
  scored card. Capture MUST remain suspended during playback and the hold. A late or duplicate
  callback MUST NOT advance twice. The next prompt MUST begin listening only when ready and MUST
  receive a fresh full eight-second response window. A first miss MUST queue exactly one retry
  after all first attempts in original order.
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
  or the two-minute duration ends. At 2:00 it MUST close to new answers and freeze elapsed time,
  then resolve any eligible outstanding transcript and finish pronunciation plus the one-second
  feedback hold for the final scored card before showing the result. A round MUST pass only when
  every distinct word was answered correctly within two minutes, including successful retries.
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
- **FR-027**: On finalization, the app MUST persist the session result, each selected word's
  first-attempt and retry outcomes, and earned progression for the selected JLPT deck. Promotion
  MUST be applied exactly once and MUST NOT depend on which result action is tapped. Existing
  save-failure recovery MUST retain the in-memory result and offer Retry or Exit.
- **FR-028**: The result screen MUST show Close beside exactly one primary action. A perfect pass
  and a pass with recovery MUST show Next; an incomplete or unsuccessful result, including Stop
  or timeout, MUST show Retry. Close MUST return to deck selection. Next MUST advance one tier and
  Retry MUST retain the same tier; progression MUST remain independent for N1 through N5 and MUST
  cap at Tier 13, where a pass offers another Tier 13 round.
- **FR-029**: Next, Retry, and manual deck selection MUST use the same fresh-round preparation
  flow. Next after a perfect pass MUST prefer fresh words and exclude the previous round's words
  when the deck permits. Next after a recovery pass MUST select words missed on the first attempt
  before filling with fresh words. Retry MUST select missed words before filling with fresh words.
  Each flow MUST create a new round ID, select distinct initial source IDs, show an idle first card
  with one microphone Start action, and begin capture only after Start.
- **FR-030**: Before a subsequent round acquires capture, playback, timers, or subscriptions, the
  preceding round MUST release all of them. Late callbacks from a prior round MUST be ignored and
  MUST NOT interrupt, score, or alter the new round.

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
- **SC-010**: In acceptance testing, whole-word reading matching accepts every listed example
  exactly after normalization, rejects fragments and unsupported ambiguous kanji mappings, leaves
  early nonmatches open, and credits each attempt at most once across alternatives and callbacks.
- **SC-011**: In acceptance testing, every scored first attempt, retry, and correction produces
  exactly one appropriate feedback pronunciation, remains visible through playback, and advances
  exactly once after playback or bounded recovery plus a one-second hold. A green-then-yellow-
  then-red retry flow requires no further microphone tap and completes with the correct pass/fail
  outcome.
- **SC-012**: In acceptance testing, an early nonmatch leaves the same attempt open for a later
  accepted answer within eight seconds, while two consecutive silent cards each time out exactly
  once, produce their own feedback, and give the next card a fresh full eight-second window.
- **SC-013**: With a controllable clock, feedback remains visible 0.9 seconds after playback or
  bounded recovery completes and advances exactly once at 1.0 second for green, yellow, and red
  feedback, including the final card; late and duplicate callbacks have no additional effect.
- **SC-014**: In acceptance testing, perfect passes, recovery passes, and incomplete or
  unsuccessful rounds show the correct Close plus Next or Retry actions; promotion is persisted
  exactly once independently of the selected action, and Tier 13 never unlocks Tier 14.
- **SC-015**: In acceptance testing, Next and Retry prepare the specified missed/fresh word
  selection at the correct tier, with a new round ID, no duplicate initial source IDs, an idle
  first card, and Start required before capture. Closing and reopening N5 after a perfect Tier 2
  pass restores Tier 3 with fresh words; a recovery pass includes its missed word once; Retry
  includes a twice-missed word once.
- **SC-016**: In consecutive-round testing, Next, Retry, and Close followed by selecting the
  same deck release the prior round's resources before acquisition by the next round. Late
  callbacks cannot interrupt it, and on a physical iPhone each next Start acquires the microphone
  and accepts a spoken first-card answer without relaunching.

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
- The selected vocabulary collection name is presentation-only navigation context; practice tier
  progression remains independently stored per JLPT deck.
- A reading is a set of whole-word alternatives derived from the card reading as specified in
  FR-010. Katakana normalization does not erase meaningful small っ, voicing, or vowel length.
  Only unambiguous deck evidence can map a kanji candidate to a reading.
- Every scored attempt produces one feedback pronunciation. Multiple readings use the matched
  reading on success and the first listed reading on a miss; capture is suspended while it plays.
  The next prompt does not begin until pronunciation completes or bounded recovery runs and the
  one-second feedback hold elapses.
- A correction is available only while the relevant attempt can still be changed and does not
  create a second progress event for the same word.
- Finalization is idempotent. The saved result, attempt details, and deck-specific promotion are
  committed once before result actions continue; a save failure retains the in-memory result for
  Retry or Exit recovery.
- Result actions use one shared preparation path. A perfect pass excludes prior words when the
  deck has enough alternatives; recovery passes and unsuccessful rounds prioritize their missed
  words, and all remaining initial selections are fresh where possible.
- Close returns to deck selection without discarding the saved result. Reopening a deck restores
  its own progression and previous result, independently of every other JLPT deck.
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
