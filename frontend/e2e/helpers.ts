import { type Page, expect } from "@playwright/test";

/** ログインした状態（Cookie）を保存するファイル。コミットしない（.gitignore） */
export const STORAGE_STATE = "playwright/.auth/owner.json";

/** ログインしていない状態。ログインの状態を使い回さないテストで使う */
export const SIGNED_OUT = { cookies: [], origins: [] };

/**
 * ログインしていない状態でログイン画面を開き、画面が動き出すまで待つ。path にほかの画面を渡すと、
 * ログイン画面に移るのを待つ。
 * 移る前の画面も、ログインしているかを Rails に確かめるので、その応答は目印にしない（#66）。
 * URL がログイン画面になってから、［ログイン］が押せる（動き出すと、この名前になる）のを待つ
 */
export async function openLoginPage(page: Page, path = "/login"): Promise<void> {
  await page.goto(path);
  await page.waitForURL((url) => url.pathname === "/login");
  await expect(page.getByRole("button", { name: "ログイン", exact: true })).toBeEnabled();
}

/** ログイン画面で ID とパスワードを入れて［ログイン］を押す */
export async function submitLogin(page: Page, loginId: string, password: string): Promise<void> {
  await page.getByLabel("ID", { exact: true }).fill(loginId);
  await page.getByLabel("パスワード", { exact: true }).fill(password);
  await page.getByRole("button", { name: "ログイン", exact: true }).click();
}

/** スマホの幅のときは、≡ でサイドメニューを開く */
export async function openMenuIfPhone(page: Page, isPhone: boolean): Promise<void> {
  if (!isPhone) return;
  await page.getByRole("button", { name: "メニューを開く" }).click();
  await expect(sideMenu(page)).toBeVisible();
}

export function sideMenu(page: Page) {
  return page.getByRole("complementary", { name: "メニュー" });
}
