import type { NextConfig } from "next";

// 画面は静的なファイルとして書き出し、nginx で配る。処理はすべて Rails に置く（要件定義書 7.3）。
// サーバーで動く機能（rewrites、Server Actions、画像の最適化など）は使わない。
// 使うと `next dev` の時点でエラーになるので、うっかり使っても気づける。
const nextConfig: NextConfig = {
  output: "export",
  images: {
    // 既定の画像の最適化はサーバーが要るため切る。表紙の画像は S3 の期限付き URL で出す（要件定義書 7.4）
    unoptimized: true,
  },
  turbopack: {
    rules: {
      "*.css": {
        loaders: ["@tailwindcss/turbopack"],
        as: "*.css",
      },
    },
  },
};

export default nextConfig;
