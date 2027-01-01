import { describe, expect, test } from "vitest";
import {
  type FoundBook,
  NO_LABEL,
  bookMeta,
  filterByLabels,
  isIsbnShape,
  labelOptions,
  salesDateText,
  volumeToAdd,
} from "./bookSearch";

const book = (series_name: string | null): FoundBook => ({
  isbn: "9789999000011",
  title: "架空の本",
  sub_title: null,
  series_name,
  authors: "架空 花子",
  publisher: null,
  book_format: null,
  sales_date_raw: null,
  sales_date: null,
  volume: null,
  cover_url: null,
  user_book_id: null,
});

describe("タイトルに添える巻数", () => {
  test.each([
    ["青の祓魔師", 35, 35],
    ["青の祓魔師 35", 35, null],
    ["青の祓魔師(035)", 35, null],
    ["ハリー・ポッターと炎のゴブレット 4-1", 4, null],
    ["青の祓魔師 35", null, null],
    // 題名の数字が巻数と違えば、巻数を添える
    ["3月のライオン", 17, 17],
  ])("%s（巻数 %s）には %s を添える", (title, volume, expected) => {
    expect(volumeToAdd({ title, volume })).toBe(expected);
  });
});

describe("著者・判型・発売日", () => {
  test("年月日がそろった発売日は / でつなぎ、ほかの形はそのまま出す", () => {
    expect(salesDateText("2026-04-03")).toBe("2026/04/03");
    expect(salesDateText("1997.12")).toBe("1997.12");
    expect(salesDateText(null)).toBeNull();
  });

  test("分からないものは出さない", () => {
    expect(bookMeta({ authors: "架空 花子", book_format: "bunko", sales_date_raw: "2026-04-03" })).toBe(
      "架空 花子・文庫・2026/04/03",
    );
    expect(bookMeta({ authors: null, book_format: null, sales_date_raw: "c1999" })).toBe("c1999");
  });
});

describe("ISBN の形", () => {
  test.each([
    ["9784999900011", true],
    ["978-4-9999-0001-1", true],
    ["４９９９９０００１X", true],
    ["499990001x", true],
    ["青の祓魔師", false],
    ["978499990001", false],
    ["", false],
  ])("%s は %s", (value, expected) => {
    expect(isIsbnShape(value)).toBe(expected);
  });
});

describe("レーベル名の絞り込み", () => {
  const books = [book(null), book("架空文庫"), book("架空コミックス"), book("架空コミックス"), book(null), book(null)];

  test("選択肢は冊数の多い順で、「レーベルなし」は最後", () => {
    expect(labelOptions(books)).toEqual([
      { value: "架空コミックス", name: "架空コミックス", count: 2 },
      { value: "架空文庫", name: "架空文庫", count: 1 },
      { value: NO_LABEL, name: "レーベルなし", count: 3 },
    ]);
  });

  test("何も選んでいなければすべて、選べばその本だけ（複数選べる）", () => {
    expect(filterByLabels(books, new Set())).toHaveLength(6);
    expect(filterByLabels(books, new Set(["架空文庫", NO_LABEL]))).toHaveLength(4);
  });
});
