"use client";

import { useRef, type PointerEvent } from "react";
import { defaultNotesHeight, minNotesHeight, minSlideHeight, setNotesHeight, useLayout } from "@/state/layout-store";

/** Line between slide and notes. Dragging or ↑ ↓ change the height of the notes, a double click resets it. */
export function NotesDivider() {
    const height = useLayout((state) => state.notesHeight);
    const drag = useRef<{ y: number; height: number } | null>(null);

    function resize(divider: HTMLElement, target: number) {
        const available = (divider.parentElement?.clientHeight ?? 0) - minSlideHeight;
        setNotesHeight(Math.max(minNotesHeight, Math.min(target, available)));
    }
    /** Can be lower than the stored height when the window is small. */
    const shownHeight = (divider: HTMLElement) =>
        divider.nextElementSibling?.getBoundingClientRect().height ?? defaultNotesHeight;
    const stop = () => (drag.current = null);

    return (
        <div
            role="separator"
            aria-orientation="horizontal"
            aria-label="Grösse der Notizen"
            aria-valuenow={height}
            aria-valuemin={minNotesHeight}
            title="Ziehen ändert die Grösse der Notizen, Doppelklick setzt sie zurück"
            tabIndex={0}
            className="group relative z-10 -my-1 flex h-2.5 flex-none cursor-row-resize touch-none items-center outline-none"
            // Notes that are being edited keep the focus.
            onMouseDown={(event) => event.preventDefault()}
            onPointerDown={(event: PointerEvent<HTMLDivElement>) => {
                if (event.button !== 0) return;
                event.currentTarget.setPointerCapture(event.pointerId);
                drag.current = { y: event.clientY, height: shownHeight(event.currentTarget) };
            }}
            onPointerMove={(event) => {
                if (drag.current) resize(event.currentTarget, drag.current.height + drag.current.y - event.clientY);
            }}
            onPointerUp={stop}
            onPointerCancel={stop}
            onDoubleClick={() => setNotesHeight(defaultNotesHeight)}
            onKeyDown={(event) => {
                const step = { ArrowUp: 20, ArrowDown: -20 }[event.key];
                if (!step) return;
                event.preventDefault();
                resize(event.currentTarget, shownHeight(event.currentTarget) + step);
            }}
        >
            <div className="h-px w-full bg-line group-hover:h-0.5 group-hover:bg-accent group-focus-visible:h-0.5 group-focus-visible:bg-accent group-active:h-0.5 group-active:bg-accent" />
            <div className="absolute left-1/2 h-1 w-10 -translate-x-1/2 rounded-full bg-muted group-hover:bg-accent" />
        </div>
    );
}
