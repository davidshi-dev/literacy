import { DurableObject } from "cloudflare:workers";
import type { Env } from "./index";

export const TELEMETRY_DAILY_CAP = 1_000;
export const REPORT_DAILY_CAP = 20;

/**
 * One install's counters (research R13). A Durable Object is the one place that adds and checks in a single step,
 * so two requests cannot both fit under the limit. A count is kept per kind and UTC day; older days are dropped.
 */
export class InstallLimits extends DurableObject {
  /** Adds `count` to `kind`'s total for `day` if the total stays within `cap`. Returns whether it fit. */
  async take(kind: string, day: number, count: number, cap: number): Promise<boolean> {
    const key = `${kind}:${day}`;
    const used = (await this.ctx.storage.get<number>(key)) ?? 0;
    if (used + count > cap) return false;
    if (used === 0) {
      const stale = await this.ctx.storage.list({ prefix: `${kind}:` });
      await this.ctx.storage.delete([...stale.keys()].filter((k) => k !== key));
    }
    await this.ctx.storage.put(key, used + count);
    return true;
  }
}

/** UTC days since the epoch, so every limit resets at 00:00 UTC. */
export function utcDay(now: number = Date.now()): number {
  return Math.floor(now / 86_400_000);
}

/** Counts `count` new items against the install's daily `cap`; false when that would pass it. */
export async function takeDaily(env: Env, installID: string, kind: string, count: number, cap: number): Promise<boolean> {
  if (count === 0) return true;
  const stub = env.LIMITS.get(env.LIMITS.idFromName(installID));
  return stub.take(kind, utcDay(), count, cap);
}
