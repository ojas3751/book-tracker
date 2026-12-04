import createClient from "openapi-fetch";
import type { paths } from "./schema";

// Rails の API を呼ぶクライアント。型は Rails の OpenAPI の定義から作る（npm run gen:api。要件定義書 7.3）。
//
// 本番では画面と API が同じ場所にあり、nginx が /api/ を Rails に中継するので、URL の頭は空でよい。
// 手元の開発では、画面（3001）から Rails（3000）を直接呼ぶ。
// 静的な書き出しでは Next.js の転送機能（rewrites）が使えないため。
export const api = createClient<paths>({
  baseUrl: process.env.NEXT_PUBLIC_API_BASE_URL ?? "",
});
