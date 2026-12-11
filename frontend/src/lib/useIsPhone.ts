"use client";

import { useSyncExternalStore } from "react";

/**
 * スマホの見た目にする幅の条件。globals.css の --breakpoint-pc（834px）と同じ値にする（globals.test.ts で確かめる）。
 * 見た目は CSS（pc:、max-pc:）で分け、ここでは JavaScript でしか分けられないこと（後ろを inert にする、引く操作）にだけ使う
 */
export const PHONE_QUERY = "(width < 834px)";

function subscribe(onChange: () => void): () => void {
  const query = window.matchMedia(PHONE_QUERY);
  query.addEventListener("change", onChange);
  return () => query.removeEventListener("change", onChange);
}

/** 今の画面の幅がスマホの見た目か。幅が変わると描き直す。書き出すとき（サーバー側）は PC として扱う */
export function useIsPhone(): boolean {
  return useSyncExternalStore(
    subscribe,
    () => window.matchMedia(PHONE_QUERY).matches,
    () => false,
  );
}
