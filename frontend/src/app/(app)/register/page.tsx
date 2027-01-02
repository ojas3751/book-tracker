import type { Metadata } from "next";
import { Suspense } from "react";
import { RegisterScreen } from "./RegisterScreen";

export const metadata: Metadata = { title: "本の登録" };

// 本の登録（要件定義書 3.1、4.3）。手で入力して登録は M7 で作る。
// 登録内容の入力を URL の ?reg=ISBN で表すので、URL の ? 以降を読む画面は <Suspense> で包む（静的に書き出すときの決まり）
export default function RegisterPage() {
  return (
    <Suspense>
      <RegisterScreen />
    </Suspense>
  );
}
