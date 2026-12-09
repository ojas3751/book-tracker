"use client";

import { useRouter } from "next/navigation";
import { useEffect } from "react";
import { HOME_PATH } from "@/lib/navigation";

// 「/」を開いたら、ホーム（本棚）に移る。静的に書き出すので、サーバーで移す仕組み（redirect）は使えない。
// ログインしていなければ、移った先の本棚からログイン画面に移る
export default function RootPage() {
  const router = useRouter();
  useEffect(() => {
    router.replace(HOME_PATH);
  }, [router]);
  return null;
}
