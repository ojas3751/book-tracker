import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { AppShell } from "./AppShell";
import { ErrorDialogProvider } from "./ErrorDialog";

const { deleteMock, leaveMock, pathnameMock } = vi.hoisted(() => ({
  deleteMock: vi.fn(),
  leaveMock: vi.fn(),
  pathnameMock: vi.fn(() => "/shelf"),
}));
vi.mock("@/lib/api/client", () => ({ api: { DELETE: deleteMock } }));
vi.mock("@/lib/navigation", () => ({ leaveToLogin: leaveMock, redirectToLogin: vi.fn(), isOnLoginPage: () => false }));
vi.mock("next/navigation", () => ({ usePathname: pathnameMock }));

beforeEach(() => pathnameMock.mockReturnValue("/shelf"));
afterEach(() => {
  cleanup();
  vi.resetAllMocks();
});

function renderShell() {
  render(
    <ErrorDialogProvider>
      <AppShell>
        <p>画面の中身</p>
      </AppShell>
    </ErrorDialogProvider>,
  );
}

const menu = () => screen.getByRole("complementary", { name: "メニュー", hidden: true });

describe("画面の枠（サイドメニューと上のバー）", () => {
  test("サイドメニューに4つの画面への入口を並べ、開いている画面に印を付ける", () => {
    pathnameMock.mockReturnValue("/settings/");
    renderShell();
    const links = screen.getAllByRole("link", { hidden: true });
    expect(links.map((a) => a.textContent)).toEqual(["本棚", "本の登録", "新刊候補", "設定"]);
    expect(links.map((a) => a.getAttribute("href"))).toEqual(["/shelf", "/register", "/candidates", "/settings"]);
    expect(screen.getByRole("link", { name: "設定", hidden: true }).getAttribute("aria-current")).toBe("page");
    expect(screen.getByRole("heading", { level: 1 }).textContent).toBe("設定");
    expect(screen.getByText("画面の中身")).toBeDefined();
  });

  test("スマホでは ≡ でメニューを開き、後ろの暗い部分や Esc キーで閉じる", () => {
    renderShell();
    expect(menu().className).toContain("invisible");

    fireEvent.click(screen.getByRole("button", { name: "メニューを開く" }));
    expect(menu().className).not.toMatch(/(^| )invisible/);

    fireEvent.keyDown(document.body, { key: "Escape" });
    expect(menu().className).toMatch(/(^| )invisible/);

    fireEvent.click(screen.getByRole("button", { name: "メニューを開く" }));
    fireEvent.click(document.querySelector("[aria-hidden='true'].fixed")!);
    expect(menu().className).toMatch(/(^| )invisible/);
  });

  test("［ログアウト］でログアウトし、ログイン画面に移る", async () => {
    deleteMock.mockResolvedValue({ response: new Response(null, { status: 204 }) });
    renderShell();
    fireEvent.click(screen.getByRole("button", { name: "ログアウト", hidden: true }));
    await vi.waitFor(() => expect(leaveMock).toHaveBeenCalledOnce());
    expect(deleteMock).toHaveBeenCalledWith("/api/session");
  });

  test("ログアウトに失敗したら、ポップアップで知らせて画面に残る", async () => {
    deleteMock.mockRejectedValue(new TypeError("Failed to fetch"));
    renderShell();
    fireEvent.click(screen.getByRole("button", { name: "ログアウト", hidden: true }));
    const dialog = await screen.findByRole("alertdialog", { name: "ログアウトできませんでした" });
    expect(dialog.textContent).toContain("NW-01");
    expect(leaveMock).not.toHaveBeenCalled();
  });
});
