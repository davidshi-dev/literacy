# Spec 016: App Gate Practice (Cards Before Distracting Apps)

**Status**: Draft idea, not clarified · Not met (0 of 3 stories met)
**Depends on**: word practice (sessions), daily word (when the list is empty).

The user picks apps they open too often. Opening one of them first asks a few word cards; once they
are answered, the app opens for a while before asking again. The pause breaks the reflex and turns
each urge to scroll into a short review, as the one sec app does.

**How to read the stories.** Each story is **Met**, **Partly met** or **Not met**. Met means a
passed unit test or simulator flow covers every behaviour listed; what is not yet true or checked is
under **Open**.

## User Stories

### Story 1: Choose which apps are gated (P1) · Not met

- The user picks gated apps and app categories from the system's app picker.
- The user picks cards per gate (1–5, default 2) and the open window (5, 15 or 30 minutes, default
  15); gating can be paused for the rest of the day.

### Story 2: Answer cards before a gated app opens (P1) · Not met

- Opening a gated app outside its open window shows the gate instead of the app.
- The gate runs a practice session of the chosen length with the enabled card kinds; answers count
  as practice.
- Answering every card, right or wrong, opens the app for the open window.
- "Not now" closes the gate and leaves the app closed.
- Targets:
  - The gate's first card appears within 1 s of opening a gated app.
  - Passing a 2-card gate takes 2 answers and 1 tap to continue to the app.
  - No gated app opens outside its window without the gate (yes/no).

### Story 3: See how often I was gated (P2) · Not met

- Practice shows gates passed and cards answered today and this week.

## Edge Cases

- To Learn list empty → the gate shows today's daily word for 5 s instead of cards.
- Several gated apps opened in a row → one passed gate covers all of them for the open window.
- Gating permission withdrawn in system settings → the app says gating is off and how to restore it.

## Assumptions

- Which apps are gated and when they were opened stay on-device; gating sends nothing.

## Platform Notes (iOS)

- The Screen Time API (Family Controls) shields chosen apps. A shield cannot show cards itself, so its
  button hands off to literacy; research the exact flow before planning. Family Controls needs an
  Apple entitlement for distribution.
