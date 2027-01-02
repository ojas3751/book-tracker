import { defineConfig, devices } from "@playwright/test";
import { API_URL, WEB_URL } from "./e2e/env";

// 画面を本物のブラウザで動かす自動テスト（E2E テスト。要件定義書 7.7）。npm run e2e で動かす。
// Rails・MySQL・画面を一緒に起動し、ログインから本の登録までを通して確かめる。
//
// ふだんの開発とは別の Rails（3100、偽の取得先、DB book_tracker_e2e）と画面（3101）を使う。
// テストを流している間も、手で試す画面はそのまま使え、テストの本は手元の本棚に入らない

const CI = !!process.env.CI;

export default defineConfig({
  testDir: "./e2e",
  globalSetup: "./e2e/global-setup.ts",
  globalTeardown: "./e2e/global-teardown.ts",
  fullyParallel: true,
  forbidOnly: CI,
  // 失敗したテストをやり直すと、ログインの試行の回数（10分に5回）を余計に使うので、やり直さない
  retries: 0,
  reporter: CI ? [["github"], ["html", { open: "never" }]] : [["list"], ["html", { open: "never" }]],
  use: {
    // 手元の開発と同じく 127.0.0.1 で開く（localhost だと Rails と別のサイトになり、ログインの Cookie が届かない）
    baseURL: WEB_URL,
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
      // 手元では E2E 用のコンテナ（compose.yaml の api-e2e）を起動する。CI では Docker を使わず、Rails を直接起動する
      // （DB_NAME などの値は .github/workflows/ci.yml で渡す）。
      // 手元では、起動の前に残っている E2E 用のコンテナを消す。docker compose down は profiles を付けた
      // コンテナを残すので、そのまま起動すると、消えた古いネットワークを指していて「network not found」になる。
      // 3100 が応えるときはこの起動は走らないので、使い回しているコンテナは消さない
      command: CI
        ? "bin/rails e2e:reset && bin/rails server -b 127.0.0.1 -p 3100 -P tmp/pids/e2e.pid"
        : "docker compose rm --stop --force api-e2e && docker compose up api-e2e",
      cwd: CI ? "../backend" : "..",
      url: `${API_URL}/api/health`,
      reuseExistingServer: !CI,
      timeout: 180_000,
    },
    {
      command: "npx next dev -p 3101 -H 127.0.0.1",
      // 出力先を分けて、ふだんの開発サーバー（3001）と並べて動かす。API の宛先は E2E 用の Rails にする
      env: { NEXT_DIST_DIR: ".next/e2e", NEXT_PUBLIC_API_BASE_URL: API_URL },
      url: `${WEB_URL}/login`,
      reuseExistingServer: !CI,
      timeout: 180_000,
    },
  ],
});
