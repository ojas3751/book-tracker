"use client";

import { type ReactNode, useId, useState } from "react";
import { Button } from "@/components/Button";
import { Cover } from "@/components/Cover";
import { useErrorDialog } from "@/components/ErrorDialog";
import { FieldLabel, Input } from "@/components/Input";
import { LoadError } from "@/components/LoadError";
import { useToast } from "@/components/Toast";
import { api } from "@/lib/api/client";
import { request } from "@/lib/api/request";
import { FORMAT_LABELS, bookMeta } from "@/lib/bookSearch";
import {
  type Draft,
  type Format,
  type Tag,
  chooseSeries,
  initialValues,
  shownValues,
  toInput,
} from "@/lib/registration";
import { useLoad } from "@/lib/useLoad";

// 登録内容の入力（要件定義書 3.1、3.2）。本の登録の検索結果に重ねて開く（4.7）。
// 並びと言葉はモック（mock/app.js の regFormHTML）と同じ

export type Registered = { isbn: string; title: string; userBookId: number };

type Props = { isbn: string; onRegistered: (registered: Registered) => void; onCancel: () => void };

const SERIES_CHOICES = [
  { value: "existing", label: "既存のシリーズ" },
  { value: "new", label: "新しく作る" },
  { value: "none", label: "なし" },
] as const;

const FORMATS: readonly { value: Format; label: string }[] = [
  { value: "any", label: "すべて" },
  ...(["tankobon", "bunko", "shinsho", "comic"] as const).map((value) => ({ value, label: FORMAT_LABELS[value] })),
];

const PURCHASES = [
  { value: "purchased", label: "購入済み" },
  { value: "planned", label: "購入予定" },
  { value: "skip", label: "買わない" },
] as const;

const READS = [
  { value: "tsundoku", label: "積読" },
  { value: "reading", label: "読書中" },
  { value: "finished", label: "読了" },
] as const;

const MEDIA = [
  { value: "paper", label: "紙媒体" },
  { value: "ebook", label: "電子書籍" },
] as const;

const SELECT = "h-[38px] w-full rounded-lg border border-line bg-surface px-2 text-sm text-fg";

export function RegistrationForm(props: Props) {
  const loaded = useLoad(async () => {
    const [draft, { tags }] = await Promise.all([
      request(() => api.GET("/api/registration_draft", { params: { query: { isbn: props.isbn } } })),
      request(() => api.GET("/api/tags")),
    ]);
    return { draft, tags };
  });

  if (loaded.status === "loading") {
    return (
      <p role="status" className="px-4 py-12 text-center text-fg-2">
        本の情報を確かめています…
        <br />
        <span className="text-xs">10秒ほどかかることがあります</span>
      </p>
    );
  }
  if (loaded.status === "error") return <LoadError error={loaded.error} onRetry={loaded.reload} />;
  return <Form {...props} draft={loaded.data.draft} tags={loaded.data.tags} />;
}

