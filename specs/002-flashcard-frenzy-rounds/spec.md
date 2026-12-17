# Feature Specification: Flashcard Frenzy Practice Rounds

**Feature Branch**: `002-flashcard-frenzy-rounds`

**Created**: 2026-12-09

**Status**: Implemented DEBUG prototype; live validation and native-model follow-up remain open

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
  the current card's `reading`, splitting alternatives on `、`, trimming whitespace, removing edge
  `～`, `〜`, or `~` placeholders, and normalizing katakana to hiragana. If reading is null and the
  written form is entirely kana, use the written form as the fallback. The live recognizer must
  deliver hiragana-only utterances; exact set membership is applied to complete utterances after
  the same normalization. Preserve small っ, voicing, and vowel length. Early nonmatches leave the
  response open, while repeated callbacks can credit an attempt only once.
- Q: What feedback should follow a scored attempt? → A: Every scored attempt shows feedback: green
  for correct, yellow for a first miss, and red for a second miss. Green keeps its existing cue,
  pronunciation, one-second hold, and automatic advance. Yellow/red play their cue and all listed
  readings, then remain available for Replay, “Hear my attempt”, “I said this”, and Next until the
  learner advances. A successful multiple-reading answer uses the matched reading; a miss displays
  all accepted readings. Capture and both clocks remain suspended throughout miss review.
- Q: How should retry and deadline completion behave with feedback? → A: **Superseded for miss
  review by Session 2026-12-16.** First misses remain pending until their ordered retry. A correct
  retry or second miss settles the word once. At 2:00 the round closes to new answers and freezes
  elapsed time, then resolves any eligible transcript and completes the current feedback state
  before showing the result. Green feedback retains its pronunciation and existing hold; yellow/red
  review remains until the learner taps Next, including on the final card. Playback callbacks,
  including late or duplicate callbacks, must not advance twice; Stop remains available throughout.

### Session 2026-12-10 — Multiple Readings and Spoken Corrections

- Q: How should multiple readings and later spoken corrections behave within one card's response window? → A: Derive Expected readings only from the vocabulary entry's `reading`, splitting on `、`, normalizing katakana to hiragana, and removing edge placeholders `～`, `〜`, and `~`. Accept complete alternatives such as あす and あした for 明日, and accept く for ～区 while pronouncing く. The live recognizer must emit the spoken result as hiragana; a kanji transcript such as 明日 is not converted or graded. Keep the original eight-second deadline across repeated speech and pauses; a nonmatching utterance, including a finalized nonmatch, leaves the attempt listening while time remains. Evaluate later utterances independently rather than matching cumulative text, require a complete spoken answer, and credit the card exactly once. A fragment such as あし must not credit a card expecting あし when it appears only as a partial transcript of あした.
- Q: How must a non-hiragana result be handled when its pronunciation cannot be independently supplied by the recognizer? → A: The production/Apple fallback keeps the attempt open without credit and does not manufacture kana from writtenForm or kanji. The DEBUG Fujie boundary supplies `result.kana`; the app normalizes that value to hiragana before grading. An unavailable evaluated reading is shown as `Reading unresolved` only after scoring.

### Session 2026-12-10 — Miss Settlement and Successful Reading Playback

- Q: When does a wrong utterance become a miss, and which reading is pronounced after a successful match? → A: A wrong utterance, including a finalized wrong utterance, leaves healthy recognition open until the original eight-second deadline. At that deadline, resolve eligible speech from the window using the existing round-deadline and transcription-grace rules; a first-attempt miss is yellow and queues one retry, while a retry miss is red and settles the word. A later correct utterance in the same window records one success and no retry. When a specific accepted reading is independently identified, pronounce that reading. An ambiguous written-form kanji transcript remains unresolved and does not credit; misses read all listed readings automatically and remain visible until the learner taps Next.

### Session 2026-12-10 — Independent Reading Evaluation

