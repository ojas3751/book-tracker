import { type Page, expect, test } from "@playwright/test";
import { STORAGE_STATE } from "./helpers";

// 重ねて開くページ（要件定義書 4.7、7.3）。今の本棚は、確かめるための仮の一覧（M3 で本物にする）。
// 最初に保存したログインの状態を使う
test.use({ storageState: STORAGE_STATE });

const listItem = (page: Page, name: string) => page.getByRole("button", { name, exact: true });
const panel = (page: Page, name: string) => page.getByRole("region", { name, exact: true });

test.describe("PC の右のパネル", () => {
  test.skip(({ isMobile }) => isMobile, "PC の幅だけ（スマホのボトムシートは M1-8）");

  test("一覧から開くと右に出て、一覧は狭くなって見えたまま。ブラウザの戻る操作で閉じる", async ({ page }) => {
    await page.goto("/shelf");
    const item = listItem(page, "仮のシリーズ 3");
    const before = (await item.boundingBox())!.width;

    await item.click();
    await expect(page).toHaveURL("/shelf?series=3");
    await expect(panel(page, "仮のシリーズ 3")).toBeVisible();
    await expect(item).toBeVisible();
    await expect.poll(async () => (await item.boundingBox())!.width).toBeLessThan(before - 300);

    await page.goBack();
    await expect(page).toHaveURL("/shelf");
    await expect(panel(page, "仮のシリーズ 3")).toBeHidden();
    await expect.poll(async () => (await item.boundingBox())!.width).toBe(before);
  });

  test("開いている間に一覧の別のものを押すと、中身を差し替える。戻ると一覧だけに戻る", async ({ page }) => {
    await page.goto("/shelf");
    await listItem(page, "仮のシリーズ 3").click();
    await expect(panel(page, "仮のシリーズ 3")).toBeVisible();

    await listItem(page, "仮のシリーズ 5").click();
    await expect(page).toHaveURL("/shelf?series=5");
    await expect(panel(page, "仮のシリーズ 5")).toBeVisible();
    await expect(panel(page, "仮のシリーズ 3")).toBeHidden();

    await page.goBack();
    await expect(page).toHaveURL("/shelf");
    await expect(panel(page, "仮のシリーズ 5")).toBeHidden();
  });

  test("2枚目はパネルの中で重ね、下のページは押せない。［戻る］［閉じる］で1枚ずつ閉じる", async ({ page }) => {
    await page.goto("/shelf");
    await listItem(page, "仮のシリーズ 3").click();
    await panel(page, "仮のシリーズ 3").getByRole("button", { name: "仮の本 301" }).click();
    await expect(page).toHaveURL("/shelf?series=3&book=301");
    await expect(panel(page, "仮の本 301")).toBeVisible();
    await expect(panel(page, "仮のシリーズ 3")).toHaveAttribute("inert");

    await panel(page, "仮の本 301").getByRole("button", { name: "戻る" }).click();
    await expect(page).toHaveURL("/shelf?series=3");
    await expect(panel(page, "仮の本 301")).toBeHidden();
    await expect(panel(page, "仮のシリーズ 3")).not.toHaveAttribute("inert");

    await panel(page, "仮のシリーズ 3").getByRole("button", { name: "閉じる" }).click();
    await expect(page).toHaveURL("/shelf");
    await expect(panel(page, "仮のシリーズ 3")).toBeHidden();

    // 画面の中で閉じたときも、履歴は開く前と同じ（もう一度戻ると、本棚より前の場所に戻る）
    await page.goForward();
    await expect(page).toHaveURL("/shelf?series=3");
  });

  test("2枚開いているときに一覧の別のものを押すと、1枚目だけにして差し替える", async ({ page }) => {
    await page.goto("/shelf");
    await listItem(page, "仮のシリーズ 3").click();
    await panel(page, "仮のシリーズ 3").getByRole("button", { name: "仮の本 302" }).click();
    await expect(page).toHaveURL("/shelf?series=3&book=302");

    await listItem(page, "仮のシリーズ 7").click();
    await expect(page).toHaveURL("/shelf?series=7");
    await expect(panel(page, "仮のシリーズ 7")).toBeVisible();
    await expect(panel(page, "仮の本 302")).toBeHidden();

    await page.goBack();
    await expect(page).toHaveURL("/shelf");
  });

  test("Esc キーで一番上のページから閉じる", async ({ page }) => {
    await page.goto("/shelf");
    await listItem(page, "仮のシリーズ 3").click();
    await panel(page, "仮のシリーズ 3").getByRole("button", { name: "仮の本 301" }).click();
    await expect(panel(page, "仮の本 301")).toBeVisible();

    await page.keyboard.press("Escape");
    await expect(page).toHaveURL("/shelf?series=3");
    await page.keyboard.press("Escape");
    await expect(page).toHaveURL("/shelf");
  });

  test("URL を直接開いても重ねて出す。閉じるときは、ほかのサイトに戻らずに1枚ずつ閉じる", async ({ page }) => {
    await page.goto("/shelf?series=2&book=201");
    await expect(panel(page, "仮の本 201")).toBeVisible();

    await panel(page, "仮の本 201").getByRole("button", { name: "戻る" }).click();
    await expect(page).toHaveURL("/shelf?series=2");
    await panel(page, "仮のシリーズ 2").getByRole("button", { name: "閉じる" }).click();
    await expect(page).toHaveURL("/shelf");
    await expect(listItem(page, "仮のシリーズ 2")).toBeVisible();
  });

  test("開いて閉じても、一覧のスクロール位置を保つ", async ({ page }) => {
    await page.goto("/shelf");
    const item = listItem(page, "仮のシリーズ 35");
    await item.scrollIntoViewIfNeeded();
    const scrolled = await page.evaluate(() => window.scrollY);
    expect(scrolled).toBeGreaterThan(0);

    await item.click();
    await expect(panel(page, "仮のシリーズ 35")).toBeVisible();
    expect(await page.evaluate(() => window.scrollY)).toBe(scrolled);

    await page.goBack();
    await expect(panel(page, "仮のシリーズ 35")).toBeHidden();
    expect(await page.evaluate(() => window.scrollY)).toBe(scrolled);
  });
});

test.describe("スマホ（M1-8 でボトムシートにするまでの仮の形）", () => {
  test.skip(({ isMobile }) => !isMobile, "スマホの幅だけ");

  test("一覧から開くと画面の幅いっぱいに出し、ブラウザの戻る操作で閉じる", async ({ page }) => {
    await page.goto("/shelf");
    await listItem(page, "仮のシリーズ 3").click();
    await expect(page).toHaveURL("/shelf?series=3");
    const box = (await panel(page, "仮のシリーズ 3").boundingBox())!;
    expect(box.width).toBeCloseTo(page.viewportSize()!.width, 0);

    await page.goBack();
    await expect(page).toHaveURL("/shelf");
    await expect(panel(page, "仮のシリーズ 3")).toBeHidden();
  });
});
