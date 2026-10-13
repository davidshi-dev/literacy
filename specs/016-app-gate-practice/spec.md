# Spec 016: App Gate Practice (Cards Before Distracting Apps)

**Status**: Draft idea, not clarified or approved. **Depends on**: word practice (sessions).

The user picks apps they open too often. Opening one of them first asks a few word cards; once they
are answered, the app opens for a while before asking again. The pause breaks the reflex and
turns each urge to scroll into a short review, as the one sec app does.

## User Stories

- **US1 (P1) Choose which apps are gated**: FR-001, FR-002.
- **US2 (P1) Answer cards before a gated app opens**: FR-003–FR-007.
- **US3 (P2) See how often I was gated**: FR-008.

## Edge Cases

- To Learn list empty → the gate shows today's daily word for 5 s instead of cards.
- Several gated apps opened in a row → one passed gate covers all of them for the open window.
- Gating permission withdrawn in system settings → the app says gating is off and how to restore it.

## Requirements

| ID | Requirement |
|---|---|
| FR-001 | The user picks gated apps and app categories from the system's app picker. |
| FR-002 | The user picks cards per gate (1–5, default 2) and the open window (5, 15 or 30 minutes, default 15); gating can be paused for the rest of the day. |
| FR-003 | Opening a gated app outside its open window shows the gate instead of the app. |
| FR-004 | The gate runs a practice session of the chosen length with the enabled card kinds. |
| FR-005 | Answering every card, right or wrong, opens the app for the open window. |
| FR-006 | "Not now" closes the gate and leaves the app closed. |
| FR-007 | Answers count as practice. |
| FR-008 | Practice shows gates passed and cards answered today and this week. |

## Success Criteria

| ID | Criterion |
|---|---|
| SC-001 | The gate's first card appears within 1 s of opening a gated app. |
| SC-002 | Passing a 2-card gate takes 2 answers and 1 tap to continue to the app. |
| SC-003 | No gated app opens outside its window without the gate (yes/no). |

## Assumptions

- Which apps are gated and when they were opened stay on-device; gating sends nothing.

## Platform Notes (iOS)

- The Screen Time API (Family Controls) shields chosen apps. A shield cannot show cards itself, so
  its button hands off to literacy; research the exact flow before planning. Family Controls
  needs an Apple entitlement for distribution.
