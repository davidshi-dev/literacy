import { authenticateInstall } from "./auth";
import { errorResponse } from "./http";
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
}

interface Route {
  method: string;
  path: string;
  handle(request: Request, env: Env, installID: string): Promise<Response>;
}

/** Install routes. Anything not listed is 404. */
const routes: Route[] = [
  {
    method: "POST",
    path: "/v1/telemetry",
    async handle() {
      return errorResponse(501, "not implemented");
    },
  },
];

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    const route = routes.find((r) => r.method === request.method && r.path === url.pathname);
    if (!route) return errorResponse(404, "not found");
    const auth = await authenticateInstall(request, env.INSTALL_KEYS);
    if (auth instanceof Response) return auth;
    return route.handle(request, env, auth.installID);
  },
} satisfies ExportedHandler<Env>;
