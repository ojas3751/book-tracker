import { afterEach, describe, expect, test, vi } from "vitest";
import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { useState } from "react";
import { AppError } from "@/lib/api/errors";
import { ErrorDialogProvider, useErrorDialog } from "./ErrorDialog";

afterEach(cleanup);

// 入力欄と［保存］があり、保存に失敗する画面
function FailingForm() {
  const showError = useErrorDialog();
  const [text, setText] = useState("");
  return (
    <>
      <input aria-label="メモ" value={text} onChange={(e) => setText(e.target.value)} />
      <button
        onClick={() =>
          showError(new AppError({ code: "RQ-03", receipt: "3f9a1c2b", message: "入力した内容を確かめてください" }), "保存できませんでした")
        }
      >
        保存
      </button>
    </>
  );
}

function renderForm() {
  render(
    <ErrorDialogProvider>
      <FailingForm />
    </ErrorDialogProvider>,
  );
  fireEvent.change(screen.getByLabelText("メモ"), { target: { value: "書きかけのメモ" } });
  fireEvent.click(screen.getByText("保存"));
}

describe("操作に失敗したときのポップアップ", () => {
  test("題名、説明、エラーコードと受付番号を出す", () => {
    renderForm();
    const dialog = screen.getByRole("alertdialog", { name: "保存できませんでした" });
    expect(dialog.textContent).toContain("入力した内容を確かめてください");
    expect(dialog.textContent).toContain("エラーコード：RQ-03 #3f9a1c2b");
  });

  test("［閉じる］で閉じ、入力した内容は残り、押したボタンに戻る", () => {
    renderForm();
    expect(document.activeElement?.textContent).toBe("閉じる");
    fireEvent.click(screen.getByText("閉じる"));
    expect(screen.queryByRole("alertdialog")).toBeNull();
    expect((screen.getByLabelText("メモ") as HTMLInputElement).value).toBe("書きかけのメモ");
    expect(document.activeElement?.textContent).toBe("保存");
  });

  test("Esc キーでも閉じる", () => {
    renderForm();
    fireEvent.keyDown(document, { key: "Escape" });
    expect(screen.queryByRole("alertdialog")).toBeNull();
  });

  test("外側を押すと閉じ、内側を押しても閉じない", () => {
    renderForm();
    const dialog = screen.getByRole("alertdialog");
    fireEvent.click(dialog);
    expect(screen.queryByRole("alertdialog")).not.toBeNull();
    fireEvent.click(dialog.parentElement!);
    expect(screen.queryByRole("alertdialog")).toBeNull();
  });

  test("AppError でないものは、画面の不具合（UI-01）として出す", () => {
    vi.spyOn(console, "error").mockImplementation(() => {});
    function Broken() {
      const showError = useErrorDialog();
      return <button onClick={() => showError(new Error("内部の詳しい情報"))}>押す</button>;
    }
    render(
      <ErrorDialogProvider>
        <Broken />
      </ErrorDialogProvider>,
    );
    fireEvent.click(screen.getByText("押す"));
    const dialog = screen.getByRole("alertdialog");
    expect(dialog.textContent).toContain("UI-01");
    expect(dialog.textContent).not.toContain("内部の詳しい情報");
  });
});
