// 画面の移り先
export const LOGIN_PATH = "/login";
/** ホーム（本棚。要件定義書 4.1）。「/」を開いたときもここに移る */
export const HOME_PATH = "/shelf";

/** ログインのあとに戻る画面を、ログイン画面の URL に付けるときの名前（/login?next=/shelf%3Fseries%3D12） */
export const NEXT_PARAM = "next";

export function isOnLoginPage(): boolean {
  return window.location.pathname.replace(/\/$/, "") === LOGIN_PATH;
}

/**
 * ログイン画面に移る。ログインしたら、いま開いている画面（URL の番号を含む）に戻れるよう、その場所を付けておく。
 * ログインが切れたとき、前のユーザーの画面の状態（読み込んだ一覧など）を残さないよう、
 * Next.js の画面の移り方（useRouter）ではなく、ページごと読み込み直す。API の共通の処理（React の外）からも呼ぶため
 */
export function redirectToLogin(): void {
  const here = window.location.pathname + window.location.search;
  const atHome = here === "/" || here === HOME_PATH;
  const url = atHome ? LOGIN_PATH : `${LOGIN_PATH}?${new URLSearchParams({ [NEXT_PARAM]: here })}`;
  window.location.assign(url); // 上のとおり、わざと読み込み直す
}

/**
 * ログアウトのあと、ログイン画面に移る。戻り先は付けない（次にログインしたらホームから始める）。
 * ログアウトした人の画面の状態を残さないよう、ページごと読み込み直す
 */
export function leaveToLogin(): void {
  // eslint-disable-next-line @next/next/no-location-assign-relative-destination -- 上のとおり、わざと読み込み直す
  window.location.assign(LOGIN_PATH);
}

/**
 * ログインのあとに戻る画面。URL に付いた値は誰でも書き換えられるので、このサイトの中の場所だけを受け付ける。
 * 別のサイトに飛ばされる（//example.com や https://... を渡される）のを防ぐ。ほかはホームにする。
 * 文字の並びで調べると、ブラウザが読み替える書き方（/\example.com、途中のタブなど）を見落とすので、
 * ブラウザと同じ URL の解釈で場所を出し、このサイトかどうかを比べる
 */
export function safeNextPath(next: string | null): string {
  if (!next?.startsWith("/")) return HOME_PATH;
  let url: URL;
  try {
    url = new URL(next, window.location.origin);
  } catch {
    return HOME_PATH;
  }
  if (url.origin !== window.location.origin) return HOME_PATH;
  if (url.pathname.replace(/\/$/, "") === LOGIN_PATH) return HOME_PATH;
  return url.pathname + url.search + url.hash;
}
