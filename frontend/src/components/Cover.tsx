// 本の表紙。画像が無い本（NDL サーチで取った本はすべて）は、タイトルを書いた仮の表紙を出す（要件定義書 4.8）。
// 見た目はモック（mock/style.css の .cover）と同じ。タイトルは外にも文字で出すので、読み上げでは飛ばす

/** 仮の表紙の地の色（モックの mock/data.js と同じ）。白い文字を載せるので、表示の色によらず変えない */
const COLORS = [
  "#3b5b92", "#8c3b3b", "#2f6b4f", "#6b4f8c", "#a0622d", "#2d6f80",
  "#6f6f22", "#803060", "#4a4a4a", "#b0473a", "#356a9c", "#5d7d3a",
];

/** 同じタイトルは同じ色にする */
function colorOf(title: string): string {
  let hash = 0;
  for (const char of title) hash = (hash * 31 + (char.codePointAt(0) ?? 0)) >>> 0;
  return COLORS[hash % COLORS.length];
}

const FRAME = "relative aspect-[2/3] overflow-hidden rounded-[3px_6px_6px_3px] shadow-[0_1px_3px_rgb(0_0_0/0.18)]";

/** 仮の表紙の中の文字の大きさ。sm は幅 56px の小さい表紙（モックの .cover-sm） */
const TEXT = {
  md: { title: "line-clamp-5 text-[11px] pc:text-[13px]", volume: "text-xl pc:text-2xl" },
  sm: { title: "line-clamp-3 text-[8px]", volume: "text-xs" },
} as const;

export function Cover({
  title,
  volume,
  url,
  size = "md",
}: {
  title: string;
  volume: number | null;
  url: string | null;
  size?: keyof typeof TEXT;
}) {
  if (url) {
    // 静的な書き出しでは、Next.js の画像の最適化を使えない（要件定義書 7.3）
    // eslint-disable-next-line @next/next/no-img-element
    return <img src={url} alt="" loading="lazy" className={`w-full object-cover ${FRAME}`} />;
  }

  const color = colorOf(title);
  // 検索結果のグリッドでは、押せるボタンの中に置くので、div ではなく span にする
  return (
    <span
      aria-hidden="true"
      className={`flex flex-col justify-between p-[9%] text-on-cover ${FRAME}`}
      style={{ background: `linear-gradient(150deg, color-mix(in srgb, ${color} 78%, #fff), ${color} 70%)` }}
    >
      <span className={`leading-[1.3] font-bold break-all ${TEXT[size].title}`}>{title}</span>
      {volume !== null && (
        <span className={`self-end leading-none font-extrabold ${TEXT[size].volume}`}>{volume}</span>
      )}
    </span>
  );
}
