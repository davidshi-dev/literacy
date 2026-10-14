import type { Env } from "./index";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const TOKEN = /^[0-9a-f]{32}$/;
const NOT_FOUND = () => Response.json({ error: "not found" }, { status: 404 });

/**
 * `GET /v1/files/<id>/<token>/<name>`: a report's image or passages, for the issue that shows it. The unguessable
 * token is the only credential, because GitHub's image proxy fetches these links without one. A wrong id, token
 * or name, and an image that was never sent or has expired, are all the same 404.
 */
export async function handleFile(request: Request, env: Env): Promise<Response> {
  const [, , , id = "", token = "", name = ""] = new URL(request.url).pathname.split("/");
  if (!UUID.test(id) || !TOKEN.test(token)) return NOT_FOUND();
  const report = await env.BUCKET.get(`reports/${id.toLowerCase()}/report.json`);
  if (!report || report.customMetadata?.token !== token) return NOT_FOUND();

  const headers = {
    "Cache-Control": "private, max-age=31536000, immutable",
    "X-Robots-Tag": "noindex",
  };
  if (name === "original.png" || name === "translated.png") {
    const image = await env.BUCKET.get(`reports/${id.toLowerCase()}/${name}`);
    if (!image) return NOT_FOUND();
    return new Response(image.body, { headers: { ...headers, "Content-Type": "image/png" } });
  }
  if (name === "passages.json") {
    const passages = ((await report.json()) as { passages?: unknown }).passages ?? [];
    return new Response(JSON.stringify(passages), { headers: { ...headers, "Content-Type": "application/json" } });
  }
  return NOT_FOUND();
}
