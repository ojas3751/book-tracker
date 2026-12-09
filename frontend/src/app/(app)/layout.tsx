import { RequireLogin } from "@/components/RequireLogin";

// ログインしてから使う画面をまとめる（フォルダ名の (app) は URL には出ない）。
// ログイン画面（app/login）だけをこの外に置く
export default function AppLayout({ children }: LayoutProps<"/">) {
  return <RequireLogin>{children}</RequireLogin>;
}
