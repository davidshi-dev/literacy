import { errorResponse, UUID } from "./http";
import type { Env } from "./index";
import { TELEMETRY_DAILY_CAP, takeDaily } from "./limits";

const MAX_ENTRIES = 100;
const MAX_BODY_BYTES = 1_000_000;
const KINDS = ["event", "error", "benchmark", "usage"] as const;
type Kind = (typeof KINDS)[number];
/** The order of the step columns in a data point (data-model.md "Data point"). */
const STEPS = ["recognize", "reread", "availability", "engine", "translate", "crop", "collect"] as const;

interface Entry {
  kind: Kind;
  id: string;
  body: Record<string, unknown>;
}

type Parsed = { entries: Entry[] } | Response;

function isObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/** Reads and validates the whole batch before anything is stored, so a bad entry stores none. */
async function parse(request: Request): Promise<Parsed> {
  const declared = Number(request.headers.get("Content-Length") ?? "0");
  if (declared > MAX_BODY_BYTES) return errorResponse(413, "body over 1 MB");
  const text = await request.text();
  if (new TextEncoder().encode(text).length > MAX_BODY_BYTES) return errorResponse(413, "body over 1 MB");
  let parsed: unknown;
  try {
    parsed = JSON.parse(text);
  } catch {
    return errorResponse(400, "body is not JSON");
  }
  if (!isObject(parsed) || !Array.isArray(parsed.entries)) return errorResponse(400, "entries must be a list");
  const raw = parsed.entries as unknown[];
  if (raw.length === 0) return errorResponse(400, "entries is empty");
  if (raw.length > MAX_ENTRIES) return errorResponse(413, `more than ${MAX_ENTRIES} entries`);
  const entries: Entry[] = [];
  for (const [index, item] of raw.entries()) {
    if (!isObject(item)) return errorResponse(400, `entry ${index} is not an object`);
    const { kind, id, body } = item;
    if (!KINDS.includes(kind as Kind)) return errorResponse(400, `entry ${index} has an unknown kind`);
    if (typeof id !== "string" || !UUID.test(id)) return errorResponse(400, `entry ${index} has an id that is not a UUID`);
    if (!isObject(body)) return errorResponse(400, `entry ${index} has a body that is not an object`);
    entries.push({ kind: kind as Kind, id: id.toLowerCase(), body });
  }
  return { entries };
}

const text = (value: unknown): string => (typeof value === "string" ? value : "");
const number = (value: unknown): number => (typeof value === "number" && Number.isFinite(value) ? value : 0);

/** One Analytics Engine data point (research R10). A field the entry lacks is "" or 0. */
export function dataPoint(entry: Entry, installID: string): AnalyticsEngineDataPoint {
  const blobs: string[] = new Array(13).fill("");
  const doubles: number[] = new Array(14).fill(0);
  const { body } = entry;
  blobs[0] = entry.kind;
  blobs[3] = text(body.appVersion);
  if (entry.kind === "event") {
    blobs[1] = text(body.outcome);
    blobs[2] = text(body.languagePairID);
    blobs[4] = text(body.mode);
    const steps = Array.isArray(body.steps) ? body.steps.filter(isObject) : [];
    STEPS.forEach((name, i) => {
      const step = steps.find((s) => s.name === name);
      blobs[5 + i] = text(step?.outcome);
      doubles[6 + i] = number(step?.durationMs);
    });
    doubles[0] = number(body.passageCount);
    doubles[1] = number(body.wordsCollected);
    doubles[2] = number(body.wordsNew);
    doubles[3] = number(body.firstShownMs);
    doubles[4] = number(body.firstTranslationMs);
    doubles[5] = number(body.startupMs);
    doubles[13] = number(steps.at(-1)?.atMs);
  } else if (entry.kind === "error") {
    blobs[1] = text(body.stage);
    blobs[2] = text(body.languagePairID);
    blobs[12] = text(body.message);
  } else if (entry.kind === "usage") {
    // blob2 the event name; blob13 its values as JSON (counts, choices, flags and ids only), read with JSONExtract.
    blobs[1] = text(body.name);
    blobs[12] = isObject(body.values) ? JSON.stringify(body.values) : "";
  } else if (entry.kind === "usage") {
    // blob2 the event name; blob13 its values as JSON (counts, choices, flags and ids only), read with JSONExtract.
    blobs[1] = text(body.name);
    blobs[12] = isObject(body.values) ? JSON.stringify(body.values) : "";
  }
  return { indexes: [installID], blobs, doubles };
}

export async function handleTelemetry(request: Request, env: Env, installID: string): Promise<Response> {
  const parsed = await parse(request);
  if (parsed instanceof Response) return parsed;
  const receivedAt = new Date().toISOString();
  // A resent entry is already stored and is not counted again.
  const fresh: Entry[] = [];
  const seen = new Set<string>();
  for (const entry of parsed.entries) {
    if (seen.has(entryKey(entry))) continue;
    seen.add(entryKey(entry));
    if (!(await env.BUCKET.head(entryKey(entry)))) fresh.push(entry);
  }
  if (!(await takeDaily(env, installID, "telemetry", fresh.length, TELEMETRY_DAILY_CAP))) {
    return errorResponse(429, "daily limit reached");
  }
  for (const entry of fresh) {
    await env.BUCKET.put(entryKey(entry), JSON.stringify(entry.body), {
      httpMetadata: { contentType: "application/json" },
      customMetadata: { installID, receivedAt },
    });
    env.TELEMETRY.writeDataPoint(dataPoint(entry, installID));
  }
  return Response.json({ stored: parsed.entries.length, new: fresh.length });
}

const entryKey = (entry: Entry): string => `telemetry/${entry.kind}/${entry.id}.json`;
