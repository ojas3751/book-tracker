import type { Metadata } from "next";
import { ThemeSetting } from "@/components/ThemeSetting";

export const metadata: Metadata = { title: "設定" };

// 設定（要件定義書 3.8）。見た目はモック（mock/style.css の .settings、.set-sec）と同じ。
// 未所持の既刊の表示、タグの管理、対象外一覧は M6 で足す
export default function SettingsPage() {
  return (
    <div className="max-w-[720px]">
      <section className="mb-8">
        <h2 className="mb-2.5 text-base font-bold">表示の色</h2>
        <ThemeSetting />
        <p className="mt-1 mb-2 text-xs text-fg-2">自動は端末の設定に合わせます。この設定は、この端末のブラウザに保存されます</p>
      </section>
    </div>
  );
}
