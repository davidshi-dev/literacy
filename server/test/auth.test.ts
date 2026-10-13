import { reset } from "cloudflare:test";
import { afterEach, describe, expect, it } from "vitest";
import { INSTALL_ID, INSTALL_KEY, authed, bucketKeys, call, post, testEnv } from "./helpers";

const batch = { entries: [] };

afterEach(async () => {
  await reset();
});

describe("install key", () => {
  it.each([
    ["no Authorization header", {}],
    ["a wrong key", { Authorization: "Bearer not-the-key", "X-Install-ID": INSTALL_ID }],
    ["an empty key", { Authorization: "Bearer ", "X-Install-ID": INSTALL_ID }],
    ["no Bearer scheme", { Authorization: INSTALL_KEY, "X-Install-ID": INSTALL_ID }],
    ["the key in another header", { "X-Api-Key": INSTALL_KEY, "X-Install-ID": INSTALL_ID }],
  ])("%s is 401 and stores nothing", async (_name, headers) => {
    const { env, points } = testEnv();
    const response = await call(post("/v1/telemetry", batch, headers), env);
    expect(response.status).toBe(401);
    expect(await response.json()).toEqual({ error: "unauthorized" });
    expect(await bucketKeys(env)).toEqual([]);
    expect(points.writeDataPoint).not.toHaveBeenCalled();
  });

  it("refuses a key that was removed from INSTALL_KEYS", async () => {
    const { env } = testEnv({ INSTALL_KEYS: "some-other-key" });
    const response = await call(post("/v1/telemetry", batch, authed()), env);
    expect(response.status).toBe(401);
  });

  it("refuses the owner key on an install route", async () => {
    const { env } = testEnv({ OWNER_KEY: "owner-key-bbbbbbbbbbbbbbbb" });
    const response = await call(
      post("/v1/telemetry", batch, authed({ Authorization: "Bearer owner-key-bbbbbbbbbbbbbbbb" })),
      env,
    );
    expect(response.status).toBe(401);
  });

  it("accepts any key in the comma-separated list", async () => {
    const { env } = testEnv({ INSTALL_KEYS: `old-key-cccccccccccccccc, ${INSTALL_KEY}` });
    const response = await call(post("/v1/telemetry", batch, authed()), env);
    expect(response.status).not.toBe(401);
    expect(response.status).not.toBe(404);
  });

  it("never matches an empty entry in the list", async () => {
    const { env } = testEnv({ INSTALL_KEYS: ",," });
    const response = await call(post("/v1/telemetry", batch, authed({ Authorization: "Bearer " })), env);
    expect(response.status).toBe(401);
  });

  it("checks the key before the body is read", async () => {
    const { env } = testEnv();
    const request = post("/v1/telemetry", batch, { Authorization: "Bearer wrong", "X-Install-ID": INSTALL_ID });
    const response = await call(request, env);
    expect(response.status).toBe(401);
    expect(request.bodyUsed).toBe(false);
  });
});

describe("install id", () => {
  it.each([
    ["missing", undefined],
    ["not a UUID", "not-a-uuid"],
  ])("%s is 400", async (_name, id) => {
    const { env, points } = testEnv();
    const headers = authed();
    if (id === undefined) delete headers["X-Install-ID"];
    else headers["X-Install-ID"] = id;
    const response = await call(post("/v1/telemetry", batch, headers), env);
    expect(response.status).toBe(400);
    expect(await response.json()).toEqual({ error: "missing or malformed X-Install-ID" });
    expect(points.writeDataPoint).not.toHaveBeenCalled();
  });
});

describe("routing", () => {
  it.each([
    ["POST", "/nope"],
    ["GET", "/v1/telemetry"],
    ["POST", "/"],
  ])("%s %s is 404", async (method, path) => {
    const { env } = testEnv();
    const request = new Request(`https://api.test${path}`, { method, headers: authed() });
    const response = await call(request, env);
    expect(response.status).toBe(404);
    expect(await response.json()).toEqual({ error: "not found" });
  });
});
