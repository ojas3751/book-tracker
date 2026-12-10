import { configDefaults, defineConfig } from "vitest/config";
import react from "@vitejs/plugin-react";
import tsconfigPaths from "vite-tsconfig-paths";

// 画面のテスト（要件定義書 7.7）。設定は Next.js の同梱ドキュメント（guides/testing/vitest）のとおり
export default defineConfig({
  plugins: [tsconfigPaths(), react()],
  test: {
    environment: "jsdom",
    // e2e/ は本物のブラウザで動かすテスト（Playwright。npm run e2e）なので、Vitest では動かさない
    exclude: [...configDefaults.exclude, "e2e/**"],
  },
});
