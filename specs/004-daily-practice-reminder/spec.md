# Feature Specification: Optional Daily Practice Reminder

**Feature Branch**: `004-daily-practice-reminder`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Create Spec 004: Optional Daily Practice Reminder."

## Clarifications

### Session 2026-12-10

- Q: When should a practice attempt affect reminder eligibility? → A: Evaluate attempts recorded
  by the selected reminder time. An earlier qualifying attempt suppresses that day's pending
  reminder; a later attempt still counts as practice for the day but cannot cause a second reminder
  on that day, including after the reminder time is changed following delivery.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Configure a daily reminder (Priority: P1)

As a learner, I want to choose a daily reminder time from deck selection so that I can be
reminded to practice when I have not practiced that day.

**Why this priority**: Configuration is the foundation for an optional reminder and must remain
available without preventing normal practice.

**Independent Test**: From deck selection, enable a reminder, grant permission, choose a time,
then disable and change the time while verifying the displayed status and scheduled behavior.

**Acceptance Scenarios**:

1. **Given** reminders are disabled, **When** the learner enables them from deck selection,
   **Then** the app asks for notification permission before scheduling a reminder.
2. **Given** notification permission is granted, **When** the learner selects a daily time,
   **Then** the reminder is enabled for that local time and its status is visible from deck
   selection.
3. **Given** reminders are enabled, **When** the learner disables them, **Then** pending
   reminders are cancelled and no later reminder is delivered.
4. **Given** reminders are enabled at one time, **When** the learner changes the time, **Then**
   the previous schedule is replaced and at most one schedule remains active.
5. **Given** notification permission is denied, **When** the learner tries to enable reminders,
   **Then** the app explains that reminders are unavailable, shows the disabled status, and keeps
   deck selection and practice available.

---

### User Story 2 - Receive only a needed reminder (Priority: P1)

As a learner, I want the reminder to depend on whether I practiced today so that it does not
interrupt me after I have already made an attempt.

**Why this priority**: The reminder must reinforce daily practice without creating duplicate or
irrelevant notifications.

**Independent Test**: Configure a reminder, record attempts on different local calendar days,
and verify whether the daily reminder is delivered at the chosen time.

**Acceptance Scenarios**:

1. **Given** a reminder is enabled and no qualifying attempt has been recorded today, **When**
   the chosen local time arrives, **Then** one reminder is delivered for that day.
2. **Given** a reminder is enabled and a qualifying attempt has been recorded today, **When** the
   chosen local time arrives, **Then** no reminder is delivered for that day.
3. **Given** a reminder is set for 8:30 p.m., **When** the learner attempts one N3 word at 6:00
   p.m. and stops the round, **Then** Report shows “Practiced today” and no reminder fires at
   8:30 p.m., even if the learner usually practices N1.
4. **Given** the learner opens the app, views Report, or prepares a round without recording a
   word attempt, **When** the chosen time arrives, **Then** the reminder remains eligible.
5. **Given** no qualifying attempt is recorded before the chosen time, **When** the reminder has
   been delivered, **Then** no second reminder is delivered later that same local calendar day.
6. **Given** a reminder is set for 8:30 p.m., **When** the learner records an attempt at 8:25
   p.m., **Then** the pending reminder is suppressed; **when** the learner's first attempt is at
   8:35 p.m., **Then** the 8:30 reminder was valid, Report shows “Practiced today,” and no second
   reminder fires that day.

---

### User Story 3 - Start practice from a reminder (Priority: P1)

As a learner, I want tapping the reminder to return me to my last-selected deck so that I can
start practicing quickly without starting a round accidentally.

**Why this priority**: The reminder is useful only if it leads to the intended deck while
preserving the learner's control over microphone use and round timing.

**Independent Test**: Set a last-selected deck, tap a delivered reminder, and verify the deck
destination, readiness state, Start action, round clock, and microphone behavior.

**Acceptance Scenarios**:

1. **Given** a reminder is delivered, **When** the learner taps it, **Then** the app opens the
   last-selected JLPT deck.
2. **Given** the last-selected deck is ready, **When** the learner arrives from the reminder,
   **Then** the learner can start practice from that deck and the round clock and microphone do
   not begin before Start is tapped.
3. **Given** the last-selected deck is not ready, **When** the learner taps the reminder, **Then**
   the app explains that the deck is unavailable and keeps the learner in the app without
   activating a round or microphone.

### Edge Cases

- The learner denies notification permission. Reminders remain disabled, the status explains why,
  and deck selection, offline decks, Report, and practice remain usable.
- Permission was granted previously but is later revoked. The app shows reminders as unavailable
  and does not claim that a reminder is scheduled.
- The learner enables reminders without a selected time. The app requires a time before marking
  reminders enabled.
- The learner changes or disables reminders after a notification was scheduled but before it is
  delivered. The old pending reminder is replaced or cancelled, respectively.
- The learner records an attempt just before the chosen time. That attempt qualifies for the
  local calendar day and prevents the reminder from being delivered.
- With an 8:30 p.m. reminder, an 8:25 p.m. qualifying attempt suppresses the pending reminder;
  an 8:35 p.m. first attempt leaves the 8:30 reminder valid, marks Report as “Practiced today,”
  and does not permit another reminder that day.
- A round is stopped after at least one word attempt. The stopped round still qualifies as
  practiced today, regardless of which JLPT deck was used.
- A round is prepared but never started, or the app is opened or Report is viewed without an
  attempt. These actions do not qualify as practiced today.
