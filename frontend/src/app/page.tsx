"use client";

import { Button } from "@/components/Button";
import { useErrorDialog } from "@/components/ErrorDialog";
import { LoadError } from "@/components/LoadError";
import { api } from "@/lib/api/client";
import { AppError } from "@/lib/api/errors";
import { request } from "@/lib/api/request";
import { useLoad } from "@/lib/useLoad";

// 開発中の確認用の画面。本棚などの本当の画面ができたら（M1-6）置き換える。
// - Rails の API（/api/health）を呼んで、つながっているかを出す。失敗したら画面の中のエラー表示を出す
// - 操作に失敗したときのポップアップの見た目を、見本のエラーで確かめる
export default function Home() {
  const health = useLoad(() => request(() => api.GET("/api/health")));
  const showError = useErrorDialog();

  return (
    <main className="flex flex-1 flex-col items-center justify-center gap-4 p-8">
      <h1 className="text-2xl font-bold">book-tracker</h1>
      {health.status === "loading" && <p>確かめています…</p>}
      {health.status === "ok" && <p>Rails と DB につながっています</p>}
      {health.status === "error" && (
        <LoadError title="Rails と DB の状態を読み込めませんでした" error={health.error} onRetry={health.reload} />
      )}
      <Button
        onClick={() =>
          showError(
            new AppError({ code: "RQ-03", receipt: "3f9a1c2b", message: "入力した内容を確かめてください" }),
            "保存できませんでした（見本）",
          )
        }
      >
        ポップアップの見本を出す
      </Button>
    </main>
  );
}
