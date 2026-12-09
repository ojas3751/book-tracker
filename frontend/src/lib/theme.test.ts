import { afterEach, describe, expect, test, vi } from "vitest";
import { APPLY_THEME_SCRIPT, THEME_STORAGE_KEY, getTheme, setTheme } from "./theme";

afterEach(() => {
  localStorage.clear();
  delete document.documentElement.dataset.theme;
  vi.restoreAllMocks();
});

// <head> のスクリプトを、ブラウザが HTML を読むときと同じように動かす
function runHeadScript() {
  new Function(APPLY_THEME_SCRIPT)();
}

describe("表示の色", () => {
  test("保存していなければ自動で、data-theme を付けない", () => {
    runHeadScript();
    expect(getTheme()).toBe("auto");
    expect(document.documentElement.dataset.theme).toBeUndefined();
  });

  test("ダークを選ぶと保存し、次に開いたときに画面を出す前のスクリプトで当たる", () => {
    setTheme("dark");
    expect(document.documentElement.dataset.theme).toBe("dark");

    delete document.documentElement.dataset.theme; // 開き直した状態
    runHeadScript();
    expect(document.documentElement.dataset.theme).toBe("dark");
    expect(getTheme()).toBe("dark");
  });

  test("自動に戻すと、保存した値を消して data-theme を外す", () => {
    setTheme("light");
    setTheme("auto");
    expect(localStorage.getItem(THEME_STORAGE_KEY)).toBeNull();
    expect(document.documentElement.dataset.theme).toBeUndefined();
  });

  test("知らない値が保存されていたら、自動として扱う", () => {
    localStorage.setItem(THEME_STORAGE_KEY, "sepia");
    runHeadScript();
    expect(getTheme()).toBe("auto");
    expect(document.documentElement.dataset.theme).toBeUndefined();
  });

  test("localStorage が使えなくても止まらず、自動のままにする", () => {
    vi.spyOn(Storage.prototype, "getItem").mockImplementation(() => {
      throw new Error("SecurityError");
    });
    expect(() => runHeadScript()).not.toThrow();
    expect(getTheme()).toBe("auto");
  });
});
