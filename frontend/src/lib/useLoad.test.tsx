import { afterEach, describe, expect, test, vi } from "vitest";
import { act, cleanup, renderHook } from "@testing-library/react";
import { StrictMode } from "react";
import { useLoad } from "./useLoad";

afterEach(cleanup);

describe("useLoad", () => {
  test("Strict Mode で effect が2回走っても、呼ぶのは1回。reload() で呼び直す", async () => {
    const load = vi.fn().mockResolvedValueOnce("最初").mockResolvedValueOnce("読み直し");
    const { result } = renderHook(() => useLoad(load), { wrapper: StrictMode });

    await act(async () => {});
    expect(load).toHaveBeenCalledTimes(1);
    expect(result.current).toMatchObject({ status: "ok", data: "最初" });

    await act(async () => result.current.reload());
    expect(load).toHaveBeenCalledTimes(2);
    expect(result.current).toMatchObject({ status: "ok", data: "読み直し" });
  });
});
