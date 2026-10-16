/**
 * Everything a cron run is allowed to spend, in one place: lower these to fit a plan's limits.
 * Worst case a run: 80 + 40 GitHub calls (RETRY_PER_RUN issues at 4, RETENTION_PER_RUN issues at 2) and about 230 bucket operations.
 */

/** A stored report waits this long for its own request to open the issue before the cron retries it. */
export const SETTLE_MS = 2 * 60 * 1000;
/** Issues opened a run: each costs up to 4 GitHub calls and 5 bucket operations. */
export const RETRY_PER_RUN = 20;
/** Markers read a run (one listing); the oldest settled RETRY_PER_RUN of them are tried. */
export const PENDING_LISTED = 1000;
/** The one-time marker backfill: listing pages and markers written a run. */
export const BACKFILL_PAGES = 5;
export const BACKFILL_PER_RUN = 20;
export const BACKFILL_DONE_MS = 100 * 365 * 24 * 60 * 60 * 1000;
/** The retention sweep: listing pages and issues checked a run (each up to 2 GitHub calls and 5 bucket operations). */
export const RETENTION_PAGES = 2;
export const RETENTION_PER_RUN = 20;
/** An issue GitHub fails on this many runs in a row is skipped until the walk comes round again. */
export const MAX_FAILED_RUNS = 3;
