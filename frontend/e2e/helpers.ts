import { type Page, expect } from "@playwright/test";

/** ログインした状態（Cookie）を保存するファイル。コミットしない（.gitignore） */
export const STORAGE_STATE = "playwright/.auth/owner.json";

/** ログインしていない状態。ログインの状態を使い回さないテストで使う */
export const SIGNED_OUT = { cookies: [], origins: [] };

/** 固定のユーザーの ID とパスワード（playwright.config.ts のとおり、環境変数から読む） */
export function owner(): { loginId: string; password: string } {
  const loginId = process.env.OWNER_LOGIN_ID;
  const password = process.env.OWNER_PASSWORD;
  if (!loginId || !password) {
    throw new Error("OWNER_LOGIN_ID と OWNER_PASSWORD が必要です（手元ではリポジトリ直下の .env に書く）");
  }
  return { loginId, password };
}

/**
 * ログイン画面を開き、画面が動き出すまで待つ。
 * 動き出す前に入力して送ると、ブラウザの標準の送信になり、入力が URL に付いてしまうため。
 * ログイン画面は動き出すとすぐに、ログインしているかを Rails に確かめるので、その応答を目印にする
 */
export async function openLoginPage(page: Page, path = "/login"): Promise<void> {
  const checked = page.waitForResponse(
    (response) => response.url().endsWith("/api/session") && response.request().method() === "GET",
  );
  await page.goto(path);
  await checked;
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
