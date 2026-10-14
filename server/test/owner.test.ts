import { reset } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { authed, call, testEnv } from "./helpers";
import { PNG, bugReport, fakeGitHub, reportID, reportRequest } from "./reportHelpers";

const OWNER = "owner-key-bbbbbbbbbbbbbbbb";
const github = { GITHUB_TOKEN: "ghp_test", GITHUB_REPO: "owner/repo", OWNER_KEY: OWNER };
const owner = (path: string, key: string | null = OWNER) =>
  new Request(`https://api.test${path}`, { headers: key ? { Authorization: `Bearer ${key}` } : {} });

beforeEach(() => {
  vi.stubGlobal("fetch", fakeGitHub().handler);
});
afterEach(async () => {
  vi.unstubAllGlobals();
  await reset();
});

async function seed(env: ReturnType<typeof testEnv>["env"]) {
  const word = { mistake: "notText", word: "日", passageText: "日" };
  await call(reportRequest({ report: bugReport({ id: reportID(1), kind: "word", word }), original: PNG }), env);
  await call(reportRequest({ report: bugReport({ id: reportID(2), kind: "bug" }), original: PNG }), env);
  await call(reportRequest({ report: bugReport({ id: reportID(3), kind: "word", word }), original: PNG }, { "X-Install-ID": "9a8b7c6d-5e4f-4a3b-8c2d-1e0f9a8b7c6d" }), env);
}

describe("owner routes", () => {
  it.each([
    ["no key", null],
    ["a wrong key", "wrong"],
    ["an install key", authed().Authorization.slice("Bearer ".length)],
  ])("refuse %s with 401", async (_name, key) => {
    const { env } = testEnv(github);
    for (const path of ["/v1/word-reports", `/v1/word-reports/${reportID(1)}`]) {
      expect((await call(owner(path, key), env)).status).toBe(401);
    }
  });

  it("is 401 when no owner key is configured", async () => {
    const { env } = testEnv({ ...github, OWNER_KEY: undefined });
    expect((await call(owner("/v1/word-reports", ""), env)).status).toBe(401);
  });

  it("lists word report ids with their receipt dates, oldest first, and only word reports", async () => {
    const { env } = testEnv(github);
    await seed(env);
    const response = await call(owner("/v1/word-reports"), env);
    expect(response.status).toBe(200);
    const { reports } = (await response.json()) as { reports: { id: string; receivedAt: string }[] };
    expect(reports.map((r) => r.id).sort()).toEqual([reportID(1), reportID(3)]);
    expect(Date.parse(reports[0].receivedAt)).toBeLessThanOrEqual(Date.parse(reports[1].receivedAt));
  });

  it("lists only reports received since a date", async () => {
    const { env } = testEnv(github);
    await seed(env);
    const future = new Date(Date.now() + 60_000).toISOString();
    const response = await call(owner(`/v1/word-reports?since=${encodeURIComponent(future)}`), env);
    expect(((await response.json()) as { reports: unknown[] }).reports).toEqual([]);
  });

  it("returns a word report as the multipart the phone sent", async () => {
    const { env } = testEnv(github);
    await seed(env);
    const response = await call(owner(`/v1/word-reports/${reportID(1)}`), env);
    expect(response.status).toBe(200);
    expect(response.headers.get("Content-Type")).toMatch(/^multipart\/form-data/);
    const form = await response.formData();
    expect(JSON.parse(String(form.get("report"))).word.word).toBe("日");
    const original = form.get("original") as File;
    expect([...new Uint8Array(await original.arrayBuffer())]).toEqual([...PNG]);
  });

  it("answers 404 for a report that is not a word report or does not exist", async () => {
    const { env } = testEnv(github);
    await seed(env);
    expect((await call(owner(`/v1/word-reports/${reportID(2)}`), env)).status).toBe(404);
    expect((await call(owner(`/v1/word-reports/${reportID(77)}`), env)).status).toBe(404);
    expect((await call(owner("/v1/word-reports/not-a-uuid"), env)).status).toBe(404);
  });
});
