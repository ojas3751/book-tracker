import type { Metadata } from "next";
import { NotYet } from "@/components/NotYet";

export const metadata: Metadata = { title: "新刊候補" };

// 新刊候補（要件定義書 3.7.8）。M5 で作る
export default function CandidatesPage() {
  return <NotYet milestone="M5" />;
}
