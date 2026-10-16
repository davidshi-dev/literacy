/** Errors are always `{"error": "<reason>"}` (007-telemetry-logging data model). */
export function errorResponse(status: number, message: string): Response {
  return Response.json({ error: message }, { status });
}

export const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
