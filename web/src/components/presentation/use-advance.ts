import { useCallback, useEffect, useEffectEvent, useRef } from "react";
import { seconds } from "@/lib/slide-motion";

/**
 * Goes on by itself some time after everything on the slide has ended. A pause keeps the time that is left. Returns how
 * many seconds are left, or null if nothing happens by itself.
 */
export function useAdvance(
    afterMs: number | undefined,
    /** When the last step ends. */
    restsAt: number,
    isPaused: boolean,
    /** Changes with the slide and its step; the time starts anew. */
    place: string,
    onAdvance: () => void,
): () => number | null {
    const advance = useEffectEvent(onAdvance);
    const endsAt = useRef<number | null>(null);
    const left = useRef({ place: "", seconds: 0 });

    useEffect(() => {
        if (afterMs === undefined || isPaused) return;
        const full = Math.max(afterMs, 0) / 1000;
        const remaining = left.current.place === place ? left.current.seconds : full;
        const end = Math.max(restsAt, seconds()) + remaining;
        endsAt.current = end;
        const timeout = setTimeout(() => advance(), (end - seconds()) * 1000);
        return () => {
            clearTimeout(timeout);
            endsAt.current = null;
            left.current = { place, seconds: Math.min(Math.max(end - seconds(), 0), full) };
        };
    }, [afterMs, restsAt, isPaused, place]);

    return useCallback(() => {
        const now = seconds();
        // Only counts down once everything has ended.
        return endsAt.current === null || now < restsAt ? null : Math.max(endsAt.current - now, 0);
    }, [restsAt]);
}
