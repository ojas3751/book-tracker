import type { components } from "./api/schema";

// 登録内容の入力欄の値と、API に送る形への変換（要件定義書 3.1 の初期値の表、3.2、3.5）

export type Draft = components["schemas"]["RegistrationDraft"];
export type SeriesOption = components["schemas"]["SeriesOption"];
export type Tag = components["schemas"]["TagList"]["tags"][number];
export type UserBookInput = components["schemas"]["UserBookInput"];
export type SeriesChoice = Draft["initial"]["series_choice"];
export type Format = Draft["initial"]["preferred_format"];
export type PurchaseStatus = UserBookInput["purchase_status"];
export type ReadStatus = NonNullable<UserBookInput["read_status"]>;
export type MediaType = NonNullable<UserBookInput["media_type"]>;

/** 巻数の上限（Rails の TitleVolume::MAX_VOLUME と同じ） */
const MAX_VOLUME = 9999;

/** 入力欄の値。null の項目は「利用者が触っていない」で、選んでいるシリーズに合わせた初期値を出す */
export type RegistrationValues = {
  seriesChoice: SeriesChoice;
  seriesId: number | null;
  newName: string;
  volume: string;
  tracking: boolean | null;
  format: Format | null;
  purchase: PurchaseStatus;
  read: ReadStatus;
  media: MediaType | null;
  /** 購入場所。undefined は触っていない、null は「選んでください」を選んだ */
  store: number | null | undefined;
  tagIds: number[];
};

export function initialValues({ initial }: Draft): RegistrationValues {
  return {
    seriesChoice: initial.series_choice,
    seriesId: initial.series_id,
    newName: initial.new_series_name,
    volume: initial.volume === null ? "" : String(initial.volume),
    tracking: null,
    format: null,
    purchase: "planned",
    read: "tsundoku",
    media: null,
    store: undefined,
    tagIds: [],
  };
}

/**
 * シリーズの選び方を変える。「新刊を追う」と「追う判型」はシリーズごとの設定なので、触った値は持ち越さない
 * （持ち越すと、選び直したシリーズの設定を、前のシリーズの値で上書きしてしまう）
 */
export function chooseSeries(
  values: RegistrationValues,
  seriesChoice: SeriesChoice,
  seriesId: number | null,
): RegistrationValues {
  return { ...values, seriesChoice, seriesId, tracking: null, format: null };
}

/** 画面に出す値。触っていない項目は、選んでいるシリーズから決める */
export function shownValues(values: RegistrationValues, draft: Draft) {
  const series =
    values.seriesChoice === "existing" ? draft.series.find((one) => one.id === values.seriesId) : undefined;
  const last = series?.last_purchase;

  return {
    series,
    tracking: values.tracking ?? series?.tracking ?? draft.initial.tracking,
    format: values.format ?? series?.preferred_format ?? draft.initial.preferred_format,
    // 同じシリーズで最後に購入した本の値。なければ、紙媒体と、空の購入場所
    media: values.media ?? last?.media_type ?? "paper",
    store: values.store !== undefined ? values.store : (last?.store_tag_id ?? null),
  };
}

/** API に送る形にする。足りない項目や誤りがあれば、画面に出す文を返す */
export function toInput(values: RegistrationValues, draft: Draft): { input: UserBookInput } | { problem: string } {
  const shown = shownValues(values, draft);
  const purchased = values.purchase === "purchased";
  const { seriesChoice } = values;

  if (purchased && shown.store === null) return { problem: "購入場所を選んでください" };
  if (seriesChoice === "existing" && !shown.series) return { problem: "シリーズを選んでください" };
  if (seriesChoice === "new" && !values.newName.trim()) return { problem: "シリーズの表示名を入れてください" };

  const volume = values.volume.normalize("NFKC").trim();
  const number = volume === "" ? null : Number(volume);
  if (seriesChoice !== "none" && volume !== "" && !(/^\d+$/.test(volume) && Number(volume) <= MAX_VOLUME)) {
    return { problem: `巻数は0〜${MAX_VOLUME}の数字で入れてください` };
  }

  // 既存のシリーズの設定は、変えたものだけを送る（送らなければ、Rails はそのままにする）
  const changed = <T>(value: T, current: T | undefined) =>
    seriesChoice === "new" || (seriesChoice === "existing" && value !== current) ? value : null;

  return {
    input: {
      isbn: draft.book.isbn,
      series_id: shown.series?.id ?? null,
      new_series_name: seriesChoice === "new" ? values.newName.trim() : null,
      tracking: changed(shown.tracking, shown.series?.tracking),
      preferred_format: changed(shown.format, shown.series?.preferred_format),
      volume: seriesChoice === "none" ? null : number,
      purchase_status: values.purchase,
      read_status: purchased ? values.read : null,
      media_type: purchased ? shown.media : null,
      store_tag_id: purchased ? shown.store : null,
      tag_ids: values.tagIds,
    },
  };
}
