import { describe, expect, it } from "vitest";
import { authed, call, post, testEnv } from "./helpers";
import { bugReport, reportRequest } from "./reportHelpers";

// The app records a refusal's reason in its error entry (007 story 2), so no reason may echo what was sent.
const M = "MARKER-7c1e9a";
const long = (n: number) => `${M}${"x".repeat(n)}`;

async function refusal(request: Request): Promise<string> {
  const response = await call(request, testEnv().env);
  expect([400, 413]).toContain(response.status);
  return ((await response.json()) as { error: string }).error;
}

describe("a refusal's reason never echoes what was sent", () => {
  const telemetry: [string, unknown][] = [
    ["body not JSON", `{"entries": ${M}`],
    ["entries not a list", { entries: M, [M]: M }],
    ["entries empty", { entries: [], [M]: M }],
    ["too many entries", { entries: Array.from({ length: 5000 }, () => ({ kind: M, id: M })) }],
    ["entry not an object", { entries: [M] }],
    ["unknown kind", { entries: [{ kind: M, id: M, body: { id: M } }] }],
    ["body not an object", { entries: [{ kind: "error", id: M, body: M }] }],
    ["over 1 MB", { entries: [{ kind: "error", id: M, body: { id: long(1_100_000) } }] }],
  ];
  it.each(telemetry)("telemetry: %s", async (_name, body) => {
    const request = typeof body === "string"
      ? new Request("https://api.test/v1/telemetry", { method: "POST", headers: authed(), body })
      : post("/v1/telemetry", body, authed());
    expect(await refusal(request)).not.toContain(M);
  });

  it("a malformed install id", async () => {
    expect(await refusal(post("/v1/telemetry", { entries: [] }, authed({ "X-Install-ID": M })))).not.toContain(M);
  });

  const fields = ["description", "expected", "screen", "appVersion", "createdAt", "telemetry", "id", "kind"];
  const wordFields = ["mistake", "word", "passageText", "correctedText", "note", "split", "correctedSplit", "words"];
  const reports: [string, unknown][] = [
    ["not JSON", M],
    ["not an object", JSON.stringify([M])],
    ...fields.flatMap((f): [string, unknown][] => [
      [`${f} wrong type`, bugReport({ [f]: { [M]: M } })],
      [`${f} too long`, bugReport({ [f]: long(300_000) })],
    ]),
    ["telemetry line not an object", bugReport({ telemetry: [M] })],
    ["telemetry line too long", bugReport({ telemetry: [{ summary: long(5000), createdAt: M }] })],
    ["telemetry too many lines", bugReport({ telemetry: Array.from({ length: 500 }, () => ({ summary: M })) })],
    ...wordFields.flatMap((f): [string, unknown][] => [
      [`word.${f} wrong type`, bugReport({ word: { [f]: { [M]: M } } })],
      [`word.${f} too long`, bugReport({ word: { [f]: [long(100_000)] } })],
      [`word.${f} text too long`, bugReport({ word: { [f]: long(100_000) } })],
    ]),
    ["word not an object", bugReport({ word: M })],
  ];
  it.each(reports)("report: %s", async (_name, report) => {
    expect(await refusal(reportRequest({ report: report as string }))).not.toContain(M);
  });

  it("report: missing part, bad PNG, bad multipart", async () => {
    expect(await refusal(reportRequest({}))).not.toContain(M);
    const png = new Uint8Array(new TextEncoder().encode(M));
    expect(await refusal(reportRequest({ report: bugReport(), original: png }))).not.toContain(M);
    const bad = new Request("https://api.test/v1/reports", { method: "POST", headers: authed(), body: M });
    expect(await refusal(bad)).not.toContain(M);
  });
});
