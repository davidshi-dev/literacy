import { errorResponse } from "./http";
import type { Env } from "./index";
import { listReports } from "./reportStore";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** `GET /v1/word-reports?since=<ISO date>`: the ids and receipt dates of word reports, oldest first. */
export async function listWordReports(request: Request, env: Env): Promise<Response> {
  const since = Date.parse(new URL(request.url).searchParams.get("since") ?? "") || 0;
  const reports = (await listReports(env))
    .filter((r) => r.meta.kind === "word" && Date.parse(r.meta.receivedAt ?? "") >= since)
    .map((r) => ({ id: r.id, receivedAt: r.meta.receivedAt }))
    .sort((a, b) => Date.parse(a.receivedAt) - Date.parse(b.receivedAt))
    .slice(0, 1000);
  return Response.json({ reports });
}

/** `GET /v1/word-reports/<id>`: a stored word report as the multipart form the phone sent. */
export async function getWordReport(request: Request, env: Env): Promise<Response> {
  const id = new URL(request.url).pathname.split("/")[3] ?? "";
  if (!UUID.test(id)) return errorResponse(404, "not found");
  const report = await env.BUCKET.get(`reports/${id.toLowerCase()}/report.json`);
  if (!report || report.customMetadata?.kind !== "word") return errorResponse(404, "not found");
  const form = new FormData();
  form.set("report", await report.text());
  for (const name of ["original", "translated"]) {
    const image = await env.BUCKET.get(`reports/${id.toLowerCase()}/${name}.png`);
    if (image) form.set(name, new File([await image.arrayBuffer()], `${name}.png`, { type: "image/png" }));
  }
  return new Response(form);
}
