import { expect, test as setup } from "@playwright/test";
import { STORAGE_STATE, openLoginPage, owner, submitLogin } from "./helpers";

// ほかのテストの前に1回だけログインし、その状態（Cookie）を保存する
setup("ログインして、ログインの状態を保存する", async ({ page }) => {
  const { loginId, password } = owner();
  await openLoginPage(page);
  await submitLogin(page, loginId, password);
  await expect(page).toHaveURL("/shelf");
  await page.context().storageState({ path: STORAGE_STATE });
});
