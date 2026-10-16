import type { Env } from "./index";
import { openIssue } from "./issue";
import { listPending, markPending, scanReports } from "./reportStore";
import { sweepRetention } from "./retention";

const SETTLE_MS = 2 * 60 * 1000;
/** Issues opened a run: each costs up to 4 GitHub calls and 5 bucket operations. Lower these to fit a plan's limits. */
const RETRY_PER_RUN = 20;
/** Markers read a run (one listing); the oldest settled RETRY_PER_RUN of them are tried. */
const PENDING_LISTED = 1000;
/** The one-time marker backfill: listing pages and markers written a run. */
const BACKFILL_PAGES = 5;
const BACKFILL_PER_RUN = 20;
const BACKFILL_DONE_MS = 100 * 365 * 24 * 60 * 60 * 1000;

/**
 * Opens the issue for reports stored over two minutes ago that still have a `pending/` marker, oldest first, at
 * most 20 a run. It never looks at the report bucket, so a new report waits at most one run however many are stored.
 */
export async function retryIssues(env: Env, now: number): Promise<void> {
  const waiting = (await listPending(env, PENDING_LISTED))
    .filter((p) => now - Date.parse(p.receivedAt) > SETTLE_MS)
    .sort((a, b) => Date.parse(a.receivedAt) - Date.parse(b.receivedAt))
    .slice(0, RETRY_PER_RUN);
  for (const { id } of waiting) {
    const outcome = await openIssue(env, id);
    if (outcome === "unauthorized" || outcome === "unconfigured") return; // every report would fail the same way; look again next run
  }
}

/**
 * Marks reports stored before markers existed (no issue number, not refused) as pending: one walk of the bucket
 * through a cursor, then never again (the cursor rests for a hundred years). Writing a marker twice is harmless.
 */
export async function backfillPending(env: Env, now: number): Promise<void> {
  const scan = await scanReports(env, "backfill", {
    now,
    pages: BACKFILL_PAGES,
    max: BACKFILL_PER_RUN,
    pauseMs: BACKFILL_DONE_MS,
    take: (r) => !r.meta.issue && !r.meta.issueError,
  });
  if (!scan) return;
  for (const report of scan.entries) await markPending(env, report.id, report.meta.receivedAt ?? "");
  await scan.commit();
}

/** Every five minutes: retry issues, then a bounded step of the retention sweep (and the one-time backfill). */
export async function runScheduled(env: Env, scheduledTime: number): Promise<void> {
  await backfillPending(env, scheduledTime);
  await retryIssues(env, scheduledTime);
  await sweepRetention(env, scheduledTime);
}
