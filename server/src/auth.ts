import { errorResponse } from "./http";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

async function digest(text: string): Promise<ArrayBuffer> {
  return crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
}

/** True when `candidate` equals one of `keys`, compared in constant time (equal-length digests). Empty never matches. */
async function matches(candidate: string, keys: string[]): Promise<boolean> {
  if (candidate === "") return false;
  const wanted = await digest(candidate);
  let found = false;
  for (const key of keys) {
    const same = crypto.subtle.timingSafeEqual(wanted, await digest(key));
    found = found || same;
  }
  return found;
}

function bearer(request: Request): string {
  const header = request.headers.get("Authorization") ?? "";
  return header.startsWith("Bearer ") ? header.slice("Bearer ".length) : "";
}

/** True when the request carries `key` as its bearer token. An unset or empty key never matches. */
export async function authenticateOwner(request: Request, ownerKey: string | undefined): Promise<boolean> {
  return matches(bearer(request), ownerKey ? [ownerKey] : []);
}

/**
 * An install route needs a key from `INSTALL_KEYS` (comma-separated, so a new key can go in before the old one
 * comes out) and an `X-Install-ID` UUID. The key is checked first and the body is never read here. Returns the
 * install id, or the response to send.
 */
export async function authenticateInstall(
  request: Request,
  installKeys: string | undefined,
): Promise<{ installID: string } | Response> {
  const keys = (installKeys ?? "").split(",").map((key) => key.trim()).filter((key) => key !== "");
  if (!(await matches(bearer(request), keys))) return errorResponse(401, "unauthorized");
  const installID = request.headers.get("X-Install-ID") ?? "";
  if (!UUID.test(installID)) return errorResponse(400, "missing or malformed X-Install-ID");
  return { installID: installID.toLowerCase() };
}