function Form({ draft, tags, onRegistered, onCancel }: Props & { draft: Draft; tags: Tag[] }) {
  const id = useId();
  const [values, setValues] = useState(() => initialValues(draft));
  const [state, setState] = useState<"editing" | "sending" | "done">("editing");
  const showError = useErrorDialog();
  const showToast = useToast();

  const { book } = draft;
  const shown = shownValues(values, draft);
  const stores = tags.filter((tag) => tag.kind === "store");
  const generals = tags.filter((tag) => tag.kind === "general");
  const set = (next: Partial<typeof values>) => setValues((current) => ({ ...current, ...next }));

  async function register() {
    const result = toInput(values, draft);
    if ("problem" in result) {
      showToast(result.problem);
      return;
    }

    setState("sending");
    try {
      const created = await request(() => api.POST("/api/user_books", { body: result.input }));
      setState("done");
      onRegistered({ isbn: book.isbn, title: book.title, userBookId: created.user_book_id });
    } catch (thrown) {
      setState("editing");
      showError(thrown, "登録できませんでした");
    }
  }

  const top = (
    <div className="grid grid-cols-[56px_1fr] items-start gap-3 wrap-anywhere">
      <Cover title={book.title} volume={draft.initial.volume} url={null} size="sm" />
      <div className="min-w-0">
        <p className="text-sm font-semibold">{book.title}</p>
        <p className="mt-1 text-xs text-fg-2">{bookMeta(book)}</p>
      </div>
    </div>
  );

  if (draft.user_book_id !== null) {
    return (
      <>
        {top}
        <p className="mt-6 text-sm text-fg-2">この本はすでに登録されています</p>
      </>
    );
  }

  return (
    <>
      {top}

      <SectionHead>シリーズ</SectionHead>
      <Choices
        legend="シリーズの選び方"
        hideLegend
        options={SERIES_CHOICES}
        value={values.seriesChoice}
        onChange={(choice) => setValues((current) => chooseSeries(current, choice, current.seriesId))}
        disabled={draft.series.length === 0 ? "existing" : undefined}
      />
      {values.seriesChoice === "existing" && (
        <select
          aria-label="シリーズ"
          value={values.seriesId ?? ""}
          onChange={(e) =>
            setValues((current) => chooseSeries(current, "existing", e.target.value ? Number(e.target.value) : null))
          }
          className={`mb-4 ${SELECT}`}
        >
          <option value="">選んでください</option>
          {draft.series.map((series) => (
            <option key={series.id} value={series.id}>
              {series.name}
            </option>
          ))}
        </select>
      )}
      {values.seriesChoice === "new" && (
        <Field label="シリーズの表示名" htmlFor={`${id}name`}>
          <Input
            id={`${id}name`}
            maxLength={255}
            autoComplete="off"
            value={values.newName}
            onChange={(e) => set({ newName: e.target.value })}
          />
        </Field>
      )}
      {values.seriesChoice !== "none" && (
        <>
          <Field label="巻数" htmlFor={`${id}volume`}>
            <Input
              id={`${id}volume`}
              inputMode="numeric"
              maxLength={4}
              autoComplete="off"
              className="max-w-[120px]"
              value={values.volume}
              onChange={(e) => set({ volume: e.target.value })}
            />
          </Field>
          <div className="mb-4 flex flex-col items-start gap-1.5">
            <span className="text-xs font-semibold text-fg-2">新刊を追う</span>
            <span className="flex items-center gap-2.5">
              <Switch label="新刊を追う" checked={shown.tracking} onChange={(tracking) => set({ tracking })} />
              <span aria-hidden="true">{shown.tracking ? "追う" : "追わない"}</span>
            </span>
          </div>
          <Choices legend="追う判型" options={FORMATS} value={shown.format} onChange={(format) => set({ format })} />
          {values.seriesChoice === "existing" && (
            <p className="-mt-2 mb-4 text-xs text-fg-3">「新刊を追う」と「追う判型」は、シリーズの設定として保存されます</p>
          )}
        </>
      )}

      <SectionHead>ステータス</SectionHead>
      <Choices legend="購入状況" options={PURCHASES} value={values.purchase} onChange={(purchase) => set({ purchase })} />
      {values.purchase === "purchased" && (
        <>
          <Choices legend="読書状態" options={READS} value={values.read} onChange={(read) => set({ read })} />
          <Choices legend="媒体" required options={MEDIA} value={shown.media} onChange={(media) => set({ media })} />
          <Field label="購入場所" required htmlFor={`${id}store`}>
            <select
              id={`${id}store`}
              value={shown.store ?? ""}
              onChange={(e) => set({ store: e.target.value ? Number(e.target.value) : null })}
              className={SELECT}
            >
              <option value="">選んでください</option>
              {stores.map((tag) => (
                <option key={tag.id} value={tag.id}>
                  {tag.name}
                </option>
              ))}
            </select>
          </Field>
        </>
      )}
      {/* タグの追加は設定（M6）。選べるタグが無いうちは、欄を出さない */}
      {generals.length > 0 && (
        <fieldset className="mb-4">
          <legend className="mb-1.5 text-xs font-semibold text-fg-2">タグ</legend>
          <div className="flex flex-wrap gap-1.5">
            {generals.map((tag) => (
              <Chip
                key={tag.id}
                type="checkbox"
                checked={values.tagIds.includes(tag.id)}
                onChange={() =>
                  set({
                    tagIds: values.tagIds.includes(tag.id)
                      ? values.tagIds.filter((one) => one !== tag.id)
                      : [...values.tagIds, tag.id],
                  })
                }
              >
                {tag.name}
              </Chip>
            ))}
          </div>
        </fieldset>
      )}

      <div className="mt-2 flex justify-end gap-2">
        <Button onClick={onCancel}>キャンセル</Button>
        <Button variant="primary" disabled={state !== "editing"} onClick={register}>
          {state === "editing" ? "登録" : state === "sending" ? "登録しています…" : "登録しました"}
        </Button>
      </div>
    </>
  );
}

