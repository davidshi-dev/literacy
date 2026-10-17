import { afterEach, describe, expect, it, vi } from "vitest";
import worker from "../src/index";
import { scanReports } from "../src/reportStore";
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
    for (; runs < 1000 && remaining() > 0; runs += 1) { // one issue a run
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

  const lateReport = (id: string, meta: Record<string, string> = {}) => ({
    body: JSON.stringify({ id, kind: "bug", description: "late", screen: "s", appVersion: "1", createdAt: "2026-10-13T09:12:00Z" }),
    customMetadata: { kind: "bug", receivedAt: new Date(T0).toISOString(), token: "t", ...meta },
  });

  it("opens the issue of a late report on the next run, however large the bucket and wherever it sorts", async () => {
    const gh = fakeGitHub();
    gh.answer(503);
    vi.stubGlobal("fetch", gh.handler);
    const { bucket, store, stats } = fakeBucket();
    fillWithWordReports(store, 10_200);
    const { env } = testEnv({ ...github, BUCKET: bucket });
    const ctx = testContext();
    // Filed through the real route so it gets its marker; its id sorts before every stored word report.
    const early = "00000000-0000-4000-8000-00000000000a";
    const form = new FormData();
    form.set("report", JSON.stringify({ id: early, kind: "bug", description: "late" }));
    await worker.fetch(
      new Request("https://api.test/v1/reports", { method: "POST", headers: { Authorization: "Bearer install-key-aaaaaaaaaaaaaaaa", "X-Install-ID": "3f1c2b6e-8d0a-4c43-9d6e-1a2b3c4d5e6f" }, body: form }),
      env,
      ctx,
    );
    await settle(ctx);
    expect(store.get(reportKey(early))!.customMetadata.issue).toBeUndefined();
    gh.answer(0);
    stats.lists = 0;
    await cron(env, Date.now() + 10 * MINUTE);
    expect(store.get(reportKey(early))!.customMetadata.issue).toBeDefined();
    expect(store.has(`pending/${early}`)).toBe(false);
    expect(gh.created()).toHaveLength(1);
  });

  it("marks a report stored before markers existed, once, and opens its issue", async () => {
    const gh = fakeGitHub();
    vi.stubGlobal("fetch", gh.handler);
    const { bucket, store } = fakeBucket();
    fillWithWordReports(store, 10_200);
    const id = reportID(7);
    store.set(reportKey(id), lateReport(id));
    const { env } = testEnv({ ...github, BUCKET: bucket });
    let runs = 0;
    for (; runs < MAX_RUNS && !store.get(reportKey(id))!.customMetadata.issue; runs += 1) {
      await cron(env, T0 + DAY + runs * 5 * MINUTE);
    }
    expect(store.get(reportKey(id))!.customMetadata.issue).toBeDefined();
    expect(gh.created()).toHaveLength(1);
    expect(store.has(`pending/${id}`)).toBe(false);
    // The backfill walk is over: it does not list the bucket for it again.
    await cron(env, T0 + DAY + (runs + 1) * 5 * MINUTE);
    expect(JSON.parse(store.get("cursors/backfill.json")!.body).resumeAt).toBeGreaterThan(T0 + 365 * DAY);
  });

  it("keeps a report with a transient failure pending without holding up newer ones", async () => {
    const gh = fakeGitHub();
    gh.refuseCreate(500);
    vi.stubGlobal("fetch", gh.handler);
    const { bucket, store } = fakeBucket();
    const { env } = testEnv({ ...github, BUCKET: bucket });
    for (const n of [1, 2]) {
      store.set(reportKey(reportID(n)), lateReport(reportID(n)));
      store.set(`pending/${reportID(n)}`, { body: "", customMetadata: { receivedAt: new Date(T0).toISOString() } });
    }
    await cron(env, T0 + 10 * MINUTE);
    expect(store.has(`pending/${reportID(1)}`)).toBe(true);
    gh.refuseCreate(0);
    await cron(env, T0 + 15 * MINUTE);
    expect(store.get(reportKey(reportID(1)))!.customMetadata.issue).toBeDefined();
    expect(store.has(`pending/${reportID(1)}`)).toBe(false);
  });
});

