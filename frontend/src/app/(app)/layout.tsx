import { AppShell } from "@/components/AppShell";
import { RequireLogin } from "@/components/RequireLogin";

// ログインしてから使う画面をまとめる（フォルダ名の (app) は URL には出ない）。
// ログイン画面（app/login）と、ホームに移すだけの「/」（app/page.tsx）は、この外に置く
export default function AppLayout({ children }: LayoutProps<"/">) {
  return (
    <RequireLogin>
      <AppShell>{children}</AppShell>
    </RequireLogin>
  );
}
