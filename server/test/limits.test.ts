import { reset } from "cloudflare:test";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { authed, bucketKeys, call, post, testEnv } from "./helpers";

const OTHER_INSTALL = "9a8b7c6d-5e4f-4a3b-8c2d-1e0f9a8b7c6d";
const id = (n: number) => `00000000-0000-4000-8000-${String(n).padStart(12, "0")}`;
const errors = (from: number, count: number) =>
  Array.from({ length: count }, (_, i) => ({
    kind: "error",
    id: id(from + i),
    body: { id: id(from + i), stage: "translate", message: "boom", languagePairID: "zh-Hans>en", appVersion: "1" },
  }));
const send = (entries: unknown[], headers: Record<string, string> = {}) =>
  post("/v1/telemetry", { entries }, authed(headers));

const noon = Date.UTC(2026, 9, 13, 12, 0, 0);

beforeEach(() => {
  vi.useFakeTimers({ toFake: ["Date"] });
  vi.setSystemTime(noon);
});

afterEach(async () => {
  vi.useRealTimers();
  await reset();
});

/** Stores `count` entries from the default install, 100 per request. */
async function fill(env: ReturnType<typeof testEnv>["env"], count: number): Promise<void> {
  for (let sent = 0; sent < count; sent += 100) {
    const response = await call(send(errors(sent, Math.min(100, count - sent))), env);
    expect(response.status).toBe(200);
  }
}

describe("daily telemetry limit", () => {
  it("stores 1,000 entries in a UTC day and refuses the 1,001st with 429", async () => {
    const { env, points } = testEnv();
    await fill(env, 1_000);
    const response = await call(send(errors(5_000, 1)), env);
    expect(response.status).toBe(429);
    expect(await response.json()).toEqual({ error: "daily limit reached" });
    expect(await bucketKeys(env)).toHaveLength(1_000);
    expect(points.writeDataPoint).toHaveBeenCalledTimes(1_000);
  });

  it("refuses a batch that would cross the limit whole", async () => {
    const { env } = testEnv();
    await fill(env, 990);
    const response = await call(send(errors(5_000, 20)), env);
    expect(response.status).toBe(429);
    expect(await bucketKeys(env)).toHaveLength(990);
  });

  it("does not count another install against it", async () => {
    const { env } = testEnv();
    await fill(env, 1_000);
    const response = await call(send(errors(7_000, 5), { "X-Install-ID": OTHER_INSTALL }), env);
    expect(response.status).toBe(200);
  });

  it("starts a new count at 00:00 UTC", async () => {
    const { env } = testEnv();
    vi.setSystemTime(Date.UTC(2026, 9, 13, 23, 59, 0));
    await fill(env, 1_000);
    expect((await call(send(errors(5_000, 1)), env)).status).toBe(429);
    vi.setSystemTime(Date.UTC(2026, 9, 14, 0, 0, 1));
    expect((await call(send(errors(5_000, 1)), env)).status).toBe(200);
  });

  it("does not count an entry it already holds again", async () => {
    const { env } = testEnv();
    await fill(env, 999);
    // One stored entry again plus one new: only the new one counts, so it fits exactly.
    const response = await call(send([...errors(0, 1), ...errors(5_000, 1)]), env);
    expect(await response.json()).toEqual({ stored: 2, new: 1 });
    // At the limit, resending what is stored still succeeds.
    const resend = await call(send(errors(0, 100)), env);
    expect(resend.status).toBe(200);
    expect(await resend.json()).toEqual({ stored: 100, new: 0 });
  });
});
