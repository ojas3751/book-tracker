import { type Locator, type Page, expect, test } from "@playwright/test";
import { STORAGE_STATE } from "./helpers";

// 重ねて開くページ（要件定義書 4.7、7.3）。今の本棚は、確かめるための仮の一覧（M3 で本物にする）。
// 最初に保存したログインの状態を使う
test.use({ storageState: STORAGE_STATE });

const listItem = (page: Page, name: string) => page.getByRole("button", { name, exact: true });
const panel = (page: Page, name: string) => page.getByRole("region", { name, exact: true });

test.describe("PC の右のパネル", () => {
  test.skip(({ isMobile }) => isMobile, "PC の幅だけ");

  test("一覧から開くと右に出て、一覧は狭くなって見えたまま。ブラウザの戻る操作で閉じる", async ({ page }) => {
    await page.goto("/shelf");
    const item = listItem(page, "仮のシリーズ 3");
    const before = (await item.boundingBox())!.width;

    await item.click();
    await expect(page).toHaveURL("/shelf?series=3");
    await expect(panel(page, "仮のシリーズ 3")).toBeVisible();
    await expect(item).toBeVisible();
    await expect.poll(async () => (await item.boundingBox())!.width).toBeLessThan(before - 300);
    // PC では後ろを暗くせず、一覧は操作できるまま
    await expect(page.locator("[data-sheet-backdrop]")).toBeHidden();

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

test.describe("スマホのボトムシート", () => {
  test.skip(({ isMobile }) => !isMobile, "スマホの幅だけ");

  const backdrop = (page: Page) => page.locator("[data-sheet-backdrop]");
  const handle = (sheet: Locator) => sheet.locator("[data-sheet-handle]");
  /** 一覧・上のバーを囲む要素（シートを開いている間は inert になり、読み上げの木からも外れるので、role では探さない） */
  const content = (page: Page) => page.locator("main").locator("..");

  /** 取っ手をつまんで、縦に dy だけ引いて離す（上が負） */
  async function dragHandle(page: Page, sheet: Locator, dy: number) {
    const box = (await handle(sheet).boundingBox())!;
    const x = box.x + box.width / 2;
    const y = box.y + box.height / 2;
    await page.mouse.move(x, y);
    await page.mouse.down();
    await page.mouse.move(x, y + dy / 2);
    await page.mouse.move(x, y + dy);
    await page.mouse.up();
  }

  /** 動きが終わってからの高さ */
  async function settledHeight(sheet: Locator): Promise<number> {
    await sheet.evaluate((el) => Promise.all(el.getAnimations().map((a) => a.finished)));
    return (await sheet.boundingBox())!.height;
  }

  /** 1枚目（シリーズページ）の見出しの行の下の端が、2枚目の上の端とちょうど重なる（見出しの行の下の線 1px だけは2枚目に隠れる） */
  async function expectSeriesHeaderJustAbove(page: Page, book: Locator) {
    const header = (await panel(page, "仮のシリーズ 3").locator("header").boundingBox())!;
    const bookTop = (await book.boundingBox())!.y;
    const hidden = header.y + header.height - bookTop;
    expect(hidden).toBeGreaterThanOrEqual(0);
    expect(hidden).toBeLessThanOrEqual(1.5);
  }

  test("一覧から開くと下から出し、後ろを暗くして操作もスクロールもできないようにする。ブラウザの戻る操作で閉じる", async ({
    page,
  }) => {
    await page.goto("/shelf");
    const item = listItem(page, "仮のシリーズ 3");
    await item.click();
    await expect(page).toHaveURL("/shelf?series=3");

    const sheet = panel(page, "仮のシリーズ 3");
    await expect(sheet).toBeVisible();
    const viewport = page.viewportSize()!;
    const height = await settledHeight(sheet);
    const box = (await sheet.boundingBox())!;
    expect(box.width).toBeCloseTo(viewport.width, 0);
    expect(box.y + box.height).toBeCloseTo(viewport.height, 0);
    expect(height).toBeCloseTo(viewport.height * 0.85, -1);

    await expect(backdrop(page)).toHaveCSS("opacity", "1");
    await expect(content(page)).toHaveAttribute("inert");
    // 一覧のあった場所を押しても、届くのは暗い部分
    const hit = await page.evaluate(() => document.elementFromPoint(20, 80)?.hasAttribute("data-sheet-backdrop"));
    expect(hit).toBe(true);
    await expect(page.locator("html")).toHaveCSS("overflow", "hidden");

    await page.goBack();
    await expect(page).toHaveURL("/shelf");
    await expect(sheet).toBeHidden();
    await expect(content(page)).not.toHaveAttribute("inert");
    await expect(page.locator("html")).not.toHaveCSS("overflow", "hidden");
  });

  test("2枚重ねると下のシートは押せない。暗い部分を押すと、一番上のシートから閉じる", async ({ page }) => {
    await page.goto("/shelf");
    await listItem(page, "仮のシリーズ 3").click();
    await panel(page, "仮のシリーズ 3").getByRole("button", { name: "仮の本 301" }).click();
    await expect(page).toHaveURL("/shelf?series=3&book=301");
    const book = panel(page, "仮の本 301");
    await expect(book).toBeVisible();
    await expect(panel(page, "仮のシリーズ 3")).toHaveAttribute("inert");
    // 2枚目は1枚目より低く、上に1枚目の見出しの行がちょうど見える。見えている1枚目の見出しを押しても、届くのは暗い部分
    await settledHeight(book);
    await expectSeriesHeaderJustAbove(page, book);
    const seriesHeading = (await panel(page, "仮のシリーズ 3").getByRole("heading").boundingBox())!;
    const hit = await page.evaluate(
      (y) => document.elementFromPoint(100, y)?.hasAttribute("data-sheet-backdrop"),
      seriesHeading.y + seriesHeading.height / 2,
    );
    expect(hit).toBe(true);

    // 背の低い画面（スマホを横にしたときなど）でも、見出しの行は隠れない
    await page.setViewportSize({ width: 360, height: 600 });
    await settledHeight(book);
    await expectSeriesHeaderJustAbove(page, book);

    await backdrop(page).click({ position: { x: 20, y: 20 } });
    await expect(page).toHaveURL("/shelf?series=3");
    await expect(book).toBeHidden();
    await expect(panel(page, "仮のシリーズ 3")).not.toHaveAttribute("inert");

    await backdrop(page).click({ position: { x: 20, y: 20 } });
    await expect(page).toHaveURL("/shelf");
    await expect(panel(page, "仮のシリーズ 3")).toBeHidden();
  });

  test("取っ手を上に引くと全画面、少し下に引くと元の高さ、さらに下に引くと閉じる", async ({ page }) => {
    await page.goto("/shelf");
    await listItem(page, "仮のシリーズ 3").click();
    const sheet = panel(page, "仮のシリーズ 3");
    await expect(sheet).toBeVisible();
    const viewport = page.viewportSize()!;
    const normal = await settledHeight(sheet);

    await dragHandle(page, sheet, -80);
    await expect.poll(() => settledHeight(sheet)).toBeCloseTo(viewport.height, 0);
    await expect(page).toHaveURL("/shelf?series=3");

    await dragHandle(page, sheet, 80);
    await expect.poll(() => settledHeight(sheet)).toBeCloseTo(normal, 0);

    // 少しだけ引いたときは、何も変えずに元の位置に戻す
    await dragHandle(page, sheet, 30);
    await expect.poll(() => settledHeight(sheet)).toBeCloseTo(normal, 0);
    await expect(page).toHaveURL("/shelf?series=3");

    await dragHandle(page, sheet, 150);
    await expect(page).toHaveURL("/shelf");
    await expect(sheet).toBeHidden();
  });

  test("見出しの行を引いても動く。ボタンを押したときは引く操作にしない", async ({ page }) => {
    await page.goto("/shelf");
    await listItem(page, "仮のシリーズ 3").click();
    const sheet = panel(page, "仮のシリーズ 3");
    await expect(sheet).toBeVisible();
    await settledHeight(sheet);

    const heading = (await sheet.getByRole("heading").boundingBox())!;
    const x = heading.x + heading.width / 2;
    const y = heading.y + heading.height / 2;
    await page.mouse.move(x, y);
    await page.mouse.down();
    await page.mouse.move(x, y + 150);
    await page.mouse.up();
    await expect(page).toHaveURL("/shelf");
    await expect(sheet).toBeHidden();

    await listItem(page, "仮のシリーズ 3").click();
    await sheet.getByRole("button", { name: "閉じる" }).click();
    await expect(page).toHaveURL("/shelf");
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
