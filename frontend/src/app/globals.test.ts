import { readFileSync } from "node:fs";
import { describe, expect, test } from "vitest";

// Tailwind は text-<名前> を、色の名前にも文字の大きさの名前にも使う。
// 同じ名前があると、text-base が「文字の大きさ」ではなく「文字の色」になり、文字が地の色に溶けて見えなくなる（M1-6 で起きた）
const FONT_SIZE_NAMES = ["xs", "sm", "base", "lg", "xl", "2xl", "3xl", "4xl", "5xl", "6xl", "7xl", "8xl", "9xl"];

describe("globals.css の色の名前", () => {
  test("Tailwind の文字の大きさの名前と重ならない", () => {
    // テストはブラウザのまね（jsdom）の中で動き、import.meta.url がファイルの場所にならないので、frontend/ からの道筋で読む
    const css = readFileSync("src/app/globals.css", "utf8");
    const colorNames = [...css.matchAll(/--color-([a-z0-9-]+)\s*:/g)].map((m) => m[1]);
    expect(colorNames.length).toBeGreaterThan(0);
    expect(colorNames.filter((name) => FONT_SIZE_NAMES.includes(name))).toEqual([]);
  });
});
