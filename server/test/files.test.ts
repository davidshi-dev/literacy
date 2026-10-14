import { reset } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { call, settle, testContext, testEnv } from "./helpers";
import { PNG, bugReport, fakeGitHub, reportID, reportRequest } from "./reportHelpers";

const github = { GITHUB_TOKEN: "ghp_test", GITHUB_REPO: "owner/repo" };

afterEach(async () => {
  vi.unstubAllGlobals();
  await reset();
});

describe("GET /v1/files/<id>/<token>/<name>", () => {
  beforeEach(() => vi.stubGlobal("fetch", fakeGitHub().handler));

  async function filed() {
    const { env } = testEnv(github);
    const ctx = testContext();
    await call(reportRequest({ report: bugReport(), original: PNG, translated: PNG }), env, ctx);
    await settle(ctx);
    const token = (await env.BUCKET.head(`reports/${reportID()}/report.json`))!.customMetadata!.token!;
    return { env, token };
  }

  const get = (path: string) => new Request(`https://api.test/v1/files/${path}`);

  it("serves an image to anyone holding the link, with long private caching and no indexing", async () => {
    const { env, token } = await filed();
    const response = await call(get(`${reportID()}/${token}/original.png`), env);
    expect(response.status).toBe(200);
    expect(response.headers.get("Content-Type")).toBe("image/png");
    expect(response.headers.get("Cache-Control")).toBe("private, max-age=31536000, immutable");
    expect(response.headers.get("X-Robots-Tag")).toBe("noindex");
    expect([...new Uint8Array(await response.arrayBuffer())]).toEqual([...PNG]);
  });

  it("serves the translated view and the passages as JSON", async () => {
    const { env, token } = await filed();
    expect((await call(get(`${reportID()}/${token}/translated.png`), env)).status).toBe(200);
    const passages = await call(get(`${reportID()}/${token}/passages.json`), env);
    expect(passages.headers.get("Content-Type")).toBe("application/json");
    expect(((await passages.json()) as { text: string }[])[1].text).toBe("请问火车站在哪里？");
  });

  it("answers a wrong token, id, name or a missing image with the same 404", async () => {
    const { env, token } = await filed();
    const attempts = [
      `${reportID()}/${"0".repeat(32)}/original.png`,
      `${reportID(9)}/${token}/original.png`,
      `${reportID()}/${token}/secret.png`,
      `${reportID()}/${token}/report.json`,
    ];
    const bodies = [];
    for (const path of attempts) {
      const response = await call(get(path), env);
      expect(response.status).toBe(404);
      bodies.push(await response.text());
    }
    expect(new Set(bodies).size).toBe(1);
  });

  it("answers 404 for a report filed without that image", async () => {
    const { env } = testEnv(github);
    await call(reportRequest({ report: bugReport({ id: reportID(2) }), original: PNG }), env);
    const token = (await env.BUCKET.head(`reports/${reportID(2)}/report.json`))!.customMetadata!.token!;
    expect((await call(get(`${reportID(2)}/${token}/translated.png`), env)).status).toBe(404);
  });
});
