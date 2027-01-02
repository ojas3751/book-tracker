import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import { act, cleanup, fireEvent, render, screen, within } from "@testing-library/react";
import { startTransition, useState } from "react";
import { renderToString } from "react-dom/server";
import { ErrorDialogProvider } from "@/components/ErrorDialog";
import { ToastProvider } from "@/components/Toast";
import type { FoundBook } from "@/lib/bookSearch";
import type { Layer } from "@/lib/layers";
import type { Draft } from "@/lib/registration";
import { RegisterScreen } from "./RegisterScreen";

// API を差し替え、Rails の応答ごとの動きを確かめる
const { getMock, postMock } = vi.hoisted(() => ({ getMock: vi.fn(), postMock: vi.fn() }));
vi.mock("@/lib/api/client", () => ({ api: { GET: getMock, POST: postMock } }));

// URL と戻る操作の扱いは useLayers のもの（E2E で確かめる）。ここでは開け閉めだけを持つものに差し替える。
// 本物は、URL の変化を Next.js が startTransition で反映する（ほかの state の変化より後になる）ので、同じにする
vi.mock("@/lib/useLayers", () => ({
  useLayers: () => {
    const [stack, setStack] = useState<Layer[]>([]);
    return {
      stack,
      openFromList: (layer: Layer) => startTransition(() => setStack([layer])),
      openOnTop: () => {},
      closeTop: () => startTransition(() => setStack([])),
    };
  },
}));
// jsdom には画面の幅の条件（matchMedia）が無い
vi.mock("@/lib/useIsPhone", () => ({ useIsPhone: () => false }));

// jsdom には IntersectionObserver が無い。テストから「一覧の終わりが近づいた」を起こせるようにする
let reachEnd: () => void = () => {};
class FakeObserver {
  constructor(callback: (entries: { isIntersecting: boolean }[]) => void) {
    reachEnd = () => callback([{ isIntersecting: true }]);
  }
  observe() {}
  disconnect() {}
}

const book = (n: number, attrs: Partial<FoundBook> = {}): FoundBook => ({
  isbn: `978999900${String(n).padStart(4, "0")}`,
  title: `架空の本 ${n}`,
  sub_title: null,
  series_name: "架空コミックス",
  authors: "架空 花子",
  publisher: "架空出版",
  book_format: null,
  sales_date_raw: "2026-04-03",
  sales_date: "2026-04-03",
  volume: null,
  cover_url: null,
  user_book_id: null,
  ...attrs,
});

const found = (books: FoundBook[], truncated = false) => ({
  data: { books, truncated },
  response: new Response(null, { status: 200 }),
});
const failed = {
  error: { error: { code: "EX-01", receipt: "3f9a1c2b", message: "本の情報を取得できませんでした" } },
  response: new Response(null, { status: 502 }),
};

const scrollTo = vi.fn();

beforeEach(() => {
  vi.stubGlobal("IntersectionObserver", FakeObserver);
  // jsdom はスクロールできないので、呼ばれたことだけを確かめる
  vi.stubGlobal("scrollTo", scrollTo);
  localStorage.clear();
});

afterEach(() => {
  cleanup();
  vi.resetAllMocks();
  vi.unstubAllGlobals();
});

function search(word: string) {
  fireEvent.change(screen.getByRole("searchbox"), { target: { value: word } });
  fireEvent.click(screen.getByRole("button", { name: "検索" }));
}

const results = () => within(screen.getByRole("list", { name: "検索結果" })).getAllByRole("listitem");

