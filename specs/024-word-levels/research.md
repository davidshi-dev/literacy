# Research 024: Word Levels

Measured 2026-10-31 (report-only run); the numbers below are what a worker needs, not to be re-measured.

### R1 Level list

- **Decision**: HSK 3.0 (2021) from https://github.com/ivankra/hsk30, `hsk30-expanded.csv`. 11,165 rows,
  10,978 distinct words; per level 500 / 772 / 973 / 1000 / 1071 / 1140 / 5636 (7-9 as one band, level 7).
  99.8% of its words are CC-CEDICT headwords; the rest are dropped by the build, which prints how many.
- **Licence**: ivankra/hsk30 is MIT; the list's origin is the Ministry of Education's standard, which states
  no licence. The owner accepts that residual risk (2026-10-31). `docs/LICENSES.md` gets the MIT notice and a
  note on the origin.
- **Two levels for one word** (one word in several readings): the build keeps the lowest (spec edge case).
- **Rejected**: HSK 2.0 (smaller, retired scale); a level of our own (spec: none).

### R2 Where the level lives

- **Decision**: an `hsk_level` column on `entries` in `cedict.sqlite`, joined by `tools/build_dict.py` the way
  jieba's `frequency` is (same download-to-cache step, same rebuild). Not stored on the To Learn entry: a
  stored field needs a V5 migration, and words collected before levels existed would need a back-fill
  (spec edge case); a lookup by the dictionary form has neither.
- **Rationale**: the level is a property of the word, not of the owner's list; the dictionary file is already
  a build output with a licence section.

### R3 Ordering new words

- **Decision**: fetch the language's new words (text, sighting count, first sighting) off the main actor, ask the
  language for all their levels in one batch query, sort in memory by level (none after the highest), then
  sighting count descending, then oldest first. The current SwiftData sort cannot see the level.
- **Cost**: one fetch of up to the whole list and one batched query (chunks under SQLite's variable limit);
  the target (first card within 0.5 s on 5,000 words) is held by a unit test.
- **Rejected**: a stored level on the entry (R2); sorting on the main actor.

### R4 Language layer

- `LearningLanguage` gains `levels(of words: [String]) -> [String: Int]` (default empty: no scale) and
  `levelLabel(_ level: Int?) -> String?` (default nil: nothing shown). Chinese reads the dictionary column and
  labels "HSK 1" to "HSK 6", "HSK 7-9", and "Beyond HSK" for none. The pipeline, store and screens never name HSK.
