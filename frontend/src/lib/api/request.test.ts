import { afterEach, describe, expect, test, vi } from "vitest";
import { AppError } from "./errors";
import { request } from "./request";

// ログイン画面に移る部分を差し替え、移ろうとしたかだけを確かめる
const { redirectMock, onLoginPageMock } = vi.hoisted(() => ({
  redirectMock: vi.fn(),
  onLoginPageMock: vi.fn(() => false),
}));
vi.mock("../navigation", () => ({ redirectToLogin: redirectMock, isOnLoginPage: onLoginPageMock }));

afterEach(() => {
  redirectMock.mockReset();
  onLoginPageMock.mockReset();
  onLoginPageMock.mockReturnValue(false);
});

const errorBody = (code: string, message = "説明") => ({ error: { code, receipt: "3f9a1c2b", message } });
const respond = (status: number, body?: unknown) => async () =>
  status < 400
    ? { data: body, response: new Response(null, { status }) }
    : { error: body, response: new Response(null, { status }) };

async function caught(promise: Promise<unknown>): Promise<AppError> {
  try {
    await promise;
  } catch (e) {
    expect(e).toBeInstanceOf(AppError);
    return e as AppError;
  }
  throw new Error("エラーにならなかった");
}

describe("request（API の呼び方）", () => {
  test("成功なら中身を返す", async () => {
    await expect(request(respond(200, { status: "ok" }))).resolves.toEqual({ status: "ok" });
  });

  test("Rails のエラーは、そのエラーコードと受付番号を持つ", async () => {
    const error = await caught(request(respond(404, errorBody("RQ-02", "見つかりませんでした"))));
    expect(error).toMatchObject({ code: "RQ-02", receipt: "3f9a1c2b", message: "見つかりませんでした", status: 404 });
  });

  test("サーバーにつながらなければ NW-01（受付番号なし）", async () => {
    const error = await caught(
      request(async () => {
        throw new TypeError("Failed to fetch");
      }),
    );
    expect(error.code).toBe("NW-01");
    expect(error.receipt).toBeUndefined();
  });

  test("決まった形でないエラーの応答（中継の nginx のエラーページなど）は NW-02", async () => {
    const error = await caught(request(respond(502, "<html>Bad Gateway</html>")));
    expect(error).toMatchObject({ code: "NW-02", status: 502 });
  });

  test("成功の応答を JSON として読めなければ NW-02", async () => {
    const error = await caught(
      request(async () => {
        throw new SyntaxError("Unexpected token <");
      }),
    );
    expect(error.code).toBe("NW-02");
  });

  test("ログインしていなければ（AU-01）、ログイン画面に移り、エラーを返さない", async () => {
    const settled = vi.fn();
    request(respond(401, errorBody("AU-01"))).then(settled, settled);
    await vi.waitFor(() => expect(redirectMock).toHaveBeenCalledOnce());
    await new Promise((resolve) => setTimeout(resolve, 10));
    expect(settled).not.toHaveBeenCalled();
  });

  test("ログイン画面にいるときの AU-01 は、移らずにエラーとして返す", async () => {
    onLoginPageMock.mockReturnValue(true);
    const error = await caught(request(respond(401, errorBody("AU-01"))));
    expect(error.code).toBe("AU-01");
    expect(redirectMock).not.toHaveBeenCalled();
  });

  test("ID かパスワードが違う（AU-02）ときは、移らずにエラーとして返す", async () => {
    const error = await caught(request(respond(401, errorBody("AU-02"))));
    expect(error.code).toBe("AU-02");
    expect(redirectMock).not.toHaveBeenCalled();
  });
});
