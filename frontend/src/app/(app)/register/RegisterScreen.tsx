"use client";

import { type FormEvent, type ReactNode, useEffect, useId, useMemo, useRef, useState } from "react";
import { Button } from "@/components/Button";
import { LayerPanels } from "@/components/LayerPanels";
import { LoadError } from "@/components/LoadError";
import { Segmented } from "@/components/Segmented";
import { useToast } from "@/components/Toast";
import { api } from "@/lib/api/client";
import { type AppError, toAppError } from "@/lib/api/errors";
import { request } from "@/lib/api/request";
import { type FoundBook, type LabelOption, filterByLabels, isIsbnShape, labelOptions } from "@/lib/bookSearch";
import { useLayers } from "@/lib/useLayers";
import { useStarted } from "@/lib/useStarted";
import { type ViewMode, useViewMode } from "@/lib/viewMode";
import { type Registered, RegistrationForm } from "./RegistrationForm";
import { SearchResults } from "./SearchResults";

// 本の登録の検索（要件定義書 3.1、4.4、4.9）。検索語はこの画面の中だけで持ち、画面の URL には付けない（7.6）。
// 検索の欄と、件数・レーベル・表示の切り替えは、スクロールしても画面の上に残す。
// 本を押すと、登録内容の入力を検索結果に重ねて開く（4.7。/register?reg=ISBN）。
// 手で入力して登録する入口は M7、シリーズページなどの［＋］から開く形は M3 で作る

/** 本の登録で重ねて開くもの */
const REGISTER_LAYERS = ["reg"] as const;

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

const NO_BOOKS: FoundBook[] = [];

export function RegisterScreen() {
  const started = useStarted();
  const [field, setField] = useState<Field>("title");
  const [word, setWord] = useState("");
  const [search, setSearch] = useState<Search | null>(null);
  const [selected, setSelected] = useState<ReadonlySet<string>>(new Set());
  const [view, setView] = useViewMode("register", "list");
  const lastId = useRef(0);

  const layers = useLayers(REGISTER_LAYERS);
  const openIsbn = layers.stack[0]?.id;
  // 閉じてから同じ本を開き直したときに、前の入力が残らないように、開いた回数を入力欄の key に入れる。
  // 回数は、本を押したときではなく、開いている本が変わったときに数える。URL の反映は押したあとになるので、
  // 押したときに数えると、前の本の入力欄が作り直されて、下調べの API を呼び直す
  const [opening, setOpening] = useState({ isbn: openIsbn, count: 0 });
  if (opening.isbn !== openIsbn) {
    setOpening({ isbn: openIsbn, count: openIsbn ? opening.count + 1 : opening.count });
  }
  const showToast = useToast();
  // 登録の応答は、別の本に差し替えたあとで返ることがある。閉じてよいかは、返ったときに開いているもので決める
  const latestLayers = useRef(layers);
  useEffect(() => {
    latestLayers.current = layers;
  });

  function openRegistration(isbn: string) {
    layers.openFromList({ kind: "reg", id: isbn });
  }

  function registered({ isbn, title, userBookId }: Registered) {
    // 検索し直さずに、一覧の本に「登録済み」を付ける
    setSearch((current) =>
      current?.status === "ok"
        ? {
            ...current,
            books: current.books.map((book) => (book.isbn === isbn ? { ...book, user_book_id: userBookId } : book)),
          }
        : current,
    );
    showToast(`「${title}」を登録しました`);
    if (latestLayers.current.stack[0]?.id === isbn) latestLayers.current.closeTop();
  }

  const found = search?.status === "ok" ? search : null;
  const allBooks = found?.books ?? NO_BOOKS;
  const options = useMemo(() => labelOptions(allBooks), [allBooks]);
  // 同じ検索語で検索し直したとき、今の結果に無いレーベル名は、選んでいないことにする
  const chosen = useMemo(
    () => new Set(options.map((option) => option.value).filter((value) => selected.has(value))),
    [options, selected],
  );
  const books = useMemo(() => filterByLabels(allBooks, chosen), [allBooks, chosen]);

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

  // 絞り込みや表示を変えると中身が大きく変わるので、先頭から見直せるように一番上に戻す
  function changeSelected(next: ReadonlySet<string>) {
    window.scrollTo({ top: 0 });
    setSelected(next);
  }

  function changeView(next: ViewMode) {
    window.scrollTo({ top: 0 });
    setView(next);
  }

  return (
    <div className="flex flex-col gap-3">
      {/* 上のバーのすぐ下に残す部分。main の余白の分だけ外に広げて、後ろの一覧が透けないようにする */}
      <div className="sticky top-topbar z-10 -mx-4 -mt-3 flex flex-col gap-2 bg-page px-4 py-2 pc:-mx-6 pc:-mt-4 pc:px-6">
        <form role="search" onSubmit={submit} className="flex flex-wrap items-center gap-2">
          <Segmented label="検索する項目" options={FIELDS} value={field} onChange={changeField} />
          {/* スマホでは項目の切り替えの下の行に、欄と［検索］を横に並べる */}
          <div className="flex min-w-0 flex-[1_1_100%] gap-2 pc:flex-[1_1_280px]">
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
              className="h-10 min-w-0 flex-1 rounded-full border border-line bg-surface px-3.5 text-fg"
            />
            <Button type="submit" variant="primary" disabled={!started}>
              検索
            </Button>
          </div>
        </form>
        {found && allBooks.length > 0 && (
          // key を検索ごとに変えて、別の検索をしたらレーベルの一覧を閉じる
          <Toolbar
            key={found.id}
            count={
              chosen.size === 0 ? `${allBooks.length}件見つかりました` : `${allBooks.length}件中${books.length}件を表示`
            }
            options={options}
            selected={chosen}
            onSelect={changeSelected}
            view={view}
            onView={changeView}
          />
        )}
      </div>
      {/* 取得先の利用条件で求められる表示（要件定義書 4.9 の「クレジット表示」） */}
      <p className="text-xs text-fg-3">国立国会図書館サーチの API を利用しています</p>

      {(!search || search.status === "waiting") && <Message>タイトル・著者・ISBNで探して、登録する本を選びます</Message>}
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
      {found?.truncated && (
        <p className="rounded-card border border-line bg-surface px-3.5 py-2.5 text-[13px] text-warn">
          件数が多いため、一部だけを表示しています。検索語に巻数を足すか、ISBN で検索すると見つかります
        </p>
      )}
      {found && allBooks.length === 0 && <Message>「{found.q}」に一致する本は見つかりませんでした</Message>}
      {found && allBooks.length > 0 && (
        // 検索、表示の切り替え、絞り込みが変わったら、出す件数を最初から数え直す
        <SearchResults
          key={`${found.id}:${view}:${[...chosen].join("\n")}`}
          books={books}
          view={view}
          openIsbn={openIsbn}
          onOpen={openRegistration}
        />
      )}
      <LayerPanels
        layers={layers}
        render={(layer) => ({
          title: "登録内容の入力",
          body: (
            <RegistrationForm
              key={`${layer.id}:${opening.count}`}
              isbn={layer.id}
              onRegistered={registered}
              onCancel={layers.closeTop}
            />
          ),
        })}
      />
    </div>
  );
}

