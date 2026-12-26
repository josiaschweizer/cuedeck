"use client";

import { createContext } from "react";

/** What live blocks show; the editor and a running presentation provide different values. */
export interface BlockContextValue {
    timerText: (id: string | undefined) => string;
    /** Stopped seconds, or null. */
    result: (id: string | undefined) => number | null;
    sourceTitle: (id: string | undefined) => string;
}

export const BlockContext = createContext<BlockContextValue>({
    timerText: () => "0:00",
    result: () => null,
    sourceTitle: () => "Bildschirm",
});