- Q: How should the grader compare expected and recognized Japanese readings? → A: Derive Expected independently from the JSON `reading` alternatives by splitting on `、`, trimming whitespace, removing edge `～`, `〜`, or `~` placeholders, and normalizing katakana to hiragana; retain the kana-only fallback when `reading` is null. Require the recognition boundary to supply each complete Evaluated utterance in hiragana, normalize it to hiragana, and credit only exact whole-word equality with Expected. A writtenForm match or kanji-to-kana post-conversion never credits. Add acceptance cases for 秋/あき, 青い/あおい, カメラ/かめら, 開く/あく after あき→あく correction, and unresolved non-hiragana output. DEBUG Heard remains hiragana-only, Evaluated is the derived reading or `Reading unresolved`, and Expected is revealed only after scoring.
- Q: What additional observed recognition cases and entry-specific alias must be captured? → A: Treat the active card as the only source of Expected; the same completed hiragana recognition result and alternatives MUST yield the same independently derived Evaluated reading or `Reading unresolved` regardless of which card is active. The active card's writtenForm, reading, and ordered alternatives MUST never fill a missing Evaluated reading. For the 秋 and 青い cards, credit only when the kana-emitting recognizer supplies あき or あおい, respectively; a non-hiragana 明日 result remains unresolved and listening until a complete hiragana utterance arrives. For the vocabulary entry displayed as “Ah!, Oh!”, accept complete ああ and あぁ but pronounce ああ; this alias is scoped to that entry and does not relax meaningful kana differences elsewhere.

### Session 2026-12-11 — Hiragana-only Recognition

- Q: What script must the live Japanese recognizer expose for partial and final speech results? → A: The DEBUG Fujie boundary exposes kana through `result.kana`, and the app normalizes it to hiragana. The Apple Speech fallback may return kanji and does not satisfy the DEBUG pronunciation-grading boundary; it must not be post-converted by the app. Native on-device inference remains a follow-up.
- Q: How should a hiragana-only spoken utterance be graded? → A: Compare each complete utterance exactly with the current card's accepted `reading` alternatives after katakana-to-hiragana normalization. A nonmatching utterance leaves the same attempt listening within its original eight-second window; a later matching utterance earns one green result and no retry. Partial prefixes, cumulative text, pauses, and repeated callbacks MUST NOT score the card early or reset either deadline.

### Session 2026-12-10 — Exact Retry Timing and Feedback Hold

- Q: How should repeated speech, scored feedback, and automatic advancement behave? → A: Keep an
  early nonmatch within the same attempt eligible for another answer during the full eight-second
  window. Green feedback retains its existing pronunciation, one-second hold, and automatic
  advance. Yellow/red feedback remains visible after its automatic reading until Next; Replay and
  “Hear my attempt” interrupt and restart audio, and Next cancels audio and advances once. Capture
  and both clocks remain suspended during the entire miss review. The next card receives a fresh
  full eight-second window only when it is visible and capture-ready.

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

### Session 2026-12-12 — Fujie DEBUG Prototype and Live Findings

- The DEBUG recognizer is Fujie Lab's `Speech2TextCascadeOffline` running on the Mac through a
  LAN-only service. It loads the exact gated Hugging Face model
  `fujielab/icefall_asr_csj_cejc_reazon_large_phn_writ_comp_ev_cascade_zipformer_offline_writaux_proncond`
  with the locally authenticated Hugging Face account. The phone sends one completed WAV attempt;
  the Mac returns `result.kana`; the phone retains the card's expected readings and performs
  grading locally. Model weights and credentials remain outside git. Native iPhone model
  conversion is explicitly deferred.
- `result.kana` is normalized to hiragana before it is shown as Evaluated/Heard or compared. The
  matcher accepts reading alternatives separated by `、`, `;`, or `；`, removes explanatory text
  after `（` or `(` for matching, strips edge `～`, `〜`, or `~` placeholders, and expands a
  long-vowel mark according to the preceding kana (`あー` matches `ああ`, `カー` matches `かあ`,
  and similarly for the other vowel rows). Small `っ`, voicing, and other meaningful kana
  differences remain significant.
- A reading such as `すくう（みずを〜）` therefore accepts `すくう`, and
  `やはり; やっぱり` accepts either `やはり` or `やっぱり`; the complete card text remains
  visible to the learner. `〜区` accepts `く` and `ク` after normalization.
- The selected deck keeps its history priority, but words within the difficult, unseen, and
  fallback buckets are shuffled so a kana-ordered source deck does not produce a run of words
  beginning with `あ`. Initial source IDs remain distinct; retry ordering remains unchanged.
- Feedback uses bundled DEBUG audio: correct answers play `RightAnswer.mp3` and do not read the
  result; first misses play `WrongYellow.mp3` and then read all listed readings; second misses
  play `WrongRed.mp3` and then read all listed readings. Green feedback uses its existing
  playback/hold and automatic advance. Yellow/red review keeps both clocks paused and capture
  suspended until Next, including silent decision time; its cue and automatic readings are
  distinct from Replay and “Hear my attempt.” Speech playback uses the slower DEBUG synthesis rate
  when synthesis is requested.