function Message({ children }: { children: ReactNode }) {
  return (
    <p role="status" className="px-4 py-12 text-center text-fg-2 wrap-anywhere">
      {children}
    </p>
  );
}

/** 件数、レーベル名の絞り込み、表示の切り替え。レーベル名の一覧は、この行のすぐ下に重ねて出す */
function Toolbar({
  count,
  options,
  selected,
  onSelect,
  view,
  onView,
}: {
  count: string;
  options: readonly LabelOption[];
  selected: ReadonlySet<string>;
  onSelect: (selected: ReadonlySet<string>) => void;
  view: ViewMode;
  onView: (view: ViewMode) => void;
}) {
  const [filterOpen, setFilterOpen] = useState(false);
  const panelId = useId();
  const button = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (!filterOpen) return;
    const onKey = (event: KeyboardEvent) => {
      if (event.key !== "Escape" || event.defaultPrevented) return;
      event.preventDefault();
      setFilterOpen(false);
      button.current?.querySelector("button")?.focus();
    };
    document.addEventListener("keydown", onKey);
    return () => document.removeEventListener("keydown", onKey);
  }, [filterOpen]);

  return (
    <div className="relative flex flex-wrap items-center justify-between gap-2">
      <p role="status" className="text-[13px] text-fg-2">
        {count}
      </p>
      <div className="ml-auto flex items-center gap-1.5">
        {/* 一覧を開いている間も押せるように、後ろの幕より手前に置く */}
        <div ref={button} className={filterOpen ? "relative z-20" : undefined}>
          <Button size="sm" aria-expanded={filterOpen} aria-controls={panelId} onClick={() => setFilterOpen((v) => !v)}>
            レーベル{selected.size > 0 && `（${selected.size}）`}
            <span aria-hidden="true">{filterOpen ? "▲" : "▼"}</span>
          </Button>
        </div>
        <Segmented label="表示の切り替え" options={VIEWS} value={view} onChange={onView} />
      </div>
      {filterOpen && (
        <>
          {/* 一覧の外を押したら閉じる。開いている間は後ろをスクロールさせない（globals.css の data-filter-open） */}
          <div data-testid="filter-backdrop" aria-hidden="true" className="fixed inset-0 z-10" onClick={() => setFilterOpen(false)} />
          <div
            id={panelId}
            data-filter-open
            className="absolute inset-x-0 top-full z-20 mt-1 pc:left-auto pc:w-[360px]"
          >
            <LabelFilter options={options} selected={selected} onSelect={onSelect} />
          </div>
        </>
      )}
    </div>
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
    <fieldset className="rounded-card border border-line bg-surface px-3.5 py-2.5 shadow-overlay">
      <legend className="sr-only">レーベル名で絞り込む</legend>
      <div className="flex max-h-[45dvh] flex-col overflow-y-auto overscroll-contain">
        {options.map((option) => (
          <label key={option.value} className="flex cursor-pointer items-center gap-2 py-1.5 text-sm">
            <input
              type="checkbox"
              checked={selected.has(option.value)}
              onChange={() => toggle(option.value)}
              className="size-[18px] flex-none accent-accent"
            />
            <span className="min-w-0 wrap-anywhere">{option.name}</span>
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
