import { reset } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import worker, { type Env } from "../src/index";
import { BACKFILL_PER_RUN, RETENTION_PER_RUN, RETRY_PER_RUN, SUBREQUEST_LIMIT } from "../src/runCaps";
import { call, settle, testContext, testEnv } from "./helpers";
import { PNG, bugReport, fakeGitHub, reportID, reportRequest } from "./reportHelpers";

const github = { GITHUB_TOKEN: "ghp_test", GITHUB_REPO: "owner/repo" };
const T0 = Date.UTC(2026, 9, 13, 12, 0, 0);
const DAY = 24 * 60 * 60 * 1000;
const MARGIN = 2;

beforeEach(() => {
  vi.useFakeTimers({ toFake: ["Date"] });
  vi.setSystemTime(T0);
});
afterEach(async () => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
  await reset();
});

/** The bucket with every operation counted: on the free plan each one is a subrequest. */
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
  it("a worst-case cron run stays under the free plan's 50", async () => {
    const gh = fakeGitHub();
    vi.stubGlobal("fetch", gh.handler);
    const { env: base } = testEnv(github);
    const old = new Date(T0 - DAY).toISOString();
    const now = new Date(T0).toISOString();

    // Backfill: the first BACKFILL_PER_RUN ids hold reports stored without a marker (fresh, so the retry leaves them).
    for (let n = 1; n <= BACKFILL_PER_RUN; n += 1) await putReport(base, n, { receivedAt: now });
    // Retry: more waiting reports than a run opens, each taking the longest path (images, labels, a refused create).
    const waiting = RETRY_PER_RUN + 2;
    for (let n = 11; n < 11 + waiting; n += 1) {
      await putReport(base, n, { receivedAt: old });
      await base.BUCKET.put(`pending/${reportID(n)}`, "", { customMetadata: { receivedAt: old } });
      await base.BUCKET.put(`reports/${reportID(n)}/original.png`, PNG);
      await base.BUCKET.put(`reports/${reportID(n)}/translated.png`, PNG);
    }
    gh.refuseCreate(422);
    // Retention: more closed issues than a run checks, each due for removal and with a stale recorded close time.
    for (let n = 31; n < 31 + RETENTION_PER_RUN + 2; n += 1) {
      await putReport(base, n, { receivedAt: old, issue: String(500 + n), closedAt: "2026-01-01T00:00:00.000Z" });
      await base.BUCKET.put(`reports/${reportID(n)}/original.png`, PNG);
      gh.issues.push({ number: 500 + n, body: "", state: "closed", closed_at: "2026-02-01T00:00:00.000Z" });
    }

    const { counts, env } = counted(base);
    gh.calls.length = 0;
    const ctx = testContext();
    await worker.scheduled!({ scheduledTime: T0, cron: "*/5 * * * *", noRetry() {} } as ScheduledController, env, ctx);
    await settle(ctx);

    expect(gh.created()).toHaveLength(RETRY_PER_RUN); // the retry really did its full batch
    expect(gh.comments()).toHaveLength(RETENTION_PER_RUN); // and so did the retention sweep
    expect(await base.BUCKET.head("cursors/backfill.json")).not.toBeNull();
    const total = counts.bucket + gh.calls.length;
    expect(total).toBeGreaterThanOrEqual(SUBREQUEST_LIMIT - 5); // the run really was the worst case: 33 bucket operations and 14 GitHub calls
    expect(total).toBeLessThanOrEqual(SUBREQUEST_LIMIT - MARGIN);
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
    expect(counts.bucket + gh.calls.length + counts.durable).toBeLessThanOrEqual(SUBREQUEST_LIMIT - MARGIN);
  });
});
