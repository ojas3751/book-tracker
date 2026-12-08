"use client";

import { LoadError } from "@/components/LoadError";
import { toAppError } from "@/lib/api/errors";

// 画面の中で想定していない不具合が起きたとき（Next.js の error.js）。
// 画面が真っ白にならないよう、エラーコード（AppError でなければ UI-01）と［もう一度読み込む］を出す（要件定義書 4.9）
export default function ErrorPage({ error, retry }: { error: unknown; retry: () => void }) {
  return <LoadError title="画面を表示できませんでした" error={toAppError(error)} onRetry={retry} />;
}
