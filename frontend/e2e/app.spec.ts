import { type Page, expect, test } from "@playwright/test";
import { STORAGE_STATE, openMenuIfPhone, sideMenu } from "./helpers";

// ログインしてから使う画面：サイドメニューと各画面の入口、表示の色（要件定義書 4.2、3.8）。
// 最初に保存したログインの状態を使う
test.use({ storageState: STORAGE_STATE });

const SCREENS = [
  { path: "/register", title: "本の登録" },
  { path: "/candidates", title: "新刊候補" },
  { path: "/settings", title: "設定" },
  { path: "/shelf", title: "本棚" },
] as const;

test("サイドメニューから各画面に移る。今の画面に印が付く", async ({ page }, testInfo) => {
  const isPhone = testInfo.project.name === "phone";
  await page.goto("/shelf");
  await expect(page.getByRole("heading", { level: 1, name: "本棚" })).toBeVisible();

  for (const screen of SCREENS) {
    await openMenuIfPhone(page, isPhone);
    await sideMenu(page).getByRole("link", { name: screen.title }).click();
    await expect(page).toHaveURL(screen.path);
    await expect(page.getByRole("heading", { level: 1, name: screen.title })).toBeVisible();
    // スマホでは、画面を移るとメニューを閉じる
    if (isPhone) await expect(sideMenu(page)).toBeHidden();

    await openMenuIfPhone(page, isPhone);
    await expect(sideMenu(page).getByRole("link", { name: screen.title })).toHaveAttribute("aria-current", "page");
    if (isPhone) await page.keyboard.press("Escape");
  }
});

test.describe("PC", () => {
  test.skip(({ isMobile }) => isMobile, "PC の幅だけ");

  test("サイドメニューを常に出し、≡ は出さない", async ({ page }) => {
    await page.goto("/shelf");
    await expect(sideMenu(page)).toBeVisible();
    await expect(page.getByRole("button", { name: "メニューを開く" })).toBeHidden();
  });
});

test.describe("スマホ", () => {
  test.skip(({ isMobile }) => !isMobile, "スマホの幅だけ");

  test("サイドメニューは普段は閉じ、≡ で開く。Esc と後ろの暗い部分で閉じる", async ({ page }) => {
    await page.goto("/shelf");
    await expect(page.getByRole("heading", { level: 1, name: "本棚" })).toBeVisible();
    await expect(sideMenu(page)).toBeHidden();

    await openMenuIfPhone(page, true);
    await page.keyboard.press("Escape");
    await expect(sideMenu(page)).toBeHidden();

    await openMenuIfPhone(page, true);
    // サイドメニュー（幅 150px）の外の、暗くした部分を押す
    const viewport = page.viewportSize()!;
    await page.mouse.click(viewport.width - 20, viewport.height / 2);
    await expect(sideMenu(page)).toBeHidden();
  });
});

/** 画面の背景の色（CSS の計算後の値） */
function pageBackground(page: Page): Promise<string> {
  return page.evaluate(() => getComputedStyle(document.body).backgroundColor);
}

test("設定で選んだ表示の色は、すぐに変わり、開き直しても残る。自動は端末の設定に合わせる", async ({ page }) => {
  await page.emulateMedia({ colorScheme: "light" });
  await page.goto("/settings");
  const colors = page.getByRole("group", { name: "表示の色" });
  await expect(colors.getByRole("button", { name: "自動" })).toHaveAttribute("aria-pressed", "true");
  const light = await pageBackground(page);

  await colors.getByRole("button", { name: "ダーク" }).click();
  await expect(page.locator("html")).toHaveAttribute("data-theme", "dark");
  const dark = await pageBackground(page);
  expect(dark).not.toBe(light);

  await page.reload();
  await expect(page.locator("html")).toHaveAttribute("data-theme", "dark");
  await expect(colors.getByRole("button", { name: "ダーク" })).toHaveAttribute("aria-pressed", "true");

  // 自動に戻すと、端末の設定に合わせる（ライト → ダークに切り替えて確かめる）
  await colors.getByRole("button", { name: "自動" }).click();
  await expect(page.locator("html")).not.toHaveAttribute("data-theme");
  expect(await pageBackground(page)).toBe(light);
  await page.emulateMedia({ colorScheme: "dark" });
  expect(await pageBackground(page)).toBe(dark);
});
