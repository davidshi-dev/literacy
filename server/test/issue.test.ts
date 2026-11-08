import { reset } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { call, settle, testContext, testEnv } from "./helpers";
import { PNG, bugReport, fakeGitHub, reportID, reportRequest } from "./reportHelpers";
import { ISSUE_SEARCH_PAGES } from "../src/runCaps";
import { issueBody, issueTitle, openIssue, type StoredReport } from "../src/issue";

const github = { GITHUB_TOKEN: "ghp_test", GITHUB_REPO: "owner/repo" };
const links = { origin: "https://api.test", token: "abc123", original: true, translated: true };
const report = (o: Record<string, unknown> = {}) => bugReport(o) as unknown as StoredReport;

afterEach(async () => {
  vi.unstubAllGlobals();
  await reset();
});

describe("title", () => {
  it("is the kind and the first line of the description", () => {
    expect(issueTitle(report())).toBe("Bug: The 9:30 at the top right corner was detected as a word.");
    expect(issueTitle(report({ kind: "feature", description: "Dark mode\nplease" }))).toBe("Feature: Dark mode");
  });

  it("is cut at a word with an ellipsis past 80 characters", () => {
    const title = issueTitle(report({ description: "word ".repeat(40) }));
    expect(title.length).toBeLessThanOrEqual(80);
    expect(title.endsWith("…")).toBe(true);
    expect(title).not.toMatch(/wor…$/);
  });

  it("names the word and its mistake for a word report", () => {
    const word = { mistake: "notText", word: "日", passageText: "日" };
    expect(issueTitle(report({ kind: "word", description: "", word }))).toBe("Word: 日 (not text)");
  });

  it("names every picked word of a word report", () => {
    const word = { mistake: "notText", words: ["日", "本"], passageText: "日本" };
    expect(issueTitle(report({ kind: "word", description: "", word }))).toBe("Word: 日, 本 (not text)");
  });
});

describe("body", () => {
  it("holds the description, expected result, screen, version, telemetry, images, passages and the marker", () => {
    const body = issueBody(report(), links);
    expect(body).toContain("It keeps happening.");
    expect(body).toContain("**Expected:** the clock is ignored");
    expect(body).toContain("| Translated screen | 0.3.0 (12) | 2026-10-13T09:12:00Z |");
    expect(body).toContain("- `capture succeeded · 59 passages`");
    expect(body).toContain("![Translated view](https://api.test/v1/files/" + reportID() + "/abc123/translated.png)");
    expect(body).toContain("![Original screenshot](https://api.test/v1/files/" + reportID() + "/abc123/original.png)");
    expect(body).toContain("<details><summary>2 passages</summary>");
    expect(body).toContain("| 请问火车站在哪里？ | Excuse me, where is the train station? | yes | 火车站 huǒ chē zhàn (train station) |");
    expect(body).toContain("| 日 | Sun | rejected: picture |  |");
    expect(body.trimEnd().endsWith(`<!-- report:${reportID()} -->`)).toBe(true);
  });

  it("leaves out the images that were not sent", () => {
    const body = issueBody(report(), { ...links, original: false, translated: false });
    expect(body).not.toContain("![");
  });

  it("neutralises mentions and table breaks in what a reporter typed", () => {
    const body = issueBody(
      report({ description: "ping @octocat", passages: [{ text: "a|b", translation: "x\ny", rejection: null }] }),
      links,
    );
    expect(body).not.toMatch(/@octocat/);
    expect(body).toContain("a\\|b");
    expect(body).toContain("| a\\|b | x y | yes |");
  });

  it("links the full passages past 60,000 characters", () => {
    const passages = Array.from({ length: 700 }, (_, i) => ({ text: `段落${i}`.repeat(10), translation: "t".repeat(60) }));
    const body = issueBody(report({ passages }), links);
    expect(body.length).toBeLessThan(60_000);
    expect(body).toContain("/passages.json)");
    expect(body).not.toContain("<details>");
  });

  it("describes a word report's mistake and corrections", () => {
    const word = { mistake: "misread", word: "日", passageText: "日本", correctedText: "目本", note: "n" };
    const body = issueBody(report({ kind: "word", word, passages: undefined }), links);
    expect(body).toContain("**Word report:** misread");
    expect(body).toContain("- Should read: 目本");
    expect(body).toContain("- Word: 日");
  });

  it("lists every picked word of a word report", () => {
    const word = { mistake: "notText", words: ["日", "本"], passageText: "日本" };
    expect(issueBody(report({ kind: "word", word, passages: undefined }), links)).toContain("- Words: 日, 本");
  });
});

