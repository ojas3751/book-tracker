import { defineConfig } from "vitest/config";
import react from "@vitejs/plugin-react";
import tsconfigPaths from "vite-tsconfig-paths";

// 画面のテスト（要件定義書 7.7）。設定は Next.js の同梱ドキュメント（guides/testing/vitest）のとおり
export default defineConfig({
  plugins: [tsconfigPaths(), react()],
  test: {
    environment: "jsdom",
  },
});
