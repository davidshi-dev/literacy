import { afterEach, describe, expect, it, vi } from "vitest";
import worker from "../src/index";
import { testContext, testEnv, settle } from "./helpers";
import { fakeGitHub, reportID } from "./reportHelpers";

const github = { GITHUB_TOKEN: "ghp_test", GITHUB_REPO: "owner/repo" };
const T0 = Date.UTC(2026, 9, 13, 12, 0, 0);
const MINUTE = 60_000;
const DAY = 24 * 60 * MINUTE;

afterEach(() => vi.unstubAllGlobals());

/** An in-memory R2 stand-in that pages like the real one (1,000 keys a listing) and counts its calls. */
function fakeBucket() {
  const store = new Map<string, { body: string; customMetadata: Record<string, string> }>();
  const stats = { lists: 0, ops: 0 };
  const view = (key: string) => {
    const o = store.get(key);
    return o && { key, customMetadata: o.customMetadata, text: async () => o.body, arrayBuffer: async () => new TextEncoder().encode(o.body).buffer };
  };
  const bucket = {
    async list(options: { prefix?: string; cursor?: string; startAfter?: string; limit?: number } = {}) {
      stats.lists += 1;
      const after = options.cursor ?? options.startAfter ?? "";
      const keys = [...store.keys()].filter((k) => k.startsWith(options.prefix ?? "") && k > after).sort();
      const page = keys.slice(0, options.limit ?? 1000);
      const truncated = keys.length > page.length;
      return { objects: page.map((k) => view(k)!), truncated, cursor: truncated ? page[page.length - 1] : undefined };
    },
    async get(key: string) {
      stats.ops += 1;
      return view(key) ?? null;
    },
    async head(key: string) {
      stats.ops += 1;
      return view(key) ?? null;
    },
    async put(key: string, body: string, options?: { customMetadata?: Record<string, string> }) {
      stats.ops += 1;
      store.set(key, { body: String(body), customMetadata: options?.customMetadata ?? {} });
    },
    async delete(keys: string | string[]) {
      stats.ops += 1;
      for (const k of [keys].flat()) store.delete(k);
    },
  };
  return { bucket: bucket as unknown as R2Bucket, store, stats };
}

const uuid = (prefix: string, n: number) => `${prefix}0000000-0000-4000-8000-${String(n).padStart(12, "0")}`;
const reportKey = (id: string) => `reports/${id}/report.json`;

function put(store: ReturnType<typeof fakeBucket>["store"], id: string, meta: Record<string, string>) {
  store.set(reportKey(id), { body: "{}", customMetadata: meta });
  store.set(`reports/${id}/original.png`, { body: "png", customMetadata: {} });
  store.set(`reports/${id}/translated.png`, { body: "png", customMetadata: {} });
}

/** Ten thousand and some word reports (never retried or swept) that sort before every id a test cares about. */
function fillWithWordReports(store: ReturnType<typeof fakeBucket>["store"], count: number) {
  for (let n = 0; n < count; n += 1) {
    store.set(reportKey(uuid("0", n)), { body: "{}", customMetadata: { kind: "word", issue: String(n + 1), receivedAt: new Date(T0).toISOString() } });
  }
}

async function cron(env: ReturnType<typeof testEnv>["env"], at: number) {
  const ctx = testContext();
  await worker.scheduled!({ scheduledTime: at, cron: "*/5 * * * *", noRetry() {} } as ScheduledController, env, ctx);
  await settle(ctx);
}

const MAX_RUNS = 40;
const RUN_LISTINGS = 8; // retry and retention together
const RUN_GITHUB_CALLS = 45;

