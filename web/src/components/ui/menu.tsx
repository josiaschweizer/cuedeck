"use client";

import { useEffect, useEffectEvent, useLayoutEffect, useRef } from "react";

export interface MenuItem {
    title: string;
    disabled?: boolean;
    run: () => void;
}

export interface MenuRequest {
    x: number;
    y: number;
    items: MenuItem[];
}

/** Popup menu at a viewport position; closes on a choice, Esc or a click outside. */
export function Menu({ x, y, items, onClose }: MenuRequest & { onClose: () => void }) {
    const ref = useRef<HTMLDivElement>(null);
    const close = useEffectEvent(onClose);

    useLayoutEffect(() => {
        const menu = ref.current;
        if (!menu) return;
        menu.style.left = `${Math.max(4, Math.min(x, innerWidth - menu.offsetWidth - 8))}px`;
        menu.style.top = `${Math.max(4, Math.min(y, innerHeight - menu.offsetHeight - 8))}px`;
        menu.querySelector<HTMLButtonElement>("button:not(:disabled)")?.focus();
    }, [x, y]);

    useEffect(() => {
        const pointerdown = (event: PointerEvent) => {
            if (!ref.current?.contains(event.target as Node)) close();
        };
        const keydown = (event: KeyboardEvent) => {
            if (event.key !== "Escape") return;
            event.stopPropagation();
            close();
        };
        addEventListener("pointerdown", pointerdown, true);
        addEventListener("keydown", keydown, true);
        return () => {
            removeEventListener("pointerdown", pointerdown, true);
            removeEventListener("keydown", keydown, true);
        };
    }, []);

    return (
        <div
            ref={ref}
            role="menu"
            className="fixed z-40 flex flex-col rounded-lg border border-line bg-panel p-1 shadow-xl"
        >
            {items.map(({ title, disabled, run }) => (
                <button
                    key={title}
                    type="button"
                    role="menuitem"
                    disabled={disabled}
                    className="rounded px-3 py-1.5 text-left enabled:hover:bg-control disabled:opacity-40"
                    onClick={() => {
                        onClose();
                        run();
                    }}
                >
                    {title}
                </button>
            ))}
        </div>
    );
}
