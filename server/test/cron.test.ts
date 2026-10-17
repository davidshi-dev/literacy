import { reset } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import worker from "../src/index";
import { MAX_FAILED_RUNS, RETRY_PER_RUN } from "../src/runCaps";
import { call, settle, testContext, testEnv } from "./helpers";
import { PNG, bugReport, fakeGitHub, reportID, reportRequest } from "./reportHelpers";

const github = { GITHUB_TOKEN: "ghp_test", GITHUB_REPO: "owner/repo" };
const T0 = Date.UTC(2026, 9, 13, 12, 0, 0);
const MINUTE = 60_000;
const DAY = 24 * 60 * MINUTE;
const install = (n: number) => `9a8b7c6d-5e4f-4a3b-8c2d-${String(n).padStart(12, "0")}`;

beforeEach(() => {
  vi.useFakeTimers({ toFake: ["Date"] });
  vi.setSystemTime(T0);
});
afterEach(async () => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
  await reset();
});

/** One cron run at `at` (minute 0 of the hour unless a test says otherwise). */
async function cron(env: ReturnType<typeof testEnv>["env"], at: number) {
  vi.setSystemTime(at);
  const ctx = testContext();
  await worker.scheduled!({ scheduledTime: at, cron: "*/5 * * * *", noRetry() {} } as ScheduledController, env, ctx);
  await settle(ctx);
}

async function file(env: ReturnType<typeof testEnv>["env"], n = 1, kind = "bug", installID?: string) {
  const ctx = testContext();
  const headers: Record<string, string> = installID ? { "X-Install-ID": installID } : {};
  await call(reportRequest({ report: bugReport({ id: reportID(n), kind }), original: PNG, translated: PNG }, headers), env, ctx);
  await settle(ctx);
}

const issueOf = async (env: ReturnType<typeof testEnv>["env"], n = 1) =>
  (await env.BUCKET.head(`reports/${reportID(n)}/report.json`))?.customMetadata?.issue;

