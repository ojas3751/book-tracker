// 表示の色（要件定義書 3.8）。自動（端末の設定に合わせる）／ライト／ダーク。
// 端末ごとに変えられるよう、ブラウザの localStorage に保存する（Cookie は使わない）。
// 色そのものは globals.css にあり、<html data-theme="light|dark"> で固定する。自動のときは data-theme を付けない

export const THEMES = ["auto", "light", "dark"] as const;
export type Theme = (typeof THEMES)[number];

export const THEME_STORAGE_KEY = "book-tracker.theme";

/**
 * 画面が表示される前に、保存した色を当てるスクリプト（layout.tsx の <head> に直接書く）。
 * React が動き出すより前に走るので、一瞬ほかの色で表示されることがない。
 * localStorage が使えない（使えない設定のブラウザなど）ときは、何もせず自動のままにする
 */
export const APPLY_THEME_SCRIPT = `(function(){try{var t=localStorage.getItem(${JSON.stringify(THEME_STORAGE_KEY)});if(t==="light"||t==="dark")document.documentElement.dataset.theme=t}catch(e){}})()`;

function isTheme(value: unknown): value is Theme {
  return typeof value === "string" && (THEMES as readonly string[]).includes(value);
}

/** 保存している表示の色。保存していない・読めないときは自動 */
export function getTheme(): Theme {
  try {
    const saved = localStorage.getItem(THEME_STORAGE_KEY);
    return isTheme(saved) ? saved : "auto";
  } catch {
    return "auto";
  }
}

/** 表示の色を <html> に当てる */
export function applyTheme(theme: Theme): void {
  if (theme === "auto") delete document.documentElement.dataset.theme;
  else document.documentElement.dataset.theme = theme;
}

// 保存できないブラウザでも、開いている間は選んだ色を覚えておく
let unsaved: Theme | null = null;
const listeners = new Set<() => void>();

/** 表示の色が変わったら呼ぶ関数を登録する（useSyncExternalStore 用）。戻り値で登録を外す */
export function subscribeTheme(listener: () => void): () => void {
  listeners.add(listener);
  return () => listeners.delete(listener);
}

/** 選んでいる表示の色（保存できなかったときは、開いている間に選んだもの） */
export function currentTheme(): Theme {
  return unsaved ?? getTheme();
}

/** 表示の色を変えて保存する（設定の画面から呼ぶ）。保存できなくても、開いている間は変わる */
export function setTheme(theme: Theme): void {
  applyTheme(theme);
  unsaved = null;
  try {
    if (theme === "auto") localStorage.removeItem(THEME_STORAGE_KEY);
    else localStorage.setItem(THEME_STORAGE_KEY, theme);
  } catch {
    // 保存できない設定のブラウザ。次に開いたときは自動に戻る
    unsaved = theme;
  }
  listeners.forEach((listener) => listener());
}
