/**
 * Everything a cron run is allowed to spend, in one place. The Worker runs on Cloudflare's free plan: 50 subrequests
 * per invocation. R2 binding calls are counted as subrequests too (Cloudflare's pages don't say clearly that they
 * are not), so the caps are sized with them in. Worst case a run, in subrequests:
 *   backfill  1 cursor read + 1 listing + 3 markers + 1 cursor write                         =  6
 *   retry     1 listing + 3 issues x 10 (4 GitHub + 6 bucket operations, when GitHub refuses) = 31
 *   retention 1 cursor read + 1 listing + 1 issue x 7 (2 GitHub + 5 bucket) + 1 cursor write = 10
 * which is 47, three under the limit. `test/subrequests.test.ts` drives that worst case and holds the total.
 */
export const SUBREQUEST_LIMIT = 50;

/** A stored report waits this long for its own request to open the issue before the cron retries it. */
export const SETTLE_MS = 2 * 60 * 1000;
/** Issues opened a run: each costs up to 4 GitHub calls and 6 bucket operations. */
export const RETRY_PER_RUN = 3;
/** Markers read a run (one listing); the oldest settled RETRY_PER_RUN of them are tried. */
export const PENDING_LISTED = 1000;
/** The one-time marker backfill: listing pages and markers written a run. */
export const BACKFILL_PAGES = 1;
export const BACKFILL_PER_RUN = 3;
export const BACKFILL_DONE_MS = 100 * 365 * 24 * 60 * 60 * 1000;
/** The retention sweep: listing pages and issues checked a run (each up to 2 GitHub calls and 5 bucket operations). */
export const RETENTION_PAGES = 1;
export const RETENTION_PER_RUN = 1;
/** An issue GitHub fails on this many runs in a row is skipped until the walk comes round again. */
export const MAX_FAILED_RUNS = 3;
