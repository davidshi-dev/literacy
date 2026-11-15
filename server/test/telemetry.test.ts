import { reset } from "cloudflare:test";
import { afterEach, describe, expect, it } from "vitest";
import { INSTALL_ID, authed, bucketKeys, call, post, testEnv } from "./helpers";

const id = (n: number) => `00000000-0000-4000-8000-${String(n).padStart(12, "0")}`;

const event = {
  id: id(1),
  createdAt: "2026-10-13T09:12:00Z",
  languagePairID: "zh-Hans>en",
  appVersion: "0.3.0 (12)",
  outcome: "partial",
  mode: "card",
  passageCount: 59,
  wordsCollected: 40,
  wordsNew: 12,
  firstShownMs: 480,
  firstTranslationMs: 900,
  startupMs: 35,
  steps: [
    { name: "recognize", outcome: "succeeded", atMs: 487, durationMs: 450, done: 59, total: 59 },
    { name: "translate", outcome: "partial", atMs: 1500, durationMs: 640, done: 50, total: 59 },
    { name: "collect", outcome: "succeeded", atMs: 1800, durationMs: 300, done: 40, total: 40 },
  ],
};
const error = {
  id: id(2),
  createdAt: "2026-10-13T09:12:01Z",
  stage: "translate",
  message: "TranslationNotInstalled",
  languagePairID: "zh-Hans>en",
  appVersion: "0.3.0 (12)",
};
const benchmark = { id: id(3), createdAt: "2026-10-13T09:13:00Z", appVersion: "0.3.0 (12)", lines: ["a 120ms"] };

const entry = (kind: string, body: Record<string, unknown> & { id: string }) => ({ kind, id: body.id, body });
const send = (entries: unknown[]) => post("/v1/telemetry", { entries }, authed());

afterEach(async () => {
  await reset();
});

