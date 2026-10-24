import { cloudflareTest } from "@cloudflare/vitest-plugin";
import { defineConfig } from "vitest/config";

export default defineConfig({
  plugins: [cloudflareTest({ wrangler: { configPath: "./wrangler.toml" } })],
  // Several of these tests build 100 reports; the default 5 s fails them when the machine is busy with simulator runs.
  test: { testTimeout: 30_000, hookTimeout: 30_000 },
});
