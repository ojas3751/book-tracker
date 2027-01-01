"use client";

import { useCallback, useSyncExternalStore } from "react";

// 一覧のグリッドとリストの切り替え。最後に選んだ表示を、画面ごとに覚えておく（要件定義書 4.4）。
// 表示の色（theme.ts）と同じく、ブラウザの localStorage に保存する

export type ViewMode = "grid" | "list";

const storageKey = (screen: string) => `book-tracker.view.${screen}`;

// 保存できないブラウザでも、開いている間は選んだ表示を覚えておく
const unsaved = new Map<string, ViewMode>();
const listeners = new Set<() => void>();

function subscribe(listener: () => void): () => void {
  listeners.add(listener);
  return () => listeners.delete(listener);
}

function read(screen: string, fallback: ViewMode): ViewMode {
  const held = unsaved.get(screen);
  if (held) return held;
  try {
    const saved = localStorage.getItem(storageKey(screen));
    return saved === "grid" || saved === "list" ? saved : fallback;
  } catch {
    return fallback;
  }
}

/** 画面 screen の表示と、それを変える関数。初めて開いたときは fallback */
export function useViewMode(screen: string, fallback: ViewMode): [ViewMode, (mode: ViewMode) => void] {
  const mode = useSyncExternalStore(
    subscribe,
    () => read(screen, fallback),
    () => fallback,
  );

  const setMode = useCallback(
    (next: ViewMode) => {
      unsaved.delete(screen);
      try {
        localStorage.setItem(storageKey(screen), next);
      } catch {
        unsaved.set(screen, next);
      }
      listeners.forEach((listener) => listener());
    },
    [screen],
  );

  return [mode, setMode];
}