- Physical-iPhone testing showed the Fujie flow working for normal spoken answers, retry flow,
  feedback audio, consecutive rounds, and the reading cases above as reported during device
  testing. The DEBUG “Heard” field was also corrected so a delayed result from a prior attempt
  cannot overwrite the active card. Formal latency statistics, exhaustive physical coverage,
  and native on-device inference remain unverified.

### Session 2026-12-16 — Miss Review Audio and Manual Advancement

- Q: What controls and lifecycle should a settled yellow or red miss review provide? → A: Both
  miss cards show “Hear my attempt” alongside the furigana replay and “I said this” controls.
  The attempt control plays the most recent completed clip for the displayed Heard result at its
  original speed, even when recognition returned no reading; without a captured clip it is
  disabled and says “No attempt recorded.” Replay interrupts current audio and restarts the
  selected reading from the beginning. The automatic miss-cue reading does not count as a replay
  tap; replay speed alternates slow, normal, slow, normal, and the button labels the next speed.
  Next is immediate and idempotent: it cancels cue, automatic reading, or replay audio, advances
  once, and opens the round result instead when the round has ended. Capture and both clocks remain
  suspended throughout review. Attempt clips are retained only on the phone until the learner
  leaves the card or ends the round. “I said this” remains the explicit scoring correction.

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
7. **Given** the learner says a wrong word during a healthy first attempt, **Then** the same
   attempt remains open without another microphone tap while time remains. **When** the attempt
   reaches its 8-second deadline and any eligible speech from that window has been resolved,
   **Then** the app shows yellow feedback with the Japanese written form, furigana, and English
   meaning, pronounces the first listed reading, suspends recognition during playback, and queues
   the word for exactly one retry after all first attempts in their original order. Progress
   remains unchanged while the retry is pending.
8. **Given** a queued retry is answered correctly within its 8-second timeout, **When** the answer is accepted, **Then** the
   word settles as recovered, the progress bar advances once for that word, and the current combo
   can start or extend from the successful retry.
9. **Given** a queued retry receives a wrong utterance during healthy recognition, **Then** the
   retry remains open while time remains. **When** the retry reaches its 8-second deadline and any
   eligible speech from that window has been resolved, **Then** the word settles as needing more
   practice, red feedback is shown, the first listed reading is pronounced, the progress bar
   advances once for that word, and the word is flagged for practice.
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
    complete hiragana or katakana whole-word accepted reading, **Then** matching uses exact
    normalized set membership. For `回る、回す / まわる、まわす`, まわる, まわす, and マワス
    are accepted after normalization; a kanji-only candidate such as 回す is not converted or
    graded by borrowing the active card's reading. The fragment まわ is rejected. For `～君 / ～くん`,
    くん and クン are accepted but くんれん is rejected.
    The fragment まわ is rejected. For `～君 / ～くん`, くん and クン are accepted but くんれん
    is rejected.
14. **Given** the card is 踏む / ふむ, **When** an early candidate is not accepted and the
    learner says フム at second six, **Then** the early nonmatch leaves the window open, the later
    normalized reading earns one correct answer, no retry is queued, and green feedback pronounces
    ふむ once. For かまう with a null reading, かまう is the expected reading and is pronounced
    once when feedback is shown.
15. **Given** a first attempt, retry, or corrected attempt is scored, **When** its feedback is
   displayed, **Then** green, yellow, or red feedback shows the written form, available furigana,
   and English meaning. Green feedback follows the existing cue, playback, and one-second hold;
   yellow and red feedback remain visible after their cue and automatic reading finish until the
   learner taps the miss-card Next action.
16. **Given** a card is 踏む / ふむ and the microphone is healthy, **When** an early candidate is
   rejected and the learner says フム at second six, **Then** the response window remains open,
   the later reading is accepted once, green feedback pronounces ふむ once, and no retry is
   queued.
17. **Given** two consecutive initial cards are visible with capture ready, **When** the learner
   remains silent through each eight-second window, **Then** each card times out exactly once,
   shows yellow feedback, plays its cue and automatic reading, and waits for the learner to tap
   Next. The review clocks remain paused and capture remains suspended while the learner decides;
   after Next, the second card gets its own full eight-second window without another microphone
   tap, and progress remains 0/2 while both retries are pending.
