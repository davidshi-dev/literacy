# Spec 015: App Gate Practice (Cards Before Distracting Apps)

**Status**: Draft idea, not clarified or approved.
**Depends on**: 010-word-practice (sessions and checked cards).

The user picks apps they open too often. Opening one of them first asks a few word cards; once
they are answered, the app opens for a while before asking again. The pause breaks the reflex
and turns each urge to scroll into a short review.

## User Stories

- **US1 (P1) Choose which apps are gated**: FR-001, FR-002.
- **US2 (P1) Answer cards before a gated app opens**: FR-003–FR-007.
- **US3 (P2) See how often I was gated**: FR-008.

## Edge Cases

- To Learn list empty → the gate shows a short pause screen with a word from the daily word
  (016-daily-word) instead of cards.
- The user closes the gate without answering → the gated app stays closed.
- Several gated apps opened in a row → one answered gate covers all of them for the open window.
- Gating permission withdrawn in system settings → the app says gating is off and how to restore it.

## Requirements

- **FR-001**: The user picks gated apps (and app categories) from the system's app picker.
- **FR-002**: The user picks cards per gate (1–5, default 2) and the open window (5, 15 or 30
  minutes, default 15); gating can be paused for the rest of the day.
- **FR-003**: Opening a gated app outside its open window shows the gate instead of the app.
- **FR-004**: The gate runs a 010-word-practice session of the chosen length, using the enabled
  card kinds.
- **FR-005**: Answering every card opens the app for the open window; right and wrong answers both
  count, so the gate never traps the user.
- **FR-006**: The gate offers "Not now", which closes it and leaves the app closed.
- **FR-007**: Answers count as practice like any session.
- **FR-008**: Practice shows how many gates were passed and cards answered today and this week.

## Success Criteria

- **SC-001**: The gate appears within 1 s of opening a gated app.
- **SC-002**: A 2-card gate takes ≤ 20 s for a typical user.
- **SC-003**: No gated app opens outside its window without the gate (yes/no, over a week of use).

## Assumptions

- Which apps are gated and when they were opened stay on-device; gating sends nothing.

## Platform Notes (iOS)

- Gating uses the Screen Time API (Family Controls, a shield over chosen apps). A shield cannot
  show cards itself, so its button opens literacy (one sec uses a similar hand-off); research the
  exact flow before planning. Family Controls needs an Apple entitlement and, like every extension
  here, an App Group (paid Developer Program).