describe("scans past the old limits", () => {
  it("removes the images of reports beyond the first 10,000 stored objects, within a per-run cap", async () => {
    const gh = fakeGitHub();
    vi.stubGlobal("fetch", gh.handler);
    const { bucket, store, stats } = fakeBucket();
    fillWithWordReports(store, 10_200);
    const ids = [1, 2, 3].map((n) => uuid("f", n));
    ids.forEach((id, i) => {
      put(store, id, { kind: "bug", issue: String(500 + i), receivedAt: new Date(T0).toISOString() });
      gh.issues.push({ number: 500 + i, body: "", state: "closed", closed_at: new Date(T0 + DAY).toISOString() });
    });
    const { env } = testEnv({ ...github, BUCKET: bucket });
    let runs = 0;
    for (; runs < MAX_RUNS && store.has(`reports/${ids[2]}/original.png`); runs += 1) {
      stats.lists = 0;
      const before = gh.calls.length;
      await cron(env, T0 + 40 * DAY + runs * 5 * MINUTE);
      expect(stats.lists).toBeLessThanOrEqual(RUN_LISTINGS);
      expect(gh.calls.length - before).toBeLessThanOrEqual(RUN_GITHUB_CALLS);
    }
    for (const id of ids) {
      expect(store.has(`reports/${id}/original.png`)).toBe(false);
      expect(store.has(`reports/${id}/translated.png`)).toBe(false);
    }
    expect(store.has(reportKey(ids[0]))).toBe(true);
  });

  it("removes the images of more than 500 closed issues, within a per-run cap", async () => {
    const gh = fakeGitHub();
    vi.stubGlobal("fetch", gh.handler);
    const { bucket, store } = fakeBucket();
    const ids: string[] = [];
    for (let n = 1; n <= 650; n += 1) {
      const id = uuid("a", n);
      ids.push(id);
      put(store, id, { kind: "bug", issue: String(1000 + n), receivedAt: new Date(T0).toISOString() });
      gh.issues.push({ number: 1000 + n, body: "", state: "closed", closed_at: new Date(T0 + DAY).toISOString() });
    }
    const { env } = testEnv({ ...github, BUCKET: bucket });
    const remaining = () => ids.filter((id) => store.has(`reports/${id}/original.png`)).length;
    let runs = 0;
    for (; runs < 100 && remaining() > 0; runs += 1) {
      const before = gh.calls.length;
      await cron(env, T0 + 40 * DAY + runs * 5 * MINUTE);
      expect(gh.calls.length - before).toBeLessThanOrEqual(RUN_GITHUB_CALLS);
    }
    expect(remaining()).toBe(0);
    expect(gh.comments()).toHaveLength(650);
  });

  it("does not look at the bucket again for an hour after a full pass", async () => {
    const gh = fakeGitHub();
    vi.stubGlobal("fetch", gh.handler);
    const { bucket, store, stats } = fakeBucket();
    put(store, uuid("a", 1), { kind: "bug", issue: "1001", receivedAt: new Date(T0).toISOString() });
    gh.issues.push({ number: 1001, body: "", state: "open", closed_at: null });
    const { env } = testEnv({ ...github, BUCKET: bucket });
    await cron(env, T0 + 5 * MINUTE);
    const issueReads = () => gh.calls.filter((c) => /\/issues\/1001$/.test(c.url)).length;
    expect(issueReads()).toBe(1);
    await cron(env, T0 + 10 * MINUTE);
    await cron(env, T0 + 50 * MINUTE);
    expect(issueReads()).toBe(1);
    await cron(env, T0 + 70 * MINUTE);
    expect(issueReads()).toBe(2);
    expect(stats.lists).toBeGreaterThan(0);
  });

  it("opens the issue of a report beyond the first 10,000 stored objects", async () => {
    const gh = fakeGitHub();
    vi.stubGlobal("fetch", gh.handler);
    const { bucket, store } = fakeBucket();
    fillWithWordReports(store, 10_200);
    const id = reportID(7);
    store.set(reportKey(id), {
      body: JSON.stringify({ id, kind: "bug", description: "late", screen: "s", appVersion: "1", createdAt: "2026-10-13T09:12:00Z" }),
      customMetadata: { kind: "bug", receivedAt: new Date(T0).toISOString(), token: "t" },
    });
    const { env } = testEnv({ ...github, BUCKET: bucket });
    let runs = 0;
    for (; runs < MAX_RUNS && !store.get(reportKey(id))!.customMetadata.issue; runs += 1) {
      await cron(env, T0 + DAY + runs * 5 * MINUTE);
    }
    expect(store.get(reportKey(id))!.customMetadata.issue).toBeDefined();
    expect(gh.created()).toHaveLength(1);
  });
});
