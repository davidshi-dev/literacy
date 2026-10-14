import type { Env } from "./index";

export interface ReportEntry {
  id: string;
  key: string;
  meta: Record<string, string>;
}

const MAX_PAGES = 10;

/** Every stored report's metadata, at most 10,000 (ten pages of the bucket listing). */
export async function listReports(env: Env): Promise<ReportEntry[]> {
  const found: ReportEntry[] = [];
  let cursor: string | undefined;
  for (let page = 0; page < MAX_PAGES; page += 1) {
    const listing = await env.BUCKET.list({ prefix: "reports/", include: ["customMetadata"], cursor });
    for (const object of listing.objects) {
      const match = /^reports\/([^/]+)\/report\.json$/.exec(object.key);
      if (match) found.push({ id: match[1], key: object.key, meta: object.customMetadata ?? {} });
    }
    if (!listing.truncated) break;
    cursor = listing.cursor;
  }
  return found;
}

/** Rewrites a report's metadata (R2 can't change it in place); a value of `undefined` removes the key. */
export async function updateMetadata(env: Env, key: string, changes: Record<string, string | undefined>): Promise<void> {
  const object = await env.BUCKET.get(key);
  if (!object) return;
  const meta: Record<string, string> = { ...object.customMetadata };
  for (const [name, value] of Object.entries(changes)) {
    if (value === undefined) delete meta[name];
    else meta[name] = value;
  }
  await env.BUCKET.put(key, await object.text(), { httpMetadata: { contentType: "application/json" }, customMetadata: meta });
}
