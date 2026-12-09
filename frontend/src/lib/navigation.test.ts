import { describe, expect, test } from "vitest";
import { safeNextPath } from "./navigation";

describe("safeNextPath（ログインのあとに戻る画面）", () => {
  test("このサイトの中の場所は、URL の番号ごとそのまま戻る", () => {
    expect(safeNextPath("/shelf?series=12&book=34")).toBe("/shelf?series=12&book=34");
  });

  test("無ければホーム", () => {
    expect(safeNextPath(null)).toBe("/shelf");
    expect(safeNextPath("")).toBe("/shelf");
  });

  test.each([
    ["https://example.com/"],
    ["//example.com"],
    ["/\\example.com"],
    ["/\t/example.com"],
    ["javascript:alert(1)"],
    ["shelf"],
  ])("別のサイトや、このサイトの場所でないもの（%j）はホームにする", (next) => {
    expect(safeNextPath(next)).toBe("/shelf");
  });

  test("ログイン画面に戻ろうとしたら、行ったり来たりしないようホームにする", () => {
    expect(safeNextPath("/login")).toBe("/shelf");
    expect(safeNextPath("/login/?next=/shelf")).toBe("/shelf");
  });
});
