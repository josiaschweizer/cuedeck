"use client";

import { useEffect, useMemo, useState, type KeyboardEvent, type RefObject } from "react";
import { SlideStage } from "@/components/stage/slide-stage";
import { backgroundOf, pictureOf, type Frame, type Slide } from "@/lib/project";
import type { Guide } from "@/lib/snapping";
import { useCanEdit, useDeck } from "@/state/deck-store";
import { deleteSelection, nudgeSelection, select, step, useEditor } from "@/state/editor-store";
import { BlockLayer } from "./block-layer";

/** Frame of a block while it is dragged; the deck changes only on release. */
export interface DragPreview {
    id: string;
    frame: Frame;
    guides: Guide[];
}

const moves: Record<string, [dx: number, dy: number]> = {
    ArrowLeft: [-1, 0],
    ArrowRight: [1, 0],
    ArrowUp: [0, -1],
    ArrowDown: [0, 1],
};

/** The current slide with its blocks to edit. Takes the keyboard focus for arrow keys. */
export function SlideCanvas({ slide, ref }: { slide: Slide; ref: RefObject<HTMLDivElement | null> }) {
    const bytes = useDeck((state) => pictureOf(slide, state.assets));
    const canEdit = useCanEdit();
    const selection = useEditor((state) => state.selection);
    const [preview, setPreview] = useState<DragPreview | null>(null);
    const blocks = useMemo(
        () =>
            preview
                ? slide.blocks.map((block) => (block.id === preview.id ? { ...block, ...preview.frame } : block))
                : slide.blocks,
        [slide.blocks, preview],
    );

    // Keys act on a new selection at once, also when it was made in the inspector or the palette.
    useEffect(() => {
        ref.current?.focus();
    }, [ref, selection]);

    /** Arrow keys move the selected block (⇧ in larger steps), otherwise they change slides. */
    function keydown(event: KeyboardEvent) {
        if (event.metaKey || event.ctrlKey || event.altKey) return;
        const { key } = event;
        if (selection && moves[key]) {
            const [dx, dy] = moves[key];
            const distance = event.shiftKey ? 10 : 1;
            nudgeSelection(dx * distance, dy * distance);
        } else if (selection && (key === "Backspace" || key === "Delete")) deleteSelection();
        else if (selection && key === "Escape") select(null);
        else if (["ArrowLeft", "ArrowUp", "PageUp"].includes(key)) step(-1);
        else if (["ArrowRight", "ArrowDown", "PageDown", " "].includes(key)) step(1);
        else return;
        event.preventDefault();
    }

    return (
        <div ref={ref} tabIndex={0} className="min-h-0 flex-1 px-6 pt-3 pb-5 outline-none" onKeyDown={keydown}>
            <div className="stage-fit flex size-full items-center justify-center">
                <div className="relative">
                    <SlideStage slideID={slide.id} bytes={bytes} background={backgroundOf(slide)} blocks={blocks} />
                    {canEdit && <BlockLayer blocks={blocks} guides={preview?.guides ?? []} onPreview={setPreview} />}
                </div>
            </div>
        </div>
    );
}
