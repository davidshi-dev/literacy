import type { Env } from "./index";
import { listReports, updateMetadata } from "./reportStore";

const DAY_MS = 24 * 60 * 60 * 1000;
export const IMAGE_DAYS = 30;
const PAGES = 5;
const GITHUB = "https://api.github.com";

async function closedIssues(env: Env): Promise<Map<number, string> | null> {
  const closed = new Map<number, string>();
  for (let page = 1; page <= PAGES; page += 1) {
    const response = await fetch(
      `${GITHUB}/repos/${env.GITHUB_REPO}/issues?labels=from-app&state=closed&per_page=100&page=${page}`,
      {
        headers: {
          Authorization: `Bearer ${env.GITHUB_TOKEN}`,
          Accept: "application/vnd.github+json",
          "User-Agent": "literacy-api",
          "X-GitHub-Api-Version": "2022-11-28",
        },
      },
    );
    if (!response.ok) return null;
    const issues = (await response.json()) as { number: number; closed_at?: string | null }[];
    for (const issue of issues) if (issue.closed_at) closed.set(issue.number, issue.closed_at);
    if (issues.length < 100) break;
  }
  return closed;
}

/**
 * A bug or feature report's images go 30 days after its issue closed (a word report's stay for the recognition
 * backtest). The close time is recorded when first seen and cleared if the issue is reopened, so a reopened
 * issue keeps its images; once removed, the issue gets one comment and the files route answers 404.
 */
export async function sweepRetention(env: Env, now: number): Promise<void> {
  if (!env.GITHUB_TOKEN || !env.GITHUB_REPO) return;
  const candidates = (await listReports(env)).filter(
    (r) => r.meta.issue && r.meta.kind !== "word" && r.meta.imagesRemoved !== "true",
  );
  if (candidates.length === 0) return;
  const closed = await closedIssues(env);
  if (!closed) return;

  for (const report of candidates) {
    const number = Number(report.meta.issue);
    const closedAt = closed.get(number);
    if (!closedAt) {
      if (report.meta.closedAt) await updateMetadata(env, report.key, { closedAt: undefined });
      continue;
    }
    if (report.meta.closedAt !== closedAt) await updateMetadata(env, report.key, { closedAt });
    if (now - Date.parse(closedAt) < IMAGE_DAYS * DAY_MS) continue;

    await env.BUCKET.delete([`reports/${report.id}/original.png`, `reports/${report.id}/translated.png`]);
    await updateMetadata(env, report.key, { imagesRemoved: "true", closedAt });
    await fetch(`${GITHUB}/repos/${env.GITHUB_REPO}/issues/${number}/comments`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${env.GITHUB_TOKEN}`,
        Accept: "application/vnd.github+json",
        "Content-Type": "application/json",
        "User-Agent": "literacy-api",
        "X-GitHub-Api-Version": "2022-11-28",
      },
      body: JSON.stringify({ body: "The report's images were removed 30 days after this issue was closed." }),
    });
  }
}
