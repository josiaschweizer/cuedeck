"use client";

import { useRef, type PointerEvent as ReactPointerEvent } from "react";
import { blockTitle, definitionOf } from "@/blocks/registry";
import { frameStyle } from "@/blocks/shared/css";
import type { Block, Frame } from "@/lib/project";
import { resizeFrame, snapFrame, type Edges, type Guide } from "@/lib/snapping";
import { addBlock, select, updateBlock, useEditor } from "@/state/editor-store";
import { droppedPreset } from "./block-palette";
import type { DragPreview } from "./slide-canvas";

const snapDistance = 6;
const clickTolerance = 2;

const handles: { edges: Edges; style: string }[] = [
    { edges: { left: true, top: true }, style: "left-0 top-0 cursor-nwse-resize" },
    { edges: { top: true }, style: "left-1/2 top-0 cursor-ns-resize" },
    { edges: { right: true, top: true }, style: "left-full top-0 cursor-nesw-resize" },
    { edges: { right: true }, style: "left-full top-1/2 cursor-ew-resize" },
    { edges: { right: true, bottom: true }, style: "left-full top-full cursor-nwse-resize" },
    { edges: { bottom: true }, style: "left-1/2 top-full cursor-ns-resize" },
    { edges: { left: true, bottom: true }, style: "left-0 top-full cursor-nesw-resize" },
    { edges: { left: true }, style: "left-0 top-1/2 cursor-ew-resize" },
];

interface BlockLayerProps {
    blocks: Block[];
    guides: Guide[];
    onPreview: (preview: DragPreview | null) => void;
}

/** Outlines, handles and guides above the slide. Holding ⌥ while dragging turns snapping off. */
export function BlockLayer({ blocks, guides, onPreview }: BlockLayerProps) {
    const selection = useEditor((state) => state.selection);
    const layer = useRef<HTMLDivElement>(null);

    /** Moves (`edges` null) or resizes a block with a live preview; the edit is one undo step on release. */
    function drag(down: ReactPointerEvent, block: Block, edges: Edges | null) {
        const rect = layer.current?.getBoundingClientRect();
        if (down.button !== 0 || !rect) return;
        const { clientX, clientY } = down;
        const origin: Frame = { x: block.x, y: block.y, w: block.w, h: block.h };
        const others = blocks.filter(({ id }) => id !== block.id);
        let frame: Frame | null = null;

        const move = (event: PointerEvent) => {
            const dx = event.clientX - clientX;
            const dy = event.clientY - clientY;
            // A click only selects; without this, snapping could shift a block that was merely clicked.
            if (!frame && Math.hypot(dx, dy) < clickTolerance) return;
            const percentX = (dx / rect.width) * 100;
            const percentY = (dy / rect.height) * 100;
            frame = edges
                ? resizeFrame(origin, edges, percentX, percentY)
                : { ...origin, x: origin.x + percentX, y: origin.y + percentY };
            let shownGuides: Guide[] = [];
            if (!event.altKey) {
                const snapped = snapFrame(
                    frame,
                    others,
                    (snapDistance / rect.width) * 100,
                    (snapDistance / rect.height) * 100,
                    edges,
                );
                if (snapped.frame.w > 0 && snapped.frame.h > 0) ({ frame, guides: shownGuides } = snapped);
            }
            onPreview({ id: block.id, frame, guides: shownGuides });
        };
        const finish = (event: PointerEvent) => {
            removeEventListener("pointermove", move);
            removeEventListener("pointerup", finish);
            removeEventListener("pointercancel", finish);
            const final = frame;
            if (final && event.type === "pointerup") updateBlock(block.id, (target) => Object.assign(target, final));
            onPreview(null);
        };
        addEventListener("pointermove", move);
        addEventListener("pointerup", finish);
        addEventListener("pointercancel", finish);
    }

    return (
        <div
            ref={layer}
            className="absolute inset-0"
            onPointerDown={(event) => {
                if (event.target === event.currentTarget) select(null);
            }}
            onDragOver={(event) => {
                if (event.dataTransfer.types.includes("text/plain")) event.preventDefault();
            }}
            onDrop={(event) => {
                const preset = droppedPreset(event.dataTransfer);
                if (!preset) return;
                event.preventDefault();
                const rect = event.currentTarget.getBoundingClientRect();
                addBlock(
                    preset,
                    ((event.clientX - rect.left) / rect.width) * 100,
                    ((event.clientY - rect.top) / rect.height) * 100,
                );
            }}
        >
            {blocks.map((block) => {
                const isSelected = block.id === selection;
                return (
                    <div
                        key={block.id}
                        title={blockTitle(block)}
                        style={frameStyle(block)}
                        data-testid="outline"
                        className={`absolute min-h-1.5 min-w-1.5 cursor-move touch-none ${
                            isSelected
                                ? "border-2 border-selection"
                                : definitionOf(block)?.hasDashedOutline
                                  ? "border border-dashed border-white/60 hover:border-solid hover:border-selection"
                                  : "border border-transparent hover:border-selection"
                        }`}
                        onPointerDown={(event) => {
                            select(block.id);
                            drag(event, block, null);
                        }}
                    >
                        {isSelected &&
                            handles.map(({ edges, style }) => (
                                // The hit area is larger than the drawn square.
                                <span
                                    key={style}
                                    className={`absolute -m-2 grid size-4 touch-none place-items-center ${style}`}
                                    onPointerDown={(event) => {
                                        event.stopPropagation();
                                        drag(event, block, edges);
                                    }}
                                >
                                    <span className="size-2 border border-selection bg-white" />
                                </span>
                            ))}
                    </div>
                );
            })}
            {guides.map(({ axis, position }) => (
                <div
                    key={axis}
                    className={`pointer-events-none absolute bg-guide ${axis === "x" ? "inset-y-0 w-px" : "inset-x-0 h-px"}`}
                    style={{ [axis === "x" ? "left" : "top"]: `${position}%` }}
                />
            ))}
        </div>
    );
}
