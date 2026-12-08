import type { AppError } from "@/lib/api/errors";

/** エラーコードと受付番号（例：エラーコード：RQ-02 #3f9a1c2b）。要件定義書 4.9、7.6 */
export function ErrorCode({ error }: { error: AppError }) {
  return (
    <p className="text-xs text-fg-3">
      エラーコード：
      <span className="font-mono">
        {error.code}
        {error.receipt && ` #${error.receipt}`}
      </span>
    </p>
  );
}
