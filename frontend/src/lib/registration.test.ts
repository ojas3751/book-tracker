import { describe, expect, test } from "vitest";
import { type Draft, chooseSeries, initialValues, shownValues, toInput } from "./registration";

const draft = (initial: Partial<Draft["initial"]> = {}): Draft => ({
  book: {
    isbn: "9789999000035",
    title: "架空の本 3",
    sub_title: null,
    series_name: null,
    authors: "架空 花子",
    publisher: null,
    book_format: "comic",
    sales_date_raw: "2026-04-03",
    sales_date: "2026-04-03",
  },
  user_book_id: null,
  initial: {
    series_choice: "existing",
    series_id: 1,
    new_series_name: "架空の本",
    volume: 3,
    preferred_format: "comic",
    tracking: true,
    ...initial,
  },
  series: [
    {
      id: 1,
      name: "架空の本",
      preferred_format: "any",
      tracking: false,
      last_purchase: { media_type: "ebook", store_tag_id: 11 },
    },
    { id: 2, name: "別の本", preferred_format: "bunko", tracking: true, last_purchase: null },
  ],
});

const input = (result: ReturnType<typeof toInput>) => {
  if ("problem" in result) throw new Error(result.problem);
  return result.input;
};

describe("登録内容の入力の値", () => {
  test("既存のシリーズは、そのシリーズの設定と、最後に購入した本の媒体・購入場所を出す", () => {
    const shown = shownValues(initialValues(draft()), draft());
    expect(shown).toMatchObject({ tracking: false, format: "any", media: "ebook", store: 11 });
  });

  test("最後に購入した本が無ければ、媒体は紙媒体、購入場所は空", () => {
    const values = chooseSeries(initialValues(draft()), "existing", 2);
    expect(shownValues(values, draft())).toMatchObject({ tracking: true, format: "bunko", media: "paper", store: null });
  });

  test("触っていない設定は送らず、購入予定では購入の項目を送らない", () => {
    expect(input(toInput(initialValues(draft()), draft()))).toEqual({
      isbn: "9789999000035",
      series_id: 1,
      new_series_name: null,
      tracking: null,
      preferred_format: null,
      volume: 3,
      purchase_status: "planned",
      read_status: null,
      media_type: null,
      store_tag_id: null,
      tag_ids: [],
    });
  });

  test("既存のシリーズは、変えた設定だけを送る。元に戻した値は送らない", () => {
    const values = { ...initialValues(draft()), tracking: true, format: "any" as const };
    expect(input(toInput(values, draft()))).toMatchObject({ tracking: true, preferred_format: null });
  });

  test("シリーズを選び直すと、前のシリーズで変えた設定は持ち越さない", () => {
    const edited = { ...initialValues(draft()), tracking: true, format: "comic" as const };
    const values = chooseSeries(edited, "existing", 2);
    expect(input(toInput(values, draft()))).toMatchObject({ series_id: 2, tracking: null, preferred_format: null });
  });

  test("新規のシリーズは、出している値を送る", () => {
    const values = { ...initialValues(draft({ series_choice: "new", series_id: null })), newName: " 架空の本（紙） " };
    expect(input(toInput(values, draft()))).toMatchObject({
      series_id: null,
      new_series_name: "架空の本（紙）",
      tracking: true,
      preferred_format: "comic",
      volume: 3,
    });
  });

  test("シリーズなしは、シリーズと巻数を送らない", () => {
    const values = chooseSeries(initialValues(draft()), "none", null);
    expect(input(toInput(values, draft()))).toMatchObject({
      series_id: null,
      new_series_name: null,
      tracking: null,
      preferred_format: null,
      volume: null,
    });
  });

  test("購入済みは、読書状態、媒体、購入場所を送る", () => {
    const values = { ...initialValues(draft()), purchase: "purchased" as const };
    expect(input(toInput(values, draft()))).toMatchObject({
      read_status: "tsundoku",
      media_type: "ebook",
      store_tag_id: 11,
    });
  });

  test("巻数は全角でも読み、空欄は送らない", () => {
    const values = initialValues(draft());
    expect(input(toInput({ ...values, volume: "１２" }, draft())).volume).toBe(12);
    expect(input(toInput({ ...values, volume: "" }, draft())).volume).toBeNull();
    expect(input(toInput({ ...values, volume: "0" }, draft())).volume).toBe(0);
  });

  test.each([
    ["購入場所を選んでください", { purchase: "purchased" as const, store: null }],
    ["シリーズを選んでください", { seriesId: null }],
    ["シリーズの表示名を入れてください", { seriesChoice: "new" as const, newName: "  " }],
    ["巻数は0〜9999の数字で入れてください", { volume: "3.5" }],
    ["巻数は0〜9999の数字で入れてください", { volume: "-1" }],
    ["巻数は0〜9999の数字で入れてください", { volume: "10000" }],
  ])("足りないときや誤りは、送らずに知らせる：%s", (problem, change) => {
    expect(toInput({ ...initialValues(draft()), ...change }, draft())).toEqual({ problem });
  });
});
