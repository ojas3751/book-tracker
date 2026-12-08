// 画面の移り先。ログイン画面は M1-5 で作る
export const LOGIN_PATH = "/login";

export function isOnLoginPage(): boolean {
  return window.location.pathname.replace(/\/$/, "") === LOGIN_PATH;
}

/**
 * ログイン画面に移る。ログインが切れたとき、前のユーザーの画面の状態（読み込んだ一覧など）を残さないよう、
 * Next.js の画面の移り方（useRouter）ではなく、ページごと読み込み直す。API の共通の処理（React の外）からも呼ぶため
 */
export function redirectToLogin(): void {
  // eslint-disable-next-line @next/next/no-location-assign-relative-destination -- 上のとおり、わざと読み込み直す
  window.location.assign(LOGIN_PATH);
}
