"use client";

import { useSyncExternalStore } from "react";

/**
 * 画面が動き出したか。書き出した HTML では false で、ブラウザで動き出すと true になる。
 * それまでは、フォームの欄とボタンを操作できないようにする。
 * 動き出す前に打った文字は消え、送るとブラウザの標準の送信になって、入力が URL に付きうるため
 */
export function useStarted(): boolean {
  return useSyncExternalStore(
    () => () => {},
    () => true,
    () => false,
  );
}
