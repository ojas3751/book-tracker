import type { Metadata } from "next";
import { NotYet } from "@/components/NotYet";

export const metadata: Metadata = { title: "本の登録" };

// 本の登録（要件定義書 3.1、4.3）。M2 で作る
export default function RegisterPage() {
  return <NotYet milestone="M2" />;
}
