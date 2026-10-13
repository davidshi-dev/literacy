/** Errors are always `{"error": "<reason>"}` (007-telemetry-logging data model). */
export function errorResponse(status: number, message: string): Response {
  return Response.json({ error: message }, { status });
}
