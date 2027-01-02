"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import { AppError, toAppError } from "./api/errors";

export type LoadState<T> =
  | { status: "loading" }
  | { status: "ok"; data: T }
  | { status: "error"; error: AppError };

/**
 * 画面を開いたときにデータを読み込む。失敗したら error を返し、reload() で読み込み直す。
 * 失敗は画面の中に出す（LoadError。要件定義書 4.9）。
 *   const shelf = useLoad(() => request(() => api.GET("/api/...")));
 */
export function useLoad<T>(load: () => Promise<T>): LoadState<T> & { reload: () => void } {
  const [state, setState] = useState<LoadState<T>>({ status: "loading" });
  const [attempt, setAttempt] = useState(0);

  // 呼ぶたびに作り直される関数を、読み込みのきっかけにしないよう ref に入れる
  const loadRef = useRef(load);
  useEffect(() => {
    loadRef.current = load;
  });

  // 開発中の React（Strict Mode）は effect を2回走らせる。2回目は、1回目の呼び出しの結果を待つ
  // （呼び出しの回数に制限がある API を、2回呼ばないため）。reload() のときは呼び直す
  const called = useRef<{ attempt: number; result: Promise<T> } | null>(null);

  useEffect(() => {
    let active = true;
    if (called.current?.attempt !== attempt) called.current = { attempt, result: loadRef.current() };
    called.current.result.then(
      (data) => active && setState({ status: "ok", data }),
      (thrown: unknown) => active && setState({ status: "error", error: toAppError(thrown) }),
    );
    return () => {
      active = false;
    };
  }, [attempt]);

  const reload = useCallback(() => {
    setState({ status: "loading" });
    setAttempt((n) => n + 1);
  }, []);

  return { ...state, reload };
}
