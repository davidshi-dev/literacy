import type { Env } from "./index";
import { openIssue } from "./issue";
import { listPending, markPending, scanReports } from "./reportStore";
import { sweepRetention } from "./retention";
import { BACKFILL_DONE_MS, BACKFILL_PAGES, BACKFILL_PER_RUN, PENDING_LISTED, RETRY_PER_RUN, SETTLE_MS } from "./runCaps";


/**
 * Opens the issue for reports stored over two minutes ago that still have a `pending/` marker, oldest first, at
 * most RETRY_PER_RUN a run. It never looks at the report bucket, so a new report waits at most one run however many are stored.
 */
export async function retryIssues(env: Env, now: number): Promise<void> {
  // A marker without a readable time counts as the oldest: it is retried, not stuck forever.
  const storedAt = (receivedAt: string) => Date.parse(receivedAt) || 0;
  const waiting = (await listPending(env, PENDING_LISTED))
    .filter((p) => now - storedAt(p.receivedAt) > SETTLE_MS)
    .sort((a, b) => storedAt(a.receivedAt) - storedAt(b.receivedAt))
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

/** Every five minutes: backfill, retry issues, then a bounded step of the retention sweep. One failing step doesn't skip the others. */
export async function runScheduled(env: Env, scheduledTime: number): Promise<void> {
  const steps: [string, (env: Env, now: number) => Promise<void>][] = [
    ["backfill", backfillPending],
    ["retry", retryIssues],
    ["retention", sweepRetention],
  ];
  for (const [step, run] of steps) {
    try {
      await run(env, scheduledTime);
    } catch (error) {
      console.error(JSON.stringify({ event: "cron_step_failed", step, error: error instanceof Error ? error.name : "unknown" }));
    }
  }
}
