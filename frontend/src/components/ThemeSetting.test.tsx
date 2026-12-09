import { afterEach, describe, expect, test } from "vitest";
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { THEME_STORAGE_KEY } from "@/lib/theme";
import { ThemeSetting } from "./ThemeSetting";

afterEach(() => {
  cleanup();
  localStorage.clear();
  delete document.documentElement.dataset.theme;
});

const pressed = () => screen.getAllByRole("button").find((b) => b.getAttribute("aria-pressed") === "true")?.textContent;

describe("表示の色の切り替え", () => {
  test("保存していなければ「自動」を選んだ形で出す", () => {
    render(<ThemeSetting />);
    expect(pressed()).toBe("自動");
  });

  test("保存している色を選んだ形で出す", () => {
    localStorage.setItem(THEME_STORAGE_KEY, "light");
    render(<ThemeSetting />);
    expect(pressed()).toBe("ライト");
  });

  test("押すとすぐに色が変わって保存され、押したボタンが選んだ形になる", () => {
    render(<ThemeSetting />);
    fireEvent.click(screen.getByRole("button", { name: "ダーク" }));
    expect(document.documentElement.dataset.theme).toBe("dark");
    expect(localStorage.getItem(THEME_STORAGE_KEY)).toBe("dark");
    expect(pressed()).toBe("ダーク");

    fireEvent.click(screen.getByRole("button", { name: "自動" }));
    expect(document.documentElement.dataset.theme).toBeUndefined();
    expect(localStorage.getItem(THEME_STORAGE_KEY)).toBeNull();
    expect(pressed()).toBe("自動");
  });
});