- The local calendar day changes across midnight. Eligibility is evaluated using the learner's
  current local calendar day, and the next day may receive its own reminder.
- The learner taps a reminder while offline. The app opens the locally saved last-selected deck
  when it is available; otherwise it explains that the deck is not ready and does not start
  practice.
- The learner taps a reminder more than once. The app does not start more than one round or
  activate the microphone before Start.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The app MUST provide reminder controls from the deck selection screen to enable,
  disable, and change the daily reminder time.
- **FR-002**: Enabling reminders MUST request notification permission when permission has not yet
  been granted.
- **FR-003**: If notification permission is denied or unavailable, the app MUST show a clear
  user-facing status explaining that reminders are unavailable and MUST keep deck selection,
  saved offline decks, Report, and practice available.
- **FR-004**: The app MUST persist the learner's reminder enabled state and selected local time
  across app launches.
- **FR-005**: Changing the reminder time MUST replace the prior daily schedule, and disabling
  reminders MUST cancel pending reminders.
- **FR-006**: At the selected reminder time, the app MUST evaluate practice attempts recorded by
  that time in the learner's local calendar day. It MUST deliver a reminder only when no qualifying
  attempt was recorded by that time, and MUST deliver no more than one reminder for that local
  calendar day.
- **FR-007**: The app MUST use the same practiced-today rule as Spec 003: one recorded word
  attempt in any JLPT deck qualifies for the local calendar day, including an attempt in a round
  stopped early.
- **FR-008**: Opening the app, viewing Report, preparing a round, or any other action without a
  recorded word attempt MUST NOT qualify as practiced today.
- **FR-009**: A qualifying attempt in any JLPT deck recorded before the selected reminder time
  MUST suppress that day's pending reminder, regardless of the learner's usual or last-practiced
  deck. An attempt recorded after the reminder fires MUST still count as practice for the day but
  MUST NOT cause a second reminder, including if the reminder time is later changed.
- **FR-010**: Tapping a reminder MUST open the learner's last-selected JLPT deck.
- **FR-011**: If the last-selected deck is ready, the app MUST let the learner start practice
  from that deck, but MUST NOT begin the round clock or activate the microphone until the learner
  taps Start.
- **FR-012**: If the last-selected deck is unavailable or not ready, the app MUST explain the
  state and MUST NOT begin a round or activate the microphone.
- **FR-013**: Reminder delivery and suppression MUST continue to respect the learner's local
  calendar day when the app is not open.

### Key Entities *(include if feature involves data)*

- **Daily Reminder Preference**: The learner's enabled or disabled state, selected local time,
  and permission-related status.
- **Practice-Day Qualification**: The local calendar day and whether at least one recorded word
  attempt in any JLPT deck has occurred on that day.
- **Reminder Delivery**: The daily reminder eligibility and delivery state for a local calendar
  day, limited to at most one delivered reminder.
- **Last-Selected Deck**: The JLPT level most recently selected by the learner and the saved
  deck state used when a reminder is opened.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: In acceptance testing, learners can enable, disable, and change the reminder time
  from deck selection, with the displayed status matching the resulting schedule in 100% of
  tested cases.
- **SC-002**: In acceptance testing, eligibility uses attempts recorded by the selected reminder
  time: an earlier qualifying attempt delivers zero reminders, while no qualifying attempt by
  that time delivers one reminder at most. Across all schedule changes, no local calendar day
  delivers more than one reminder.
- **SC-003**: In acceptance testing, one recorded attempt in any JLPT deck, including a stopped
  round, marks Report as “Practiced today” regardless of whether it occurred before or after the
  reminder time. An attempt before the time suppresses the pending reminder; an attempt after a
  delivered reminder does not create a second reminder, regardless of the learner's usual deck.
- **SC-004**: In acceptance testing, app launch, Report viewing, and round preparation without
  an attempt never suppress a reminder or mark the learner as practiced today.
- **SC-005**: In acceptance testing, denying or revoking notification permission leaves deck
  selection, saved offline decks, Report, and practice usable in 100% of tested cases.
- **SC-006**: In acceptance testing, tapping a reminder opens the last-selected deck in 100% of
  tested cases; a ready deck reaches practice without starting the clock or microphone before
  Start.
- **SC-007**: In acceptance testing, disabling reminders cancels pending delivery, and changing
  the time leaves only the replacement schedule active.

## Assumptions

- Spec 003 remains the source of truth for the learner's local calendar day and practiced-today
  rule.
- A recorded word attempt is created only when a practice card receives an answer, timeout, or
  other settled attempt outcome; merely preparing or viewing a round is not an attempt.
- The operating system is responsible for presenting a delivered local notification when the
  learner has granted permission; the app is responsible for eligibility and schedule changes.
- The reminder is optional and has no effect on deck availability, offline access, progression,
  reports, or the ability to practice.
- The last-selected deck preference can be restored without a network connection when its saved
  deck is available.
- Only one daily reminder time is supported in this feature.
- Daily reminder scheduling does not include reminder history, snoozing, multiple reminder times,
  or reminder customization beyond the selected time.

## Out of Scope

- Timed practice-round rules, speech recognition, speech playback, and learning progression,
  which belong to Spec 002.
- Deck download, refresh, and offline vocabulary storage, which belong to Spec 001.
- Report presentation and mastery calculations, which belong to Spec 003.
- Multiple reminders per day, snooze actions, reminder sound or content customization, and
  reminder history.