18. **Given** one scored card is correct, one is a first miss, and one is a retry miss, **When**
   each result is shown, **Then** green feedback follows the existing automatic cue, playback,
   one-second hold, and advance, while yellow and red feedback each show Replay, “Hear my attempt,”
   “I said this,” and Next and remain until Next. A late or duplicate callback does not advance
   either miss review twice.
19. **Given** the learner misses a card after saying あき, pausing, and then saying あく, **When**
   the card is nevertheless marked missed, **Then** the review shows the Heard result belonging to
   the most recent completed clip and enables “Hear my attempt” for that clip. The learner hears
   the second clip at original speed, compares the returned recognition with the model reading,
   may tap “I said this,” and may tap “Replay slowly” followed by “Replay at normal speed.” **When**
   the learner taps Next halfway through that normal-speed reading, **Then** all current and queued
   review audio stops, exactly one next card appears, its clocks are no longer paused, and it has a
   fresh full eight-second answer window.
20. **Given** the current card is 明日 with readings あす and あした, **When** the learner says
   a wrong word, pauses, and then says あした before the eight-second deadline, **Then** the
   later utterance is evaluated independently, produces one green result, pronounces the
   applicable Japanese reading once, and advances only after playback and the existing
   one-second hold. **When** the learner repeats the scenario with あす, **Then** it also
   produces one green result without a retry.
21. **Given** the recognizer first reports あさ and later reports あした for an 明日 card,
   **When** both utterances occur within the same eight-second attempt, **Then** the later
   complete utterance is evaluated independently and may earn the card even if the recognizer
   exposes both in one cumulative result. **Given** a card expecting あし, **When** the only
   available result briefly contains あし as a partial prefix of あした but the complete
   utterance is あした, **Then** the card is not credited by the partial prefix.
   **Given** the recognizer supplies only the ambiguous written-form candidate 明日, **Then**
   the card remains open for independently resolved reading evidence or another utterance and
   does not receive credit from written-form equality alone.
22. **Given** the learner says only wrong utterances or remains silent while recognition is
   healthy, **When** the eight-second window expires, **Then** the normal timeout/miss path
   produces yellow feedback on a first attempt or red feedback on a retry; a wrong finalized
   utterance before the deadline does not consume the retry or settle the card early.
23. **Given** a first attempt accepts あし, **When** the learner says a wrong word at second two
   and then says あし at second six, **Then** the attempt records one first-attempt success,
   shows green feedback, pronounces あし once, and queues zero retries. **When** the learner
   repeats the attempt with only あした and lets the original window expire, **Then** it shows
   yellow feedback on a first attempt or red feedback on a retry.
24. **Physical-iPhone recognition check — pending**: Given the live recognizer is configured for
   hiragana-only output, **When** the learner speaks 秋 or 青い, **Then** every partial and final
   Heard value is hiragana and the completed utterance supplies あき or あおい directly for exact
   comparison with the active card's reading. Each matching card earns exactly one green result.
   **Given** an ambiguous or non-hiragana result is exposed by the recognizer, **Then** it MUST NOT
   be converted from kanji by the app or graded from writtenForm; the attempt remains listening
   for another independently emitted hiragana utterance within its original eight-second window.
   Physical-device verification remains pending.
25. **Given** the vocabulary entry displayed as “Ah!, Oh!”, **When** the learner provides the
   complete recognized form ああ or あぁ, **Then** both forms earn exactly one green result and
   feedback requests playback of ああ. This alias applies only to that entry; small kana, voicing,
   and vowel length remain meaningful for every other entry.
26. **Physical-iPhone check — pending**: Given a card expecting あし, **When** the learner says
   あし and stops, **Then** the device shows one green result and pronounces あし once. **When**
   the learner starts a fresh attempt for the same card, says あした, pauses, and then says あし
   before the original deadline, **Then** an intermediate あし transcript does not prematurely
   settle the card, the later complete answer produces one green result and one pronunciation of
   あし, zero retries are queued, and no additional microphone tap is needed. **When** the learner
   says only あした and lets the window expire, **Then** yellow appears on a first attempt or red
   appears on a retry.
