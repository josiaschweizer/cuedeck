"use client";

import { createContext } from "react";
import type { MediaBytes } from "@/lib/media";

/** What blocks show; the editor and a running presentation provide different values. */
export interface BlockContextValue {
    timerText: (id: string | undefined) => string;
    /** Stopped seconds, or null. */
    result: (id: string | undefined) => number | null;
    sourceTitle: (id: string | undefined) => string;
    /** Files of the presentation by path. */
    media: Record<string, MediaBytes>;
}

export const BlockContext = createContext<BlockContextValue>({
    timerText: () => "0:00",
    result: () => null,
    sourceTitle: () => "Bildschirm",
    media: {},
});
