import { expect, test as setup } from "@playwright/test";
import { E2E_OWNER } from "./env";
import { STORAGE_STATE, openLoginPage, submitLogin } from "./helpers";

// ほかのテストの前に1回だけログインし、その状態（Cookie）を保存する
setup("ログインして、ログインの状態を保存する", async ({ page }) => {
  const { loginId, password } = E2E_OWNER;
  await openLoginPage(page);
  await submitLogin(page, loginId, password);
  await expect(page).toHaveURL("/shelf");
  await page.context().storageState({ path: STORAGE_STATE });
});
