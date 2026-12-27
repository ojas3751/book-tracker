import { afterEach, beforeEach, describe, expect, test, vi } from "vitest";
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { renderToString } from "react-dom/server";
import LoginPage from "./page";

// API とページの移動を差し替え、Rails の応答ごとの動きを確かめる
const { getMock, postMock, replaceMock } = vi.hoisted(() => ({
  getMock: vi.fn(),
  postMock: vi.fn(),
  replaceMock: vi.fn(),
}));
vi.mock("@/lib/api/client", () => ({ api: { GET: getMock, POST: postMock } }));
vi.mock("next/navigation", () => ({ useRouter: () => ({ replace: replaceMock }) }));

const errorBody = (code: string, message: string) => ({ error: { code, receipt: "3f9a1c2b", message } });
const notLoggedIn = {
  error: errorBody("AU-01", "ログインしてください"),
  response: new Response(null, { status: 401 }),
};
const loggedIn = { data: { user: { login_id: "owner" } }, response: new Response(null, { status: 200 }) };

beforeEach(() => {
  window.history.replaceState(null, "", "/login");
  getMock.mockResolvedValue(notLoggedIn);
});

afterEach(() => {
  cleanup();
  vi.resetAllMocks();
});

function fillAndSubmit(id: string, password: string) {
  fireEvent.change(screen.getByLabelText("ID"), { target: { value: id } });
  fireEvent.change(screen.getByLabelText("パスワード"), { target: { value: password } });
  fireEvent.click(screen.getByRole("button", { name: "ログイン" }));
}

describe("ログイン画面", () => {
  test("動き出す前の HTML では入力も［ログイン］もできず、読み込み中と出し、送り方は POST", () => {
    const container = document.createElement("div");
    container.innerHTML = renderToString(<LoginPage />);
    expect(container.querySelectorAll("input:disabled")).toHaveLength(2);
    expect(container.querySelector("button[type=submit]")).toHaveProperty("disabled", true);
    expect(container.querySelector("button[type=submit]")?.textContent).toBe("読み込んでいます…");
    expect(container.querySelector("form")?.getAttribute("method")).toBe("post");
  });

  test("ログインできたら、URL の next の画面に戻る", async () => {
    window.history.replaceState(null, "", "/login?next=%2Fshelf%3Fseries%3D12");
    postMock.mockResolvedValue({ data: loggedIn.data, response: new Response(null, { status: 201 }) });
    render(<LoginPage />);

    fillAndSubmit(" owner ", "correct horse battery");
    await vi.waitFor(() => expect(replaceMock).toHaveBeenCalledWith("/shelf?series=12"));
    expect(postMock).toHaveBeenCalledWith("/api/session", {
      body: { login_id: "owner", password: "correct horse battery" },
    });
  });

  test("ID かパスワードが違えば、エラーコードと一緒に出し、入力した内容は残す", async () => {
    postMock.mockResolvedValue({
      error: errorBody("AU-02", "ID かパスワードが違います"),
      response: new Response(null, { status: 401 }),
    });
    render(<LoginPage />);

    fillAndSubmit("owner", "wrong password!");
    const alert = await screen.findByText("ID かパスワードが違います");
    expect(alert.parentElement?.textContent).toContain("AU-02 #3f9a1c2b");
    expect((screen.getByLabelText("パスワード") as HTMLInputElement).value).toBe("wrong password!");
    expect(screen.getByRole("button", { name: "ログイン" })).toHaveProperty("disabled", false);
    expect(replaceMock).not.toHaveBeenCalled();
  });

  test("サーバーにつながらなければ NW-01 を出す", async () => {
    postMock.mockRejectedValue(new TypeError("Failed to fetch"));
    render(<LoginPage />);

    fillAndSubmit("owner", "correct horse battery");
    expect((await screen.findByRole("alert")).textContent).toContain("NW-01");
  });

  test("空のまま押したら、API を呼ばずに入れるよう伝える", async () => {
    render(<LoginPage />);
    fillAndSubmit("  ", "");
    expect(await screen.findByText("ID とパスワードを入れてください")).toBeDefined();
    expect(postMock).not.toHaveBeenCalled();
  });

  test("既にログインしていれば、ログイン画面を飛ばして戻り先へ移る", async () => {
    getMock.mockResolvedValue(loggedIn);
    render(<LoginPage />);
    await vi.waitFor(() => expect(replaceMock).toHaveBeenCalledWith("/shelf"));
  });
});
