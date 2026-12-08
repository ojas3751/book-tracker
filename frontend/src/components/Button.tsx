import type { ComponentProps } from "react";

// ボタン。見た目はモック（mock/style.css の .btn）と同じ
const VARIANTS = {
  default: "border-line bg-surface hover:bg-surface-2",
  primary:
    "border-accent bg-accent text-on-accent hover:bg-[color-mix(in_srgb,var(--color-accent)_85%,var(--color-fg))]",
  danger: "border-line bg-surface text-danger hover:bg-surface-2",
  ghost: "border-transparent bg-transparent text-accent hover:bg-accent-weak",
} as const;

const SIZES = {
  md: "h-[38px] px-3.5 text-sm",
  sm: "h-[30px] px-2.5 text-[13px]",
} as const;

type Props = ComponentProps<"button"> & {
  variant?: keyof typeof VARIANTS;
  size?: keyof typeof SIZES;
};

export function Button({ variant = "default", size = "md", type = "button", className = "", ...props }: Props) {
  return (
    <button
      type={type}
      className={`inline-flex cursor-pointer items-center justify-center gap-1.5 rounded-lg border whitespace-nowrap ${VARIANTS[variant]} ${SIZES[size]} ${className}`}
      {...props}
    />
  );
}
