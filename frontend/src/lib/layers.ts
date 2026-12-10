// 重ねて開くページ（シリーズページ、ブックページなど。要件定義書 4.7）を、URL で表す（7.3）。
// 例：/shelf?series=12&book=34 は、本棚の上にシリーズ 12 を開き、その上にブック 34 を重ねている。
// 静的に書き出すので、ページごとの URL は作れない。一覧の URL に番号を付けて開く

/** 重ねるのは2枚まで（シリーズページ → ブックページ） */
export const MAX_LAYERS = 2;

/** 重ねて開いているページ1枚。kind は URL に付ける名前（series、book など） */
export type Layer = { kind: string; id: string };

const ID_PATTERN = /^[1-9][0-9]*$/;

/**
 * URL の ? 以降から、重ねて開いているページを、下から順に並べる。
 * kinds は、その画面で重ねられるものを、下に来るものから順に並べる（本棚なら series、book）。
 * 番号の形でない値（手で書き換えた URL など）は、開いていないものとして扱う
 */
export function layersFromParams(params: URLSearchParams, kinds: readonly string[]): Layer[] {
  const layers: Layer[] = [];
  for (const kind of kinds) {
    const id = params.get(kind);
    if (id && ID_PATTERN.test(id)) layers.push({ kind, id });
  }
  return layers.slice(0, MAX_LAYERS);
}

/** 重ねて開くページを layers にした URL。ほかの値（検索の条件など）はそのまま残す */
export function urlWithLayers(
  pathname: string,
  params: URLSearchParams,
  kinds: readonly string[],
  layers: readonly Layer[],
): string {
  const next = new URLSearchParams(params);
  for (const kind of kinds) next.delete(kind);
  for (const layer of layers) next.set(layer.kind, layer.id);
  const query = next.toString();
  return query ? `${pathname}?${query}` : pathname;
}
