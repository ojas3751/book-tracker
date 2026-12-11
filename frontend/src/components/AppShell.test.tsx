import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { type ReactNode, use, useEffect } from "react";
import { createPortal } from "react-dom";
import { AppShell } from "./AppShell";
import { ErrorDialogProvider } from "./ErrorDialog";
import { LayerHostContext } from "./LayerHost";

const { deleteMock, leaveMock, pathnameMock, isPhoneMock } = vi.hoisted(() => ({
  deleteMock: vi.fn(),
  leaveMock: vi.fn(),
  pathnameMock: vi.fn(() => "/shelf"),
  isPhoneMock: vi.fn(() => false),
}));
vi.mock("@/lib/api/client", () => ({ api: { DELETE: deleteMock } }));
vi.mock("@/lib/navigation", () => ({ leaveToLogin: leaveMock, redirectToLogin: vi.fn(), isOnLoginPage: () => false }));
vi.mock("next/navigation", () => ({ usePathname: pathnameMock }));
// jsdom には画面の幅の条件（matchMedia）が無いので、スマホかどうかはテストで決める
vi.mock("@/lib/useIsPhone", () => ({ useIsPhone: isPhoneMock }));

beforeEach(() => {
  pathnameMock.mockReturnValue("/shelf");
  isPhoneMock.mockReturnValue(false);
});
afterEach(() => {
  cleanup();
  vi.resetAllMocks();
});

function renderShell(children: ReactNode = <p>画面の中身</p>) {
  render(
    <ErrorDialogProvider>
      <AppShell>{children}</AppShell>
    </ErrorDialogProvider>,
  );
}

/** 重ねて開くページ（LayerPanels）の代わり。開いていると枠に知らせ、枠が用意した場所に中身を出す */
function OpenLayer() {
  const host = use(LayerHostContext)!;
  useEffect(() => {
    host.setOpen(true);
    return () => host.setOpen(false);
  }, [host]);
  return host.root && createPortal(<section aria-label="重ねたページ" />, host.root);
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

  test("PC で重ねて開くページを開いている間は、画面の中身をパネルの分だけ狭くし、操作できるままにする", () => {
    renderShell(<OpenLayer />);
    const content = screen.getByRole("main").parentElement!;
    expect(content.className).toContain("pc:mr-panel");
    expect(content.hasAttribute("inert")).toBe(false);
    // 重ねたページは、画面の中身の外に出す
    expect(content.contains(screen.getByRole("region", { name: "重ねたページ" }))).toBe(false);
  });

  test("スマホで重ねて開くページを開いている間は、上のバーと画面の中身を操作できないようにする", () => {
    isPhoneMock.mockReturnValue(true);
    renderShell(<OpenLayer />);
    const content = screen.getByRole("main", { hidden: true }).parentElement!;
    expect(content.hasAttribute("inert")).toBe(true);
    expect(screen.getByRole("region", { name: "重ねたページ" })).toBeDefined();
  });

  test("重ねて開くページを開いていなければ、スマホでも画面の中身を操作できる", () => {
    isPhoneMock.mockReturnValue(true);
    renderShell();
    const content = screen.getByRole("main").parentElement!;
    expect(content.hasAttribute("inert")).toBe(false);
    expect(content.className).not.toContain("pc:mr-panel");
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
