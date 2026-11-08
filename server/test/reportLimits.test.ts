import { reset } from "cloudflare:test";
import { afterEach, describe, expect, it, vi } from "vitest";
import { issueBody } from "../src/issue";
import { LIMITS } from "../src/reportLimits";
import { bucketKeys, call, testEnv } from "./helpers";
import { bugReport, fakeGitHub, reportID, reportRequest } from "./reportHelpers";

afterEach(async () => {
  vi.unstubAllGlobals();
  await reset();
});

async function post(report: Record<string, unknown>) {
  const { env } = testEnv();
  const response = await call(reportRequest({ report }), env);
  return { response, env, error: ((await response.clone().json()) as { error?: string }).error };
}

describe("POST /v1/reports limits", () => {
  it("accepts a description and an expected result of exactly 2,000 characters", async () => {
    const { response } = await post(bugReport({ description: "字".repeat(2000), expected: "e".repeat(2000) }));
    expect(response.status).toBe(200);
  });

  it("counts characters the way the phone does: a flag or a family emoji is one", async () => {
    const family = "👨‍👩‍👧‍👦"; // 11 UTF-16 units, one Character in Swift
    const flag = "🇨🇳";
    const { response } = await post(bugReport({ description: family.repeat(250) + flag.repeat(750) }));
    expect(response.status).toBe(200);
  });

  it("rejects 2,001 characters with the field and the limit, and stores nothing", async () => {
    const { response, env, error } = await post(bugReport({ description: "字".repeat(2001) }));
    expect(response.status).toBe(413);
    expect(error).toBe("description is over 2000 characters");
    expect(await bucketKeys(env)).toEqual([]);
    const second = await post(bugReport({ expected: "e".repeat(2001) }));
    expect(second.error).toBe("expected is over 2000 characters");
  });

  it("rejects a text far longer than its characters suggest (one character with endless marks)", async () => {
    const { response, error } = await post(bugReport({ description: `e${"́".repeat(LIMITS.textUnits)}` }));
    expect(response.status).toBe(413);
    expect(error).toBe("description is too long");
  });

  it("accepts 20 telemetry lines and rejects 21", async () => {
    const line = { createdAt: "2026-10-13T09:11:58Z", summary: "capture succeeded" };
    expect((await post(bugReport({ telemetry: Array(20).fill(line) }))).response.status).toBe(200);
    const over = await post(bugReport({ id: reportID(2), telemetry: Array(21).fill(line) }));
    expect(over.response.status).toBe(413);
    expect(over.error).toBe("telemetry has more than 20 lines");
  });

  it.each([
    ["screen", { screen: "s".repeat(101) }, "screen is too long"],
    ["appVersion", { appVersion: "v".repeat(51) }, "appVersion is too long"],
    ["createdAt", { createdAt: "d".repeat(41) }, "createdAt is too long"],
    ["telemetry summary", { telemetry: [{ summary: "t".repeat(301) }] }, "a telemetry line is too long"],
    ["description type", { description: 5 }, "report has no description"],
    ["expected type", { expected: 5 }, "expected must be text"],
    ["word mistake", { word: { mistake: "m".repeat(21), word: "日" } }, "word.mistake is too long"],
    ["word word", { word: { mistake: "split", word: "w".repeat(101) } }, "word.word is too long"],
    ["word passageText", { word: { mistake: "split", word: "日", passageText: "p".repeat(3001) } }, "word.passageText is too long"],
    ["word note", { word: { mistake: "meaning", word: "日", note: "n".repeat(2001) } }, "word.note is over 2000 characters"],
    ["word split total", { word: { mistake: "split", word: "日", split: ["s".repeat(1500), "s".repeat(1501)] } }, "word.split is too long"],
    ["word split count", { word: { mistake: "split", word: "日", correctedSplit: Array(1001).fill("s") } }, "word.correctedSplit is too long"],
    ["word words total", { word: { mistake: "split", words: ["s".repeat(500), "s".repeat(501)] } }, "word.words is too long"],
    ["word words count", { word: { mistake: "split", words: Array(101).fill("s") } }, "word.words is too long"],
    ["a picked word", { word: { mistake: "split", words: ["w".repeat(101)] } }, "word.words is too long"],
    ["words type", { word: { mistake: "split", words: "日" } }, "word.words must be a list of text"],
  ])("rejects an over-long %s", async (_name, change, reason) => {
    const { response, error } = await post(bugReport(change));
    expect([400, 413]).toContain(response.status);
    expect(error).toBe(reason);
  });
});

