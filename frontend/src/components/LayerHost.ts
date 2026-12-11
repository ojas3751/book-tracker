"use client";

import { createContext } from "react";

/**
 * 重ねて開くページ（LayerPanels）と、画面の枠（AppShell）をつなぐ。
 * - root：ページを出す場所。画面の中身（一覧）の外に置き、スマホでは中身だけを inert にできるようにする
 * - setOpen：ページを開いているかを枠に知らせる。枠は、PC では中身を狭くし、スマホでは中身を操作できないようにする
 */
export type LayerHost = { root: HTMLElement | null; setOpen: (open: boolean) => void };

export const LayerHostContext = createContext<LayerHost | null>(null);
