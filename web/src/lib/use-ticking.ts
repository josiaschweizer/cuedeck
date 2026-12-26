"use client";

import { useSyncExternalStore } from "react";

const listeners = new Set<() => void>();
let ticker: ReturnType<typeof setInterval> | undefined;

/** One shared interval, so all views of a timer change at the same moment. */
function subscribe(listener: () => void) {
    listeners.add(listener);
    ticker ??= setInterval(() => listeners.forEach((run) => run()), 100);
    return () => {
        listeners.delete(listener);
        if (listeners.size > 0) return;
        clearInterval(ticker);
        ticker = undefined;
    };
}

/** A text that depends on the time; the component renders again only when the text changes. */
export const useTicking = (read: () => string) => useSyncExternalStore(subscribe, read, () => "");
