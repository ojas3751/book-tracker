import { readFileSync, readdirSync } from "node:fs";
import { describe, expect, test } from "vitest";
import { PHONE_QUERY } from "@/lib/useIsPhone";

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

// globals.css で Tailwind の既定の色（白と黒を含む）を消しているので、text-white などは書いても何も当たらない
// （M2-4 で、表紙の文字が黒くなった）
describe("Tailwind の既定の色の class", () => {
  test("部品の中で使っていない", () => {
    const files = readdirSync("src", { recursive: true, encoding: "utf8" }).filter(
      (file) => file.endsWith(".tsx") && !file.endsWith(".test.tsx"),
    );
    expect(files.length).toBeGreaterThan(0);
    const used = files.filter((file) =>
      /\b(text|bg|border|ring|fill|stroke|accent|from|to)-(white|black)\b/.test(readFileSync(`src/${file}`, "utf8")),
    );
    expect(used).toEqual([]);
  });
});

// body に overflow: hidden があると、スクロールを止めている間、上に固定した行が外れる（M2-4）
describe("globals.css の body", () => {
  test("横にはみ出た分は clip で切り、hidden は使わない", () => {
    const css = readFileSync("src/app/globals.css", "utf8");
    const body = css.match(/\n {2}body \{[^}]*\}/)?.[0];
    expect(body).toContain("overflow-x: clip;");
    expect(body).not.toMatch(/overflow(-[xy])?:\s*hidden/);
  });
});

describe("globals.css の PC とスマホの境目", () => {
  test("JavaScript で使う幅の条件（useIsPhone）と同じ値にしている", () => {
    const css = readFileSync("src/app/globals.css", "utf8");
    const breakpoint = css.match(/--breakpoint-pc:\s*([0-9]+px)/)?.[1];
    expect(breakpoint).toBeDefined();
    expect(PHONE_QUERY).toBe(`(width < ${breakpoint})`);
  });
});
