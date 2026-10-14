# Research 019: Watch Practice

## R1 Who schedules the taps

- **Decision**: the phone plans the next 24 hours of taps (times spread over the chosen hours with
  ±20 minutes of randomness, one due word each with its two meanings) and sends the plan to the watch;
  the watch schedules local notifications from it. A new plan replaces the old one whenever the phone
  app runs or the list changes.
- **Rationale**: the watch has no copy of the list or scheduler; a plan is small and works away from
  the phone.

## R2 Answering in the notification

- **Decision**: a custom notification interface on the watch shows the word, reading and two meaning
  buttons and gives right/wrong feedback in place. The answer is sent to the phone with guaranteed
  delivery (queued until reachable) and recorded through word practice with the time it was given.
- **Alternatives**: notification action buttons (no feedback before the notification closes).