27. **Physical-iPhone check — pending**: Given a card with writtenForm 開く and reading あく,
   **When** the learner says あき, pauses, then says あく before the original deadline, **Then**
   every Heard value is hiragana, あき leaves the card listening, あく earns exactly one green
   result, あく is pronounced once, and no retry is queued. A kanji transcript such as 悪く MUST
   never appear in Heard or be converted by the app to satisfy this scenario.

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
- A finalized nonmatching utterance is also not a miss while the original response window remains.
  The learner may speak again without tapping the microphone; pauses and later speech do not reset
  or extend either clock and do not consume the word's later retry.
- Recognition may expose a cumulative transcript containing multiple utterances. Complete
  utterances or available alternatives are evaluated independently rather than as one cumulative
  answer. A partial prefix must not credit a longer spoken word.
- Expected readings are derived only from the JSON `reading`: split on `、`, `;`, and `；`, trim
  whitespace, remove explanatory parenthetical text and edge `～`, `〜`, or `~` markers, normalize
  katakana to hiragana, and expand `ー` by the preceding kana's vowel row. A kana-only
  `writtenForm` is the fallback when `reading` is null. The DEBUG Fujie boundary supplies
  `result.kana`; the app normalizes it to hiragana before comparison. The Apple Speech fallback
  does not guarantee kana and must not post-convert kanji. Evaluated readings are complete
  utterances compared exactly with Expected; small `っ`, voicing, and vowel length remain
  meaningful. A wrong utterance leaves the attempt open, while a matching later utterance scores
  once. Native on-device inference and exhaustive physical verification remain follow-up work.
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
- Playback is interrupted or unavailable after a scored attempt. Green feedback retains its
  existing bounded recovery and automatic hold. Yellow/red review remains available until Next;
  Replay or “Hear my attempt” interrupts and restarts the selected audio, while Next cancels all
  current and queued audio. A late or duplicate completion callback cannot advance the round twice.
- A miss has no captured clip, or the latest completed clip has no recognized reading. “Hear my
  attempt” is disabled only in the former case and displays “No attempt recorded”; in the latter
  case it remains enabled and plays the clip while the displayed Heard state remains associated
  with that clip.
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
  record a timeout only after eligible speech finished within the window has been resolved.
  Speech finished within 8 seconds and before the two-minute round deadline
  MUST remain eligible even if transcription arrives later. An early or finalized nonmatch MUST
  leave the attempt open so the learner can speak again during the same response window; it MUST
  NOT score a miss while time remains. Pausing or speaking again MUST NOT reset, extend, or
  consume the card's original deadline or its later retry.
- **FR-008**: The app MUST select each distinct word from the chosen deck once in the initial
  card selection and MUST NOT repeat it there. A first miss MUST leave the progress bar
  unchanged and queue that word for exactly one retry after all first attempts. Resolving the
  retry MUST advance the progress bar once for that word.
- **FR-009**: Word selection MUST use practice history to favor difficult words, include unseen
  words when available, and reduce the frequency of consistently recalled words. Within each
  priority bucket, the initial selection MUST be shuffled so a source deck ordered by kana does
  not create a predictable run of words beginning with the same sound. Missed-word priority and
  ordered retries MUST remain intact.
- **FR-010**: The app MUST show an English prompt and require the live Japanese recognition boundary
  to return the Fujie model's independent `result.kana` for each completed utterance. The app
  MUST normalize katakana to hiragana before displaying Heard/Evaluated or grading; a kanji-only
  result MUST remain unresolved and MUST NOT be converted using the card. Complete utterances
  MUST be compared exactly with current JSON `reading` alternatives after splitting on `、`, `;`,
  and `；`, trimming, removing edge `～`, `〜`, or `~` markers, and ignoring explanatory text
  after `（` or `(` for matching. A reading such as `すくう（みずを〜）` therefore accepts
  `すくう`. If reading is null and writtenForm is entirely kana, writtenForm MUST be the fallback
  Expected reading.
  A nonmatching complete utterance MUST leave the same attempt listening within its original
  eight-second window; a later matching utterance MUST earn one credit without resetting either
  deadline. A long-vowel mark MUST expand according to the preceding kana, so `あー` matches
  `ああ` and `カー` matches `かあ`; small っ, voicing, and other meaningful kana differences
  MUST remain meaningful. Partial prefixes, cumulative transcript text, writtenForm equality,
  and repeated callbacks MUST NOT award credit. `やはり; やっぱり` MUST accept either complete
  reading, and `〜区` MUST accept `く` or `ク` after normalization. The current Apple Speech
  adapter does not guarantee independent kana output, so the Fujie kana-emitting recognition
  boundary is required for this DEBUG prototype; native on-device conversion remains deferred.
  For the vocabulary entry displayed as “Ah!, Oh!”, complete ああ and あぁ MUST both be accepted and MUST
  use ああ for playback; this alias is entry-scoped.
