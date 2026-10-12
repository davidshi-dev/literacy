# literacy: long-term vision

**Status**: Draft, owner's direction as of 2026-09-29. This is where the app is heading, not a
feature spec. It has no requirements or IDs, and nothing here authorises code. Each item becomes
real only through its own Spec Kit cycle (constitution V). The privacy line was amended for
this vision (constitution 4.0.0); the open questions are listed near the end.

## The idea

Collect the words you actually meet in your life, then learn them as part of your life instead
of in a separate study session. Three phases, in order.

## Phase 1: Gather

Build up the To Learn dictionary with as little effort as possible, from wherever the user
meets the language:

- Screenshot translate (001-screenshot-translate-and-capture), with automatic collection for every channel, and the capture card (009-capture-card).
- Viewing: photos, taken in the app or shared to it (002-viewing-capture).
- Listening: speech turned into text (003-listening-capture).
- Writing: the literacy keyboard (004-keyboard-translate-and-capture).
- Possibly more channels later.

Every channel feeds the one To Learn list (constitution III). This phase is mostly built; its
device checklists are still open.

## Phase 2: Learn

Once the list is worth learning from, get the user to learn it by fitting practice into daily
routines. Ideas so far, none of them decided:

- **Flashcards** (`specs/010-word-practice`): the shared practice engine every idea below uses.
  Read in your own passage, write the reading, choose the meaning.
- **Alarm clock** (`specs/011-alarm-practice`): the alarm stops when you answer cards built from
  your own To Learn words.
- **Conversation** (`specs/012-conversation-practice`): a 5-10 minute daily spoken conversation
  with an AI voice tutor that uses your due words and corrects your tones.
- **Watching** (`specs/013-watching-capture`): shows from your own media server (Plex) with
  reading-aid and translated subtitles; also a capture channel.
- **Doomscrolling alternative** (`specs/014-practice-feed`): a feed you can scroll endlessly that
  teaches your words instead of wasting your time.
- **Weekly competition**: players pay to enter. Rounds get progressively harder and the last
  player standing takes the pool (money or "coins"). Not drafted: needs the legal review below.
- More to come.

Common thread: the material is always the user's own words, from Phase 1, so practice is
relevant by construction.

## Phase 3: Monetise

Owner's preference: avoid subscriptions; prefer once-off purchases. Options being weighed:

- **Competition rake**: the app keeps a cut of each prize pool.
- **Once-off purchase of a language** to learn (for example, Chinese is free to try, each
  further language is bought once). Fits the learning-language layer (005-language-selection).
- **Paywalled features**: some Phase 2 features behind a purchase.

Not decided. A subscription is the fallback, not the plan.

### Leading direction (2026-09-29)

- **Main revenue: once-off language purchases.** Competitions are an opt-in engagement feature,
  not the main earner, so a weak competition never threatens the business.
- **Competitions are goal-based pools.** Everyone who hits their goal splits what those who
  missed forfeited (see the paid-entry section below). Not last-one-standing.
- **Stake and prize are in-app credit, not cash.** The stake is a purchased digital credit,
  winners get credit back plus a share of the pool, and credit is only spent inside the app. No
  cash payout, so no payout licensing. Income is the cut of forfeited stakes.
- **The core is never locked.** Gathering, the To Learn list and basic practice stay free. A
  missed goal costs the stake, never access to the user's own data.
- **Rejected: free subscription time as the prize, with a full lock-out on a miss.** It is a
  subscription in disguise, it holds the user's own words hostage, and it punishes busy weeks.

### Store fees

- **Start with plain in-app purchase.** Nothing depends on how the fee dispute ends.
- **Own the entitlement, not the receipt.** The rule is "this account owns Chinese", so a web
  purchase or a future Android purchase unlocks the same thing.
- **Web checkout later.** Apple's fee on web purchases is unsettled as of 2026-09: US apps may
  link out with no commission after the April 2025 Epic ruling, but Apple is asking for 15% and
  the Supreme Court hears the question no earlier than early 2027. The EU and Japan already
  apply Apple fees to link-outs. Revisit once accounts exist and the ruling is clearer. Expect
  a worse purchase flow (leaving the app) and the cost of running accounts, receipts and refunds.
- Check the rules for each launch country before committing.

## Resolved

- **Privacy (constitution I, amended to 4.0.0 on 2026-09-29)**: accounts, a server and payments
  are allowed once a spec adds them. Captured content and the To Learn list never leave the
  device. Each spec lists exactly what it sends. The app works without an account for gathering
  and local learning.
- **Platform (constitution II)**: iOS only for now. Specs stay platform-neutral, with mechanisms
  in `Platform Notes (iOS)`, so an Android port adds its own notes without rewriting them. The
  language-purchase model must therefore not depend on Apple-only concepts in the spec itself.

## Still open before Phases 2 and 3 are specified

- **Paid entry with a prize pool**: this is the main risk. Gambling is usually defined as
  paying (consideration) for a prize that depends on chance. Remove one of the three and it is
  generally not gambling, but the rules differ by country and state and Apple and Google add
  their own. Options, roughly safest first:
  1. **Free entry, prizes funded by the app.** No consideration. Weakest for the "players fund
     the pool" idea.
  2. **Skill contest, not chance.** Entry fee allowed in many places, if the outcome is decided by
     skill (answering words correctly) and never by random draw. Some jurisdictions still restrict
     or ban fee-based skill contests, so entry is blocked there.
  3. **Goal-based pool, not last-one-standing.** Everyone who hits a fixed goal splits the pool of
     those who did not (the model behind fitness apps such as StepBet and DietBet, as I understand
     it). It reads as a commitment contract more than a lottery, and suits learning better than
     a single winner does.
  4. **Non-cash prizes**, such as a language unlock, at the cost of the "takes all the money" pull.
- **Payments**: Apple restricts using in-app purchase to buy currency for real-money contests.
  Cash-style entry and payout likely need a separate payment provider and, for real money, may
  need licensing in the app's countries. Buying "coins" by in-app purchase and paying them out as
  prizes is the riskiest version.
- **Legal review**: talk to a lawyer in the launch country before designing Phase 2 competitions
  or Phase 3 revenue from them. Nothing here is legal advice.
- **Content ownership**: the competition needs a shared question source that does not use anyone's
  private captures (server-provided words, per constitution I).
- **App Store distribution**: personal-first today. Phase 3 assumes a public release.

## Next step

Approve and build 010-word-practice first; the other Phase 2 drafts reuse it. Then the alarm
clock, since it needs no server.
