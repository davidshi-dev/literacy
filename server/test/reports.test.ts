import { reset } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { INSTALL_ID, authed, bucketKeys, call, settle, testContext, testEnv } from "./helpers";
import { PNG, bugReport, fakeGitHub, reportID, reportRequest } from "./reportHelpers";

const github = { GITHUB_TOKEN: "ghp_test", GITHUB_REPO: "owner/repo" };

afterEach(async () => {
  vi.unstubAllGlobals();
  await reset();
});

describe("POST /v1/reports", () => {
  let gh: ReturnType<typeof fakeGitHub>;
  beforeEach(() => {
    gh = fakeGitHub();
    vi.stubGlobal("fetch", gh.handler);
  });

  it("stores the report and both images with the install, receipt time and a token, and replies 200 at once", async () => {
    const { env } = testEnv(github);
    const response = await call(reportRequest({ report: bugReport(), original: PNG, translated: PNG }), env);
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ stored: true });
    expect(await bucketKeys(env)).toEqual([
      `pending/${reportID()}`, // GitHub isn't configured here, so the report still waits for its issue
      `reports/${reportID()}/original.png`,
      `reports/${reportID()}/report.json`,
      `reports/${reportID()}/translated.png`,
    ]);
    const stored = await env.BUCKET.get(`reports/${reportID()}/report.json`);
    expect(stored!.customMetadata?.installID).toBe(INSTALL_ID);
    expect(stored!.customMetadata?.token).toMatch(/^[0-9a-f]{32}$/);
    expect(Date.parse(stored!.customMetadata!.receivedAt!)).not.toBeNaN();
    expect(stored!.customMetadata?.kind).toBe("bug");
    expect(((await stored!.json()) as { description: string }).description).toContain("9:30");
  });

  it("does not call GitHub before replying", async () => {
    const { env } = testEnv(github);
    const ctx = testContext();
    const response = await call(reportRequest({ report: bugReport(), original: PNG }), env, ctx);
    expect(response.status).toBe(200);
    expect(ctx.pending).toHaveLength(1); // the issue is opened after the reply, in waitUntil
    await settle(ctx);
    expect(gh.created()).toHaveLength(1);
  });

  it("stores a report with no images and no passages", async () => {
    const { env } = testEnv(github);
    const response = await call(
      reportRequest({ report: bugReport({ passages: undefined, hasAttachment: false, hasTranslatedView: false }) }),
      env,
    );
    expect(response.status).toBe(200);
    expect(await bucketKeys(env)).toEqual([`pending/${reportID()}`, `reports/${reportID()}/report.json`]);
  });

  it("replies 200 and stores nothing when the same report arrives again", async () => {
    const { env } = testEnv(github);
    const ctx = testContext();
    await call(reportRequest({ report: bugReport(), original: PNG }), env, ctx);
    await settle(ctx);
    const before = await env.BUCKET.get(`reports/${reportID()}/report.json`);
    const again = await call(reportRequest({ report: bugReport({ description: "changed" }), original: PNG }), env);
    expect(again.status).toBe(200);
    expect(await again.json()).toEqual({ stored: true });
    const after = await env.BUCKET.get(`reports/${reportID()}/report.json`);
    expect(after!.etag).toBe(before!.etag);
    expect(after!.customMetadata?.token).toBe(before!.customMetadata?.token);
  });

  it.each([
    ["no report part", { original: PNG }],
    ["a report that is not JSON", { report: "{not json" }],
    ["a report without an id", { report: bugReport({ id: undefined }) }],
    ["an id that is not a UUID", { report: bugReport({ id: "abc" }) }],
    ["an unknown kind", { report: bugReport({ kind: "complaint" }) }],
    ["a missing description", { report: bugReport({ description: undefined }) }],
    ["an original that is not a PNG", { report: bugReport(), original: new Uint8Array([1, 2, 3, 4, 5, 6, 7, 8, 9]) }],
    ["a translated view that is not a PNG", { report: bugReport(), translated: new Uint8Array([0, 0, 0, 0, 0, 0, 0, 0, 0]) }],
  ])("refuses %s with 400 and stores nothing", async (_name, parts) => {
    const { env } = testEnv(github);
    const response = await call(reportRequest(parts), env);
    expect(response.status).toBe(400);
    expect(typeof ((await response.json()) as { error: string }).error).toBe("string");
    expect(await bucketKeys(env)).toEqual([]);
  });

  it("refuses a body over 25 MB with 413", async () => {
    const { env } = testEnv(github);
    const request = reportRequest({ report: bugReport(), original: PNG }, { "Content-Length": String(26 * 1024 * 1024) });
    const response = await call(request, env);
    expect(response.status).toBe(413);
    expect(await bucketKeys(env)).toEqual([]);
  });

  it("is refused without the install key", async () => {
    const { env } = testEnv(github);
    const response = await call(reportRequest({ report: bugReport() }, { Authorization: "Bearer nope" }), env);
    expect(response.status).toBe(401);
    expect(await bucketKeys(env)).toEqual([]);
  });

  it("still stores and replies 200 when GitHub is down, leaving the issue for the cron", async () => {
    vi.stubGlobal("fetch", fakeGitHub({ down: true }).handler);
    const { env } = testEnv(github);
    const ctx = testContext();
    const response = await call(reportRequest({ report: bugReport(), original: PNG }), env, ctx);
    await settle(ctx);
    expect(response.status).toBe(200);
    const stored = await env.BUCKET.get(`reports/${reportID()}/report.json`);
    expect(stored!.customMetadata?.issue).toBeUndefined();
  });
});