describe("the cursor", () => {
  const take = () => true;
  const options = (now: number, extra = {}) => ({ now, pages: 5, max: 20, pauseMs: 60 * MINUTE, take, ...extra });
  const seed = (store: ReturnType<typeof fakeBucket>["store"], count: number) => {
    for (let n = 1; n <= count; n += 1) store.set(reportKey(uuid("b", n)), { body: "{}", customMetadata: {} });
  };
  const cursorFile = (store: ReturnType<typeof fakeBucket>["store"], name: string) => store.get(`cursors/${name}.json`);

  it("treats a key past the end as the end of the walk", async () => {
    const { bucket, store } = fakeBucket();
    seed(store, 3);
    store.set("cursors/t.json", { body: JSON.stringify({ after: "reports/zzzz" }), customMetadata: {} });
    const { env } = testEnv({ BUCKET: bucket });
    const scan = await scanReports(env, "t", options(T0));
    expect(scan!.entries).toEqual([]);
    await scan!.commit();
    expect(JSON.parse(cursorFile(store, "t")!.body)).toEqual({ resumeAt: T0 + 60 * MINUTE });
    expect((await scanReports(env, "t", options(T0 + 61 * MINUTE)))!.entries).toHaveLength(3); // the next walk starts at the top
  });

  it("redoes a batch whose run crashed before commit", async () => {
    const { bucket, store } = fakeBucket();
    seed(store, 30);
    const { env } = testEnv({ BUCKET: bucket });
    const crashed = await scanReports(env, "t", options(T0, { max: 10 }));
    expect(crashed!.entries).toHaveLength(10); // no commit: the run died
    const again = await scanReports(env, "t", options(T0, { max: 10 }));
    expect(again!.entries.map((e) => e.id)).toEqual(crashed!.entries.map((e) => e.id));
    await again!.commit();
    const next = await scanReports(env, "t", options(T0, { max: 10 }));
    expect(next!.entries[0].id).toBe(uuid("b", 11));
  });

  it("wraps around to the first report after the last, resting for the pause", async () => {
    const { bucket, store } = fakeBucket();
    seed(store, 5);
    const { env } = testEnv({ BUCKET: bucket });
    const pass = await scanReports(env, "t", options(T0));
    expect(pass!.entries).toHaveLength(5);
    await pass!.commit();
    expect(await scanReports(env, "t", options(T0 + 30 * MINUTE))).toBeNull();
    const second = await scanReports(env, "t", options(T0 + 61 * MINUTE));
    expect(second!.entries.map((e) => e.id)).toEqual([1, 2, 3, 4, 5].map((n) => uuid("b", n)));
  });

  it("starts over, logging once, when the cursor file is unreadable", async () => {
    const warn = vi.spyOn(console, "warn").mockImplementation(() => {});
    const { bucket, store } = fakeBucket();
    seed(store, 3);
    store.set("cursors/t.json", { body: "{not json", customMetadata: {} });
    const { env } = testEnv({ BUCKET: bucket });
    const scan = await scanReports(env, "t", options(T0));
    expect(scan!.entries).toHaveLength(3);
    expect(warn).toHaveBeenCalledWith(JSON.stringify({ event: "cursor_unreadable", name: "t" }));
    warn.mockRestore();
  });
});

describe("failing issues in the retention sweep", () => {
  /** `stuck` issues that GitHub answers 503 for, and one closed issue that is due; runs the cron `runs` times. */
  async function sweep(stuck: number, runs: number) {
    const warn = vi.spyOn(console, "warn").mockImplementation(() => {});
    const gh = fakeGitHub();
    const { bucket, store } = fakeBucket();
    const stuckIDs = Array.from({ length: stuck }, (_, n) => uuid("a", n + 1));
    const fine = uuid("a", 9);
    stuckIDs.forEach((id, n) => put(store, id, { kind: "bug", issue: String(2001 + n), receivedAt: new Date(T0).toISOString() }));
    put(store, fine, { kind: "bug", issue: "2009", receivedAt: new Date(T0).toISOString() });
    gh.issues.push({ number: 2009, body: "", state: "closed", closed_at: new Date(T0).toISOString() });
    const inner = gh.handler;
    vi.stubGlobal("fetch", async (input: RequestInfo | URL, init?: RequestInit) =>
      /\/issues\/200[1-8]$/.test(String(input)) ? new Response("", { status: 503 }) : inner(input, init));
    const { env } = testEnv({ ...github, BUCKET: bucket });
    for (let run = 0; run < runs; run += 1) await cron(env, T0 + 40 * DAY + run * 5 * MINUTE);
    return { warn, store, stuckIDs, fine };
  }

  for (const stuck of [1, 2, 3]) {
    it(`skips ${stuck} stuck issue(s) in one batch after three runs and moves on`, async () => {
      const { warn, store, stuckIDs, fine } = await sweep(stuck, 3 * stuck + 2); // one issue a run, three runs on each stuck one
      expect(store.has(`reports/${fine}/original.png`)).toBe(false);
      const walked = JSON.parse(store.get("cursors/retention.json")!.body);
      expect(walked.resumeAt).toBeDefined(); // the batch was committed: the walk reached its end
      for (const id of stuckIDs) expect(warn).toHaveBeenCalledWith(JSON.stringify({ event: "retention_skipped", id, status: 503 }));
      warn.mockRestore();
    });
  }

  it("keeps looking at a batch with a stuck issue for the first two runs", async () => {
    const { warn, store } = await sweep(2, 2);
    expect(JSON.parse(store.get("cursors/retention.json")!.body).resumeAt).toBeUndefined();
    warn.mockRestore();
  });
});
