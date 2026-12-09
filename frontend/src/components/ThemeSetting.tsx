"use client";

import { useSyncExternalStore } from "react";
import { type Theme, currentTheme, setTheme, subscribeTheme } from "@/lib/theme";
import { Segmented } from "./Segmented";

const OPTIONS = [
  { value: "auto", label: "自動" },
  { value: "light", label: "ライト" },
  { value: "dark", label: "ダーク" },
] as const satisfies readonly { value: Theme; label: string }[];

/**
 * 表示の色の切り替え（要件定義書 3.8）。押すとすぐに色が変わり、この端末のブラウザに保存する。
 * 書き出した HTML では「自動」を選んだ形で作り、画面が動き出してから保存した値に合わせる
 * （サーバー側では localStorage を読めないため。useSyncExternalStore の3つ目の引数）
 */
export function ThemeSetting() {
  const theme = useSyncExternalStore(subscribeTheme, currentTheme, () => "auto" as const);
  return <Segmented label="表示の色" options={OPTIONS} value={theme} onChange={setTheme} />;
}
