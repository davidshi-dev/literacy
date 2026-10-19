import { vi } from "vitest";
import { authed } from "./helpers";

export const PNG = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 1, 2, 3, 4]);
export const reportID = (n = 1) => `10000000-0000-4000-8000-${String(n).padStart(12, "0")}`;

export function bugReport(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    id: reportID(),
    kind: "bug",
    description: "The 9:30 at the top right corner was detected as a word.\nIt keeps happening.",
    expected: "the clock is ignored",
    screen: "Translated screen",
    appVersion: "0.3.0 (12)",
    createdAt: "2026-10-13T09:12:00Z",
    telemetry: [{ createdAt: "2026-10-13T09:11:58Z", summary: "capture succeeded · 59 passages" }],
    passages: [
      { text: "日", translation: "Sun", rejection: "picture" },
      {
        text: "请问火车站在哪里？",
        translation: "Excuse me, where is the train station?",
        words: [{ text: "火车站", readings: [{ pinyin: "huǒ chē zhàn", pinyinPlain: "huochezhan", definitions: ["train station"] }] }],
      },
    ],
    hasAttachment: true,
    hasTranslatedView: true,
    ...overrides,
  };
}

export interface Parts {
  report?: unknown | string;
  original?: Uint8Array | null;
  translated?: Uint8Array | null;
}

export function reportRequest(parts: Parts, headers: Record<string, string> = {}): Request {
  const form = new FormData();
  if (parts.report !== undefined) {
    form.set("report", typeof parts.report === "string" ? parts.report : JSON.stringify(parts.report));
  }
  if (parts.original) form.set("original", new File([parts.original], "original.png", { type: "image/png" }));
  if (parts.translated) form.set("translated", new File([parts.translated], "translated.png", { type: "image/png" }));
  return new Request("https://api.test/v1/reports", { method: "POST", headers: { ...authed(), ...headers }, body: form });
}

export interface GitHubCall {
  method: string;
  url: string;
  body?: Record<string, unknown>;
}

/** A stand-in for GitHub's REST API on the global `fetch`; records every call. */
export function fakeGitHub(options: { down?: boolean; existing?: { number: number; body: string; created_at?: string }[] } = {}) {
  const calls: GitHubCall[] = [];
  const issues: { number: number; body: string; state: string; closed_at: string | null; created_at?: string }[] = (options.existing ?? []).map((i) => ({
    ...i,
    state: "open",
    closed_at: null,
  }));
  let next = 100;
  let status = options.down ? 503 : 0;
  let createStatus = 0;
  const handler = vi.fn(async (input: RequestInfo | URL, init?: RequestInit) => {
    const url = String(input);
    const method = init?.method ?? "GET";
    const body = init?.body ? (JSON.parse(String(init.body)) as Record<string, unknown>) : undefined;
    calls.push({ method, url, body });
    if (status) return new Response("unavailable", { status });
    const single = /\/issues\/(\d+)$/.exec(url);
    if (method === "GET" && single) {
      const issue = issues.find((i) => i.number === Number(single[1]));
      return issue ? Response.json(issue) : new Response("not found", { status: 404 });
    }
    if (method === "GET" && url.includes("/issues")) {
      const query = new URL(url).searchParams;
      const wanted = query.get("state") ?? "open";
      // Like GitHub: newest first unless direction=asc, `per_page` (30 by default) a page, pages counted from 1.
      const ordered = issues.filter((i) => wanted === "all" || i.state === wanted).sort((a, b) => (query.get("direction") === "asc" ? a.number - b.number : b.number - a.number));
      const size = Number(query.get("per_page") ?? 30);
      const page = Number(query.get("page") ?? 1);
      // Like GitHub, every issue has a creation time; one given none was created "now", after any report filed earlier.
      const stamped = ordered.map((i) => ({ ...i, created_at: i.created_at ?? new Date().toISOString() }));
      return Response.json(stamped.slice((page - 1) * size, page * size));
    }
    if (method === "POST" && url.endsWith("/labels")) return Response.json({ message: "already_exists" }, { status: 422 });
    if (method === "POST" && url.endsWith("/issues")) {
      if (createStatus) return Response.json({ message: "refused" }, { status: createStatus });
      const number = next++;
      issues.push({ number, body: String(body?.body ?? ""), state: "open", closed_at: null, created_at: new Date().toISOString() });
      return Response.json({ number, html_url: `https://github.com/x/y/issues/${number}` }, { status: 201 });
    }
    if (method === "POST" && url.includes("/comments")) return Response.json({}, { status: 201 });
    return new Response("not found", { status: 404 });
  });
  return {
    calls,
    issues,
    handler,
    created: () => calls.filter((c) => c.method === "POST" && c.url.endsWith("/issues")),
    comments: () => calls.filter((c) => c.method === "POST" && c.url.includes("/comments")),
    /** Makes every call answer `code` (0 = healthy again). */
    answer: (code: number) => {
      status = code;
    },
    /** Makes only the issue-create call answer `code` (0 = healthy again). */
    refuseCreate: (code: number) => {
      createStatus = code;
    },
    close: (number: number, at: string) => {
      const issue = issues.find((i) => i.number === number)!;
      issue.state = "closed";
      issue.closed_at = at;
    },
    reopen: (number: number) => {
      const issue = issues.find((i) => i.number === number)!;
      issue.state = "open";
      issue.closed_at = null;
    },
  };
}
