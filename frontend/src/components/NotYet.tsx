/** 中身をまだ作っていない画面に出す（作り終わったら消す） */
export function NotYet({ milestone }: { milestone: string }) {
  return <p className="py-12 text-center text-sm text-fg-3">この画面の中身は {milestone} で作ります</p>;
}