- **FR-011**: The app MUST evaluate the deadline from the learner's speech time rather than
  transcription completion time. The two-minute round deadline takes precedence over the
  per-card timeout.
- **FR-012**: Every scored attempt MUST show feedback: green for correct, yellow for a first
  miss, and red for a second miss. Feedback MUST reveal the written form, available furigana,
  and English meaning. A correct result MUST stop the card timer, show green feedback, play
  `RightAnswer.mp3`, and advance automatically after the existing hold without reading the result.
  A first miss MUST stop the card timer, show yellow feedback, play `WrongYellow.mp3`, then read
  all listed readings in displayed order, and remain visible until the learner taps the miss-card
  Next action. A second miss MUST do the same with red feedback and `WrongRed.mp3`. Yellow and
  red cards MUST provide “Hear my attempt”, the furigana replay control, “I said this”, and Next.
  The furigana replay button MUST label the next action as “Replay slowly” or “Replay at normal
  speed”; its first tap is slow, its second normal, and later taps alternate. The automatic reading
  MUST NOT count as a tap and the sequence MUST reset for each new miss.
  “Hear my attempt” MUST play the most recent completed attempt clip associated with the displayed
  Heard result at original speed, even when that attempt has no recognized reading. If no clip was
  captured, the control MUST be disabled and display “No attempt recorded.” Either playback control
  MUST interrupt current audio and restart its selected audio from the beginning. Next MUST stop
  current and queued feedback audio and advance exactly once, including when audio is playing; if
  the round has ended, it MUST open the round result. Late playback callbacks and rapid duplicate
  taps MUST have no additional effect.
  For multiple readings, a successful answer MUST use the specific independently matched reading
  when speech playback is requested. If the only usable transcript is an unresolved written-form
  kanji, the attempt MUST NOT be credited or pronounced as a success; if the attempt later becomes
  a miss, the miss MUST use the first listed reading. A miss MUST display all accepted readings.
  For a kana-only entry with null reading, the written form MUST be used. Recognition MUST be
  suspended and both clocks MUST remain paused throughout yellow/red review, including silent
  decision time and all audio. Attempt clips MUST remain temporarily on the phone only until the
  learner leaves the card or ends the round. A first miss MUST queue exactly one retry after all
  first attempts in original order; review controls MUST NOT change the miss count or retry order.
- **FR-013**: A successful retry MUST settle the word as recovered. A wrong utterance during a
  healthy retry MUST remain open until the original eight-second deadline. After eligible speech
  is resolved at that deadline, a retry miss or retry timeout MUST settle the word as needing more
  practice.
- **FR-014**: Each distinct word MUST advance the progress bar exactly once when its final result
  is settled, regardless of whether it was correct first try, recovered, or missed twice.
- **FR-015**: The app MUST track current combo and highest combo for each session. Any miss MUST
  break current combo; a subsequent correct answer or retry can start or extend a new combo.
- **FR-016**: The app MUST provide an “I said this” correction for a misrecognized answer, and
  the correction MUST update the attempt result, combo, progress, and retry queue exactly once.
  On a miss review, the correction MUST apply to the displayed Heard result and its associated
  most recent completed attempt clip; “Hear my attempt” remains playback-only and MUST NOT score
  or alter the recorded miss by itself.
- **FR-017**: A recognition-service interruption before either deadline MUST preserve the current
  card and attempt count, MUST pause both the round clock and card response timer, MUST NOT count
  as a miss, and MUST leave combo, progress, and retry queue unchanged. When recognition becomes
  available, the learner MUST be able to resume that attempt and both clocks MUST continue from
  their remaining times. Silence while recognition is healthy MUST continue to count toward the
  8-second timeout.
