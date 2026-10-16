import type { Env } from "./index";

export interface ReportEntry {
  id: string;
  key: string;
  meta: Record<string, string>;
}

const MAX_PAGES = 10;

/** Every stored report's metadata, at most 10,000 (ten pages of the bucket listing). */
export async function listReports(env: Env): Promise<ReportEntry[]> {
  const found: ReportEntry[] = [];
  let cursor: string | undefined;
  for (let page = 0; page < MAX_PAGES; page += 1) {
    const listing = await env.BUCKET.list({ prefix: "reports/", include: ["customMetadata"], cursor });
    for (const object of listing.objects) {
      const match = /^reports\/([^/]+)\/report\.json$/.exec(object.key);
      if (match) found.push({ id: match[1], key: object.key, meta: object.customMetadata ?? {} });
    }
    if (!listing.truncated) break;
    cursor = listing.cursor;
  }
  return found;
}

const SCAN_PAGE = 1000;

interface ScanState {
  after?: string;
  resumeAt?: number;
  /** Reports that stopped the last uncommitted batch, and in how many runs in a row (only ids of that batch). */
  failing?: Record<string, number>;
}

export interface Scan {
  entries: ReportEntry[];
  /** Moves the cursor past `entries`; skip it to look at the same reports again next run. */
  commit(): Promise<void>;
  /** Counts this report as having stopped the batch; returns how many runs in a row it has (this one included). Kept by `hold`. */
  fail(id: string): number;
  /** Looks at this batch again next run: keeps the cursor and the `fail` counts of this run (and no others). */
  hold(): Promise<void>;
}

const jsonType = { httpMetadata: { contentType: "application/json" } };

/** The saved cursor; a missing or unreadable file means a walk from the start (the unreadable one is logged). */
async function loadState(env: Env, name: string, stateKey: string): Promise<ScanState> {
  const saved = await env.BUCKET.get(stateKey);
  if (!saved) return {};
  try {
    const parsed: unknown = JSON.parse(await saved.text());
    if (typeof parsed === "object" && parsed !== null && !Array.isArray(parsed)) return parsed as ScanState;
  } catch {
    // falls through to the log line
  }
  console.warn(JSON.stringify({ event: "cursor_unreadable", name }));
  return {};
}

/** A marker per report still waiting for its issue; the retry lists only these, however large the bucket is. */
const PENDING = "pending/";
export const pendingKey = (id: string) => `${PENDING}${id}`;

export async function markPending(env: Env, id: string, receivedAt: string): Promise<void> {
  await env.BUCKET.put(pendingKey(id), "", { customMetadata: { receivedAt } });
}

/** Up to `limit` markers (in id order, one listing): the report id and when it was stored. */
export async function listPending(env: Env, limit: number): Promise<{ id: string; receivedAt: string }[]> {
  const listing = await env.BUCKET.list({ prefix: PENDING, include: ["customMetadata"], limit });
  return listing.objects.map((o) => ({ id: o.key.slice(PENDING.length), receivedAt: o.customMetadata?.receivedAt ?? "" }));
}

/**
 * One bounded step of a walk over every stored report, carried across cron runs by a cursor kept in the bucket
 * (`cursors/<name>.json`; an unreadable one starts the walk over). A step lists at most `pages` pages of 1,000 objects and returns at most `max` reports
 * that pass `take`, in key order. When the walk reaches the end of the bucket, `commit` starts the next walk
 * after `pauseMs`; until then this returns null.
 */
export async function scanReports(
  env: Env,
  name: string,
  options: { now: number; pages: number; max: number; pauseMs: number; take: (r: ReportEntry) => boolean },
): Promise<Scan | null> {
  const stateKey = `cursors/${name}.json`;
  const state = await loadState(env, name, stateKey);
  if (state.resumeAt && options.now < state.resumeAt) return null;

  const entries: ReportEntry[] = [];
  let last = state.after;
  let finished = false;
  for (let page = 0; page < options.pages && !finished; page += 1) {
    const listing = await env.BUCKET.list({ prefix: "reports/", include: ["customMetadata"], startAfter: last, limit: SCAN_PAGE });
    for (const object of listing.objects) {
      const match = /^reports\/([^/]+)\/report\.json$/.exec(object.key);
      const entry = match && { id: match[1], key: object.key, meta: object.customMetadata ?? {} };
      if (entry && options.take(entry)) entries.push(entry);
      last = object.key;
      if (entries.length >= options.max) break;
    }
    if (entries.length >= options.max) break;
    finished = !listing.truncated;
  }

  const failed: Record<string, number> = {};
  return {
    entries,
    async commit() {
      const next: ScanState = finished ? { resumeAt: options.now + options.pauseMs } : { after: last };
      await env.BUCKET.put(stateKey, JSON.stringify(next), jsonType);
    },
    fail(id) {
      const before = state.failing?.[id];
      failed[id] = (typeof before === "number" ? before : 0) + 1;
      return failed[id];
    },
    async hold() {
      await env.BUCKET.put(stateKey, JSON.stringify({ ...state, failing: failed }), jsonType);
    },
  };
}

/** Rewrites a report's metadata (R2 can't change it in place); a value of `undefined` removes the key. */
export async function updateMetadata(env: Env, key: string, changes: Record<string, string | undefined>): Promise<void> {
  const object = await env.BUCKET.get(key);
  if (!object) return;
  const meta: Record<string, string> = { ...object.customMetadata };
  for (const [name, value] of Object.entries(changes)) {
    if (value === undefined) delete meta[name];
    else meta[name] = value;
  }
  await env.BUCKET.put(key, await object.text(), { httpMetadata: { contentType: "application/json" }, customMetadata: meta });
}
