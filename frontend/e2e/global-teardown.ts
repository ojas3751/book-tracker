import { execSync } from "node:child_process";
import path from "node:path";

// 手元では、E2E 用の Rails のコンテナを止める（起動したまま残さないため）。CI は使い捨てなので何もしない
export default function globalTeardown() {
  if (process.env.CI) return;
  execSync("docker compose stop api-e2e", { cwd: path.resolve(__dirname, "../.."), stdio: "inherit" });
}
