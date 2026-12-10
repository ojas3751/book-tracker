import { defineConfig, devices } from "@playwright/test";

// 画面を本物のブラウザで動かす自動テスト（E2E テスト。要件定義書 7.7）。npm run e2e で動かす。
// Rails・MySQL・画面を一緒に起動し、ログインから画面の移り方までを通して確かめる。
//
// ログインする固定のユーザーは、環境変数 OWNER_LOGIN_ID と OWNER_PASSWORD から読む。
// 手元では、リポジトリ直下の .env（docker compose と同じもの）を読む。CI ではダミーの値を渡す
try {
  process.loadEnvFile("../.env");
} catch {
  // .env が無い（CI など）。環境変数から読む
}

const CI = !!process.env.CI;

export default defineConfig({
  testDir: "./e2e",
  fullyParallel: true,
  forbidOnly: CI,
  // 失敗したテストをやり直すと、ログインの試行の回数（10分に5回）を余計に使うので、やり直さない
  retries: 0,
  reporter: CI ? [["github"], ["html", { open: "never" }]] : [["list"], ["html", { open: "never" }]],
  use: {
    // 手元の開発と同じく 127.0.0.1 で開く（localhost だと Rails と別のサイトになり、ログインの Cookie が届かない）
    baseURL: "http://127.0.0.1:3001",
    trace: "retain-on-failure",
  },
  projects: [
    // 最初に1回だけログインし、その状態をほかのテストで使い回す（ログインの試行の回数を使わないため）
    { name: "setup", testMatch: /.*\.setup\.ts/ },
    // 使うブラウザは Chrome と Edge（要件定義書 6.4）。どちらも Chromium なので、Chromium で確かめる
    {
      name: "pc",
      use: { ...devices["Desktop Chrome"], viewport: { width: 1280, height: 800 } },
      dependencies: ["setup"],
    },
    { name: "phone", use: { ...devices["Pixel 9"] }, dependencies: ["setup"] },
  ],
  webServer: [
    {
      // 手元では docker compose で動かしている Rails をそのまま使う（動いていなければ起動する）。
      // CI では Docker を使わず、Rails を直接起動する
      command: CI ? "bin/rails server -b 127.0.0.1 -p 3000" : "docker compose up db api",
      cwd: CI ? "../backend" : "..",
      url: "http://127.0.0.1:3000/api/health",
      reuseExistingServer: !CI,
      timeout: 180_000,
    },
    {
      command: "npm run dev",
      url: "http://127.0.0.1:3001/login",
      reuseExistingServer: !CI,
      timeout: 180_000,
    },
  ],
});
