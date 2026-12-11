"use client";

import { type PointerEvent, type ReactNode, use, useEffect, useId, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { type Layer, MAX_LAYERS } from "@/lib/layers";
import type { Layers } from "@/lib/useLayers";
import { useIsPhone } from "@/lib/useIsPhone";
import { LayerHostContext } from "./LayerHost";

/** 重ねて開くページ1枚の中身 */
export type LayerContent = { title: string; body: ReactNode };

/**
 * 重ねて開くページ（要件定義書 4.7）。見た目と動きはモック（mock/style.css の .layer、.layer-panel、.layer-sheet）と同じ。
 * PC とスマホの見た目は CSS（pc:、max-pc:）で分けるので、画面の幅が境目をまたいでも、そのまま切り替わる。
 * - PC：一覧の右にパネルを出す。一覧はパネルの分だけ狭くし（AppShell）、見えたまま操作できる。
 *   2枚目（ブックページ）は、パネルの中で1枚目（シリーズページ）の上に重ねる
 * - スマホ：下からシートを出す。上の取っ手（と見出しの行）を上に引くと全画面、下に引くと閉じる。
 *   開いている間は後ろを暗くし、操作もスクロールもできないようにする（AppShell、globals.css）。暗い部分を押すと一番上のシートを閉じる
 * - 一番上のページは、左上のボタン（1枚目は ×、2枚目は ←）、ブラウザの戻る操作、Esc キーで閉じる
 */
export function LayerPanels({ layers, render }: { layers: Layers; render: (layer: Layer) => LayerContent }) {
  const { stack, closeTop } = layers;
  const host = use(LayerHostContext);
  const isOpen = stack.length > 0;

  // 閉じるときも、動きが終わるまで中身を残す（消えてから滑り出すと、空のパネルが動いて見えるため）
  const [shown, setShown] = useState<(Layer | undefined)[]>([]);
  const nextShown = Array.from({ length: MAX_LAYERS }, (_, i) => stack[i] ?? shown[i]);
  if (nextShown.some((layer, i) => !sameLayer(layer, shown[i]))) {
    setShown(nextShown);
  }

  // 開いているかを画面の枠に知らせる（PC では一覧を狭くし、スマホでは後ろを操作できないようにする）
  useEffect(() => {
    if (!host) return;
    host.setOpen(isOpen);
    return () => host.setOpen(false);
  }, [host, isOpen]);

  // Esc キーで一番上のページを閉じる。ポップアップやスマホのメニューが開いていれば、そちらを先に閉じる（モックと同じ）
  useEffect(() => {
    if (!isOpen) return;
    const onKey = (event: KeyboardEvent) => {
      if (event.key !== "Escape" || event.defaultPrevented) return;
      event.preventDefault();
      closeTop();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [isOpen, closeTop]);

  const panels = (
    <>
      {/* スマホで後ろを暗くする幕。一番上のシートのすぐ下に置き、後ろのもの（2枚のときは下のシート）を押せないようにする */}
      <div
        aria-hidden="true"
        data-sheet-backdrop=""
        onClick={closeTop}
        style={{ zIndex: 29 + Math.max(stack.length - 1, 0) * 2 }}
        className={`fixed inset-0 bg-drawer-backdrop transition-opacity duration-200 pc:hidden ${
          isOpen ? "opacity-100" : "pointer-events-none opacity-0"
        }`}
      />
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

  // 画面の枠（AppShell）の中では、枠が用意した場所に出す。枠の外（部品のテストなど）では、その場に出す
  if (!host) return panels;
  return host.root ? createPortal(panels, host.root) : null;
}

function sameLayer(a: Layer | undefined, b: Layer | undefined): boolean {
  return a?.kind === b?.kind && a?.id === b?.id;
}

/** ボトムシートを引いたときの動き（px）。モックと同じ値 */
const DRAG = {
  /** 普段の高さから、これより下に引くと閉じる */
  close: 90,
  /** 全画面から、これより下に引くと閉じる */
  closeFromFull: 220,
  /** 全画面から、これより下に引くと普段の高さに戻す */
  shrink: 40,
  /** 普段の高さから、これより上に引くと全画面にする */
  expand: 40,
};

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
  const sectionRef = useRef<HTMLElement>(null);
  const layerKey = open && layer ? `${layer.kind}:${layer.id}` : null;
  const isPhone = useIsPhone();

  // スマホで全画面にしているか。閉じたら普段の高さに戻す（モックと同じ）
  const [full, setFull] = useState(false);
  if (!open && full) setFull(false);

  // 引いている間の位置。指の動きのたびに描き直さないよう、state ではなく ref に持ち、シートの位置を直接動かす
  const drag = useRef<{ startY: number; dy: number } | null>(null);
  const [dragging, setDragging] = useState(false);

  function startDrag(event: PointerEvent<HTMLElement>) {
    if (!isPhone || !open || covered) return;
    if ((event.target as Element).closest("button")) return;
    drag.current = { startY: event.clientY, dy: 0 };
    setDragging(true);
    event.currentTarget.setPointerCapture(event.pointerId);
  }

  function moveDrag(event: PointerEvent<HTMLElement>) {
    if (!drag.current || !sectionRef.current) return;
    drag.current.dy = event.clientY - drag.current.startY;
    // 上に引いたときはシートを動かさず、離したときに全画面にする（モックと同じ）
    sectionRef.current.style.translate = `0 ${Math.max(0, drag.current.dy)}px`;
  }

  function endDrag() {
    if (!drag.current) return;
    const { dy } = drag.current;
    drag.current = null;
    setDragging(false);
    if (sectionRef.current) sectionRef.current.style.translate = "";
    if (full ? dy > DRAG.closeFromFull : dy > DRAG.close) onClose();
    else if (full && dy > DRAG.shrink) setFull(false);
    else if (!full && dy < -DRAG.expand) setFull(true);
  }

  const dragHandlers = {
    onPointerDown: startDrag,
    onPointerMove: moveDrag,
    onPointerUp: endDrag,
    onPointerCancel: endDrag,
  };

  // 開いたとき・中身を差し替えたときは、見出しに移る（読み上げとキーボードで、開いたページから読めるように）
  useEffect(() => {
    if (layerKey) headingRef.current?.focus({ preventScroll: true });
  }, [layerKey]);

  // シートの高さ（M1-8、2026-12-11 ユーザーが決定。モックは 74dvh と 84dvh）。
  // 2枚目は1枚目より低くし、ブックページを開いていても、上に1枚目（シリーズページ）の見出しが見えるようにする。
  // 本の題名がシリーズの名前と違う作品（「氷菓」から始まる古典部シリーズなど）でも、どのシリーズの本か分かるように。
  // 2枚目は「1枚目の高さ − 1枚目の頭の部分（取っ手 18px ＋ 見出しの行 52px）」にし、背の低い画面でも見出しの行がちょうど見えるようにする。
  // 見出しの行の下の線（1px）は、2枚目の上の端と二重に見えないよう、わざと2枚目で隠す
  const sheetHeight = full
    ? "max-pc:h-dvh max-pc:rounded-none"
    : depth === 0
      ? "max-pc:h-[85dvh]"
      : "max-pc:h-[calc(85dvh-70px)]";

  return (
    <section
      ref={sectionRef}
      aria-labelledby={headingId}
      inert={!open || covered}
      data-layer-open={open ? "" : undefined}
      data-sheet-full={full ? "" : undefined}
      // 幕（LayerPanels）を挟めるよう、1枚ごとに2つずつ上げる
      style={{ zIndex: 30 + depth * 2 }}
      className={`fixed flex flex-col bg-surface shadow-overlay ${
        dragging ? "" : "transition-[translate,height,visibility] duration-250 ease-out"
      } pc:inset-y-0 pc:right-0 pc:w-panel pc:border-l pc:border-line max-pc:inset-x-0 max-pc:bottom-0 max-pc:rounded-t-2xl ${sheetHeight} ${
        open ? "visible translate-x-0 translate-y-0" : "invisible pc:translate-x-full max-pc:translate-y-full"
      }`}
    >
      {content && (
        <>
          {/* 取っ手。スマホだけ。指で引く操作だけのもので、ボタンではないので読み上げない */}
          <div
            aria-hidden="true"
            data-sheet-handle=""
            {...dragHandlers}
            className="grid h-[18px] flex-none cursor-grab touch-none place-items-center pc:hidden"
          >
            <span className="h-1 w-10 rounded-sm bg-line" />
          </div>
          <header
            {...dragHandlers}
            className="flex min-h-13 flex-none items-center gap-1 border-b border-line px-2 py-1.5 max-pc:touch-none"
          >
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