describe("POST /v1/telemetry", () => {
  it("stores each entry in R2 under its kind and id with the install and receipt time", async () => {
    const { env } = testEnv();
    const response = await call(send([entry("event", event), entry("error", error), entry("benchmark", benchmark)]), env);
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ stored: 3, new: 3 });
    expect(await bucketKeys(env)).toEqual([
      `telemetry/benchmark/${benchmark.id}.json`,
      `telemetry/error/${error.id}.json`,
      `telemetry/event/${event.id}.json`,
    ]);
    const object = await env.BUCKET.get(`telemetry/event/${event.id}.json`);
    expect(await object!.json()).toEqual(event);
    expect(object!.customMetadata?.installID).toBe(INSTALL_ID);
    expect(Date.parse(object!.customMetadata!.receivedAt!)).not.toBeNaN();
  });

  it("writes one data point per new entry, indexed by the install id", async () => {
    const { env, points } = testEnv();
    await call(send([entry("event", event), entry("error", error), entry("benchmark", benchmark)]), env);
    expect(points.writeDataPoint).toHaveBeenCalledTimes(3);
    const [eventPoint, errorPoint, benchmarkPoint] = points.writeDataPoint.mock.calls.map((c) => c[0]);

    expect(eventPoint.indexes).toEqual([INSTALL_ID]);
    // blob1 kind, 2 outcome, 3 pair, 4 version, 5 mode, 6-12 each step's outcome (recognize, reread, availability,
    // engine, translate, crop, collect), 13 message.
    expect(eventPoint.blobs).toEqual([
      "event", "partial", "zh-Hans>en", "0.3.0 (12)", "card",
      "succeeded", "", "", "", "partial", "", "succeeded", "",
    ]);
    // doubles: 1 passages, 2-3 collected and new, 4-6 first shown, first translation, startup, 7-13 durations, 14 last end.
    expect(eventPoint.doubles).toEqual([59, 40, 12, 480, 900, 35, 450, 0, 0, 0, 640, 0, 300, 1800]);

    expect(errorPoint.indexes).toEqual([INSTALL_ID]);
    expect(errorPoint.blobs).toEqual([
      "error", "translate", "zh-Hans>en", "0.3.0 (12)", "", "", "", "", "", "", "", "", "TranslationNotInstalled",
    ]);
    expect(errorPoint.doubles).toEqual(new Array(14).fill(0));

    expect(benchmarkPoint.blobs[0]).toBe("benchmark");
    expect(benchmarkPoint.blobs[3]).toBe("0.3.0 (12)");
  });

  it("accepts the usage kind and maps it to a data point with the name and its values", async () => {
    const { env, points } = testEnv();
    const usage = { id: id(7), name: "listSearched", installID: INSTALL_ID, appVersion: "0.3.0 (12)", values: { results: 4 } };
    const response = await call(send([entry("usage", usage)]), env);
    expect(response.status).toBe(200);
    expect(await bucketKeys(env)).toEqual([`telemetry/usage/${id(7)}.json`]);
    const point = points.writeDataPoint.mock.calls[0][0];
    expect(point.indexes).toEqual([INSTALL_ID]);
    // blob1 kind, 2 event name, 4 version, 13 the values as JSON.
    expect(point.blobs).toEqual([
      "usage", "listSearched", "", "0.3.0 (12)", "", "", "", "", "", "", "", "", '{"results":4}',
    ]);
    expect(point.doubles).toEqual(new Array(14).fill(0));
  });

  it("stores and counts nothing new when the same batch arrives again", async () => {
    const { env, points } = testEnv();
    await call(send([entry("event", event), entry("error", error)]), env);
    const again = await call(send([entry("event", event), entry("error", error)]), env);
    expect(again.status).toBe(200);
    expect(await again.json()).toEqual({ stored: 2, new: 0 });
    expect(points.writeDataPoint).toHaveBeenCalledTimes(2);
    expect(await bucketKeys(env)).toHaveLength(2);
  });

  it("counts an entry that appears twice in one batch once", async () => {
    const { env, points } = testEnv();
    const response = await call(send([entry("error", error), entry("error", error)]), env);
    expect(await response.json()).toEqual({ stored: 2, new: 1 });
    expect(points.writeDataPoint).toHaveBeenCalledTimes(1);
  });

  it("counts only the entries it had not seen in a partly repeated batch", async () => {
    const { env, points } = testEnv();
    await call(send([entry("event", event)]), env);
    const response = await call(send([entry("event", event), entry("error", error)]), env);
    expect(await response.json()).toEqual({ stored: 2, new: 1 });
    expect(points.writeDataPoint).toHaveBeenCalledTimes(2);
  });

  it("refuses more than 100 entries with 413 and stores nothing", async () => {
    const { env, points } = testEnv();
    const many = Array.from({ length: 101 }, (_, i) => entry("error", { ...error, id: id(100 + i) }));
    const response = await call(send(many), env);
    expect(response.status).toBe(413);
    expect(((await response.json()) as { error: string }).error).toMatch(/100/);
    expect(await bucketKeys(env)).toEqual([]);
    expect(points.writeDataPoint).not.toHaveBeenCalled();
  });

  it("accepts exactly 100 entries", async () => {
    const { env } = testEnv();
    const many = Array.from({ length: 100 }, (_, i) => entry("error", { ...error, id: id(100 + i) }));
    const response = await call(send(many), env);
    expect(response.status).toBe(200);
    expect(await bucketKeys(env)).toHaveLength(100);
  });

  it("refuses a body over 1 MB with 413", async () => {
    const { env } = testEnv();
    const big = entry("error", { ...error, message: "x".repeat(1_100_000) });
    const response = await call(send([big]), env);
    expect(response.status).toBe(413);
    expect(await bucketKeys(env)).toEqual([]);
  });

  it.each([
    ["an unknown kind", [{ kind: "crash", id: id(9), body: { id: id(9) } }]],
    ["an id that is not a UUID", [{ kind: "error", id: "abc", body: { id: "abc" } }]],
    ["a body that is not an object", [{ kind: "error", id: id(9), body: "text" }]],
    ["a body that is an array", [{ kind: "error", id: id(9), body: [] }]],
    ["no entries", []],
    ["entries that is not a list", "nope"],
  ])("refuses %s with 400 and stores nothing", async (_name, entries) => {
    const { env, points } = testEnv();
    const response = await call(post("/v1/telemetry", { entries }, authed()), env);
    expect(response.status).toBe(400);
    expect(typeof ((await response.json()) as { error: string }).error).toBe("string");
    expect(await bucketKeys(env)).toEqual([]);
    expect(points.writeDataPoint).not.toHaveBeenCalled();
  });

  it("refuses a body that is not JSON with 400", async () => {
    const { env } = testEnv();
    const request = new Request("https://api.test/v1/telemetry", { method: "POST", headers: authed(), body: "{not json" });
    expect((await call(request, env)).status).toBe(400);
  });

  it("stores none of a batch that has one bad entry", async () => {
    const { env, points } = testEnv();
    const response = await call(send([entry("event", event), { kind: "error", id: "bad", body: {} }]), env);
    expect(response.status).toBe(400);
    expect(await bucketKeys(env)).toEqual([]);
    expect(points.writeDataPoint).not.toHaveBeenCalled();
  });
});
