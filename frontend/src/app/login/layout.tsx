import type { Metadata } from "next";

// ログイン画面のタブの名前。画面（page.tsx）は画面の中で動く部品なので、ここで決める
export const metadata: Metadata = { title: "ログイン" };

export default function LoginLayout({ children }: LayoutProps<"/login">) {
  return children;
}
