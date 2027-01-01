"use client";

import { useCallback, useEffect, useRef, useState } from "react";

// 一覧の少しずつの表示（要件定義書 4.6）。件数を決め打ちにせず、画面何枚分かで決める：
// 最初に画面2枚分を出し、まだ見ていない分が画面1枚分を切ったら、次の2枚分を出す。グリッドは段単位で数える

/** 高さが測れないときに使う、画面1枚分の件数 */
const FALLBACK_PER_SCREEN = 10;

/** 画面1枚分の件数。一覧の1件目の高さと、グリッドの列の数から数える */
export function itemsPerScreen(list: HTMLElement, viewportHeight: number): number {
  const height = (list.firstElementChild as HTMLElement | null)?.offsetHeight;
  if (!height) return FALLBACK_PER_SCREEN;
  // グリッドでないとき（リスト）は "none" が返り、1列になる
  const columns = getComputedStyle(list).gridTemplateColumns.split(" ").filter(Boolean).length || 1;
  return Math.max(1, Math.round(viewportHeight / height)) * columns;
}

/**
 * total 件のうち、いま出す件数を返す。listRef を一覧の要素に、sentinelRef を一覧のすぐ後ろの要素に付ける。
 * 出し直したいとき（別の検索結果、表示の切り替え）は、使う部品の key を変える
 */
export function useIncremental(total: number) {
  // 最初に1件だけ出して高さを測り、画面2枚分にする
  const [shown, setShown] = useState(1);
  const list = useRef<HTMLUListElement | null>(null);
  const sentinelRef = useRef<HTMLDivElement>(null);

  const listRef = useCallback((node: HTMLUListElement | null) => {
    list.current = node;
    if (node) setShown((n) => Math.max(n, itemsPerScreen(node, window.innerHeight) * 2));
  }, []);

  useEffect(() => {
    const sentinel = sentinelRef.current;
    if (!sentinel || shown >= total) return;
    // 一覧の終わりが、画面の下から画面1枚分の中に入ったら足す。件数が変わるたびに見直す
    const observer = new IntersectionObserver(
      (entries) => {
        if (!entries.some((entry) => entry.isIntersecting) || !list.current) return;
        observer.disconnect();
        setShown(shown + itemsPerScreen(list.current, window.innerHeight) * 2);
      },
      { rootMargin: `0px 0px ${window.innerHeight}px 0px` },
    );
    observer.observe(sentinel);
    return () => observer.disconnect();
  }, [shown, total]);

  return { shown: Math.min(shown, total), listRef, sentinelRef };
}
