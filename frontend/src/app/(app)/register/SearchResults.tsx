"use client";

import { Cover } from "@/components/Cover";
import { type FoundBook, bookMeta, volumeToAdd } from "@/lib/bookSearch";
import { useIncremental } from "@/lib/useIncremental";
import type { ViewMode } from "@/lib/viewMode";

// 本の登録の検索結果（要件定義書 4.4、4.6）。見た目はモック（mock/style.css の .rrow、.tile）と同じ。
// 本を押して登録内容の入力を開くのは M2-6、登録済みの本のブックページを開くのは M3 で作る

const LIST = "overflow-hidden rounded-card border border-line bg-surface [&>li+li]:border-t [&>li+li]:border-line";
const GRID = "grid grid-cols-3 gap-x-2.5 gap-y-4 pc:grid-cols-[repeat(auto-fill,minmax(140px,1fr))] pc:gap-x-4 pc:gap-y-[22px]";

export function SearchResults({ books, view }: { books: readonly FoundBook[]; view: ViewMode }) {
  const { shown, listRef, sentinelRef } = useIncremental(books.length);

  return (
    <>
      <ul ref={listRef} aria-label="検索結果" className={view === "grid" ? GRID : LIST}>
        {books.slice(0, shown).map((book) =>
          view === "grid" ? <Tile key={book.isbn} book={book} /> : <Row key={book.isbn} book={book} />,
        )}
      </ul>
      <div ref={sentinelRef} />
    </>
  );
}

function Row({ book }: { book: FoundBook }) {
  const volume = volumeToAdd(book);

  return (
    // 区切りの無い長い文字（欧文の題名や著者名）でも、画面の幅を押し広げないように、どこでも折り返す
    <li className="flex flex-col gap-0.5 px-3.5 py-2.5 wrap-anywhere">
      <span className="text-sm font-semibold">
        {book.title}
        {volume !== null && <span className="ml-2">{volume}巻</span>}
        {book.user_book_id !== null && (
          <span className="ml-2 rounded bg-accent-weak px-1.5 py-px text-[11px] text-accent">登録済み</span>
        )}
      </span>
      <span className="text-xs text-fg-2">{bookMeta(book)}</span>
    </li>
  );
}

function Tile({ book }: { book: FoundBook }) {
  const volume = volumeToAdd(book);

  return (
    <li className="flex min-w-0 flex-col gap-1.5 wrap-anywhere">
      <div className="relative">
        <Cover title={book.title} volume={book.volume} url={book.cover_url} />
        {book.user_book_id !== null && (
          <span className="absolute top-1.5 right-1.5 rounded-full bg-cover-badge px-[7px] py-px text-[11px] font-semibold text-on-cover">
            登録済み
          </span>
        )}
      </div>
      {/* 長いタイトルは2行で切るので、巻数は別に出して切れないようにする */}
      <span className="line-clamp-2 text-xs leading-[1.35] font-semibold">{book.title}</span>
      {volume !== null && <span className="text-xs font-bold">{volume}巻</span>}
      <span className="text-xs leading-[1.35] text-fg-2">{bookMeta(book)}</span>
    </li>
  );
}
