import type { Metadata } from "next";
import { Suspense } from "react";
import { ShelfScreen } from "./ShelfScreen";

export const metadata: Metadata = { title: "本棚" };

// 本棚（ホーム。要件定義書 4.1）。重ねて開くページを URL の ?series=12 で表すので、
// URL の ? 以降を読む画面は <Suspense> で包む（静的に書き出すときの決まり）
export default function ShelfPage() {
  return (
    <Suspense>
      <ShelfScreen />
    </Suspense>
  );
}
