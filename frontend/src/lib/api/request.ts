import { AppError, CLIENT_ERRORS, fromErrorBody } from "./errors";
import { isOnLoginPage, redirectToLogin } from "../navigation";

type FetchResult<D> = { data?: D; error?: unknown; response: Response };

/**
 * API を呼び、成功なら中身を返す。失敗なら AppError を投げる（要件定義書 4.9）。
 *   const health = await request(() => api.GET("/api/health"));
 *
 * - Rails がエラーを返した：そのエラーコードと受付番号
 * - サーバーにつながらない：NW-01。決まった形でない応答：NW-02
 * - ログインしていない（AU-01）：ログイン画面に移る。移るまでの間に画面にエラーを出さないよう、結果は返さない
 */
export async function request<D>(call: () => Promise<FetchResult<D>>): Promise<D> {
  let result: FetchResult<D>;
  try {
    result = await call();
  } catch (thrown) {
    // fetch はつながらないと TypeError を投げる。成功の応答を JSON として読めなかったときは SyntaxError
    throw new AppError(thrown instanceof SyntaxError ? CLIENT_ERRORS.unexpectedResponse : CLIENT_ERRORS.unreachable);
  }

  if (result.response.ok) return result.data as D;

  const error = fromErrorBody(result.error, result.response.status);
  if (error.code === "AU-01" && !isOnLoginPage()) {
    redirectToLogin();
    return new Promise<never>(() => {});
  }
  throw error;
}
