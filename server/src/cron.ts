import type { Env } from "./index";
import { openIssue } from "./issue";
import { scanReports } from "./reportStore";
import { sweepRetention } from "./retention";

const SETTLE_MS = 2 * 60 * 1000;
const PER_RUN = 20;
const PAGES = 5;

/**
 * Opens the issue for reports stored over two minutes ago that have none and were not refused for good, oldest
 * first among the batch, at most 20 a run. Each run looks at the next five pages of the bucket listing; the
 * walk starts over at the end.
 */
export async function retryIssues(env: Env, now: number): Promise<void> {
  const scan = await scanReports(env, "retry", {
    now,
    pages: PAGES,
    max: PER_RUN,
    pauseMs: 0,
    take: (r) => !r.meta.issue && !r.meta.issueError && now - Date.parse(r.meta.receivedAt ?? "") > SETTLE_MS,
  });
  if (!scan) return;
  const waiting = scan.entries.sort((a, b) => Date.parse(a.meta.receivedAt!) - Date.parse(b.meta.receivedAt!));
  for (const report of waiting) {
    const outcome = await openIssue(env, report.id);
    if (outcome === "unauthorized" || outcome === "unconfigured") return; // every report would fail the same way; look again next run
  }
  await scan.commit();
}

/** Every five minutes: retry issues, then a bounded step of the retention sweep. */
export async function runScheduled(env: Env, scheduledTime: number): Promise<void> {
  await retryIssues(env, scheduledTime);
  await sweepRetention(env, scheduledTime);
}
