# Research 022: Character Breakdown

## R1 Decomposition data (measured 2026-11-21)

- **Decision**: cjk-decomp (github.com/amake/cjk-decomp), commit `c29b391fd6267e7a3541387e03a3dd60b1cd34d1`,
  `cjk-decomp.txt` sha256 `5accf5661dd509d4bc5966afaeb7f763231a39f23b00acda89d6c040740b8ab6`. Its README offers the
  data under six licences; we take Apache-2.0. The original CodePlex page is gone, so the README is the only record
  of that offer.
- **Coverage**: every one of the 1,756 characters in the first 5,000 words in practice order has an entry. 15 are
  strokes only and 207 have a part that isn't a character: 222 show no breakdown (owner), 1,534 do.
- **Roles from data** on those characters' 3,268 direct parts (exact-syllable and any-tone measured; the owner chose a
  matching final, which marks more): any-tone syllable match 14.1%, CC-CEDICT meaning 70.3%, shape only 15.6%.
  Following "variant of" and "Kangxi radical" entries recovers 59 of the shape-only parts.

## R2 Memory hooks (measured 2026-11-21)

- **Decision**: Apple's on-device model (FoundationModels) through a `TextGenerating` protocol. It reports available
  on this Mac and in the iOS 27 simulator.
- **Measured**: 10 trial characters, about 1.2 s mean per hook. 7 passed the check, 2 named a meaning the part does
  not have (忙, 苹), and 1 was refused by the safety filter (妈). Output can carry markdown, run past two sentences, or
  mix languages.
- **Consequence**: a hook is cleaned, then checked (part meanings as listed, at most two sentences, native language),
  and written once more on failure; then "Write your own" (owner).
