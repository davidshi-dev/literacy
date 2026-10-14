import { authenticateInstall, authenticateOwner } from "./auth";
import { runScheduled } from "./cron";
import { handleFile } from "./files";
import { errorResponse } from "./http";
import { getWordReport, listWordReports } from "./owner";
import { handleReport } from "./reports";
import { handleTelemetry } from "./telemetry";
import type { InstallLimits } from "./limits";

export { InstallLimits } from "./limits";

export interface Env {
  BUCKET: R2Bucket;
  TELEMETRY: AnalyticsEngineDataset;
  LIMITS: DurableObjectNamespace<InstallLimits>;
  /** Comma-separated install keys (secret). */
  INSTALL_KEYS?: string;
  /** The owner's key for the owner routes (secret). */
  OWNER_KEY?: string;
  /** A fine-grained token with Issues read and write on `GITHUB_REPO` (secret). */
  GITHUB_TOKEN?: string;
  /** `owner/name` of the private repository that receives issues. */
  GITHUB_REPO?: string;
}

interface Route {
  method: string;
  /** An exact path, or a prefix ending in `/` for a route with parts in it. */
  path: string;
  /** Who may call it: an install (default), anyone holding the link (report images), or the owner. */
  access?: "install" | "link" | "owner";
  handle(request: Request, env: Env, installID: string, ctx: ExecutionContext): Promise<Response>;
}

/** Install routes. Anything not listed is 404. */
const routes: Route[] = [
  {
    method: "POST",
    path: "/v1/telemetry",
    handle: handleTelemetry,
  },
  {
    method: "POST",
    path: "/v1/reports",
    handle: handleReport,
  },
  {
    method: "GET",
    path: "/v1/files/",
    access: "link",
    handle: (request, env) => handleFile(request, env),
  },
  { method: "GET", path: "/v1/word-reports", access: "owner", handle: (request, env) => listWordReports(request, env) },
  { method: "GET", path: "/v1/word-reports/", access: "owner", handle: (request, env) => getWordReport(request, env) },
];

export default {
  async fetch(request: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
    const url = new URL(request.url);
    const route = routes.find(
      (r) =>
        r.method === request.method &&
        (r.path.endsWith("/") ? url.pathname.startsWith(r.path) : r.path === url.pathname),
    );
    if (!route) return errorResponse(404, "not found");
    if (route.access === "link") return route.handle(request, env, "", ctx);
    if (route.access === "owner") {
      if (!(await authenticateOwner(request, env.OWNER_KEY))) return errorResponse(401, "unauthorized");
      return route.handle(request, env, "", ctx);
    }
    const auth = await authenticateInstall(request, env.INSTALL_KEYS);
    if (auth instanceof Response) return auth;
    return route.handle(request, env, auth.installID, ctx);
  },
  async scheduled(controller: ScheduledController, env: Env, ctx: ExecutionContext): Promise<void> {
    ctx.waitUntil(runScheduled(env, controller.scheduledTime));
  },
} satisfies ExportedHandler<Env>;