describe("issue retry", () => {
  it("opens the issue on the next run when GitHub was down at filing", async () => {
    const gh = fakeGitHub({ down: true });
    vi.stubGlobal("fetch", gh.handler);
    const { env } = testEnv(github);
    await file(env);
    expect(await issueOf(env)).toBeUndefined();
    gh.answer(0);
    await cron(env, T0 + 3 * MINUTE);
    expect(await issueOf(env)).toBe("100");
    expect(gh.created()).toHaveLength(1);
  });

  it("leaves a report stored under two minutes ago to its own request", async () => {
    const gh = fakeGitHub({ down: true });
    vi.stubGlobal("fetch", gh.handler);
    const { env } = testEnv(github);
    await file(env);
    gh.answer(0);
    await cron(env, T0 + 1 * MINUTE);
    expect(await issueOf(env)).toBeUndefined();
  });

  it("adopts an issue whose number was never saved, without opening a second", async () => {
    const gh = fakeGitHub({ down: true });
    vi.stubGlobal("fetch", gh.handler);
    const { env } = testEnv(github);
    await file(env);
    gh.issues.push({ number: 42, body: `x\n\n<!-- report:${reportID()} -->`, state: "open", closed_at: null });
    gh.answer(0);
    await cron(env, T0 + 3 * MINUTE);
    expect(await issueOf(env)).toBe("42");
    expect(gh.created()).toHaveLength(0);
  });

  it("opens at most RETRY_PER_RUN issues per run, oldest first, and the rest on the next run", async () => {
    const gh = fakeGitHub({ down: true });
    vi.stubGlobal("fetch", gh.handler);
    const { env } = testEnv(github);
    const total = RETRY_PER_RUN + 2;
    for (let n = 1; n <= total; n += 1) {
      vi.setSystemTime(T0 + n * 1000);
      await file(env, n, "bug", install(n));
    }
    gh.answer(0);
    await cron(env, T0 + 10 * MINUTE);
    expect(gh.created()).toHaveLength(RETRY_PER_RUN);
    expect(await issueOf(env, 1)).toBeDefined();
    expect(await issueOf(env, RETRY_PER_RUN)).toBeDefined();
    expect(await issueOf(env, RETRY_PER_RUN + 1)).toBeUndefined();
    await cron(env, T0 + 15 * MINUTE);
    expect(gh.created()).toHaveLength(total);
    expect(await issueOf(env, total)).toBeDefined();
  });

  it("counts a failed try on the report's marker and clears the marker when the issue opens", async () => {
    const gh = fakeGitHub({ down: true });
    vi.stubGlobal("fetch", gh.handler);
    const { env } = testEnv(github);
    await file(env);
    await cron(env, T0 + 3 * MINUTE);
    expect((await env.BUCKET.head(`pending/${reportID()}`))!.customMetadata).toMatchObject({ failures: "1" });
    gh.answer(0);
    await cron(env, T0 + 8 * MINUTE);
    expect(await env.BUCKET.head(`pending/${reportID()}`)).toBeNull();
  });

  it("does not let reports that keep failing take every run's slots from newer ones", async () => {
    const gh = fakeGitHub({ down: true });
    vi.stubGlobal("fetch", gh.handler);
    const { env } = testEnv(github);
    const broken = Array.from({ length: RETRY_PER_RUN }, (_, i) => i + 1); // the oldest, as many as a run opens
    const healthy = [RETRY_PER_RUN + 1, RETRY_PER_RUN + 2];
    for (const n of [...broken, ...healthy]) {
      vi.setSystemTime(T0 + n * 1000);
      await file(env, n, "bug", install(n));
    }
    // GitHub answers again, except that it fails to create the broken reports' issues.
    vi.stubGlobal("fetch", async (input: RequestInfo | URL, init?: RequestInit) => {
      const isBroken = broken.some((n) => String(init?.body ?? "").includes(`report:${reportID(n)}`));
      if (isBroken && init?.method === "POST" && String(input).endsWith("/issues")) return new Response("boom", { status: 500 });
      return gh.handler(input, init);
    });
    gh.answer(0);
    for (let run = 1; run <= MAX_FAILED_RUNS; run += 1) {
      await cron(env, T0 + (10 + run * 5) * MINUTE);
      expect(await issueOf(env, healthy[0])).toBeUndefined(); // still behind the broken ones' first tries
    }
    await cron(env, T0 + 40 * MINUTE);
    expect(await issueOf(env, healthy[0])).toBeDefined();
    expect(await issueOf(env, healthy[1])).toBeDefined();
    expect(await issueOf(env, 1)).toBeUndefined(); // the broken ones are still tried, after the others
  });

  it.each([401, 403])("leaves reports for the next run when GitHub answers %i", async (code) => {
    const gh = fakeGitHub({ down: true });
    vi.stubGlobal("fetch", gh.handler);
    const { env } = testEnv(github);
    await file(env);
    gh.answer(code);
    await cron(env, T0 + 3 * MINUTE);
    expect(await issueOf(env)).toBeUndefined();
    gh.answer(0);
    await cron(env, T0 + 8 * MINUTE);
    expect(await issueOf(env)).toBe("100");
  });
});

describe("issue refused for good", () => {
  const errorOf = async (env: ReturnType<typeof testEnv>["env"], n = 1) =>
    (await env.BUCKET.head(`reports/${reportID(n)}/report.json`))?.customMetadata?.issueError;

  it("records a 422 and never retries that report", async () => {
    const gh = fakeGitHub();
    gh.refuseCreate(422);
    vi.stubGlobal("fetch", gh.handler);
    const { env } = testEnv(github);
    await file(env);
    expect(await errorOf(env)).toBe("422");
    expect(await issueOf(env)).toBeUndefined();
    const before = gh.calls.length;
    await cron(env, T0 + 3 * MINUTE);
    await cron(env, T0 + 8 * MINUTE);
    expect(gh.calls.length).toBe(before);
  });

  it.each([404, 410])("keeps a %i retryable (our config, not the report)", async (code) => {
    const gh = fakeGitHub();
    gh.refuseCreate(code);
    vi.stubGlobal("fetch", gh.handler);
    const { env } = testEnv(github);
    await file(env);
    expect(await errorOf(env)).toBeUndefined();
    gh.refuseCreate(0);
    await cron(env, T0 + 8 * MINUTE);
    expect(await issueOf(env)).toBe("100");
  });

  it("logs a rejected report by id and status only", async () => {
    const warn = vi.spyOn(console, "warn").mockImplementation(() => {});
    const gh = fakeGitHub();
    gh.refuseCreate(422);
    vi.stubGlobal("fetch", gh.handler);
    const { env } = testEnv(github);
    await file(env);
    expect(warn).toHaveBeenCalledWith(JSON.stringify({ event: "report_rejected", id: reportID(1), status: 422 }));
    warn.mockRestore();
  });

  it("does not let 20 refused reports block newer ones", async () => {
    const gh = fakeGitHub();
    gh.refuseCreate(422);
    vi.stubGlobal("fetch", gh.handler);
    const { env } = testEnv(github);
    for (let n = 1; n <= 20; n += 1) {
      vi.setSystemTime(T0 + n * 1000);
      await file(env, n, "bug", install(n));
    }
    gh.refuseCreate(0);
    gh.answer(503);
    vi.setSystemTime(T0 + 30 * 1000);
    await file(env, 21, "bug", install(21));
    gh.answer(0);
    await cron(env, T0 + 10 * MINUTE);
    expect(await issueOf(env, 21)).toBeDefined();
  });

  it.each([429, 408, 500])("keeps retrying after a %i", async (code) => {
    const gh = fakeGitHub();
    gh.refuseCreate(code);
    vi.stubGlobal("fetch", gh.handler);
    const { env } = testEnv(github);
    await file(env);
    expect(await errorOf(env)).toBeUndefined();
    gh.refuseCreate(0);
    await cron(env, T0 + 3 * MINUTE);
    expect(await issueOf(env)).toBe("100");
  });
});

