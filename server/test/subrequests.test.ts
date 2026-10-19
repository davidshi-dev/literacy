import { reset } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import worker, { type Env } from "../src/index";
import { BACKFILL_PER_RUN, EXTERNAL_LIMIT, INTERNAL_LIMIT, ISSUE_SEARCH_PAGES, RETENTION_PER_RUN, RETRY_PER_RUN } from "../src/runCaps";
import { call, post, authed, settle, testContext, testEnv } from "./helpers";
import { PNG, bugReport, fakeGitHub, reportID, reportRequest } from "./reportHelpers";

const github = { GITHUB_TOKEN: "ghp_test", GITHUB_REPO: "owner/repo" };
const T0 = Date.UTC(2026, 9, 13, 12, 0, 0);
const DAY = 24 * 60 * 60 * 1000;
/** What a run keeps unspent: external calls (GitHub, limit 50) and internal ones (R2 and Durable Objects, limit 1,000). */
const EXTERNAL_MARGIN = 5;
const INTERNAL_MARGIN = 100;

beforeEach(() => {
  vi.useFakeTimers({ toFake: ["Date"] });
  vi.setSystemTime(T0);
});
afterEach(async () => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
  await reset();
});

/** The bucket and Durable Object with every operation counted: on the free plan these are internal subrequests. */
function counted(env: Env) {
  const counts = { bucket: 0, durable: 0 };
  const bucket = new Proxy(env.BUCKET, {
    get(target, name) {
      const value = Reflect.get(target, name, target);
      if (typeof value !== "function") return value;
      return (...args: unknown[]) => {
        counts.bucket += 1;
        return value.apply(target, args);
      };
    },
  });
  const limits = new Proxy(env.LIMITS, {
    get(target, name) {
      const value = Reflect.get(target, name, target);
      if (name !== "get") return typeof value === "function" ? value.bind(target) : value;
      return (...args: unknown[]) => {
        counts.durable += 1; // the stub call that follows is one subrequest
        return (value as (...a: unknown[]) => unknown).apply(target, args);
      };
    },
  });
  return { counts, env: { ...env, BUCKET: bucket, LIMITS: limits } as Env };
}

async function putReport(env: Env, n: number, meta: Record<string, string>) {
  await env.BUCKET.put(`reports/${reportID(n)}/report.json`, JSON.stringify({ ...bugReport({ id: reportID(n) }) }), {
    httpMetadata: { contentType: "application/json" },
    customMetadata: { kind: "bug", token: "a".repeat(32), origin: "https://api.test", ...meta },
  });
}

describe("subrequests", () => {
  it("a worst-case cron run stays under the free plan's 50 external and 1,000 internal subrequests", async () => {
    const gh = fakeGitHub();
    vi.stubGlobal("fetch", gh.handler);
    const { env: base } = testEnv(github);
    const old = new Date(T0 - DAY).toISOString();
    const now = new Date(T0).toISOString();

    // Backfill: BACKFILL_PER_RUN ids (after the retention ones) hold reports stored without a marker (fresh, so the retry leaves them).
    for (let n = 101; n < 101 + BACKFILL_PER_RUN; n += 1) await putReport(base, n, { receivedAt: now });
    // Retry: more waiting reports than a run opens, each taking the longest path (images, labels, a refused create).
    const waiting = RETRY_PER_RUN + 2;
    for (let n = 1001; n < 1001 + waiting; n += 1) {
      await putReport(base, n, { receivedAt: old });
      await base.BUCKET.put(`pending/${reportID(n)}`, "", { customMetadata: { receivedAt: old } });
      await base.BUCKET.put(`reports/${reportID(n)}/original.png`, PNG);
      await base.BUCKET.put(`reports/${reportID(n)}/translated.png`, PNG);
    }
    gh.refuseCreate(422);
    // Each search reads a full first page, so it takes its second page too.
    for (let n = 0; n < 100; n += 1) gh.issues.push({ number: 9000 + n, body: "", state: "open", closed_at: null });
    // Retention: more closed issues than a run checks, each due for removal and with a stale recorded close time.
    // (Their ids sort first: a listing that carries metadata may return as few as 100 objects, and the sweep reads one.)
    for (let n = 1; n < 1 + RETENTION_PER_RUN + 2; n += 1) {
      await putReport(base, n, { receivedAt: old, issue: String(5000 + n), closedAt: "2026-01-01T00:00:00.000Z" });
      await base.BUCKET.put(`reports/${reportID(n)}/original.png`, PNG);
      gh.issues.push({ number: 5000 + n, body: "", state: "closed", closed_at: "2026-02-01T00:00:00.000Z" });
    }

    const { counts, env } = counted(base);
    gh.calls.length = 0;
    const ctx = testContext();
    await worker.scheduled!({ scheduledTime: T0, cron: "*/5 * * * *", noRetry() {} } as ScheduledController, env, ctx);
    await settle(ctx);

    expect(gh.created()).toHaveLength(RETRY_PER_RUN); // the retry really did its full batch
    expect(gh.comments()).toHaveLength(RETENTION_PER_RUN); // and so did the retention sweep
    expect(await base.BUCKET.head("cursors/backfill.json")).not.toBeNull();
    const internal = counts.bucket + counts.durable;
    expect(gh.calls.length).toBe(RETRY_PER_RUN * (ISSUE_SEARCH_PAGES + 3) + RETENTION_PER_RUN * 2); // 42: the worst case
    expect(gh.calls.length).toBeLessThanOrEqual(EXTERNAL_LIMIT - EXTERNAL_MARGIN);
    expect(internal).toBeGreaterThanOrEqual(140); // 145 here (165 with all 5 marker listing pages), not a quiet run
    expect(internal).toBeLessThanOrEqual(INTERNAL_LIMIT - INTERNAL_MARGIN);
  });

  it("a worst-case POST /v1/reports, with its issue opened in the same invocation, stays under 50", async () => {
    const gh = fakeGitHub();
    gh.refuseCreate(422);
    vi.stubGlobal("fetch", gh.handler);
    const { env: base } = testEnv(github);
    const { counts, env } = counted(base);
    const ctx = testContext();
    const response = await call(reportRequest({ report: bugReport(), original: PNG, translated: PNG }), env, ctx);
    await settle(ctx);
    expect(response.status).toBe(200);
    expect(gh.calls.length).toBe(4); // listing, two labels, the refused create
    expect(counts.durable).toBe(1);
    expect(gh.calls.length).toBeLessThanOrEqual(EXTERNAL_LIMIT - EXTERNAL_MARGIN);
    expect(counts.bucket + counts.durable).toBeLessThanOrEqual(INTERNAL_LIMIT - INTERNAL_MARGIN);
  });

  it("POST /v1/telemetry with 100 new entries makes about 201 internal calls and none outside", async () => {
    const gh = fakeGitHub();
    vi.stubGlobal("fetch", gh.handler);
    const { env: base } = testEnv(github);
    const { counts, env } = counted(base);
    const entries = Array.from({ length: 100 }, (_, i) => ({
      kind: "event",
      id: `20000000-0000-4000-8000-${String(i).padStart(12, "0")}`,
      body: { outcome: "ok" },
    }));
    const response = await call(post("/v1/telemetry", { entries }, authed()), env);
    expect(response.status).toBe(200);
    expect(counts.bucket + counts.durable).toBe(201); // a head and a put for each entry, and the daily count
    expect(counts.bucket + counts.durable).toBeLessThanOrEqual(INTERNAL_LIMIT - INTERNAL_MARGIN);
    expect(gh.calls).toHaveLength(0);
  });
});
