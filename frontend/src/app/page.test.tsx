import { afterEach, describe, expect, test, vi } from "vitest";
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { ErrorDialogProvider } from "@/components/ErrorDialog";
import Page from "./page";

// API を呼ぶ部分を差し替え、Rails の応答ごとに出る表示を確かめる
const { getMock } = vi.hoisted(() => ({ getMock: vi.fn() }));
vi.mock("@/lib/api/client", () => ({ api: { GET: getMock } }));

afterEach(() => {
  cleanup();
  getMock.mockReset();
});

const ok = { data: { status: "ok", database: "ok" }, response: new Response(null, { status: 200 }) };

function renderPage() {
  render(
    <ErrorDialogProvider>
      <Page />
    </ErrorDialogProvider>,
  );
}

describe("開発中の確認用の画面", () => {
  test("Rails と DB につながっていれば、そう出す", async () => {
    getMock.mockResolvedValue(ok);
    renderPage();
    expect(await screen.findByText("Rails と DB につながっています")).toBeDefined();
  });

  test("DB につながらなければ、画面の中にエラーコードと［もう一度読み込む］を出す", async () => {
    getMock.mockResolvedValue({
      error: { error: { code: "DB-01", receipt: "0a1b2c3d", message: "データベースにつながりません" } },
      response: new Response(null, { status: 503 }),
    });
    renderPage();
    const alert = await screen.findByRole("alert");
    expect(alert.textContent).toContain("データベースにつながりません");
    expect(alert.textContent).toContain("DB-01 #0a1b2c3d");
  });

  test("［もう一度読み込む］で読み込み直し、つながれば表示が変わる", async () => {
    getMock.mockRejectedValueOnce(new TypeError("Failed to fetch")).mockResolvedValueOnce(ok);
    renderPage();
    expect((await screen.findByRole("alert")).textContent).toContain("NW-01");

    fireEvent.click(screen.getByText("もう一度読み込む"));
    expect(await screen.findByText("Rails と DB につながっています")).toBeDefined();
    expect(getMock).toHaveBeenCalledTimes(2);
  });
});
