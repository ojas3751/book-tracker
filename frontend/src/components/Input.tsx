import type { ComponentProps } from "react";

// 1行の入力欄。見た目はモック（mock/style.css の .input）と同じ
export function Input({ className = "", ...props }: ComponentProps<"input">) {
  return (
    <input
      className={`w-full rounded-lg border border-line bg-surface px-2.5 py-2 text-fg ${className}`}
      {...props}
    />
  );
}

// 入力欄の見出し（モックの .field-label）
export function FieldLabel({ className = "", ...props }: ComponentProps<"label">) {
  return <label className={`text-xs font-semibold text-fg-2 ${className}`} {...props} />;
}
