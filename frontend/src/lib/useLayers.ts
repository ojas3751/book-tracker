"use client";

import { usePathname, useSearchParams } from "next/navigation";
import { useCallback, useEffect, useMemo, useRef } from "react";
import { type Layer, MAX_LAYERS, layersFromParams, urlWithLayers } from "./layers";

// 重ねて開くページの開け閉め（要件定義書 4.7）。開いているページは URL が正本（./layers.ts）。
//
// 開くときはブラウザの履歴を1つ足すので、ブラウザの戻る操作（戻るボタン、戻るジェスチャー）で一番上のページが閉じる。
// 画面の中の［閉じる］も、この画面の中で開いたページなら「戻る」と同じにする（履歴が開く前と同じになる）。
// URL を直接開いたとき（ブックマーク、読み込み直しの前に開いた別のタブなど）は、戻ると別のサイトに出てしまうので、
// 戻らずに URL を置き換えて閉じる。
//
// どちらかを見分けるため、開くときに足した履歴に「何枚目を開いたか」の印を付ける。
// Next.js はブラウザの履歴の操作（history.pushState）を受け付け、useSearchParams にも反映する。
// 付けた印も消さずに残す（Next.js 16 の app-router.js の copyNextJsInternalHistoryState）。読み込み直しても残る

const DEPTH_KEY = "bookTrackerLayerDepth";

/** 今の履歴に付いている印（この画面の中で開いたページの枚数）。印が無ければ 0 */
function pushedDepth(): number {
  const depth: unknown = window.history.state?.[DEPTH_KEY];
  return typeof depth === "number" ? depth : 0;
}

function push(url: string, depth: number) {
  window.history.pushState({ [DEPTH_KEY]: depth }, "", url);
}

// 今の履歴の中身（history.state）をまるごと渡してはいけない。Next.js の内部の印（__NA）が入っていると、
// Next.js は自分で行った操作とみなして、useSearchParams に反映しない。自分の印だけを渡せば、Next.js が内部の印を足す
function replace(url: string, depth: number) {
  window.history.replaceState({ [DEPTH_KEY]: depth }, "", url);
}

export type Layers = {
  /** 開いているページ。下から順 */
  stack: Layer[];
  /** 一覧から開く。既に開いていれば、中身を差し替える（PC では一覧が見えたままなので。4.7） */
  openFromList: (layer: Layer) => void;
  /** 一番上のページの上に重ねて開く（シリーズページからブックページを開くなど）。2枚あれば何もしない */
  openOnTop: (layer: Layer) => void;
  /** 一番上のページを閉じる */
  closeTop: () => void;
};

/**
 * 重ねて開くページを扱う。kinds は、その画面で重ねられるものを、下に来るものから順に並べる。
 * useSearchParams を使うので、呼ぶ画面は <Suspense> で包む（静的な書き出しの決まり）
 */
export function useLayers(kinds: readonly string[]): Layers {
  const pathname = usePathname();
  const searchParams = useSearchParams();
  const stack = useMemo(
    () => layersFromParams(new URLSearchParams(searchParams.toString()), kinds),
    [searchParams, kinds],
  );
  // 2枚開いているときに一覧から開いたら、まず1枚戻り、戻り終わってから中身を差し替える
  const afterBack = useRef<Layer | null>(null);

  const urlFor = useCallback(
    (layers: readonly Layer[]) =>
      urlWithLayers(pathname, new URLSearchParams(window.location.search), kinds, layers),
    [pathname, kinds],
  );

  useEffect(() => {
    const layer = afterBack.current;
    if (!layer || stack.length > 1) return;
    afterBack.current = null;
    replace(urlFor([layer]), pushedDepth());
  }, [stack, urlFor]);

  const openFromList = useCallback(
    (layer: Layer) => {
      if (stack.length === 0) {
        push(urlFor([layer]), 1);
      } else if (stack.length === 1) {
        // 差し替えは履歴を足さない。戻ると一覧だけに戻る
        replace(urlFor([layer]), pushedDepth());
      } else if (pushedDepth() === stack.length) {
        afterBack.current = layer;
        window.history.back();
      } else {
        replace(urlFor([layer]), Math.min(pushedDepth(), 1));
      }
    },
    [stack, urlFor],
  );

  const openOnTop = useCallback(
    (layer: Layer) => {
      if (stack.length >= MAX_LAYERS) return;
      push(urlFor([...stack, layer]), stack.length + 1);
    },
    [stack, urlFor],
  );

  const closeTop = useCallback(() => {
    if (stack.length === 0) return;
    if (pushedDepth() === stack.length) {
      window.history.back();
    } else {
      replace(urlFor(stack.slice(0, -1)), Math.min(pushedDepth(), stack.length - 1));
    }
  }, [stack, urlFor]);

  return { stack, openFromList, openOnTop, closeTop };
}
