import { afterEach, describe, expect, test, vi } from "vitest";
import { cleanup, render, screen } from "@testing-library/react";
import Page from "./page";

// API を呼ぶ部分を差し替え、Rails の応答ごとに出る文を確かめる
const { getMock } = vi.hoisted(() => ({ getMock: vi.fn() }));
vi.mock("@/lib/api/client", () => ({ api: { GET: getMock } }));

afterEach(() => {
  cleanup();
  getMock.mockReset();
});

describe("雛形の確認用の画面", () => {
  test("Rails と DB につながっていれば、そう出す", async () => {
    getMock.mockResolvedValue({
      data: { status: "ok", database: "ok" },
      response: new Response(null, { status: 200 }),
    });
    render(<Page />);
    expect(await screen.findByText("Rails と DB につながっています")).toBeDefined();
  });

  test("DB につながらなければ、そう出す", async () => {
    getMock.mockResolvedValue({
      data: undefined,
      error: { status: "error", database: "unavailable" },
      response: new Response(null, { status: 503 }),
    });
    render(<Page />);
    expect(
      await screen.findByText("Rails にはつながりましたが、DB につながりません"),
    ).toBeDefined();
  });

  test("Rails に届かなければ、そう出す", async () => {
    getMock.mockRejectedValue(new TypeError("Failed to fetch"));
    render(<Page />);
    expect(await screen.findByText("Rails につながりません")).toBeDefined();
  });
});
