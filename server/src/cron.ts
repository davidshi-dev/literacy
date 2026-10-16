import type { Env } from "./index";
import { openIssue } from "./issue";
import { listReports } from "./reportStore";
import { sweepRetention } from "./retention";

const SETTLE_MS = 2 * 60 * 1000;
const PER_RUN = 20;

/** Opens the issue for reports stored over two minutes ago that have none and were not refused for good, oldest first, at most 20 a run. */
export async function retryIssues(env: Env, now: number): Promise<void> {
  const waiting = (await listReports(env))
    .filter((r) => !r.meta.issue && !r.meta.issueError && now - Date.parse(r.meta.receivedAt ?? "") > SETTLE_MS)
    .sort((a, b) => Date.parse(a.meta.receivedAt!) - Date.parse(b.meta.receivedAt!))
    .slice(0, PER_RUN);
  for (const report of waiting) {
    const outcome = await openIssue(env, report.id);
    if (outcome === "unauthorized" || outcome === "unconfigured") return; // every report would fail the same way
  }
}

/** Every five minutes: retry issues. Once an hour (the run in the hour's first five minutes): the retention sweep. */
export async function runScheduled(env: Env, scheduledTime: number): Promise<void> {
  await retryIssues(env, scheduledTime);
  if (new Date(scheduledTime).getUTCMinutes() < 5) await sweepRetention(env, scheduledTime);
}
