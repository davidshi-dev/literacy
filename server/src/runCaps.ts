/**
 * Everything a cron run is allowed to spend, in one place. The Worker runs on Cloudflare's free plan, which allows
 * 50 subrequests per invocation to the outside (GitHub) and 1,000 to Cloudflare's own services (R2, Durable Objects,
 * KV, D1), counted separately: https://developers.cloudflare.com/workers/platform/limits/ . Worst case a run:
 *   backfill   internal 1 cursor read + 1 listing + 100 markers + 1 cursor write                = 103
 *   retry      internal 5 listing pages + 6 issues x 6 (when GitHub refuses the create)         =  41
 *              external 6 issues x 5 (two search pages, two labels, the create)                 =  30
 *   retention  internal 1 cursor read + 1 listing + 1 cursor write + 6 issues x 3 (delete the
 *              images, read and rewrite the metadata once)                                      =  21
 *              external 6 issues x 2 (read the issue, comment on it)                            =  12
 * (The pending window the retry reads is at most 5 listing pages, in id order.)
 * which is 42 external (8 under the limit) and 165 internal (835 under). `GET /v1/word-reports` reads at most
 * OWNER_LIST_PAGES bucket listing pages and says so when it stops there. `test/subrequests.test.ts` drives that
 * worst case and holds both totals; `POST /v1/telemetry` (100 entries, about 201 internal) is held there too.
 */
export const EXTERNAL_LIMIT = 50;
export const INTERNAL_LIMIT = 1000;

/** A stored report waits this long for its own request to open the issue before the cron retries it. */
export const SETTLE_MS = 2 * 60 * 1000;
/** Issues opened a run: each costs up to ISSUE_SEARCH_PAGES + 3 GitHub calls and 6 bucket operations. */
export const RETRY_PER_RUN = 6;
/**
 * Pages of 100 issues the search for a report's existing issue reads, newest created first, up to the first issue
 * created before the report arrived (so only from-app issues opened since count). A search that ends before that edge
 * opens nothing: a retry never risks a second issue.
 */
export const ISSUE_SEARCH_PAGES = 2;
/** Bucket listing pages the owner's word-report list reads a request (1,000 objects each), under the 1,000 internal limit. */
export const OWNER_LIST_PAGES = INTERNAL_LIMIT - 100;
/** Listing pages of markers read a run; the oldest settled RETRY_PER_RUN of them are tried. */
export const PENDING_PAGES = 5;
/** The one-time marker backfill: listing pages and markers written a run. */
export const BACKFILL_PAGES = 1;
export const BACKFILL_PER_RUN = 100;
export const BACKFILL_DONE_MS = 100 * 365 * 24 * 60 * 60 * 1000;
/** The retention sweep: listing pages and issues checked a run (each up to 2 GitHub calls and 3 bucket operations). */
export const RETENTION_PAGES = 1;
export const RETENTION_PER_RUN = 6;
/**
 * A retention issue GitHub fails on this many runs in a row is skipped until the walk comes round again; a report
 * whose issue GitHub fails to open this many runs in a row is retried behind every newer one.
 */
export const MAX_FAILED_RUNS = 3;
