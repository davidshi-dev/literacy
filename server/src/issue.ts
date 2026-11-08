import type { Env } from "./index";
import { pendingKey, updateMetadata } from "./reportStore";
import { ISSUE_SEARCH_PAGES } from "./runCaps";

export const GITHUB = "https://api.github.com";
/** The passages are linked, not shown, past this many characters; GitHub refuses a body over 65,536. */
const BODY_LIMIT = 60_000;

export interface StoredReport {
  id: string;
  kind: "bug" | "feature" | "word";
  description: string;
  expected?: string;
  screen?: string;
  appVersion?: string;
  createdAt?: string;
  telemetry?: { createdAt?: string; summary?: string }[];
  word?: {
    mistake?: string;
    /** Filed before several words could be picked. */
    word?: string;
    words?: string[];
    passageText?: string;
    split?: string[];
    correctedText?: string;
    correctedSplit?: string[];
    note?: string;
  };
  passages?: {
    text?: string;
    translation?: string;
    rejection?: string;
    words?: { text?: string; readings?: { pinyin?: string; definitions?: string[] }[] }[];
  }[];
}

const WORD_MISTAKES: Record<string, string> = {
  notText: "not text",
  misread: "misread",
  split: "wrong split",
  meaning: "wrong meaning",
};

/** Text from a reporter must not ping people or break out of a table cell. */
const plain = (value: unknown): string => String(value ?? "").replace(/@/g, "@​");
const cell = (value: unknown): string => plain(value).replace(/\|/g, "\\|").replace(/\s*\n\s*/g, " ");

function clip(text: string, limit: number): string {
  const line = text.split("\n")[0].trim();
  if (line.length <= limit) return line;
  const cut = line.slice(0, limit - 1);
  const space = cut.lastIndexOf(" ");
  return `${(space > limit / 2 ? cut.slice(0, space) : cut).trimEnd()}…`;
}

/** The picked words of a word report, or the one `word` of an older one. */
function pickedWords(w: StoredReport["word"]): string[] {
  return w?.words?.length ? w.words : w?.word ? [w.word] : [];
}

export function issueTitle(report: StoredReport): string {
  if (report.kind === "word") {
    const mistake = WORD_MISTAKES[report.word?.mistake ?? ""] ?? report.word?.mistake ?? "";
    return clip(`Word: ${plain(pickedWords(report.word).join(", ") || report.description)} (${mistake})`, 80);
  }
  return clip(`${report.kind === "bug" ? "Bug" : "Feature"}: ${plain(report.description)}`, 80);
}

type Links = { origin: string; token: string; original: boolean; translated: boolean };

/**
 * The issue body. Intake (`reportLimits.ts`) bounds every field but the passages, so the rest of the body stays far
 * under GitHub's limit; the passages are shown in a collapsed table while the body fits BODY_LIMIT and linked after.
 */
export function issueBody(report: StoredReport, links: Links): string {
  const base = `${links.origin}/v1/files/${report.id}/${links.token}`;
  const out: string[] = [plain(report.description)];
  if (report.expected) out.push(`**Expected:** ${plain(report.expected)}`);
  out.push(`| Screen | Version | Filed |\n|---|---|---|\n| ${cell(report.screen)} | ${cell(report.appVersion)} | ${cell(report.createdAt)} |`);
  if (report.word) {
    const w = report.word;
    const lines = [`**Word report:** ${cell(WORD_MISTAKES[w.mistake ?? ""] ?? w.mistake)}`, pickedWords(w).length > 1 ? `- Words: ${plain(pickedWords(w).join(", "))}` : `- Word: ${plain(pickedWords(w)[0])}`];
    if (w.passageText) lines.push(`- Passage: ${plain(w.passageText)}`);
    if (w.split?.length) lines.push(`- Split as: ${plain(w.split.join(" | "))}`);
    if (w.correctedText) lines.push(`- Should read: ${plain(w.correctedText)}`);
    if (w.correctedSplit?.length) lines.push(`- Should split: ${plain(w.correctedSplit.join(" | "))}`);
    if (w.note) lines.push(`- Note: ${plain(w.note)}`);
    out.push(lines.join("\n"));
  }
  if (report.telemetry?.length) {
    const items = report.telemetry.map((t) => `- \`${String(t.summary ?? "").replace(/`/g, "'")}\``);
    out.push(`**Telemetry at filing time**\n${items.join("\n")}`);
  }
  if (links.translated) out.push(`![Translated view](${base}/translated.png)`);
  if (links.original) out.push(`![Original screenshot](${base}/original.png)`);
  if (report.passages?.length) {
    const rows = report.passages.map((p) => {
      const words = (p.words ?? [])
        .map((w) => `${w.text ?? ""} ${w.readings?.[0]?.pinyin ?? ""} (${w.readings?.[0]?.definitions?.[0] ?? ""})`.trim())
        .join(" · ");
      const kept = p.rejection ? `rejected: ${p.rejection}` : "yes";
      return `| ${cell(p.text)} | ${cell(p.translation)} | ${cell(kept)} | ${cell(words)} |`;
    });
    const table = `| Text | Translation | Kept | Words |\n|---|---|---|---|\n${rows.join("\n")}`;
    const section = `<details><summary>${report.passages.length} passage${report.passages.length === 1 ? "" : "s"}</summary>\n\n${table}\n\n</details>`;
    out.push(out.join("\n\n").length + section.length > BODY_LIMIT ? `[All ${report.passages.length} passages](${base}/passages.json)` : section);
  }
  out.push(`<!-- report:${report.id} -->`);
  return out.join("\n\n");
}

export function githubHeaders(env: Env): Record<string, string> {
  return {
    Authorization: `Bearer ${env.GITHUB_TOKEN}`,
    Accept: "application/vnd.github+json",
    "Content-Type": "application/json",
    "User-Agent": "literacy-api",
    "X-GitHub-Api-Version": "2022-11-28",
  };
}