describe("本の登録の検索", () => {
  test("動き出す前の HTML では、検索語の欄も［検索］も操作できない", () => {
    const container = document.createElement("div");
    container.innerHTML = renderToString(<RegisterScreen />);
    expect(container.querySelector("input[type=search]")).toHaveProperty("disabled", true);
    expect(container.querySelector("button[type=submit]")).toHaveProperty("disabled", true);
  });

  test("検索すると、検索中と出してから、結果をリストで出す", async () => {
    getMock.mockResolvedValue(found([book(1, { user_book_id: 7 }), book(2, { title: "架空の本", volume: 2 })]));
    render(<RegisterScreen />);

    search(" 架空の本 ");
    expect(screen.getByRole("status").textContent).toContain("検索しています");

    await screen.findByText("2件見つかりました");
    expect(getMock).toHaveBeenCalledWith("/api/book_search", { params: { query: { by: "title", q: "架空の本" } } });
    expect(results()[0].textContent).toBe("架空の本 1登録済み架空 花子・2026/04/03");
    // タイトルに巻数が無い本には、巻数を添える
    expect(results()[1].textContent).toBe("架空の本2巻架空 花子・2026/04/03");
    expect(screen.getByRole("button", { name: "リスト" }).getAttribute("aria-pressed")).toBe("true");
  });

  test("グリッドに切り替えると、次に開いたときもグリッドになる", async () => {
    getMock.mockResolvedValue(found([book(1)]));
    render(<RegisterScreen />);
    search("架空");
    await screen.findByText("1件見つかりました");

    fireEvent.click(screen.getByRole("button", { name: "グリッド" }));
    cleanup();
    render(<RegisterScreen />);
    search("架空");
    await screen.findByText("1件見つかりました");
    expect(screen.getByRole("button", { name: "グリッド" }).getAttribute("aria-pressed")).toBe("true");
  });

  test("レーベル名で絞り込める。検索し直さず、検索語を変えたら選んだ内容は消える", async () => {
    getMock.mockResolvedValue(found([book(1), book(2, { series_name: "架空文庫" }), book(3, { series_name: null })]));
    render(<RegisterScreen />);
    search("架空");
    await screen.findByText("3件見つかりました");

    fireEvent.click(screen.getByRole("button", { name: "レーベル" }));
    fireEvent.click(screen.getByRole("checkbox", { name: /架空文庫/ }));
    fireEvent.click(screen.getByRole("checkbox", { name: /レーベルなし/ }));
    expect(screen.getByText("3件中2件を表示")).toBeDefined();
    expect(scrollTo).toHaveBeenCalledTimes(2);
    expect(scrollTo).toHaveBeenLastCalledWith({ top: 0 });
    expect(results()).toHaveLength(2);
    expect(screen.getByRole("button", { name: "レーベル（2）" })).toBeDefined();
    expect(getMock).toHaveBeenCalledTimes(1);

    search("架空の本");
    await screen.findByText("3件見つかりました");
    expect(screen.getByRole("button", { name: "レーベル" })).toBeDefined();
  });

  test("レーベル名の一覧は、ボタン、外側、Esc キーで閉じる", async () => {
    getMock.mockResolvedValue(found([book(1)]));
    render(<RegisterScreen />);
    search("架空");
    await screen.findByText("1件見つかりました");
    const button = screen.getByRole("button", { name: "レーベル" });
    const open = () => screen.queryByRole("checkbox") !== null;

    fireEvent.click(button);
    expect(open()).toBe(true);
    fireEvent.click(button);
    expect(open()).toBe(false);

    fireEvent.click(button);
    fireEvent.click(screen.getByTestId("filter-backdrop"));
    expect(open()).toBe(false);

    fireEvent.click(button);
    fireEvent.keyDown(document, { key: "Escape" });
    expect(open()).toBe(false);
    expect(document.activeElement).toBe(button);
  });

  test("検索したあとで項目を変えると、同じ検索語で検索し直す", async () => {
    getMock.mockResolvedValue(found([book(1)]));
    render(<RegisterScreen />);

    fireEvent.click(screen.getByRole("button", { name: "著者" }));
    expect(getMock).not.toHaveBeenCalled();

    search("架空");
    await screen.findByText("1件見つかりました");
    fireEvent.click(screen.getByRole("button", { name: "タイトル" }));
    await screen.findByText("1件見つかりました");
    expect(getMock).toHaveBeenLastCalledWith("/api/book_search", { params: { query: { by: "title", q: "架空" } } });
    expect(getMock).toHaveBeenCalledTimes(2);
  });

  test("ISBN の形でない語のまま ISBN に切り替えると、検索せずに結果を消し、戻すと検索し直す", async () => {
    getMock.mockResolvedValue(found([book(1)]));
    render(<RegisterScreen />);
    search("架空");
    await screen.findByText("1件見つかりました");

    fireEvent.click(screen.getByRole("button", { name: "ISBN" }));
    expect(screen.queryByRole("list", { name: "検索結果" })).toBeNull();
    expect(screen.getByRole("searchbox")).toHaveProperty("value", "架空");
    expect(getMock).toHaveBeenCalledTimes(1);

    fireEvent.click(screen.getByRole("button", { name: "タイトル" }));
    await screen.findByText("1件見つかりました");
    expect(getMock).toHaveBeenCalledTimes(2);
  });

  test("ISBN の形の語なら、ISBN に切り替えると検索し直す", async () => {
    getMock.mockResolvedValue(found([book(1)]));
    render(<RegisterScreen />);
    search("978-4-9999-0001-1");
    await screen.findByText("1件見つかりました");

    fireEvent.click(screen.getByRole("button", { name: "ISBN" }));
    await screen.findByText("1件見つかりました");
    expect(getMock).toHaveBeenLastCalledWith("/api/book_search", {
      params: { query: { by: "isbn", q: "978-4-9999-0001-1" } },
    });
  });

  test("あとから始めた検索の結果を、前の検索の応答で上書きしない", async () => {
    let answerFirst: (value: unknown) => void = () => {};
    getMock.mockReturnValueOnce(new Promise((resolve) => (answerFirst = resolve)));
    getMock.mockResolvedValueOnce(found([book(2)]));
    render(<RegisterScreen />);

    search("前の検索");
    search("あとの検索");
    await screen.findByText("架空の本 2");
    await act(async () => answerFirst(found([book(1)])));

    expect(screen.queryByText("架空の本 1")).toBeNull();
    expect(screen.getByText("架空の本 2")).toBeDefined();
  });

  test("失敗したら、エラーコードと［もう一度検索］を出す", async () => {
    getMock.mockResolvedValueOnce(failed).mockResolvedValueOnce(found([book(1)]));
    render(<RegisterScreen />);
    search("架空");

    const alert = await screen.findByRole("alert");
    expect(alert.textContent).toContain("検索できませんでした");
    expect(alert.textContent).toContain("EX-01 #3f9a1c2b");

    fireEvent.click(screen.getByRole("button", { name: "もう一度検索" }));
    await screen.findByText("1件見つかりました");
  });

  test("0件のときと、一部しか取れなかったときは、その旨を出す", async () => {
    getMock.mockResolvedValueOnce(found([])).mockResolvedValueOnce(found([book(1)], true));
    render(<RegisterScreen />);

    search("無い本");
    await screen.findByText("「無い本」に一致する本は見つかりませんでした");

    search("多い本");
    await screen.findByText("1件見つかりました");
    expect(screen.getByText(/一部だけを表示しています/)).toBeDefined();
  });

  test("最初は画面2枚分を出し、一覧の終わりが近づいたら足す", async () => {
    getMock.mockResolvedValue(found(Array.from({ length: 45 }, (_, i) => book(i + 1))));
    render(<RegisterScreen />);
    search("架空");
    await screen.findByText("45件見つかりました");

    // jsdom では高さが測れないので、1画面10件として数える
    expect(results()).toHaveLength(20);
    act(() => reachEnd());
    expect(results()).toHaveLength(40);
    act(() => reachEnd());
    expect(results()).toHaveLength(45);
  });
});