function SectionHead({ children }: { children: ReactNode }) {
  return <h3 className="mt-6 mb-2.5 text-[15px] font-bold">{children}</h3>;
}

function Required() {
  return <span className="ml-1.5 text-[10px] font-bold text-danger">必須</span>;
}

function Field({
  label,
  htmlFor,
  required,
  children,
}: {
  label: string;
  htmlFor: string;
  required?: boolean;
  children: ReactNode;
}) {
  return (
    <div className="mb-4 flex flex-col gap-1.5">
      <span>
        <FieldLabel htmlFor={htmlFor}>{label}</FieldLabel>
        {required && <Required />}
      </span>
      {children}
    </div>
  );
}

/** いくつかの中から1つを選ぶ。見た目はモックの .choice と .chip、中身はラジオボタン（要件定義書 3.2） */
function Choices<V extends string>({
  legend,
  hideLegend,
  required,
  options,
  value,
  onChange,
  disabled,
}: {
  legend: string;
  /** 見出し（「シリーズ」など）がすぐ上にあるときは、読み上げだけにする */
  hideLegend?: boolean;
  required?: boolean;
  options: readonly { value: V; label: string }[];
  value: V;
  onChange: (value: V) => void;
  /** 選べない値 */
  disabled?: V;
}) {
  const name = useId();

  return (
    <fieldset className="mb-4">
      <legend className={hideLegend ? "sr-only" : "mb-1.5 text-xs font-semibold text-fg-2"}>
        {legend}
        {required && <Required />}
      </legend>
      <div className="flex flex-wrap gap-1.5">
        {options.map((option) => (
          <Chip
            key={option.value}
            type="radio"
            name={name}
            checked={option.value === value}
            disabled={option.value === disabled}
            onChange={() => onChange(option.value)}
          >
            {option.label}
          </Chip>
        ))}
      </div>
    </fieldset>
  );
}

function Chip({
  children,
  ...input
}: {
  type: "radio" | "checkbox";
  name?: string;
  checked: boolean;
  disabled?: boolean;
  onChange: () => void;
  children: ReactNode;
}) {
  return (
    <label className="relative max-w-full">
      <input className="peer sr-only" {...input} />
      <span className="flex min-h-8 cursor-pointer items-center rounded-full border border-line bg-surface px-3 text-[13px] text-fg-2 wrap-anywhere peer-checked:border-accent peer-checked:bg-accent peer-checked:text-on-accent peer-focus-visible:outline-2 peer-focus-visible:outline-offset-2 peer-focus-visible:outline-accent peer-disabled:cursor-default peer-disabled:opacity-50">
        {children}
      </span>
    </label>
  );
}

/** オンとオフの切り替え（モックの .toggle） */
function Switch({ label, checked, onChange }: { label: string; checked: boolean; onChange: (next: boolean) => void }) {
  return (
    <button
      type="button"
      role="switch"
      aria-checked={checked}
      aria-label={label}
      onClick={() => onChange(!checked)}
      className="group relative h-[26px] w-[46px] flex-none cursor-pointer rounded-full bg-star-off aria-checked:bg-accent"
    >
      <span className="absolute top-[3px] left-[3px] size-5 rounded-full bg-on-cover transition-[translate] duration-150 group-aria-checked:translate-x-5" />
    </button>
  );
}