describe("the largest valid report", () => {
  const links = { origin: "https://api.example.workers.dev", token: "a".repeat(32), original: true, translated: true };

  /**
   * Every bounded field at its limit, in the characters that grow most when escaped (@ doubles, | doubles). `typed` is
   * what the three typed fields hold: 2,000 @ (all Characters the phone allows, each doubled) by default, or with
   * `worstCase` 6,000 plain UTF-16 units each, the ceiling intake allows when a Character is several units long
   * (more than 2,000 @ doubled, so the larger of the two). That is for `issueBody` directly: intake would count 6,000
   * Characters there.
   */
  function largest(passages: unknown[], worstCase = false): Record<string, unknown> {
    const at = (n: number) => "@".repeat(n);
    const items = (n: number, each: number) => Array.from({ length: n }, () => at(each));
    const typed = worstCase ? "x".repeat(LIMITS.textUnits) : at(LIMITS.textChars);
    return bugReport({
      kind: "word",
      description: typed,
      expected: typed,
      screen: "|".repeat(LIMITS.screen),
      appVersion: "|".repeat(LIMITS.appVersion),
      createdAt: "|".repeat(LIMITS.createdAt),
      telemetry: Array.from({ length: LIMITS.telemetryLines }, () => ({ createdAt: "|".repeat(LIMITS.createdAt), summary: at(LIMITS.telemetrySummary) })),
      word: {
        mistake: at(LIMITS.mistake),
        word: at(LIMITS.word),
        words: items(LIMITS.pickedItems, LIMITS.pickedUnits / LIMITS.pickedItems),
        passageText: at(LIMITS.passageText),
        correctedText: at(LIMITS.passageText),
        note: typed,
        split: items(LIMITS.splitItems, LIMITS.splitUnits / LIMITS.splitItems),
        correctedSplit: items(LIMITS.splitItems, LIMITS.splitUnits / LIMITS.splitItems),
      },
      passages,
    });
  }

  it("is accepted at intake", async () => {
    const { response } = await post(largest([]));
    expect(response.status).toBe(200);
  });

  it("makes an issue body under GitHub's 65,536 characters, with no passages, a few, or too many to show", () => {
    for (const count of [0, 5, 100, 20_000]) {
      const passages = Array.from({ length: count }, (_, i) => ({ text: `段落${i}`.repeat(10), translation: "t".repeat(60), words: [] }));
      const body = issueBody(largest(passages, true) as never, links);
      expect(body.length).toBeLessThan(65_536);
    }
  });

  it("makes an issue body under 65,536 characters when the passages fill the room that is left", () => {
    // The passage table is shown only while it fits under the 60,000 line; find the biggest count that is shown.
    let shown = 0;
    for (let count = 1; count < 2000; count += 25) {
      const passages = Array.from({ length: count }, () => ({ text: "字".repeat(100), translation: "t".repeat(100) }));
      const body = issueBody(largest(passages, true) as never, links);
      expect(body.length).toBeLessThan(65_536);
      if (body.includes("<details>")) shown = count;
    }
    expect(shown).toBeGreaterThan(0);
  });
});

describe("a rejected report", () => {
  it("opens no issue", async () => {
    const gh = fakeGitHub();
    vi.stubGlobal("fetch", gh.handler);
    await post(bugReport({ description: "x".repeat(2001) }));
    expect(gh.calls).toHaveLength(0);
  });
});
