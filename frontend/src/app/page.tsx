"use client";

import { useEffect, useState } from "react";
import { api } from "@/lib/api/client";

// 雛形の確認用の画面。Rails の API（/api/health）を呼んで、つながっているかを出す。
// 本棚などの本当の画面は M1 から作る。
type Status =
  | { kind: "loading" }
  | { kind: "ok" }
  | { kind: "db-unavailable" }
  | { kind: "unreachable" };

export default function Home() {
  const [status, setStatus] = useState<Status>({ kind: "loading" });

  useEffect(() => {
    api
      .GET("/api/health")
      .then(({ data, response }) => {
        if (data?.status === "ok") {
          setStatus({ kind: "ok" });
        } else if (response.status === 503) {
          setStatus({ kind: "db-unavailable" });
        } else {
          setStatus({ kind: "unreachable" });
        }
      })
      .catch(() => setStatus({ kind: "unreachable" }));
  }, []);

  const message = {
    loading: "確認しています…",
    ok: "Rails と DB につながっています",
    "db-unavailable": "Rails にはつながりましたが、DB につながりません",
    unreachable: "Rails につながりません",
  }[status.kind];

  return (
    <main className="flex flex-1 flex-col items-center justify-center gap-4 p-8">
      <h1 className="text-2xl font-bold">book-tracker</h1>
      <p data-status={status.kind}>{message}</p>
    </main>
  );
}
