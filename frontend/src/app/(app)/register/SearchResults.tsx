"use client";

import type { ReactNode } from "react";
import { Cover } from "@/components/Cover";
import { type FoundBook, bookMeta, volumeToAdd } from "@/lib/bookSearch";
import { useIncremental } from "@/lib/useIncremental";
import type { ViewMode } from "@/lib/viewMode";

// 本の登録の検索結果（要件定義書 4.4、4.6）。見た目はモック（mock/style.css の .rrow、.tile）と同じ。
// 登録していない本を押すと、登録内容の入力を開く（3.1）。登録済みの本のブックページを開くのは M3 で作る

const LIST = "overflow-hidden rounded-card border border-line bg-surface [&>li+li]:border-t [&>li+li]:border-line";
const GRID = "grid grid-cols-3 gap-x-2.5 gap-y-4 pc:grid-cols-[repeat(auto-fill,minmax(140px,1fr))] pc:gap-x-4 pc:gap-y-[22px]";

type Props = {
  books: readonly FoundBook[];
  view: ViewMode;
  /** 登録内容の入力を開いている本の ISBN */
  openIsbn: string | undefined;
  onOpen: (isbn: string) => void;
};

export function SearchResults({ books, view, openIsbn, onOpen }: Props) {
  const { shown, listRef, sentinelRef } = useIncremental(books.length);
  const Item = view === "grid" ? Tile : Row;

  return (
    <>
      <ul ref={listRef} aria-label="検索結果" className={view === "grid" ? GRID : LIST}>
        {books.slice(0, shown).map((book) => (
          <Item key={book.isbn} book={book} open={book.isbn === openIsbn} onOpen={onOpen} />
        ))}
      </ul>
      <div ref={sentinelRef} />
    </>
  );
}

type ItemProps = { book: FoundBook; open: boolean; onOpen: (isbn: string) => void };

/** 登録していない本は押せるようにする */
function Pressable({
  book,
  open,
  onOpen,
  className,
  pressable,
  children,
}: ItemProps & { className: string; pressable: string; children: ReactNode }) {
  if (book.user_book_id !== null) return <div className={className}>{children}</div>;

  return (
    <button
      type="button"
      aria-current={open ? "true" : undefined}
      onClick={() => onOpen(book.isbn)}
      className={`w-full cursor-pointer text-left ${className} ${pressable}`}
    >
      {children}
    </button>
  );
}

function Row(props: ItemProps) {
  const { book } = props;
  const volume = volumeToAdd(book);

  return (
    // 区切りの無い長い文字（欧文の題名や著者名）でも、画面の幅を押し広げないように、どこでも折り返す
    <li className="wrap-anywhere">
      <Pressable
        {...props}
        className="flex flex-col gap-0.5 px-3.5 py-2.5"
        // 一覧の枠で切れないように、キーボードの枠は内側に出す
        pressable="-outline-offset-2 hover:bg-surface-2 aria-[current=true]:bg-accent-weak"
      >
        <span className="text-sm font-semibold">
          {book.title}
          {volume !== null && <span className="ml-2">{volume}巻</span>}
          {book.user_book_id !== null && (
            <span className="ml-2 rounded bg-accent-weak px-1.5 py-px text-[11px] text-accent">登録済み</span>
          )}
        </span>
        <span className="text-xs text-fg-2">{bookMeta(book)}</span>
      </Pressable>
    </li>
  );
}

function Tile(props: ItemProps) {
  const { book } = props;
  const volume = volumeToAdd(book);

  return (
    <li className="min-w-0 wrap-anywhere">
      <Pressable {...props} className="flex flex-col gap-1.5 rounded-lg" pressable="aria-[current=true]:bg-accent-weak">
        <span className="relative block">
          <Cover title={book.title} volume={book.volume} url={book.cover_url} />
          {book.user_book_id !== null && (
            <span className="absolute top-1.5 right-1.5 rounded-full bg-cover-badge px-[7px] py-px text-[11px] font-semibold text-on-cover">
              登録済み
            </span>
          )}
        </span>
        {/* 長いタイトルは2行で切るので、巻数は別に出して切れないようにする */}
        <span className="line-clamp-2 text-xs leading-[1.35] font-semibold">{book.title}</span>
        {volume !== null && <span className="text-xs font-bold">{volume}巻</span>}
        <span className="text-xs leading-[1.35] text-fg-2">{bookMeta(book)}</span>
      </Pressable>
    </li>
  );
}
