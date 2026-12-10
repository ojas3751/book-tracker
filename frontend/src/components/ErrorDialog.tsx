"use client";

import { createContext, useCallback, useContext, useEffect, useId, useRef, useState, type ReactNode } from "react";
import { type AppError, toAppError } from "@/lib/api/errors";
import { Button } from "./Button";
import { ErrorCode } from "./ErrorCode";

/**
 * 操作に失敗したとき（保存、削除など）のポップアップ（要件定義書 4.9）。
 *   const showError = useErrorDialog();
 *   try { await request(...) } catch (e) { showError(e, "保存できませんでした") }
 * 入力欄の中身には触らないので、閉じたあと、入れ直さずにもう一度試せる
 */
type ShowError = (thrown: unknown, title?: string) => void;

const ErrorDialogContext = createContext<ShowError>(() => {
  throw new Error("ErrorDialogProvider の外では使えません");
});

export function useErrorDialog(): ShowError {
  return useContext(ErrorDialogContext);
}

export function ErrorDialogProvider({ children }: { children: ReactNode }) {
  const [shown, setShown] = useState<{ title: string; error: AppError } | null>(null);
  const show = useCallback<ShowError>((thrown, title = "操作できませんでした") => {
    setShown({ title, error: toAppError(thrown) });
  }, []);
  const close = useCallback(() => setShown(null), []);

  return (
    <ErrorDialogContext.Provider value={show}>
      {children}
      {shown && <ErrorDialog title={shown.title} error={shown.error} onClose={close} />}
    </ErrorDialogContext.Provider>
  );
}

function ErrorDialog({ title, error, onClose }: { title: string; error: AppError; onClose: () => void }) {
  const titleId = useId();
  const messageId = useId();
  const closeRef = useRef<HTMLButtonElement>(null);

  useEffect(() => {
    // 開いたら［閉じる］に移り、閉じたら元の場所（押したボタンなど）に戻る
    const previous = document.activeElement instanceof HTMLElement ? document.activeElement : null;
    closeRef.current?.focus();
    // Esc は、このポップアップだけを閉じる。スマホのメニューや重ねて開くページより先に受け（capture）、閉じたら印を付ける
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key !== "Escape") return;
      e.preventDefault();
      onClose();
    };
    document.addEventListener("keydown", onKeyDown, true);
    return () => {
      document.removeEventListener("keydown", onKeyDown, true);
      previous?.focus();
    };
  }, [onClose]);

  return (
    // 後ろを暗くし、外を押したら閉じる（モックの #dialog と同じ）
    <div
      className="fixed inset-0 z-300 flex items-center justify-center bg-backdrop p-4"
      onClick={(e) => e.target === e.currentTarget && onClose()}
    >
      <div
        role="alertdialog"
        aria-modal="true"
        aria-labelledby={titleId}
        aria-describedby={messageId}
        className="max-h-[85dvh] w-full max-w-[440px] overflow-auto rounded-[14px] bg-surface p-5 shadow-overlay"
      >
        <h2 id={titleId} className="mb-2 text-base font-bold">
          {title}
        </h2>
        <p id={messageId} className="mb-2 text-sm text-fg-2">
          {error.message}
        </p>
        <ErrorCode error={error} />
        <div className="mt-[18px] flex flex-col gap-2 min-[600px]:flex-row-reverse">
          <Button ref={closeRef} variant="primary" onClick={onClose}>
            閉じる
          </Button>
        </div>
      </div>
    </div>
  );
}
