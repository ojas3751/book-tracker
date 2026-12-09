import type { Metadata } from "next";
import { NotYet } from "@/components/NotYet";

export const metadata: Metadata = { title: "本棚" };

// 本棚（ホーム。要件定義書 4.1）。一覧は M3、検索は M4 で作る
export default function ShelfPage() {
  return <NotYet milestone="M3" />;
}
