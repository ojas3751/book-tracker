"use client";

import { type ReactNode, useEffect, useId, useRef, useState } from "react";
import { type Layer, MAX_LAYERS } from "@/lib/layers";
import type { Layers } from "@/lib/useLayers";

/** 重ねて開くページ1枚の中身 */
export type LayerContent = { title: string; body: ReactNode };

/**
 * 重ねて開くページ（要件定義書 4.7）。見た目と動きはモック（mock/style.css の .layer、.layer-panel）と同じ。
 * - PC：一覧の右にパネルを出す。一覧はパネルの分だけ狭くし（AppShell）、見えたまま操作できる。
 *   2枚目（ブックページ）は、パネルの中で1枚目（シリーズページ）の上に重ねる
 * - スマホ：M1-8 でボトムシートにする。それまでは、画面の幅いっぱいのパネルにしておく
 * - 一番上のページは、左上のボタン（1枚目は ×、2枚目は ←）、ブラウザの戻る操作、Esc キーで閉じる
 */
export function LayerPanels({ layers, render }: { layers: Layers; render: (layer: Layer) => LayerContent }) {
  const { stack, closeTop } = layers;

  // 閉じるときも、動きが終わるまで中身を残す（消えてから滑り出すと、空のパネルが動いて見えるため）
  const [shown, setShown] = useState<(Layer | undefined)[]>([]);
  const nextShown = Array.from({ length: MAX_LAYERS }, (_, i) => stack[i] ?? shown[i]);
  if (nextShown.some((layer, i) => !sameLayer(layer, shown[i]))) {
    setShown(nextShown);
  }

  // Esc キーで一番上のページを閉じる。ポップアップやスマホのメニューが開いていれば、そちらを先に閉じる（モックと同じ）
  useEffect(() => {
    if (stack.length === 0) return;
    const onKey = (event: KeyboardEvent) => {
      if (event.key !== "Escape" || event.defaultPrevented) return;
      event.preventDefault();
      closeTop();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [stack.length, closeTop]);

  return (
    <>
      {nextShown.map((layer, depth) => (
        <LayerPanel
          key={depth}
          depth={depth}
          open={depth < stack.length}
          // 上に重ねたページがあるときは、下のページを押したり Tab キーで移ったりできないようにする
          covered={depth < stack.length - 1}
          layer={layer}
          content={layer && render(layer)}
          onClose={closeTop}
        />
      ))}
    </>
  );
}

function sameLayer(a: Layer | undefined, b: Layer | undefined): boolean {
  return a?.kind === b?.kind && a?.id === b?.id;
}

function LayerPanel({
  depth,
  open,
  covered,
  layer,
  content,
  onClose,
}: {
  depth: number;
  open: boolean;
  covered: boolean;
  layer: Layer | undefined;
  content: LayerContent | undefined;
  onClose: () => void;
}) {
  const headingId = useId();
  const headingRef = useRef<HTMLHeadingElement>(null);
  const layerKey = open && layer ? `${layer.kind}:${layer.id}` : null;

  // 開いたとき・中身を差し替えたときは、見出しに移る（読み上げとキーボードで、開いたページから読めるように）
  useEffect(() => {
    if (layerKey) headingRef.current?.focus({ preventScroll: true });
  }, [layerKey]);

  return (
    <section
      aria-labelledby={headingId}
      inert={!open || covered}
      data-layer-open={open ? "" : undefined}
      style={{ zIndex: 30 + depth }}
      className={`fixed inset-y-0 right-0 flex w-full flex-col border-l border-line bg-surface shadow-overlay transition-[translate,visibility] duration-250 ease-out pc:w-panel ${
        open ? "visible translate-x-0" : "invisible translate-x-full"
      }`}
    >
      {content && (
        <>
          <header className="flex min-h-13 flex-none items-center gap-1 border-b border-line px-2 py-1.5">
            <button
              type="button"
              aria-label={depth === 0 ? "閉じる" : "戻る"}
              onClick={onClose}
              className="grid size-10 flex-none cursor-pointer place-items-center rounded-lg hover:bg-surface-2"
            >
              {depth === 0 ? <CloseIcon /> : <BackIcon />}
            </button>
            <h2
              id={headingId}
              ref={headingRef}
              tabIndex={-1}
              className="mx-1 flex-1 truncate text-base font-bold outline-none"
            >
              {content.title}
            </h2>
          </header>
          <div className="flex-1 overflow-y-auto overscroll-contain px-4 pt-4 pb-10">{content.body}</div>
        </>
      )}
    </section>
  );
}

function CloseIcon() {
  return (
    <Icon>
      <path d="M6 6l12 12M18 6L6 18" />
    </Icon>
  );
}

function BackIcon() {
  return (
    <Icon>
      <path d="M15 18l-6-6 6-6" />
    </Icon>
  );
}

function Icon({ children }: { children: ReactNode }) {
  return (
    <svg
      viewBox="0 0 24 24"
      width="22"
      height="22"
      fill="none"
      stroke="currentColor"
      strokeWidth="2"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      {children}
    </svg>
  );
}
