import type { Env } from "./index";
import { GITHUB, githubHeaders } from "./issue";
import { MAX_FAILED_RUNS, RETENTION_PAGES, RETENTION_PER_RUN } from "./runCaps";
import { scanReports, updateMetadata } from "./reportStore";

const DAY_MS = 24 * 60 * 60 * 1000;
export const IMAGE_DAYS = 30;

const PASS_PAUSE_MS = 60 * 60 * 1000;

/** The issue's close time (null while open or gone), or the failing status (0: no answer) when GitHub can't answer now. */
async function closeTime(env: Env, number: number): Promise<string | null | { status: number }> {
  let response: Response;
  try {
    response = await fetch(`${GITHUB}/repos/${env.GITHUB_REPO}/issues/${number}`, { headers: githubHeaders(env) });
  } catch {
    return { status: 0 };
  }
  if (response.status === 404 || response.status === 410) return null;
  if (!response.ok) return { status: response.status };
  const issue = (await response.json()) as { state?: string; closed_at?: string | null };
  return issue.state === "closed" ? (issue.closed_at ?? null) : null;
}

/**
 * A bug or feature report's images go 30 days after its issue closed (a word report's stay for the recognition
 * backtest). The close time is recorded when first seen and cleared if the issue is reopened, so a reopened
 * issue keeps its images; once removed, the issue gets one comment and the files route answers 404.
 */
export async function sweepRetention(env: Env, now: number): Promise<void> {
  if (!env.GITHUB_TOKEN || !env.GITHUB_REPO) return;
  const scan = await scanReports(env, "retention", {
    now,
    pages: RETENTION_PAGES,
    max: RETENTION_PER_RUN,
    pauseMs: PASS_PAUSE_MS,
    take: (r) => Boolean(r.meta.issue) && r.meta.kind !== "word" && r.meta.imagesRemoved !== "true",
  });
  if (!scan) return;

  let hold = false;
  for (const report of scan.entries) {
    const number = Number(report.meta.issue);
    const closedAt = await closeTime(env, number);
    if (typeof closedAt === "object" && closedAt !== null) {
      // Look at this batch again next run, unless this issue has failed MAX_FAILED_RUNS runs in a row: skip it, so
      // stuck issues can't hold the sweep in place. It is seen again when the walk wraps around.
      if (scan.fail(report.id) < MAX_FAILED_RUNS) {
        hold = true;
        continue;
      }
      console.warn(JSON.stringify({ event: "retention_skipped", id: report.id, status: closedAt.status }));
      continue;
    }
    if (!closedAt) {
      if (report.meta.closedAt) await updateMetadata(env, report.key, { closedAt: undefined });
      continue;
    }
    const due = now - Date.parse(closedAt) >= IMAGE_DAYS * DAY_MS;
    if (due) await env.BUCKET.delete([`reports/${report.id}/original.png`, `reports/${report.id}/translated.png`]);
    // One rewrite of the metadata for both the close time and the removal.
    if (due || report.meta.closedAt !== closedAt) {
      await updateMetadata(env, report.key, due ? { closedAt, imagesRemoved: "true" } : { closedAt });
    }
    if (!due) continue;
    await fetch(`${GITHUB}/repos/${env.GITHUB_REPO}/issues/${number}/comments`, {
      method: "POST",
      headers: githubHeaders(env),
      body: JSON.stringify({ body: "The report's images were removed 30 days after this issue was closed." }),
    });
  }
  if (hold) await scan.hold();
  else await scan.commit();
}
