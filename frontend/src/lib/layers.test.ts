import { describe, expect, it } from "vitest";
import { layersFromParams, urlWithLayers } from "./layers";

const KINDS = ["series", "book"] as const;

describe("layersFromParams", () => {
  it("決めた順（下から）に並べる。URL に書いた順には左右されない", () => {
    expect(layersFromParams(new URLSearchParams("book=34&series=12"), KINDS)).toEqual([
      { kind: "series", id: "12" },
      { kind: "book", id: "34" },
    ]);
  });

  it("ブックページだけを開いてもよい（一覧から本を開いたとき）", () => {
    expect(layersFromParams(new URLSearchParams("book=34"), KINDS)).toEqual([{ kind: "book", id: "34" }]);
  });

  it("番号の形でない値は、開いていないものとして扱う", () => {
    for (const id of ["", "0", "012", "-1", "1.5", "abc", "12abc"]) {
      expect(layersFromParams(new URLSearchParams({ series: id }), KINDS)).toEqual([]);
    }
  });

  it("その画面で重ねないものは無視する", () => {
    expect(layersFromParams(new URLSearchParams("q=abc&tag=3"), KINDS)).toEqual([]);
  });
});

describe("urlWithLayers", () => {
  it("重ねて開くページを差し替え、ほかの値は残す", () => {
    const params = new URLSearchParams("q=abc&series=12&book=34");
    expect(urlWithLayers("/shelf", params, KINDS, [{ kind: "series", id: "5" }])).toBe("/shelf?q=abc&series=5");
  });

  it("すべて閉じたら ? を付けない", () => {
    expect(urlWithLayers("/shelf", new URLSearchParams("series=12"), KINDS, [])).toBe("/shelf");
  });
});
