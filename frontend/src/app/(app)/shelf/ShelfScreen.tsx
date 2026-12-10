"use client";

import { Button } from "@/components/Button";
import { type LayerContent, LayerPanels } from "@/components/LayerPanels";
import type { Layer } from "@/lib/layers";
import { useLayers } from "@/lib/useLayers";

/** 本棚で重ねて開くもの。下に来るものから順（/shelf?series=12&book=34） */
const SHELF_LAYERS = ["series", "book"] as const;

// 本棚（ホーム。要件定義書 4.1）。一覧は M3、検索は M4 で作る。
// 今は、重ねて開くページ（M1-7）を確かめるための仮の一覧を出している。M3 で本物の一覧に置き換える
const PROVISIONAL_SERIES = Array.from({ length: 40 }, (_, i) => String(i + 1));

export function ShelfScreen() {
  const layers = useLayers(SHELF_LAYERS);
  const openSeries = layers.stack.find((layer) => layer.kind === "series")?.id;

  return (
    <>
      <p className="mb-3 text-[13px] text-fg-3">一覧は M3 で作ります。今は、重ねて開くページを確かめるための仮の一覧です</p>
      <ul className="flex flex-col gap-2">
        {PROVISIONAL_SERIES.map((id) => (
          <li key={id}>
            <button
              type="button"
              onClick={() => layers.openFromList({ kind: "series", id })}
              aria-current={openSeries === id ? "true" : undefined}
              className="w-full cursor-pointer rounded-card border border-line bg-surface px-4 py-3 text-left hover:bg-surface-2 aria-[current=true]:border-accent"
            >
              仮のシリーズ {id}
            </button>
          </li>
        ))}
      </ul>
      <LayerPanels layers={layers} render={(layer) => layerContent(layer, layers.openOnTop)} />
    </>
  );
}

function layerContent(layer: Layer, openOnTop: (layer: Layer) => void): LayerContent {
  if (layer.kind === "series") {
    return {
      title: `仮のシリーズ ${layer.id}`,
      body: (
        <div className="flex flex-col items-start gap-3">
          <p className="text-sm text-fg-2">シリーズページの中身は M3 で作ります</p>
          {[1, 2].map((n) => {
            const bookId = String(Number(layer.id) * 100 + n);
            return (
              <Button key={bookId} onClick={() => openOnTop({ kind: "book", id: bookId })}>
                仮の本 {bookId}
              </Button>
            );
          })}
        </div>
      ),
    };
  }
  return {
    title: `仮の本 ${layer.id}`,
    body: <p className="text-sm text-fg-2">ブックページの中身は M3 で作ります</p>,
  };
}
