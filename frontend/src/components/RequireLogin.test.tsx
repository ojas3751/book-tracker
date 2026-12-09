import { afterEach, describe, expect, test, vi } from "vitest";
import { cleanup, render, screen } from "@testing-library/react";
import { RequireLogin } from "./RequireLogin";

const { getMock, redirectMock } = vi.hoisted(() => ({ getMock: vi.fn(), redirectMock: vi.fn() }));
vi.mock("@/lib/api/client", () => ({ api: { GET: getMock } }));
vi.mock("@/lib/navigation", () => ({ redirectToLogin: redirectMock, isOnLoginPage: () => false }));

afterEach(() => {
  cleanup();
  vi.resetAllMocks();
});

function renderGuarded() {
  render(
    <RequireLogin>
      <p>本棚</p>
    </RequireLogin>,
  );
}

describe("RequireLogin（ログインしているときだけ中身を出す）", () => {
  test("ログインしていれば中身を出す", async () => {
    getMock.mockResolvedValue({ data: { user: { login_id: "owner" } }, response: new Response(null, { status: 200 }) });
    renderGuarded();
    expect(await screen.findByText("本棚")).toBeDefined();
  });

  test("ログインしていなければ、中身を出さずにログイン画面に移る", async () => {
    getMock.mockResolvedValue({
      error: { error: { code: "AU-01", receipt: "3f9a1c2b", message: "ログインしてください" } },
      response: new Response(null, { status: 401 }),
    });
    renderGuarded();
    await vi.waitFor(() => expect(redirectMock).toHaveBeenCalledOnce());
    expect(screen.queryByText("本棚")).toBeNull();
    expect(screen.queryByRole("alert")).toBeNull();
  });

  test("確かめられなければ、画面の中にエラーと［もう一度読み込む］を出す", async () => {
    getMock.mockRejectedValue(new TypeError("Failed to fetch"));
    renderGuarded();
    const alert = await screen.findByRole("alert");
    expect(alert.textContent).toContain("NW-01");
    expect(screen.getByText("もう一度読み込む")).toBeDefined();
    expect(screen.queryByText("本棚")).toBeNull();
  });
});