describe("opening the issue", () => {
  let gh: ReturnType<typeof fakeGitHub>;
  beforeEach(() => {
    gh = fakeGitHub();
    vi.stubGlobal("fetch", gh.handler);
  });

  async function fileReport(env: ReturnType<typeof testEnv>["env"]) {
    const ctx = testContext();
    await call(reportRequest({ report: bugReport(), original: PNG, translated: PNG }), env, ctx);
    await settle(ctx);
  }

  it("creates the labels, then one issue labelled with its kind and from-app, and saves its number", async () => {
    const { env } = testEnv(github);
    await fileReport(env);
    const created = gh.created();
    expect(created).toHaveLength(1);
    expect(created[0].url).toBe("https://api.github.com/repos/owner/repo/issues");
    expect(created[0].body?.labels).toEqual(["bug", "from-app"]);
    expect(String(created[0].body?.title)).toMatch(/^Bug: /);
    const labelCalls = gh.calls.filter((c) => c.url.endsWith("/labels")).map((c) => c.body?.name);
    expect(labelCalls).toEqual(["bug", "from-app"]);
    const stored = await env.BUCKET.get(`reports/${reportID()}/report.json`);
    expect(stored!.customMetadata?.issue).toBe("100");
    expect(stored!.customMetadata?.token).toMatch(/^[0-9a-f]{32}$/); // metadata kept
  });

  it("does nothing the second time", async () => {
    const { env } = testEnv(github);
    await fileReport(env);
    const before = gh.calls.length;
    await openIssue(env, reportID());
    expect(gh.calls.length).toBe(before);
  });

  it("adopts an issue that already carries its marker instead of opening a second", async () => {
    gh = fakeGitHub({ existing: [{ number: 7, body: `old\n\n<!-- report:${reportID()} -->` }] });
    vi.stubGlobal("fetch", gh.handler);
    const { env } = testEnv(github);
    await fileReport(env);
    expect(gh.created()).toHaveLength(0);
    expect((await env.BUCKET.get(`reports/${reportID()}/report.json`))!.customMetadata?.issue).toBe("7");
  });

  // Older from-app issues (created before the report arrived, updated since: a removal comment) must not crowd the search.
  const longAgo = "2020-01-01T00:00:00.000Z";
  const older = (count: number) => Array.from({ length: count }, (_, i) => ({ number: 1 + i, body: "someone else's", created_at: longAgo }));
  const newer = (count: number) => Array.from({ length: count }, (_, i) => ({ number: 5000 + i, body: "someone else's" }));
  const target = { number: 7, body: `old\n\n<!-- report:${reportID()} -->` };

  it("opens its issue when hundreds of older from-app issues were updated since it arrived", async () => {
    gh = fakeGitHub({ existing: older(250) });
    vi.stubGlobal("fetch", gh.handler);
    const { env } = testEnv(github);
    await fileReport(env);
    expect(gh.created()).toHaveLength(1);
    expect((await env.BUCKET.get(`reports/${reportID()}/report.json`))!.customMetadata?.issue).toBe("100");
  });

  it("finds its issue past older crowds and newer ones, so a retry opens no second", async () => {
    gh = fakeGitHub({ existing: [...older(250), { ...target, number: 300 }, ...newer(150)] });
    vi.stubGlobal("fetch", gh.handler);
    const { env } = testEnv(github);
    await fileReport(env);
    expect(gh.created()).toHaveLength(0);
    expect((await env.BUCKET.get(`reports/${reportID()}/report.json`))!.customMetadata?.issue).toBe("300");
  });

  it("opens nothing, and leaves the report for the next run, when the issues opened since it arrived fill every page", async () => {
    gh = fakeGitHub({ existing: [...newer(ISSUE_SEARCH_PAGES * 100 + 50), { ...target, number: 1 }] });
    vi.stubGlobal("fetch", gh.handler);
    const { env } = testEnv(github);
    await fileReport(env);
    expect(gh.created()).toHaveLength(0);
    expect(await openIssue(env, reportID())).toBe("failed");
    expect((await env.BUCKET.get(`reports/${reportID()}/report.json`))!.customMetadata?.issue).toBeUndefined();
  });

  it("leaves the report without a number when GitHub is down, and does not throw", async () => {
    vi.stubGlobal("fetch", fakeGitHub({ down: true }).handler);
    const { env } = testEnv(github);
    await fileReport(env);
    expect((await env.BUCKET.get(`reports/${reportID()}/report.json`))!.customMetadata?.issue).toBeUndefined();
  });

  it("makes no GitHub call without a token", async () => {
    const { env } = testEnv({ GITHUB_TOKEN: undefined, GITHUB_REPO: "owner/repo" });
    await fileReport(env);
    expect(gh.calls).toHaveLength(0);
  });
});
