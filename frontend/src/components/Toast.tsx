"use client";

import { createContext, type ReactNode, useCallback, useContext, useEffect, useRef, useState } from "react";

/**
 * 操作がうまくいったことを、画面の下に短い間だけ出す（モックの #toast）。
 *   const showToast = useToast();
 *   showToast("登録しました");
 * 失敗は、閉じるまで残るポップアップにする（ErrorDialog。要件定義書 4.9）
 */
type ShowToast = (message: string) => void;

const ToastContext = createContext<ShowToast>(() => {
  throw new Error("ToastProvider の外では使えません");
});

export function useToast(): ShowToast {
  return useContext(ToastContext);
}

/** 出している時間（ミリ秒）。モックと同じ */
const DURATION = 2800;

export function ToastProvider({ children }: { children: ReactNode }) {
  const [shown, setShown] = useState<{ id: number; message: string } | null>(null);
  const lastId = useRef(0);
  const show = useCallback<ShowToast>((message) => setShown({ id: ++lastId.current, message }), []);

  useEffect(() => {
    if (!shown) return;
    const timer = setTimeout(() => setShown(null), DURATION);
    return () => clearTimeout(timer);
  }, [shown]);

  return (
    <ToastContext.Provider value={show}>
      {children}
      {/* 読み上げが拾えるように、入れ物はいつも置いておき、中身だけを出し入れする。
          重ねて開くページやボトムシートの幕より手前に出す */}
      <div role="status" className="pointer-events-none fixed inset-x-4 bottom-6 z-200 flex justify-center">
        {shown && (
          <p
            key={shown.id}
            className="max-w-full rounded-lg bg-fg px-4 py-2.5 text-sm text-page shadow-overlay transition-[opacity,translate] duration-200 wrap-anywhere starting:translate-y-4 starting:opacity-0"
          >
            {shown.message}
          </p>
        )}
      </div>
    </ToastContext.Provider>
  );
}
