import type { NextConfig } from "next";

// 画面は静的なファイルとして書き出し、nginx で配る。処理はすべて Rails に置く（要件定義書 7.3）。
// サーバーで動く機能（rewrites、Server Actions、画像の最適化など）は使わない。
// 使うと `next dev` の時点でエラーになるので、うっかり使っても気づける。
const nextConfig: NextConfig = {
  output: "export",
  // E2E テスト用の開発サーバー（3101）だけが、出力先を .next/e2e に分ける（playwright.config.ts）。
  // Next.js は同じ出力先で開発サーバーを2つ起動できないので、分けると、ふだんの開発サーバーと並べて動かせる
  distDir: process.env.NEXT_DIST_DIR || ".next",
  // Next.js は起動のとき、出力先の型の場所を tsconfig に書き足す。E2E 用の分は、本体の tsconfig.json を書き換えないように分ける
  typescript: { tsconfigPath: process.env.NEXT_DIST_DIR ? "tsconfig.e2e.json" : "tsconfig.json" },
  // 手元の開発では画面を 127.0.0.1:3001 で開く（Rails の 127.0.0.1:3000 と同じサイトにして、ログインの Cookie を届かせるため）。
  // 開発サーバーは localhost 以外から開かれると画面を動かすファイルを渡さないので、127.0.0.1 を許す。開発のときだけ効く
  allowedDevOrigins: ["127.0.0.1"],
  // 開発中だけ出る Next.js の印。既定の左下だとサイドメニューの［ログアウト］に重なるので、右下に出す
  devIndicators: { position: "bottom-right" },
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
