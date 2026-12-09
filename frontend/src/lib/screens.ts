// サイドメニューから開く画面（要件定義書 4.1、4.2）。並びはサイドメニューの順。
// シリーズページやブックページは、本棚などの URL に番号を付けて重ねて開く（/shelf?series=12。7.3）
export const SCREENS = [
  { path: "/shelf", title: "本棚" },
  { path: "/register", title: "本の登録" },
  { path: "/candidates", title: "新刊候補" },
  { path: "/settings", title: "設定" },
] as const;

export type ScreenPath = (typeof SCREENS)[number]["path"];

/** URL のパスから、その画面の名前を出す。どの画面でもなければ undefined */
export function screenTitle(pathname: string): string | undefined {
  const path = pathname.replace(/\/$/, "");
  return SCREENS.find((s) => s.path === path)?.title;
}
