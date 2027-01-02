import { type Page, expect, test } from "@playwright/test";
import { STORAGE_STATE } from "./helpers";

// 本の登録（要件定義書 3.1）。検索して、入力欄を開き、登録するまでを、実際の Rails と DB で通す。
// 本の情報は偽の取得先（backend/app/services/book_sources/fake.rb）の架空の本で、外は呼ばない
test.use({ storageState: STORAGE_STATE });

const results = (page: Page) => page.getByRole("list", { name: "検索結果" });
const form = (page: Page) => page.getByRole("region", { name: "登録内容の入力", exact: true });

async function search(page: Page, word: string) {
  await page.getByRole("searchbox", { name: "タイトルで検索" }).fill(word);
  await page.getByRole("button", { name: "検索", exact: true }).click();
}

// PC とスマホのテストは同じ DB を使って同時に動くので、登録する本（とシリーズ）を別々にする。
// series は、シリーズの選び方の初期値。巻数もレーベル名も無い本は「なし」になる
const BOOKS = {
  pc: { word: "星降る図書室", title: "星降る図書室 2", isbn: "9789999000028", series: "新しく作る" },
  phone: { word: "海辺の時計店", title: "海辺の時計店", isbn: "9789999000073", series: "なし" },
};

test("検索した本を、購入済みと購入場所を選んで登録すると、一覧に「登録済み」が付き、検索し直しても残る", async ({
  page,
}, testInfo) => {
  const book = testInfo.project.name === "phone" ? BOOKS.phone : BOOKS.pc;
  const row = results(page).getByRole("listitem").filter({ hasText: book.title });
  await page.goto("/register");
  await search(page, book.word);

  await results(page).getByRole("button", { name: book.title }).click();
  await expect(page).toHaveURL(`/register?reg=${book.isbn}`);
  await expect(form(page).getByRole("radio", { name: book.series })).toBeChecked();

  // 購入状況などのチップは、ラジオボタンを隠して名前の部分を押す見た目
  await form(page).getByText("購入済み", { exact: true }).click();
  await form(page).getByLabel("購入場所").selectOption({ label: "その他" });
  await form(page).getByRole("button", { name: "登録", exact: true }).click();

  await expect(page.getByText(`「${book.title}」を登録しました`)).toBeVisible();
  await expect(page).toHaveURL("/register");
  await expect(form(page)).toBeHidden();
  await expect(row.getByText("登録済み")).toBeVisible();
  // 登録済みの本は、押して入力欄を開けない
  await expect(results(page).getByRole("button", { name: book.title })).toHaveCount(0);

  // 読み込み直して検索し直しても「登録済み」（サーバーに保存されている）
  await page.reload();
  await search(page, book.word);
  await expect(row.getByText("登録済み")).toBeVisible();

  // URL を直接開いても、二重には登録できない
  await page.goto(`/register?reg=${book.isbn}`);
  await expect(form(page).getByText("この本はすでに登録されています")).toBeVisible();
  await expect(form(page).getByRole("button", { name: "登録", exact: true })).toHaveCount(0);
});

test("取得先が失敗したときは、エラーコードと［もう一度検索］を出す", async ({ page }) => {
  await page.goto("/register");
  await search(page, "エラーを起こす");

  await expect(page.getByRole("main")).toContainText("検索できませんでした");
  await expect(page.getByRole("main")).toContainText("EX-01");
  await expect(page.getByRole("button", { name: "もう一度検索" })).toBeVisible();
});
