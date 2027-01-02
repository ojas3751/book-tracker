import type { components } from "./api/schema";

// 本の登録の検索結果の表示と、レーベル名の絞り込み（要件定義書 3.1、4.4）

export type FoundBook = components["schemas"]["FoundBook"];

export const FORMAT_LABELS = { tankobon: "単行本", bunko: "文庫", shinsho: "新書", comic: "コミック" } as const;

/**
 * タイトルの後ろに添える巻数。タイトルに同じ数字があるときは添えない（「35 35巻」と重ならないように）。
 * 図書館の記録はタイトルに巻数が無く、発売予定の本の記録はタイトルに巻数がある（要件定義書 2.2）
 */
export function volumeToAdd({ title, volume }: Pick<FoundBook, "title" | "volume">): number | null {
  if (volume === null) return null;
  const inTitle = (title.match(/\d+/g) ?? []).some((digits) => Number(digits) === volume);
  return inTitle ? null : volume;
}

/** 発売日。年月日がそろった形は 2026/04/03 にし、ほかの形（1997.12、c1999 など）は取得先の文字のまま出す */
export function salesDateText(raw: string | null): string | null {
  if (raw === null) return null;
  const match = raw.match(/^(\d{4})-(\d{2})-(\d{2})$/);
  return match ? `${match[1]}/${match[2]}/${match[3]}` : raw;
}

/** 著者・判型・発売日。分からないものは出さない */
export function bookMeta(book: Pick<FoundBook, "authors" | "book_format" | "sales_date_raw">): string {
  return [book.authors, book.book_format && FORMAT_LABELS[book.book_format], salesDateText(book.sales_date_raw)]
    .filter(Boolean)
    .join("・");
}

/**
 * ISBN の形（10桁か13桁）か。全角、ハイフン、空白の扱いは、Rails の Isbn.parse（app/models/isbn.rb）と同じにする
 */
export function isIsbnShape(value: string): boolean {
  const digits = value.normalize("NFKC").replace(/[\s\-‐−]/g, "").toUpperCase();
  return /^(\d{13}|\d{9}[\dX])$/.test(digits);
}

/** レーベル名の無い本をまとめる選択肢の値（レーベル名は空文字にならないので、重ならない） */
export const NO_LABEL = "";

export type LabelOption = { value: string; name: string; count: number };

/** 検索結果に含まれるレーベル名の選択肢。冊数の多い順に並べ、「レーベルなし」は最後にする */
export function labelOptions(books: readonly FoundBook[]): LabelOption[] {
  const counts = new Map<string, number>();
  for (const book of books) {
    const value = book.series_name ?? NO_LABEL;
    counts.set(value, (counts.get(value) ?? 0) + 1);
  }

  return [...counts]
    .map(([value, count]) => ({ value, name: value === NO_LABEL ? "レーベルなし" : value, count }))
    .sort(
      (a, b) =>
        Number(a.value === NO_LABEL) - Number(b.value === NO_LABEL) ||
        b.count - a.count ||
        a.name.localeCompare(b.name, "ja"),
    );
}

/** 選んだレーベル名の本だけにする。何も選んでいなければ、すべて */
export function filterByLabels(books: readonly FoundBook[], selected: ReadonlySet<string>): readonly FoundBook[] {
  if (selected.size === 0) return books;
  return books.filter((book) => selected.has(book.series_name ?? NO_LABEL));
}
