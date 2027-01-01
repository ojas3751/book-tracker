"use client";

import { type FormEvent, type ReactNode, useId, useMemo, useRef, useState } from "react";
import { Button } from "@/components/Button";
import { LoadError } from "@/components/LoadError";
import { Segmented } from "@/components/Segmented";
import { api } from "@/lib/api/client";
import { type AppError, toAppError } from "@/lib/api/errors";
import { request } from "@/lib/api/request";
import { type FoundBook, type LabelOption, filterByLabels, isIsbnShape, labelOptions } from "@/lib/bookSearch";
import { useStarted } from "@/lib/useStarted";
import { type ViewMode, useViewMode } from "@/lib/viewMode";
import { SearchResults } from "./SearchResults";

// 本の登録の検索（要件定義書 3.1、4.4、4.9）。検索語はこの画面の中だけで持ち、画面の URL には付けない（7.6）。
// 手で入力して登録する入口は M7、シリーズページなどの［＋］から開く形は M3 で作る

type Field = "title" | "author" | "isbn";

const FIELDS = [
  { value: "title", label: "タイトル" },
  { value: "author", label: "著者" },
  { value: "isbn", label: "ISBN" },
] as const satisfies readonly { value: Field; label: string }[];

const PLACEHOLDERS: Record<Field, string> = {
  title: "タイトルで検索",
  author: "著者名で検索",
  isbn: "ISBN（10桁または13桁）",
};

/** id は検索の通し番号。あとから始めた検索の結果を、前の検索の応答で上書きしないために使う */
type Query = { id: number; by: Field; q: string };
type Search =
  // 項目を ISBN に切り替えて、ISBN の入力を待っている。結果は出さないが、検索したことは覚えておく
  | (Query & { status: "waiting" })
  | (Query & { status: "loading" })
  | (Query & { status: "ok"; books: FoundBook[]; truncated: boolean })
  | (Query & { status: "error"; error: AppError });

export function RegisterScreen() {
  const started = useStarted();
  const [field, setField] = useState<Field>("title");
  const [word, setWord] = useState("");
  const [search, setSearch] = useState<Search | null>(null);
  const [selected, setSelected] = useState<ReadonlySet<string>>(new Set());
  const [view, setView] = useViewMode("register", "list");
  const lastId = useRef(0);

  function run(by: Field, value: string) {
    const q = value.trim();
    // 検索語を変えたら、選んだレーベル名は消す
    if (q !== search?.q) setSelected(new Set());
    if (!q) {
      lastId.current += 1;
      setSearch(null);
      return;
    }

    const query: Query = { id: ++lastId.current, by, q };
    setSearch({ ...query, status: "loading" });
    const finish = (next: Search) => setSearch((current) => (current?.id === query.id ? next : current));
    request(() => api.GET("/api/book_search", { params: { query: { by, q } } })).then(
      (data) => finish({ ...query, status: "ok", books: data.books, truncated: data.truncated }),
      (thrown: unknown) => finish({ ...query, status: "error", error: toAppError(thrown) }),
    );
  }

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    run(field, word);
  }

  // 検索したあとで項目を変えたら、検索し直す。ただし、ISBN の形でない語のまま ISBN に切り替えたときは、
  // エラーになるだけなので検索せず、前の結果を消して入力を待つ（語は欄に残す）
  function changeField(next: Field) {
    if (next === field) return;
    setField(next);
    if (!search) return;
    if (next === "isbn" && !isIsbnShape(word)) {
      // 番号を進めて、途中の検索の応答を受け付けないようにする
      setSearch({ status: "waiting", id: ++lastId.current, by: next, q: search.q });
      return;
    }
    run(next, word);
  }

  return (
    <div className="flex flex-col gap-3">
      <form role="search" onSubmit={submit} className="flex flex-wrap items-center gap-2">
        <Segmented label="検索する項目" options={FIELDS} value={field} onChange={changeField} />
        <input
          type="search"
          aria-label={PLACEHOLDERS[field]}
          placeholder={PLACEHOLDERS[field]}
          inputMode={field === "isbn" ? "numeric" : undefined}
          maxLength={255}
          autoComplete="off"
          disabled={!started}
          value={word}
          onChange={(e) => setWord(e.target.value)}
          className="h-10 min-w-0 flex-[1_1_100%] rounded-full border border-line bg-surface px-3.5 text-fg pc:flex-[1_1_280px]"
        />
        <Button type="submit" variant="primary" disabled={!started}>
          検索
        </Button>
      </form>
      {/* 取得先の利用条件で求められる表示（要件定義書 4.9 の「クレジット表示」） */}
      <p className="text-xs text-fg-3">国立国会図書館サーチの API を利用しています</p>

      {(!search || search.status === "waiting") && (
        <Message>タイトル・著者・ISBNで探して、登録する本を選びます</Message>
      )}
      {search?.status === "loading" && (
        <Message>
          検索しています…
          <br />
          <span className="text-xs">初めての検索語は10秒ほどかかることがあります</span>
        </Message>
      )}
      {search?.status === "error" && (
        <LoadError
          error={search.error}
          title="検索できませんでした"
          retryLabel="もう一度検索"
          onRetry={() => run(search.by, search.q)}
        />
      )}
      {search?.status === "ok" && (
        <Results
          key={search.id}
          search={search}
          selected={selected}
          onSelect={setSelected}
          view={view}
          onView={setView}
        />
      )}
    </div>
  );
}