describe("image retention", () => {
  async function filedAndOpened(kind = "bug") {
    const gh = fakeGitHub();
    vi.stubGlobal("fetch", gh.handler);
    const { env } = testEnv(github);
    await file(env, 1, kind);
    return { gh, env };
  }
  const hasImages = async (env: ReturnType<typeof testEnv>["env"]) =>
    (await env.BUCKET.list({ prefix: `reports/${reportID()}/` })).objects.map((o) => o.key.split("/").pop());

  it("records when the issue was closed and keeps the images until 30 days later", async () => {
    const { gh, env } = await filedAndOpened();
    gh.close(100, new Date(T0 + 1 * DAY).toISOString());
    await cron(env, T0 + 2 * DAY);
    const meta = (await env.BUCKET.head(`reports/${reportID()}/report.json`))!.customMetadata!;
    expect(meta.closedAt).toBe(new Date(T0 + 1 * DAY).toISOString());
    expect(await hasImages(env)).toContain("original.png");
    await cron(env, T0 + 30 * DAY);
    expect(await hasImages(env)).toContain("original.png");
  });

  it("deletes the images 30 days after the close and comments once on the issue", async () => {
    const { gh, env } = await filedAndOpened();
    gh.close(100, new Date(T0 + 1 * DAY).toISOString());
    await cron(env, T0 + 2 * DAY);
    await cron(env, T0 + 32 * DAY); // one issue a run: this run ends the walk, the next (after its pause) deletes
    await cron(env, T0 + 32 * DAY + 2 * 60 * MINUTE);
    expect((await hasImages(env)).sort()).toEqual(["report.json"]);
    expect(gh.comments()).toHaveLength(1);
    expect(gh.comments()[0].url).toContain("/issues/100/comments");
    expect(String(gh.comments()[0].body?.body)).toMatch(/images were removed/);
    const meta = (await env.BUCKET.head(`reports/${reportID()}/report.json`))!.customMetadata!;
    expect(meta.imagesRemoved).toBe("true");
    await cron(env, T0 + 33 * DAY);
    expect(gh.comments()).toHaveLength(1);
  });

  it("rewrites the report's metadata once when it records the close time and removes the images together", async () => {
    const { gh, env } = await filedAndOpened();
    gh.close(100, new Date(T0 + 1 * DAY).toISOString());
    const key = `reports/${reportID()}/report.json`;
    const puts: string[] = [];
    const bucket = new Proxy(env.BUCKET, {
      get(target, name) {
        const value = Reflect.get(target, name, target);
        if (name !== "put") return typeof value === "function" ? value.bind(target) : value;
        return (k: string, ...rest: unknown[]) => {
          puts.push(k);
          return (value as (...a: unknown[]) => unknown).call(target, k, ...rest);
        };
      },
    });
    await cron({ ...env, BUCKET: bucket } as typeof env, T0 + 40 * DAY); // first sight of the close, already over 30 days
    expect(puts.filter((k) => k === key)).toHaveLength(1);
    const meta = (await env.BUCKET.head(key))!.customMetadata!;
    expect(meta).toMatchObject({ closedAt: new Date(T0 + 1 * DAY).toISOString(), imagesRemoved: "true" });
    expect(await hasImages(env)).toEqual(["report.json"]);
  });

  it("answers 404 for a removed image through its link", async () => {
    const { gh, env } = await filedAndOpened();
    const token = (await env.BUCKET.head(`reports/${reportID()}/report.json`))!.customMetadata!.token!;
    gh.close(100, new Date(T0).toISOString());
    await cron(env, T0 + 1 * DAY);
    await cron(env, T0 + 31 * DAY);
    await cron(env, T0 + 31 * DAY + 2 * 60 * MINUTE);
    const response = await call(new Request(`https://api.test/v1/files/${reportID()}/${token}/original.png`), env);
    expect(response.status).toBe(404);
  });

  it("keeps the images of an issue reopened within the 30 days", async () => {
    const { gh, env } = await filedAndOpened();
    gh.close(100, new Date(T0 + 1 * DAY).toISOString());
    await cron(env, T0 + 2 * DAY);
    gh.reopen(100);
    await cron(env, T0 + 3 * DAY);
    await cron(env, T0 + 40 * DAY);
    expect(await hasImages(env)).toContain("original.png");
    const meta = (await env.BUCKET.head(`reports/${reportID()}/report.json`))!.customMetadata!;
    expect(meta.closedAt).toBeUndefined();
  });

  it("keeps the images of an issue that is still open", async () => {
    const { env } = await filedAndOpened();
    await cron(env, T0 + 60 * DAY);
    expect(await hasImages(env)).toContain("original.png");
  });

  it("keeps a word report's images and comments nothing", async () => {
    const { gh, env } = await filedAndOpened("word");
    gh.close(100, new Date(T0 + 1 * DAY).toISOString());
    await cron(env, T0 + 2 * DAY);
    await cron(env, T0 + 60 * DAY);
    expect(await hasImages(env)).toContain("original.png");
    expect(gh.comments()).toHaveLength(0);
  });
});

