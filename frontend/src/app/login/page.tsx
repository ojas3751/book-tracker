"use client";

import { useRouter } from "next/navigation";
import { type FormEvent, useEffect, useId, useState, useSyncExternalStore } from "react";
import { Button } from "@/components/Button";
import { ErrorCode } from "@/components/ErrorCode";
import { FieldLabel, Input } from "@/components/Input";
import { api } from "@/lib/api/client";
import { type AppError, toAppError } from "@/lib/api/errors";
import { request } from "@/lib/api/request";
import { NEXT_PARAM, safeNextPath } from "@/lib/navigation";

// ログイン画面（要件定義書 4.1、7.5）。見た目はモック（mock/index.html）と同じ。
// 失敗したときは、ポップアップではなく［ログイン］の上に出す。入力した内容は残す（4.9）

/** ログインのあとに戻る画面（URL の ?next=。無ければホーム） */
function nextPath(): string {
  return safeNextPath(new URLSearchParams(window.location.search).get(NEXT_PARAM));
}

type Problem = { message: string; error?: AppError };

/**
 * 画面が動き出したか。書き出した HTML では false で、ブラウザで動き出すと true になる。
 * それまでは、ID とパスワードの欄も［ログイン］も操作できない。
 * 動き出す前に打った文字は消え、送るとブラウザの標準の送信になって ID とパスワードが URL に付きうるため
 */
function useStarted(): boolean {
  return useSyncExternalStore(
    () => () => {},
    () => true,
    () => false,
  );
}

export default function LoginPage() {
  const router = useRouter();
  const started = useStarted();
  const [loginId, setLoginId] = useState("");
  const [password, setPassword] = useState("");
  const [problem, setProblem] = useState<Problem | null>(null);
  const [sending, setSending] = useState(false);
  const idField = useId();
  const passwordField = useId();

  // 既にログインしていれば、ログイン画面を飛ばして戻り先へ。確かめられなかったときは、そのままログインしてもらう
  useEffect(() => {
    let active = true;
    request(() => api.GET("/api/session")).then(
      () => {
        if (active) router.replace(nextPath());
      },
      () => {},
    );
    return () => {
      active = false;
    };
  }, [router]);

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const id = loginId.trim();
    if (!id || !password) {
      setProblem({ message: "ID とパスワードを入れてください" });
      return;
    }
    setSending(true);
    setProblem(null);
    try {
      await request(() => api.POST("/api/session", { body: { login_id: id, password } }));
      // 移り終わるまで［ログイン］は押せないままにする
      router.replace(nextPath());
    } catch (thrown) {
      const error = toAppError(thrown);
      setProblem({ message: error.message, error });
      setSending(false);
    }
  }

  return (
    <main className="grid min-h-dvh place-items-center p-4">
      {/* method="post" は、標準の送信になったときも入力を URL に付けないための備え */}
      <form
        method="post"
        noValidate
        onSubmit={submit}
        className="w-full max-w-[360px] rounded-2xl border border-line bg-surface px-6 py-7 shadow-overlay"
      >
        <h1 className="mb-1 text-xl font-bold">book-tracker</h1>
        <p className="mb-5 text-[13px] text-fg-2">シリーズ単位で新刊を追う読書管理</p>
        <div className="mb-4 flex flex-col gap-1.5">
          <FieldLabel htmlFor={idField}>ID</FieldLabel>
          <Input
            id={idField}
            disabled={!started}
            name="login_id"
            autoComplete="username"
            autoCapitalize="none"
            spellCheck={false}
            value={loginId}
            onChange={(e) => setLoginId(e.target.value)}
          />
        </div>
        <div className="mb-4 flex flex-col gap-1.5">
          <FieldLabel htmlFor={passwordField}>パスワード</FieldLabel>
          <Input
            id={passwordField}
            disabled={!started}
            name="password"
            type="password"
            autoComplete="current-password"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
          />
        </div>
        <div role="alert" className="mb-2 min-h-5 text-[13px]">
          {problem && (
            <>
              <p className="text-danger">{problem.message}</p>
              {problem.error && <ErrorCode error={problem.error} />}
            </>
          )}
        </div>
        <Button type="submit" variant="primary" size="lg" className="w-full" disabled={!started || sending}>
          {!started ? "読み込んでいます…" : sending ? "ログインしています…" : "ログイン"}
        </Button>
      </form>
    </main>
  );
}
