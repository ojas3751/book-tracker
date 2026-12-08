// 画面に出すエラー（要件定義書 4.9、7.6）。
// Rails が返したエラーはそのコードと受付番号を使う。Rails から決まった形の応答が来なかったときは、画面の側のコードを使う。
// 画面の側のコードには受付番号を付けない（Rails の記録に残っていないため）

/** 画面の側で決めるエラーコード。一度使ったコードの意味は変えない */
export const CLIENT_ERRORS = {
  /** サーバーにつながらない（ネットワークが切れている、Rails が止まっているなど） */
  unreachable: { code: "NW-01", message: "サーバーにつながりません" },
  /** サーバーから、決まった形でない応答が来た（中継の nginx のエラーページなど） */
  unexpectedResponse: { code: "NW-02", message: "サーバーから想定していない応答がありました" },
  /** 画面の中で想定していない不具合が起きた */
  internal: { code: "UI-01", message: "画面で問題が起きました" },
} as const;

type ErrorFields = {
  code: string;
  message: string;
  /** Rails の受付番号（16進数8桁）。画面では先頭に # を付けて出す */
  receipt?: string;
  /** HTTP の状態。サーバーに届かなかったときは無い */
  status?: number;
};

export class AppError extends Error {
  readonly code: string;
  readonly receipt?: string;
  readonly status?: number;

  constructor({ code, message, receipt, status }: ErrorFields) {
    super(message);
    this.name = "AppError";
    this.code = code;
    this.receipt = receipt;
    this.status = status;
  }
}

/** Rails のエラーの応答の中身（`{ error: { code, receipt, message } }`）から作る。形が違えば NW-02 */
export function fromErrorBody(body: unknown, status: number): AppError {
  const error = typeof body === "object" && body !== null ? (body as { error?: unknown }).error : undefined;
  if (typeof error === "object" && error !== null) {
    const { code, receipt, message } = error as Record<string, unknown>;
    if (typeof code === "string" && typeof message === "string") {
      return new AppError({ code, message, status, receipt: typeof receipt === "string" ? receipt : undefined });
    }
  }
  return new AppError({ ...CLIENT_ERRORS.unexpectedResponse, status });
}

/** 投げられたものを AppError にそろえる。AppError でなければ、画面の不具合（UI-01）として扱う */
export function toAppError(thrown: unknown): AppError {
  if (thrown instanceof AppError) return thrown;
  console.error(thrown);
  return new AppError(CLIENT_ERRORS.internal);
}
