import { expect, test } from "@playwright/test";
import { SIGNED_OUT, openLoginPage, openMenuIfPhone, owner, submitLogin } from "./helpers";

// ログイン、ログインしていないときの移り方と戻り先、ログアウト（要件定義書 7.5）。
// どれもログインしていない状態から始める
test.use({ storageState: SIGNED_OUT });

test("ログインしていないときは、ログイン画面に移り、ログインすると開こうとした画面に戻る", async ({ page }) => {
  const { loginId, password } = owner();
  await openLoginPage(page, "/settings");
  await expect(page).toHaveURL("/login?next=%2Fsettings");

  await submitLogin(page, loginId, password);
  await expect(page).toHaveURL("/settings");
  await expect(page.getByRole("heading", { level: 1, name: "設定" })).toBeVisible();
});

test("「/」はホーム（本棚）に移る。ログイン画面には戻り先を付けない", async ({ page }) => {
  const { loginId, password } = owner();
  await page.goto("/");
  await expect(page).toHaveURL("/login");

  await submitLogin(page, loginId, password);
  await expect(page).toHaveURL("/shelf");
  await expect(page.getByRole("heading", { level: 1, name: "本棚" })).toBeVisible();
});

test("ID かパスワードが違うときは、［ログイン］の上にエラーを出し、入力を残す", async ({ page }) => {
  const { loginId } = owner();
  await openLoginPage(page);
  await submitLogin(page, loginId, "wrong-password-e2e");

  // Next.js も画面の移り変わりを読み上げる alert を置くので、画面の中のものに絞る
  const alert = page.getByRole("main").getByRole("alert");
  await expect(alert).toContainText("ID かパスワードが違います");
  await expect(alert).toContainText("AU-02");
  await expect(page).toHaveURL("/login");
  await expect(page.getByLabel("ID", { exact: true })).toHaveValue(loginId);
});

test("ログアウトすると、ログイン画面に移り、ほかの画面も開けなくなる", async ({ page }, testInfo) => {
  // 保存したログインの状態を消さないよう、このテストの中でログインし直す
  const { loginId, password } = owner();
  await openLoginPage(page);
  await submitLogin(page, loginId, password);
  await expect(page).toHaveURL("/shelf");

  await openMenuIfPhone(page, testInfo.project.name === "phone");
  await page.getByRole("button", { name: "ログアウト" }).click();
  await expect(page).toHaveURL("/login");

  await page.goto("/settings");
  await expect(page).toHaveURL("/login?next=%2Fsettings");
});

// JavaScript を止めて、画面が動き出す前の状態を作る
test.describe("画面が動き出す前", () => {
  test.use({ javaScriptEnabled: false });

  test("Enter を押しても送られず、入力が URL に付かない", async ({ page }) => {
    await page.goto("/login");
    await page.getByLabel("ID", { exact: true }).fill("dummy-id");
    await page.getByLabel("パスワード", { exact: true }).fill("dummy-password-e2e");
    await expect(page.getByRole("button", { name: "ログイン", exact: true })).toBeDisabled();

    await page.getByLabel("パスワード", { exact: true }).press("Enter");
    // 送信が起きるなら移り始めるだけの時間を待つ
    await page.waitForTimeout(1000);
    await expect(page).toHaveURL("/login");
  });
});

test.describe("保存した表示の色", () => {
  test.use({
    storageState: {
      cookies: [],
      origins: [{ origin: "http://127.0.0.1:3001", localStorage: [{ name: "book-tracker.theme", value: "dark" }] }],
    },
  });

  test("ログイン画面にも効く", async ({ page }) => {
    await openLoginPage(page);
    await expect(page.locator("html")).toHaveAttribute("data-theme", "dark");
  });
});
