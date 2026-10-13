import { DurableObject } from "cloudflare:workers";

// The per-install daily counter (research R13). The counting arrives with its tests.
export class InstallLimits extends DurableObject {}
