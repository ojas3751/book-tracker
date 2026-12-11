"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { type ReactNode, useEffect, useMemo, useState } from "react";
import { api } from "@/lib/api/client";
import { request } from "@/lib/api/request";
import { leaveToLogin } from "@/lib/navigation";
import { SCREENS, screenTitle } from "@/lib/screens";
import { useIsPhone } from "@/lib/useIsPhone";
import { Button } from "./Button";
import { useErrorDialog } from "./ErrorDialog";
import { LayerHostContext } from "./LayerHost";

/**
 * ログインしてから使う画面の枠：サイドメニュー、上のバー、画面の中身（要件定義書 4.2）。
 * 見た目と動きはモック（mock/app.html、style.css の .sidebar、.topbar）と同じ。
 * - PC（幅 834px 以上）：サイドメニューを常に左に出す
 * - スマホ：普段は閉じておき、上のバーの ≡ で開く。後ろの暗い部分、Esc キー、画面の切り替えで閉じる
 * - 重ねて開くページ（LayerPanels）を開いている間は、
 *   PC では上のバーと画面の中身をパネルの分だけ狭くする。スマホでは、ボトムシートの後ろにある上のバーと画面の中身を
 *   押したり Tab キーや読み上げで移ったりできないようにする（inert。スクロールを止めるのは globals.css）
 */
export function AppShell({ children }: { children: ReactNode }) {
  const pathname = usePathname();
  const [drawerOpen, setDrawerOpen] = useState(false);
  const closeDrawer = () => setDrawerOpen(false);
  const isPhone = useIsPhone();
  // 重ねて開くページは、画面の中身の外（下の layerRoot）に出す。中身の中にあると、中身と一緒に inert になるため
  const [layerRoot, setLayerRoot] = useState<HTMLDivElement | null>(null);
  const [layerOpen, setLayerOpen] = useState(false);
  const layerHost = useMemo(() => ({ root: layerRoot, setOpen: setLayerOpen }), [layerRoot]);

  useEffect(() => {
    if (!drawerOpen) return;
    // Esc は、ポップアップ → このメニュー → 重ねて開くページの順に閉じる（モックと同じ）。
    // 重ねて開くページ（window で受ける）より先に受けるため、document で受け、閉じたら印を付ける
    const onKey = (event: KeyboardEvent) => {
      if (event.key !== "Escape" || event.defaultPrevented) return;
      event.preventDefault();
      setDrawerOpen(false);
    };
    document.addEventListener("keydown", onKey);
    return () => document.removeEventListener("keydown", onKey);
  }, [drawerOpen]);

  return (
    <LayerHostContext value={layerHost}>
      <div className="min-h-full">
        <SideMenu pathname={pathname} open={drawerOpen} onNavigate={closeDrawer} />
        <div
          aria-hidden="true"
          onClick={closeDrawer}
          className={`fixed inset-0 z-40 bg-drawer-backdrop transition-opacity duration-200 pc:hidden ${
            drawerOpen ? "opacity-100" : "pointer-events-none opacity-0"
          }`}
        />
        <div inert={isPhone && layerOpen} className={`pc:ml-sidebar ${layerOpen ? "pc:mr-panel" : ""}`}>
          <header className="sticky top-0 z-20 flex h-topbar items-center gap-2 border-b border-line bg-[color-mix(in_srgb,var(--color-page)_92%,transparent)] px-2 backdrop-blur-sm pc:pl-4">
            <button
              type="button"
              aria-label="メニューを開く"
              aria-expanded={drawerOpen}
              onClick={() => setDrawerOpen(true)}
              className="grid size-10 flex-none cursor-pointer place-items-center rounded-lg hover:bg-surface-2 pc:hidden"
            >
              <MenuIcon />
            </button>
            <h1 className="ml-1 flex-1 text-[17px] font-bold">{screenTitle(pathname)}</h1>
          </header>
          <main className="px-4 pt-3 pb-24 pc:px-6 pc:pt-4">{children}</main>
        </div>
        {/* 重ねて開くページ（LayerPanels）を出す場所 */}
        <div ref={setLayerRoot} />
      </div>
    </LayerHostContext>
  );
}

function SideMenu({ pathname, open, onNavigate }: { pathname: string; open: boolean; onNavigate: () => void }) {
  const current = pathname.replace(/\/$/, "");
  return (
    <aside
      aria-label="メニュー"
      // スマホで閉じているときは、画面の外に出すだけでなく invisible にし、Tab キーで中のボタンに移らないようにする
      className={`fixed inset-y-0 left-0 z-50 flex w-sidebar flex-col border-r border-line bg-surface transition-[translate,visibility] duration-200 pc:visible pc:translate-x-0 ${
        open ? "visible translate-x-0" : "invisible -translate-x-full"
      }`}
    >
      <div className="px-5 pt-[18px] pb-3.5 text-base font-bold">book-tracker</div>
      <nav className="flex flex-col py-1">
        {SCREENS.map((screen) => {
          const active = current === screen.path;
          return (
            <Link
              key={screen.path}
              href={screen.path}
              onClick={onNavigate}
              aria-current={active ? "page" : undefined}
              className={`mx-2 my-0.5 flex items-center justify-between rounded-lg px-3.5 py-2.5 ${
                active ? "bg-accent-weak font-semibold text-accent" : "hover:bg-surface-2"
              }`}
            >
              {screen.title}
              {/* 新刊候補の件数は M5 で出す */}
            </Link>
          );
        })}
      </nav>
      <div className="mt-auto flex flex-col items-start gap-3 border-t border-line px-4 py-3">
        <LogoutButton />
      </div>
    </aside>
  );
}

/** ログアウトして、ログイン画面に移る。ログインが切れていても Rails は成功を返す（要件定義書 7.5） */
function LogoutButton() {
  const showError = useErrorDialog();
  const [sending, setSending] = useState(false);

  async function logout() {
    setSending(true);
    try {
      await request(() => api.DELETE("/api/session"));
      leaveToLogin();
    } catch (thrown) {
      showError(thrown, "ログアウトできませんでした");
      setSending(false);
    }
  }

  return (
    <Button size="sm" onClick={logout} disabled={sending}>
      ログアウト
    </Button>
  );
}

function MenuIcon() {
  return (
    <svg
      viewBox="0 0 24 24"
      width="22"
      height="22"
      fill="none"
      stroke="currentColor"
      strokeWidth="2"
      strokeLinecap="round"
      aria-hidden="true"
    >
      <path d="M4 6h16M4 12h16M4 18h16" />
    </svg>
  );
}
