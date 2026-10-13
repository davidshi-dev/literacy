# Plan 015: Practice Feed

## Approach

- `FeedSource` in LiteracyKit (`Practice/`): yields feed items in order, keeping the next 5 prepared
  off the main actor. It interleaves word-practice cards (a `PracticeSession` with the enabled kinds
  and an unbounded length) with passage items (a sighting with crop, reading, translation), at least
  one card in every three items. After due and new words it continues with words answered longest ago.
- Passage double-tap records an exposure for each of its words: a `PracticeAnswer` of kind `seen`
  that does not touch the schedule; the feed skips words seen today.
- `FeedTime`: time spent and words practised today, and the optional daily limit, in the shared
  defaults.
- App: `App/Feed/FeedView` (vertical paging scroll of `FeedItemView`, reusing word practice's card
  views), reached from practice.

## Constitution Check

- I On-device: nothing is sent; exposures are stored with the entry. Pass.
- II Apple frameworks: SwiftUI paging scroll. Pass.
- III Shared core: item order and prefetch are in the kit; cards come from word practice. Pass.
- IV Test-first, no phone: `FeedSourceTests` (order, one in three, prefetch off the main actor, skipped
  cards ungraded), a simulator flow swiping a seeded list. Pass.
- V YAGNI: no other people's content, no ranking model. Pass.
- VI Fewest taps: one swipe per item. Pass.

## Layout

- `Packages/LiteracyKit/Sources/LiteracyKit/Practice/FeedSource.swift`, `FeedTime.swift`; `seen` added to the
  practice answer kinds (word practice's data model).
- `App/Feed/FeedView.swift`, `FeedItemView.swift`.
