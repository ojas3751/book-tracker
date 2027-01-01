import type { ReactNode } from "react";

// いくつかの中から1つを選ぶボタンの並び。見た目はモック（mock/style.css の .seg）と同じ
export function Segmented<V extends string>({
  label,
  options,
  value,
  onChange,
}: {
  /** 読み上げ用の名前（例：表示の色） */
  label: string;
  /** label が絵だけのときは、name に読み上げ用の名前を入れる */
  options: readonly { value: V; label: ReactNode; name?: string }[];
  value: V;
  onChange: (value: V) => void;
}) {
  return (
    <div
      role="group"
      aria-label={label}
      className="inline-flex flex-none overflow-hidden rounded-lg border border-line bg-surface"
    >
      {options.map((option) => (
        <button
          key={option.value}
          type="button"
          aria-pressed={option.value === value}
          aria-label={option.name}
          title={option.name}
          onClick={() => onChange(option.value)}
          className="grid h-9 min-w-10 cursor-pointer place-items-center px-2 text-[13px] text-fg-2 not-first:border-l not-first:border-line aria-pressed:bg-accent-weak aria-pressed:font-semibold aria-pressed:text-accent"
        >
          {option.label}
        </button>
      ))}
    </div>
  );
}
