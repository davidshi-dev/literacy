import { errorResponse, UUID } from "./http";
import type { Env } from "./index";
import { openIssue } from "./issue";
import { REPORT_DAILY_CAP, takeDaily } from "./limits";
import { reportProblem } from "./reportLimits";
import { markPending } from "./reportStore";

const MAX_BODY_BYTES = 25 * 1024 * 1024;
const KINDS = ["bug", "feature", "word"];
const PNG_MAGIC = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];

const isPNG = (bytes: Uint8Array): boolean => bytes.length > PNG_MAGIC.length && PNG_MAGIC.every((b, i) => bytes[i] === b);

function randomToken(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(16));
  return [...bytes].map((b) => b.toString(16).padStart(2, "0")).join("");
}

/** `POST /v1/reports`: `report` (the report JSON) and optional `original` and `translated` PNG parts. */
export async function handleReport(
  request: Request,
  env: Env,
  installID: string,
  ctx: ExecutionContext,
): Promise<Response> {
  if (Number(request.headers.get("Content-Length") ?? "0") > MAX_BODY_BYTES) return errorResponse(413, "body over 25 MB");
  let form: FormData;
  try {
    form = await request.formData();
  } catch {
    return errorResponse(400, "body is not multipart/form-data");
  }

  const part = form.get("report");
  if (part === null) return errorResponse(400, "missing report part");
  const reportText = typeof part === "string" ? part : await part.text();
  let report: Record<string, unknown>;
  try {
    const parsed: unknown = JSON.parse(reportText);
    if (typeof parsed !== "object" || parsed === null || Array.isArray(parsed)) throw new Error("not an object");
    report = parsed as Record<string, unknown>;
  } catch {
    return errorResponse(400, "report is not a JSON object");
  }
  const id = typeof report.id === "string" ? report.id.toLowerCase() : "";
  if (!UUID.test(id)) return errorResponse(400, "report id is not a UUID");
  if (typeof report.kind !== "string" || !KINDS.includes(report.kind)) return errorResponse(400, "unknown report kind");
  const problem = reportProblem(report);
  if (problem) return errorResponse(problem.status, problem.reason);

  const images: [string, Uint8Array][] = [];
  let total = reportText.length;
  for (const name of ["original", "translated"]) {
    const value = form.get(name);
    if (value === null || typeof value === "string") continue;
    const bytes = new Uint8Array(await value.arrayBuffer());
    if (!isPNG(bytes)) return errorResponse(400, `${name} is not a PNG`);
    total += bytes.length;
    images.push([name, bytes]);
  }
  if (total > MAX_BODY_BYTES) return errorResponse(413, "body over 25 MB");

  const base = `reports/${id}`;
  if (await env.BUCKET.head(`${base}/report.json`)) return Response.json({ stored: true });
  if (!(await takeDaily(env, installID, "report", 1, REPORT_DAILY_CAP))) return errorResponse(429, "daily limit reached");

  // Images first: report.json existing means the report is complete.
  for (const [name, bytes] of images) {
    await env.BUCKET.put(`${base}/${name}.png`, bytes, { httpMetadata: { contentType: "image/png" } });
  }
  const receivedAt = new Date().toISOString();
  await markPending(env, id, receivedAt); // before report.json, so a stored report never lacks its marker
  await env.BUCKET.put(`${base}/report.json`, JSON.stringify({ ...report, id }), {
    httpMetadata: { contentType: "application/json" },
    customMetadata: {
      installID,
      receivedAt,
      token: randomToken(),
      kind: report.kind,
      origin: new URL(request.url).origin,
    },
  });
  ctx.waitUntil(openIssue(env, id));
  return Response.json({ stored: true });
}
