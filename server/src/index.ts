export { InstallLimits } from "./limits";

export default {
  async fetch(): Promise<Response> {
    return Response.json({ error: "not found" }, { status: 404 });
  },
} satisfies ExportedHandler;