/** Statuses that mean GitHub refused this one report; any other 4xx is our configuration. */
const REFUSALS = new Set([400, 413, 422, 451]);

/**
 * Opens the report's issue, once. Safe to call again: it stops when the report already has an issue number, and it
 * first looks for an issue that already carries the report's marker (a first call whose number was never saved).
 * A transient GitHub failure leaves the report for the next cron run; a per-report refusal (400, 413, 422, 451)
 * is recorded as `issueError` and not retried. Nothing here throws.
 */
export type IssueOutcome = "opened" | "already" | "unauthorized" | "failed" | "rejected" | "unconfigured";

export async function openIssue(env: Env, id: string): Promise<IssueOutcome> {
  const outcome = await tryOpenIssue(env, id);
  // Settled for good (issue exists, report gone, or refused): the retry stops looking at it.
  if (outcome === "opened" || outcome === "already" || outcome === "rejected") {
    try {
      await env.BUCKET.delete(pendingKey(id));
    } catch {
      // the marker stays; the next run finds the report settled and deletes it
    }
  }
  return outcome;
}

/** Issues a search page returns (GitHub's maximum). */
const SEARCH_PAGE = 100;

/** GitHub's clock may trail the Worker's by a little; an issue made just after the report arrived must not look older. */
const CLOCK_SKEW_MS = 60 * 1000;

/**
 * The number of the issue already carrying the report's marker. Newest created first, stopping at the first issue
 * created before the report arrived: the report's own issue was created after that, so the window is only the
 * from-app issues opened since, however many older ones are later updated (which `since` would count). If the search
 * ends at ISSUE_SEARCH_PAGES without reaching that edge the answer is unknown, and the caller must not open an issue.
 */
async function findIssue(env: Env, id: string, receivedAt: string): Promise<number | "none" | "unauthorized" | "failed"> {
  const edge = Date.parse(receivedAt) - CLOCK_SKEW_MS; // NaN (no usable time) never stops the search early
  for (let page = 1; page <= ISSUE_SEARCH_PAGES; page += 1) {
    const listed = await fetch(
      `${GITHUB}/repos/${env.GITHUB_REPO}/issues?labels=from-app&state=all&sort=created&direction=desc&per_page=${SEARCH_PAGE}&page=${page}`,
      { headers: githubHeaders(env) },
    );
    if (listed.status === 401 || listed.status === 403) return "unauthorized";
    if (!listed.ok) return "failed";
    const issues = (await listed.json()) as { number: number; body?: string; created_at?: string }[];
    const found = issues.find((i) => i.body?.includes(`<!-- report:${id} -->`));
    if (found) return found.number;
    const last = issues[issues.length - 1];
    if (issues.length < SEARCH_PAGE || Date.parse(last.created_at ?? "") < edge) return "none";
  }
  console.warn(JSON.stringify({ event: "issue_search_incomplete", id }));
  return "failed";
}

async function tryOpenIssue(env: Env, id: string): Promise<IssueOutcome> {
  try {
    if (!env.GITHUB_TOKEN || !env.GITHUB_REPO) return "unconfigured";
    const key = `reports/${id}/report.json`;
    const object = await env.BUCKET.get(key);
    if (!object || object.customMetadata?.issue) return "already";
    const meta = object.customMetadata ?? {};
    const text = await object.text();
    let report: StoredReport;
    try {
      report = JSON.parse(text) as StoredReport;
    } catch {
      // No issue can ever be made from this file: record it and stop, so it can't starve the retry batch.
      await updateMetadata(env, key, { issueError: "unreadable" });
      console.warn(JSON.stringify({ event: "report_unreadable", id }));
      return "rejected";
    }
    const save = async (number: number) =>
      env.BUCKET.put(key, text, {
        httpMetadata: { contentType: "application/json" },
        customMetadata: { ...meta, issue: String(number) },
      });

    const search = await findIssue(env, id, meta.receivedAt ?? "");
    if (search === "unauthorized" || search === "failed") return search;
    if (search !== "none") {
      await save(search);
      return "opened";
    }

    const labels = [report.kind, "from-app"];
    for (const name of labels) {
      // A label that already exists answers 422; either way it is there afterwards.
      await fetch(`${GITHUB}/repos/${env.GITHUB_REPO}/labels`, {
        method: "POST",
        headers: githubHeaders(env),
        body: JSON.stringify({ name }),
      });
    }
    const images = await Promise.all([
      env.BUCKET.head(`reports/${id}/original.png`),
      env.BUCKET.head(`reports/${id}/translated.png`),
    ]);
    const created = await fetch(`${GITHUB}/repos/${env.GITHUB_REPO}/issues`, {
      method: "POST",
      headers: githubHeaders(env),
      body: JSON.stringify({
        title: issueTitle(report),
        body: issueBody(report, { origin: meta.origin ?? "", token: meta.token ?? "", original: !!images[0], translated: !!images[1] }),
        labels,
      }),
    });
    if (created.status === 401 || created.status === 403) return "unauthorized";
    if (!created.ok) {
      // GitHub refused this report itself (e.g. 422, body too long): retrying cannot help, so record it and stop.
      // Other 4xx (404, 410) mean our own config is wrong, so they stay retryable.
      if (REFUSALS.has(created.status)) {
        await updateMetadata(env, key, { issueError: String(created.status) });
        console.warn(JSON.stringify({ event: "report_rejected", id, status: created.status }));
        return "rejected";
      }
      return "failed";
    }
    const number = ((await created.json()) as { number: number }).number;
    await save(number);
    return "opened";
  } catch {
    return "failed"; // left for the cron
  }
}
