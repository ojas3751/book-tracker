"use client";

import type { ReactNode } from "react";
import { api } from "@/lib/api/client";
import { request } from "@/lib/api/request";
import { useLoad } from "@/lib/useLoad";
import { LoadError } from "./LoadError";

/**
 * ログインしているときだけ中身を出す（要件定義書 7.5）。
 * API を呼ばない画面（空の画面など）でも、ログインしていなければログイン画面に移るよう、開いたときに確かめる。
 * - ログインしていない（AU-01）：request() がログイン画面に移す。移るまでは何も出さない
 * - 確かめられない（サーバーにつながらないなど）：画面の中にエラーと［もう一度読み込む］を出す（4.9）
 */
export function RequireLogin({ children }: { children: ReactNode }) {
  const session = useLoad(() => request(() => api.GET("/api/session")));

  if (session.status === "loading") return null;
  if (session.status === "error") {
    return <LoadError title="ログインの状態を確かめられませんでした" error={session.error} onRetry={session.reload} />;
  }
  return children;
}
