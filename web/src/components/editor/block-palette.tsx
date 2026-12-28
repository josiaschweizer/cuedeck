"use client";

import { Plus } from "lucide-react";
import { Button } from "@/components/ui/button";
import { blockTypes } from "@/lib/block-types";
import { addBlock } from "@/state/editor-store";

const dragPrefix = "cuedeck-block:";

/** The block type of a dropped text, or null for any other text. */
export function droppedBlockType(data: DataTransfer): string | null {
    const text = data.getData("text/plain");
    const type = text.startsWith(dragPrefix) ? text.slice(dragPrefix.length) : "";
    return Object.hasOwn(blockTypes, type) ? type : null;
}

export function BlockPalette({ isDisabled }: { isDisabled: boolean }) {
    return (
        <div className="flex flex-wrap items-center gap-2 px-6 pt-4 pb-1">
            {Object.entries(blockTypes).map(([type, { title }]) => (
                <Button
                    key={type}
                    draggable={!isDisabled}
                    disabled={isDisabled}
                    title={`${title} hinzufügen: klicken oder auf die Folie ziehen`}
                    onClick={() => addBlock(type)}
                    onDragStart={(event) => event.dataTransfer.setData("text/plain", dragPrefix + type)}
                >
                    <Plus size={14} />
                    {title}
                </Button>
            ))}
            <span className="ml-1 text-xs text-muted">Klicken oder auf die Folie ziehen</span>
        </div>
    );
}
