import { env as workerEnv } from "cloudflare:workers";
import { vi } from "vitest";
import worker, { type Env } from "../src/index";

export const INSTALL_KEY = "install-key-aaaaaaaaaaaaaaaa";
export const INSTALL_ID = "3f1c2b6e-8d0a-4c43-9d6e-1a2b3c4d5e6f";

export interface Spy {
  writeDataPoint: ReturnType<typeof vi.fn>;
}

/** The Worker's bindings: the real local R2 and Durable Object, a recording stand-in for Analytics Engine. */
export function testEnv(overrides: Partial<Env> = {}): { env: Env; points: Spy } {
  const points: Spy = { writeDataPoint: vi.fn() };
  const real = workerEnv as unknown as Env;
  return {
    env: { ...real, TELEMETRY: points as unknown as AnalyticsEngineDataset, INSTALL_KEYS: INSTALL_KEY, ...overrides },
    points,
  };
}

/** Calls the Worker's `fetch` with `env`. */
export async function call(request: Request, env: Env): Promise<Response> {
  return worker.fetch(request, env);
}

export function post(path: string, body: unknown, headers: Record<string, string> = {}): Request {
  return new Request(`https://api.test${path}`, {
    method: "POST",
    headers: { "Content-Type": "application/json", ...headers },
    body: JSON.stringify(body),
  });
}

export function authed(extra: Record<string, string> = {}): Record<string, string> {
  return { Authorization: `Bearer ${INSTALL_KEY}`, "X-Install-ID": INSTALL_ID, "X-App-Version": "0.3.0 (12)", ...extra };
}

export async function bucketKeys(env: Env): Promise<string[]> {
  return (await env.BUCKET.list()).objects.map((o) => o.key);
}
