import type { Metadata } from "next";
import { RegisterScreen } from "./RegisterScreen";

export const metadata: Metadata = { title: "本の登録" };

// 本の登録（要件定義書 3.1、4.3）。登録内容の入力は M2-6、手で入力して登録は M7 で作る
export default function RegisterPage() {
  return <RegisterScreen />;
}
