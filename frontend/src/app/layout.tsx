import type { Metadata } from "next";
import { ErrorDialogProvider } from "@/components/ErrorDialog";
import { ThemeSync } from "@/components/ThemeSync";
import { ToastProvider } from "@/components/Toast";
import { APPLY_THEME_SCRIPT } from "@/lib/theme";
import "./globals.css";

export const metadata: Metadata = {
  // 各画面で title を決めると「本棚 - book-tracker」の形になる（モックと同じ）
  title: { default: "book-tracker", template: "%s - book-tracker" },
  description: "シリーズ単位で新刊を追える読書管理アプリ",
};

// <html> の data-theme は、<head> のスクリプトが React より先に付ける。
// 書き出した HTML と食い違うのは分かっているので、suppressHydrationWarning で警告を止める
export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html lang="ja" className="h-full antialiased" suppressHydrationWarning>
      <head>
        <script dangerouslySetInnerHTML={{ __html: APPLY_THEME_SCRIPT }} />
      </head>
      <body className="flex min-h-full flex-col">
        <ThemeSync />
        <ErrorDialogProvider>
          <ToastProvider>{children}</ToastProvider>
        </ErrorDialogProvider>
      </body>
    </html>
  );
}
