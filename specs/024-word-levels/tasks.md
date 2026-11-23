# Tasks

Only open tasks; finished ones are in git history. Kit tasks are test-first.
- [x] [Story 3] Kit test, then code: the new-word order starts at the chosen level, takes every 5th new word entering practice (all callers together, counted on the phone) from below it (lowest first) while any wait, beyond-list before the lower words still waiting; practice, alarm and gate all use it (one implementation).
- [x] [Story 3] App: the level picker at the top of To Learn (HSK 1-6, 7-9, default 1, kept on the phone; hidden without a level list); a flow sets it and sees the next card follow.
- [x] [Story 4] U6 Data: `tools/themes/zh-Hans.tsv` (theme, word), the 12 themes of Story 4 drawn from the HSK list,
  about 100-300 words each; the build joins it into the dictionary (a `themes` table, `meta.theme_source`) and a
  kit accessor returns the themes and a batch of words' themes off the main actor. The owner reviews the file
  before the branch merges.
- [ ] [Story 4] U7 (kit order, picker and seed done; flow test21 still failing, see report) Kit test, then code: the new-word order takes turns between the level order and each chosen
  theme (one implementation for practice, alarm and gate); App: the theme picker beside the level picker (kept on
  the phone, hidden without a theme list); a flow ticks a theme and sees the next cards follow.
