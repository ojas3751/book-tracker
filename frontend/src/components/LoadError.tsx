import type { AppError } from "@/lib/api/errors";
import { Button } from "./Button";
import { ErrorCode } from "./ErrorCode";

/**
 * 画面を開けないとき（データを読み込めなかった）に、画面の中に出す（要件定義書 4.9）。
 * ポップアップにしないのは、閉じたあとに空の画面が残ると、本が消えたように見えるため
 */
export function LoadError({
  error,
  onRetry,
  title = "読み込めませんでした",
  retryLabel = "もう一度読み込む",
}: {
  error: AppError;
  onRetry: () => void;
  title?: string;
  retryLabel?: string;
}) {
  return (
    <div role="alert" className="flex flex-col items-center gap-2 px-4 py-12 text-center">
      <p className="font-bold">{title}</p>
      <p className="text-sm text-fg-2">{error.message}</p>
      <ErrorCode error={error} />
      <Button variant="primary" className="mt-2" onClick={onRetry}>
        {retryLabel}
      </Button>
    </div>
  );
}
