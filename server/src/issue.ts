import type { Env } from "./index";
import { pendingKey, updateMetadata } from "./reportStore";

export const GITHUB = "https://api.github.com";
export const BODY_LIMIT = 60_000;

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
    word?: string;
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

export function issueTitle(report: StoredReport): string {
  if (report.kind === "word") {
    const mistake = WORD_MISTAKES[report.word?.mistake ?? ""] ?? report.word?.mistake ?? "";
    return clip(`Word: ${plain(report.word?.word ?? report.description)} (${mistake})`, 80);
  }
  return clip(`${report.kind === "bug" ? "Bug" : "Feature"}: ${plain(report.description)}`, 80);
}

type Links = { origin: string; token: string; original: boolean; translated: boolean };

/** The long fields, in the order they are shortened when a body is over BODY_LIMIT. */
const SHORTENED_ORDER = ["description", "expected", "word", "telemetry"] as const;
type Field = (typeof SHORTENED_ORDER)[number];
type Caps = Partial<Record<Field, number>>;
/** Each round cuts the fields, in that order and only while the body is still too long, to this many characters (a telemetry line likewise, and at most 20 lines). */
const SHORTENED_LENGTHS = [2000, 500, 100, 0];
const SHORTENED = "(shortened)";

function cut(text: string, cap: number | undefined): string {
  return cap === undefined || text.length <= cap ? text : `${text.slice(0, cap).trimEnd()}… ${SHORTENED}`;
}

/**
 * The issue body. When it would pass BODY_LIMIT, the description, then the expected text, then the word fields, then
 * the telemetry lines are shortened (each cut field ends "(shortened)") until it fits, and a link to the full stored
 * report is added. Nothing is cut when the body fits.
 */
export function issueBody(report: StoredReport, links: Links): string {
  const caps: Caps = {};
  let body = buildBody(report, links, caps);
  for (const length of SHORTENED_LENGTHS) {
    for (const field of SHORTENED_ORDER) {
      if (body.length <= BODY_LIMIT) return body;
      caps[field] = length;
      body = buildBody(report, links, caps);
    }
  }
  return body;
}

/** Only a word report has an owner route that serves the whole stored report; any other is named by its id. */
function fullReportLine(report: StoredReport, origin: string): string {
  return report.kind === "word"
    ? `Full report: ${origin}/v1/word-reports/${report.id} (owner key needed)`
    : `Full report: stored as \`reports/${report.id}/report.json\` (no route serves it)`;
}

function buildBody(report: StoredReport, links: Links, caps: Caps): string {
  const shortened = Object.keys(caps).length > 0;
  const text = (value: unknown, field: Field) => plain(cut(String(value ?? ""), caps[field]));
  const base = `${links.origin}/v1/files/${report.id}/${links.token}`;
  const out: string[] = [text(report.description, "description")];
  if (report.expected) out.push(`**Expected:** ${text(report.expected, "expected")}`);
  out.push(`| Screen | Version | Filed |\n|---|---|---|\n| ${cell(report.screen)} | ${cell(report.appVersion)} | ${cell(report.createdAt)} |`);
  if (report.word) {
    const w = report.word;
    const lines = [`**Word report:** ${cell(WORD_MISTAKES[w.mistake ?? ""] ?? w.mistake)}`, `- Word: ${text(w.word, "word")}`];
    if (w.passageText) lines.push(`- Passage: ${text(w.passageText, "word")}`);
    if (w.split?.length) lines.push(`- Split as: ${text(w.split.join(" | "), "word")}`);
    if (w.correctedText) lines.push(`- Should read: ${text(w.correctedText, "word")}`);
    if (w.correctedSplit?.length) lines.push(`- Should split: ${text(w.correctedSplit.join(" | "), "word")}`);
    if (w.note) lines.push(`- Note: ${text(w.note, "word")}`);
    out.push(lines.join("\n"));
  }
  if (report.telemetry?.length) {
    const lines = caps.telemetry === undefined ? report.telemetry : report.telemetry.slice(0, 20);
    const items = lines.map((t) => `- \`${cut(String(t.summary ?? ""), caps.telemetry).replace(/`/g, "'")}\``);
    if (lines.length < report.telemetry.length) items.push(`- … ${report.telemetry.length - lines.length} more ${SHORTENED}`);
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
  if (shortened) out.push(fullReportLine(report, links.origin));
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

    const since = encodeURIComponent(meta.receivedAt ?? "");
    const listed = await fetch(`${GITHUB}/repos/${env.GITHUB_REPO}/issues?labels=from-app&state=all&since=${since}&per_page=100`, {
      headers: githubHeaders(env),
    });
    if (listed.status === 401 || listed.status === 403) return "unauthorized";
    if (!listed.ok) return "failed";
    const found = ((await listed.json()) as { number: number; body?: string }[]).find((i) => i.body?.includes(`<!-- report:${id} -->`));
    if (found) {
      await save(found.number);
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