describe("a cron run", () => {
  it("runs the other steps when one throws, logging the step and error name only", async () => {
    const error = vi.spyOn(console, "error").mockImplementation(() => {});
    const gh = fakeGitHub();
    vi.stubGlobal("fetch", gh.handler);
    const { env } = testEnv(github);
    const bucket = env.BUCKET;
    const broken = new Proxy(bucket, {
      get(target, name) {
        const value = Reflect.get(target, name, target);
        if (name !== "list") return typeof value === "function" ? value.bind(target) : value;
        return (options?: R2ListOptions) => {
          if (options?.prefix === "pending/") throw new Error("listing failed");
          return target.list(options);
        };
      },
    });
    await cron({ ...env, BUCKET: broken }, T0 + 10 * MINUTE);
    expect(error).toHaveBeenCalledWith(JSON.stringify({ event: "cron_step_failed", step: "retry", error: "Error" }));
    expect(error).toHaveBeenCalledTimes(1);
    expect(JSON.stringify(error.mock.calls)).not.toContain("listing failed"); // the message could carry report content
    expect(await bucket.head("cursors/backfill.json")).not.toBeNull(); // the step before ran
    expect(await bucket.head("cursors/retention.json")).not.toBeNull(); // and the step after
    error.mockRestore();
  });
});

describe("unusual markers and reports", () => {
  it("retries a marker with no readable receivedAt as an old one", async () => {
    const gh = fakeGitHub({ down: true });
    vi.stubGlobal("fetch", gh.handler);
    const { env } = testEnv(github);
    await file(env);
    await env.BUCKET.put(`pending/${reportID(1)}`, "", { customMetadata: { receivedAt: "garbage" } });
    gh.answer(0);
    await cron(env, T0 + 3 * MINUTE);
    expect(await issueOf(env)).toBe("100");
  });

  it("rejects a report.json that cannot be read, so it leaves the retry batch", async () => {
    const warn = vi.spyOn(console, "warn").mockImplementation(() => {});
    const gh = fakeGitHub();
    vi.stubGlobal("fetch", gh.handler);
    const { env } = testEnv(github);
    await env.BUCKET.put(`reports/${reportID(1)}/report.json`, "{not json", { customMetadata: { receivedAt: new Date(T0).toISOString() } });
    await env.BUCKET.put(`pending/${reportID(1)}`, "", { customMetadata: { receivedAt: new Date(T0).toISOString() } });
    await cron(env, T0 + 3 * MINUTE);
    expect((await env.BUCKET.head(`reports/${reportID(1)}/report.json`))?.customMetadata?.issueError).toBe("unreadable");
    expect(await env.BUCKET.head(`pending/${reportID(1)}`)).toBeNull();
    expect(warn).toHaveBeenCalledWith(JSON.stringify({ event: "report_unreadable", id: reportID(1) }));
    expect(gh.created()).toHaveLength(0);
    warn.mockRestore();
  });
});