describe("登録内容の入力", () => {
  const ok = <T,>(data: T, status = 200) => ({ data, response: new Response(null, { status }) });
  const apiError = (code: string, message: string, status: number) => ({
    error: { error: { code, receipt: "3f9a1c2b", message } },
    response: new Response(null, { status }),
  });

  const draftOf = (found: FoundBook, userBookId: number | null = null): Draft => ({
    book: {
      isbn: found.isbn,
      title: found.title,
      sub_title: null,
      series_name: found.series_name,
      authors: found.authors,
      publisher: found.publisher,
      book_format: "comic",
      sales_date_raw: found.sales_date_raw,
      sales_date: found.sales_date,
    },
    user_book_id: userBookId,
    initial: {
      series_choice: "new",
      series_id: null,
      new_series_name: "架空の本",
      volume: 1,
      preferred_format: "comic",
      tracking: true,
    },
    series: [],
  });
  const tags = {
    tags: [
      { id: 11, name: "その他", kind: "store" },
      { id: 21, name: "お気に入り", kind: "general" },
    ],
  };

  /** 検索して、1冊目の入力欄を開く */
  async function open(books: FoundBook[], draft: Draft = draftOf(books[0])) {
    getMock.mockImplementation((path: string) =>
      Promise.resolve(
        path === "/api/book_search" ? found(books) : ok(path === "/api/tags" ? tags : draft),
      ),
    );
    render(
      <ErrorDialogProvider>
        <ToastProvider>
          <RegisterScreen />
        </ToastProvider>
      </ErrorDialogProvider>,
    );
    search("架空");
    await screen.findByText(`${books.length}件見つかりました`);
    fireEvent.click(within(results()[0]).getByRole("button"));
    await screen.findByRole("heading", { name: "登録内容の入力" });
  }

  const click = (role: string, name: string) => fireEvent.click(screen.getByRole(role, { name }));
  // 閉じたパネルの中身は、滑り出す動きのために残る。開いているかは印で見る
  const panelOpen = () => document.querySelector("[data-layer-open]") !== null;

  test("本を押すと入力欄を開き、登録すると閉じて、一覧に「登録済み」を付ける", async () => {
    postMock.mockResolvedValue(ok({ user_book_id: 5, series_id: 3 }, 201));
    await open([book(1), book(2)]);
    await screen.findByRole("button", { name: "登録" });
    expect(getMock).toHaveBeenCalledWith("/api/registration_draft", {
      params: { query: { isbn: book(1).isbn } },
    });
    expect(screen.getByRole("textbox", { name: "シリーズの表示名" })).toHaveProperty("value", "架空の本");
    expect(screen.getByRole("textbox", { name: "巻数" })).toHaveProperty("value", "1");
    // 登録しているシリーズが無ければ、既存のシリーズは選べない
    expect(screen.getByRole("radio", { name: "既存のシリーズ" })).toHaveProperty("disabled", true);
    expect(screen.getByRole("radio", { name: "購入予定" })).toHaveProperty("checked", true);
    expect(screen.queryByRole("radio", { name: "積読" })).toBeNull();

    click("checkbox", "お気に入り");
    click("button", "登録");

    await screen.findByText(`「架空の本 1」を登録しました`);
    expect(postMock).toHaveBeenCalledWith("/api/user_books", {
      body: {
        isbn: book(1).isbn,
        series_id: null,
        new_series_name: "架空の本",
        tracking: true,
        preferred_format: "comic",
        volume: 1,
        purchase_status: "planned",
        read_status: null,
        media_type: null,
        store_tag_id: null,
        tag_ids: [21],
      },
    });
    expect(panelOpen()).toBe(false);
    expect(results()[0].textContent).toContain("登録済み");
    expect(within(results()[0]).queryByRole("button")).toBeNull();
    expect(results()[1].textContent).not.toContain("登録済み");
  });

  test("購入済みは購入場所が要る。失敗したら入力を残してポップアップを出す", async () => {
    postMock.mockResolvedValue(apiError("RQ-03", "入力した内容を確かめてください", 422));
    await open([book(1)]);
    await screen.findByRole("button", { name: "登録" });

    click("radio", "購入済み");
    expect(screen.getByRole("radio", { name: "積読" })).toHaveProperty("checked", true);
    expect(screen.getByRole("radio", { name: "紙媒体" })).toHaveProperty("checked", true);
    click("button", "登録");
    expect(screen.getByText("購入場所を選んでください")).toBeDefined();
    expect(postMock).not.toHaveBeenCalled();

    fireEvent.change(screen.getByRole("combobox", { name: "購入場所" }), { target: { value: "11" } });
    click("button", "登録");
    const dialog = await screen.findByRole("alertdialog");
    expect(dialog.textContent).toContain("登録できませんでした");
    expect(dialog.textContent).toContain("RQ-03 #3f9a1c2b");

    fireEvent.click(within(dialog).getByRole("button", { name: "閉じる" }));
    expect(screen.getByRole("combobox", { name: "購入場所" })).toHaveProperty("value", "11");
    expect(screen.getByRole("button", { name: "登録" })).toHaveProperty("disabled", false);
  });

  test("調べ直した本が登録済みなら、入力欄を出さない", async () => {
    await open([book(1)], draftOf(book(1), 9));
    await screen.findByText("この本はすでに登録されています");
    expect(screen.queryByRole("button", { name: "登録" })).toBeNull();
  });

  test("別の本に差し替えるときも、閉じてから別の本を開くときも、直前の本の下調べは呼び直さない", async () => {
    await open([book(1), book(2), book(3)]);
    await screen.findByRole("button", { name: "登録" });
    const asked = () =>
      getMock.mock.calls
        .filter(([path]) => path === "/api/registration_draft")
        .map(([, options]) => options.params.query.isbn);

    fireEvent.click(within(results()[1]).getByRole("button"));
    await screen.findByRole("button", { name: "登録" });
    expect(asked()).toEqual([book(1).isbn, book(2).isbn]);

    click("button", "キャンセル");
    fireEvent.click(within(results()[2]).getByRole("button"));
    await screen.findByRole("button", { name: "登録" });
    expect(asked()).toEqual([book(1).isbn, book(2).isbn, book(3).isbn]);
  });

  test("［キャンセル］で閉じ、開き直すと入力は最初に戻る", async () => {
    await open([book(1)]);
    const name = await screen.findByRole("textbox", { name: "シリーズの表示名" });
    fireEvent.change(name, { target: { value: "打ち替えた名前" } });
    click("button", "キャンセル");
    expect(panelOpen()).toBe(false);

    fireEvent.click(within(results()[0]).getByRole("button"));
    expect(await screen.findByRole("textbox", { name: "シリーズの表示名" })).toHaveProperty("value", "架空の本");
  });
});
