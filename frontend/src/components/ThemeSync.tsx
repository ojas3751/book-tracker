"use client";

import { useLayoutEffect } from "react";
import { applyTheme, getTheme } from "@/lib/theme";

/**
 * 保存した表示の色を当て直す。普段は <head> のスクリプト（APPLY_THEME_SCRIPT）が先に当てているので、何も変わらない。
 * 開発中だけ、React の Strict Mode が <html> の属性を JSX のとおりに戻して data-theme が消えるため、ここで戻す
 * （Next.js の同梱ドキュメント「Preventing Flash」）
 */
export function ThemeSync() {
  useLayoutEffect(() => {
    applyTheme(getTheme());
  }, []);
  return null;
}
