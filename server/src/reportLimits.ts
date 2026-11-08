/**
 * What `POST /v1/reports` accepts, so that every report fits one GitHub issue (65,536-character body limit) and a
 * rejected one comes back with a reason the phone shows (006 Story 3).
 *
 * The typed fields (description, expected, word.note) are counted in Characters, which is how Swift's `String.count`
 * counts them (extended grapheme clusters, here via `Intl.Segmenter`). That count is what the phone enforces at 2,000.
 * Because grapheme rules differ a little between Unicode versions, and one Character can be arbitrarily long, every
 * text also has a ceiling in UTF-16 units; the issue body's worst case is worked out from these numbers and held by
 * `test/reportLimits.test.ts`. The passages are not bounded here: past the room left in the body, the issue links them.
 */
export const LIMITS = {
  /** The typed fields: Characters, as the phone counts them. */
  textChars: 2000,
  /** The same fields in UTF-16 units (3 a Character, enough for an emoji with a skin tone and a flag). */
  textUnits: 6000,
  telemetryLines: 20,
  telemetrySummary: 300,
  screen: 100,
  appVersion: 50,
  createdAt: 40,
  mistake: 20,
  word: 100,
  /** The passage text and its correction, in UTF-16 units. */
  passageText: 3000,
  /** A split's words: how many, and their characters all together (they are the passage's words). */
  splitItems: 1000,
  splitUnits: 3000,
  /** The picked words: a sentence's chips, so far fewer than a passage's split; each is also within `word`. */
  pickedItems: 100,
  pickedUnits: 1000,
};

const segmenter = new Intl.Segmenter(undefined, { granularity: "grapheme" });

function characters(text: string): number {
  let count = 0;
  for (const _ of segmenter.segment(text)) count += 1;
  return count;
}

type Obj = Record<string, unknown>;
const isObject = (v: unknown): v is Obj => typeof v === "object" && v !== null && !Array.isArray(v);

/** A reason when the report is over a limit or has a bounded field of the wrong type; null when it is fine. */
export function reportProblem(report: Obj): { status: number; reason: string } | null {
  const bad = (reason: string) => ({ status: 400, reason });
  const over = (reason: string) => ({ status: 413, reason });

  const typed = (name: string, value: unknown, required: boolean) => {
    if (value === undefined && !required) return null;
    if (typeof value !== "string") return bad(required ? `report has no ${name}` : `${name} must be text`);
    if (value.length > LIMITS.textUnits) return over(`${name} is too long`);
    if (characters(value) > LIMITS.textChars) return over(`${name} is over ${LIMITS.textChars} characters`);
    return null;
  };
  const short = (name: string, value: unknown, max: number) => {
    if (value === undefined) return null;
    if (typeof value !== "string") return bad(`${name} must be text`);
    return value.length > max ? over(`${name} is too long`) : null;
  };

  const first =
    typed("description", report.description, true) ??
    typed("expected", report.expected, false) ??
    short("screen", report.screen, LIMITS.screen) ??
    short("appVersion", report.appVersion, LIMITS.appVersion) ??
    short("createdAt", report.createdAt, LIMITS.createdAt);
  if (first) return first;

  if (report.telemetry !== undefined) {
    if (!Array.isArray(report.telemetry)) return bad("telemetry must be a list");
    if (report.telemetry.length > LIMITS.telemetryLines) return over(`telemetry has more than ${LIMITS.telemetryLines} lines`);
    for (const line of report.telemetry) {
      if (!isObject(line)) return bad("a telemetry line must be an object");
      const problem =
        short("a telemetry line", line.summary, LIMITS.telemetrySummary) ?? short("a telemetry line", line.createdAt, LIMITS.createdAt);
      if (problem) return problem;
    }
  }

  if (report.word !== undefined) {
    if (!isObject(report.word)) return bad("word must be an object");
    const w = report.word;
    const problem =
      short("word.mistake", w.mistake, LIMITS.mistake) ??
      short("word.word", w.word, LIMITS.word) ??
      short("word.passageText", w.passageText, LIMITS.passageText) ??
      short("word.correctedText", w.correctedText, LIMITS.passageText) ??
      typed("word.note", w.note, false);
    if (problem) return problem;
    for (const name of ["split", "correctedSplit", "words"]) {
      const words = w[name];
      if (words === undefined) continue;
      if (!Array.isArray(words) || words.some((x) => typeof x !== "string")) return bad(`word.${name} must be a list of text`);
      const units = words.reduce((sum: number, x: string) => sum + x.length, 0);
      const picked = name === "words";
      if (
        words.length > (picked ? LIMITS.pickedItems : LIMITS.splitItems) ||
        units > (picked ? LIMITS.pickedUnits : LIMITS.splitUnits) ||
        (picked && words.some((x: string) => x.length > LIMITS.word))
      ) return over(`word.${name} is too long`);
    }
  }
  return null;
}