- **FR-018**: A round MUST be considered finished when every distinct word has a settled result
  or the two-minute duration ends. At 2:00 it MUST close to new answers and freeze elapsed time,
  then resolve any eligible outstanding transcript and finish the current feedback state before
  showing the result. Green feedback retains its existing pronunciation and one-second hold;
  yellow/red review requires the learner's miss-card Next action, which may open the round result.
  A round MUST pass only when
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
- **SC-003**: In acceptance testing, 100% of healthy wrong utterances remain open until the
  original eight-second deadline. At that deadline, eligible speech is resolved before scoring:
  a first-attempt miss leaves progress unchanged and produces exactly one ordered retry, while a
  retry miss settles the word as needing more practice and advances progress exactly once. A
  later correct utterance within the original window produces one success and zero retries.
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
- **SC-010**: In acceptance testing, the live recognition boundary exposes hiragana-only partial
  and final Fujie `result.kana` values are normalized to hiragana for DEBUG Heard values;
  kanji such as 悪く is unresolved and is never post-converted by the app. Whole-word matching
  derives Expected only from `reading`, supports `、`/semicolon alternatives, strips edge
  placeholders and parenthetical annotations, expands `ー` by vowel row, normalizes katakana to
  hiragana, and uses the kana-only null-reading fallback. Complete utterances are compared by
  exact normalized equality: 開く accepts あく but not あき, 秋 accepts あき, 青い accepts あおい,
  and カメラ accepts かめら or its katakana equivalent. An early wrong utterance remains open for
  a later correct utterance in the same eight-second window; the あき→pause→あく case produces
  one green result and no retry. Partial prefixes and cumulative text never score, pauses do not
  reset the deadline, and each attempt is credited at most once. ～区 accepts く, `すくう
  （みずを〜）` accepts すくう, and `やはり; やっぱり` accepts either reading. The Fujie flow
  and representative retry/multiple-reading cases were observed on a physical iPhone; exhaustive
  scenario coverage and formal latency measurement remain open.
- **SC-011**: In acceptance testing, every scored first attempt, retry, and correction produces
  the appropriate feedback cue. Green feedback remains visible through playback and advances
  exactly once after the existing hold. Yellow/red review plays its cue and automatic readings,
  remains visible until the learner taps Next, exposes Replay, “Hear my attempt”, “I said this”,
  and Next, and advances exactly once even when Next is tapped during any cue, automatic reading,
  or replay. A green-then-yellow-then-red retry flow requires no further microphone tap and
  completes with the correct pass/fail outcome.
- **SC-012**: In acceptance testing, an early or finalized nonmatch leaves the same attempt open
  for a later accepted complete utterance within the original eight seconds, without resetting
  either clock or consuming the retry; cumulative recognition text is split into independently
  evaluated utterances and partial prefixes cannot score. Two consecutive silent cards each time
  out exactly once, produce their own feedback, and give the next card a fresh full eight-second
  window.
- **SC-013**: With a controllable clock, green feedback remains visible 0.9 seconds after
  playback or bounded recovery completes and advances exactly once at 1.0 second. Yellow/red
  feedback has no automatic advance timer: both clocks remain paused and capture remains suspended
  until Next. Replay alternates slow and normal reading playback, “Hear my attempt” replays the
  selected latest clip at original speed, and late/duplicate callbacks or rapid Next taps have no
  additional effect.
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
- A first miss is settled only when a healthy attempt reaches its full card timeout after eligible
  speech from the window is resolved. A wrong utterance before that deadline is not itself a miss;
  a later correct utterance in the same window records one first-attempt success and no retry. A
  first-attempt miss queues one retry, while a retry miss settles the word. Recognition-service
  interruption is a recoverable non-miss that preserves the current attempt state and pauses both
  clocks until recovery.
- The selected vocabulary collection name is presentation-only navigation context; practice tier
  progression remains independently stored per JLPT deck.
- Expected is a set of whole-word alternatives derived only from the card's JSON `reading` as
  specified in FR-010. The DEBUG Fujie boundary supplies complete `result.kana` utterances;
  both sides are normalized to hiragana, and normalization does not erase meaningful small っ,
  voicing, or vowel length. Complete utterances are evaluated independently. A non-hiragana
  Apple Speech result is not converted or matched from writtenForm and remains unresolved until
  another complete kana utterance arrives. The DEBUG prototype uses Fujie over the Mac LAN;
  native on-device inference and exhaustive physical verification remain follow-up work.
- Every scored attempt produces one feedback state. Green uses the matched reading on success and
  retains its existing cue/pronunciation and one-second hold before automatic advance. A miss plays
  its cue and all listed readings automatically, then remains visible until Next or “I said this”;
  an unresolved written-form kanji transcript does not produce a success pronunciation. Capture and
  both clocks remain suspended throughout miss review, including silent decision time.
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
