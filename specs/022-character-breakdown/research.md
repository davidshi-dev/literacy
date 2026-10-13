# Research 022: Character Breakdown

## R1 Decomposition data

- **Decision**: bundle a character-decomposition dataset at dictionary build time
  (`tools/build_dict.py` adds a `characters` table: character, layout, parts, and for each part its
  role: meaning, sound or shape). First candidate: Make Me a Hanzi's `dictionary.txt` (decomposition in
  ideographic description sequences plus an etymology field naming the semantic and phonetic parts).
  Part meanings for the ~214 traditional radicals come from Unicode's Unihan data.
- **Open before tasks**: the licence of each candidate must allow bundling in a free or paid app, and
  goes into `docs/LICENSES.md`. If Make Me a Hanzi's terms don't fit, the fallback is a decomposition
  set under a permissive licence with roles marked by hand for the 100 most common parts.
- **Measurement to hold**: ≥ 95% of the characters in a 5,000-word test list have a breakdown.

## R2 Memory hooks

- **Decision**: hooks come from the shared `TextGenerating` on-device model (see audio practice's
  research), prompted with the character, its reading, meaning and its parts with their roles. The kit
  rejects a hook that names a part's meaning other than the listed one (a word check against each
  part's gloss) and asks once more; a second failure shows no hook and offers "Write your own".
- **Rationale**: generation is checked, not trusted (story 2's "never contradicts").