describe("daily report limit", () => {
  beforeEach(() => {
    vi.stubGlobal("fetch", fakeGitHub().handler);
    vi.useFakeTimers({ toFake: ["Date"] });
    vi.setSystemTime(Date.UTC(2026, 9, 13, 12, 0, 0));
  });
  afterEach(() => vi.useRealTimers());

  it("stores 20 reports from one install in a UTC day and refuses the 21st with 429", async () => {
    const { env } = testEnv(github);
    for (let i = 1; i <= 20; i += 1) {
      const response = await call(reportRequest({ report: bugReport({ id: reportID(i) }) }), env);
      expect(response.status).toBe(200);
    }
    const refused = await call(reportRequest({ report: bugReport({ id: reportID(21) }) }), env);
    expect(refused.status).toBe(429);
    expect(await refused.json()).toEqual({ error: "daily limit reached" });
    expect((await bucketKeys(env)).filter((k) => k.endsWith("report.json"))).toHaveLength(20);
  });

  it("does not count a report it already holds again, and a new day starts a new count", async () => {
    const { env } = testEnv(github);
    for (let i = 1; i <= 20; i += 1) await call(reportRequest({ report: bugReport({ id: reportID(i) }) }), env);
    expect((await call(reportRequest({ report: bugReport({ id: reportID(3) }) }), env)).status).toBe(200);
    vi.setSystemTime(Date.UTC(2026, 9, 14, 0, 0, 1));
    expect((await call(reportRequest({ report: bugReport({ id: reportID(21) }) }), env)).status).toBe(200);
  });

  it("counts another install separately", async () => {
    const { env } = testEnv(github);
    for (let i = 1; i <= 20; i += 1) await call(reportRequest({ report: bugReport({ id: reportID(i) }) }), env);
    const other = await call(
      reportRequest({ report: bugReport({ id: reportID(50) }) }, { "X-Install-ID": "9a8b7c6d-5e4f-4a3b-8c2d-1e0f9a8b7c6d" }),
      env,
    );
    expect(other.status).toBe(200);
    expect(authed()["X-Install-ID"]).toBe(INSTALL_ID);
  });
});