function Message({ children }: { children: ReactNode }) {
  return (
    <p role="status" className="px-4 py-12 text-center text-fg-2">
      {children}
    </p>
  );
}

function Results({
  search,
  selected,
  onSelect,
  view,
  onView,
}: {
  search: Extract<Search, { status: "ok" }>;
  selected: ReadonlySet<string>;
  onSelect: (selected: ReadonlySet<string>) => void;
  view: ViewMode;
  onView: (view: ViewMode) => void;
}) {
  const [filterOpen, setFilterOpen] = useState(false);
  const panelId = useId();
  const options = useMemo(() => labelOptions(search.books), [search.books]);
  // 同じ検索語で検索し直したとき、今の結果に無いレーベル名は、選んでいないことにする
  const chosen = useMemo(
    () => new Set(options.map((option) => option.value).filter((value) => selected.has(value))),
    [options, selected],
  );
  const books = useMemo(() => filterByLabels(search.books, chosen), [search.books, chosen]);
  const total = search.books.length;

  return (
    <>
      {search.truncated && (
        <p className="rounded-card border border-line bg-surface px-3.5 py-2.5 text-[13px] text-warn">
          件数が多いため、一部だけを表示しています。検索語に巻数を足すか、ISBN で検索すると見つかります
        </p>
      )}
      {total === 0 ? (
        <Message>「{search.q}」に一致する本は見つかりませんでした</Message>
      ) : (
        <>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <p role="status" className="text-[13px] text-fg-2">
              {chosen.size === 0 ? `${total}件見つかりました` : `${total}件中${books.length}件を表示しています`}
            </p>
            <div className="ml-auto flex items-center gap-1.5">
              <Button size="sm" aria-expanded={filterOpen} aria-controls={panelId} onClick={() => setFilterOpen((v) => !v)}>
                レーベル{chosen.size > 0 && `（${chosen.size}）`}
                <span aria-hidden="true">{filterOpen ? "▲" : "▼"}</span>
              </Button>
              <Segmented label="表示の切り替え" options={VIEWS} value={view} onChange={onView} />
            </div>
          </div>
          <div id={panelId} hidden={!filterOpen}>
            {filterOpen && <LabelFilter options={options} selected={chosen} onSelect={onSelect} />}
          </div>
          {/* 表示の切り替えと絞り込みでは、出す件数を最初から数え直す */}
          <SearchResults key={`${view}:${[...chosen].join("\n")}`} books={books} view={view} />
        </>
      )}
    </>
  );
}

/** レーベル名の絞り込み。複数選べる。何も選んでいなければ、すべて表示する */
function LabelFilter({
  options,
  selected,
  onSelect,
}: {
  options: readonly LabelOption[];
  selected: ReadonlySet<string>;
  onSelect: (selected: ReadonlySet<string>) => void;
}) {
  function toggle(value: string) {
    const next = new Set(selected);
    if (!next.delete(value)) next.add(value);
    onSelect(next);
  }

  return (
    <fieldset className="rounded-card border border-line bg-surface px-3.5 py-2.5">
      <legend className="sr-only">レーベル名で絞り込む</legend>
      <div className="flex max-h-[40vh] flex-col overflow-y-auto">
        {options.map((option) => (
          <label key={option.value} className="flex cursor-pointer items-center gap-2 py-1.5 text-sm">
            <input
              type="checkbox"
              checked={selected.has(option.value)}
              onChange={() => toggle(option.value)}
              className="size-[18px] flex-none accent-accent"
            />
            <span className="break-words">{option.name}</span>
            <span className="text-xs text-fg-3">（{option.count}）</span>
          </label>
        ))}
      </div>
      {selected.size > 0 && (
        <Button variant="ghost" size="sm" className="mt-1" onClick={() => onSelect(new Set())}>
          選択を解除
        </Button>
      )}
    </fieldset>
  );
}

const VIEWS = [
  { value: "grid", name: "グリッド", label: <GridIcon /> },
  { value: "list", name: "リスト", label: <ListIcon /> },
] as const;

const ICON_PROPS = {
  viewBox: "0 0 24 24",
  width: 18,
  height: 18,
  fill: "none",
  stroke: "currentColor",
  strokeWidth: 2,
  strokeLinecap: "round",
  "aria-hidden": true,
} as const;

function GridIcon() {
  return (
    <svg {...ICON_PROPS}>
      <rect x="4" y="4" width="6.5" height="6.5" rx="1" />
      <rect x="13.5" y="4" width="6.5" height="6.5" rx="1" />
      <rect x="4" y="13.5" width="6.5" height="6.5" rx="1" />
      <rect x="13.5" y="13.5" width="6.5" height="6.5" rx="1" />
    </svg>
  );
}

function ListIcon() {
  return (
    <svg {...ICON_PROPS}>
      <path d="M9 6h11M9 12h11M9 18h11M4.5 6h.01M4.5 12h.01M4.5 18h.01" />
    </svg>
  );
}
