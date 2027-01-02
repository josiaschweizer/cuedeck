"use client";

import { Plus } from "lucide-react";
import { blockPresets, isPreset } from "@/blocks/registry";
import { Button } from "@/components/ui/button";
import { addBlock } from "@/state/editor-store";

const dragPrefix = "cuedeck-block:";

/** The preset of a dropped text, or null for any other text. */
export function droppedPreset(data: DataTransfer): string | null {
    const text = data.getData("text/plain");
    const id = text.startsWith(dragPrefix) ? text.slice(dragPrefix.length) : "";
    return isPreset(id) ? id : null;
}

export function BlockPalette({ isDisabled }: { isDisabled: boolean }) {
    return (
        <div className="flex flex-wrap items-center gap-2 px-6 pt-4 pb-1">
            {blockPresets.map(({ id, title }) => (
                <Button
                    key={id}
                    draggable={!isDisabled}
                    disabled={isDisabled}
                    title={`${title} hinzufügen: klicken oder auf die Folie ziehen`}
                    onClick={() => addBlock(id)}
                    onDragStart={(event) => event.dataTransfer.setData("text/plain", dragPrefix + id)}
                >
                    <Plus size={14} />
                    {title}
                </Button>
            ))}
            <span className="ml-1 text-xs text-muted">Klicken oder auf die Folie ziehen</span>
        </div>
    );
}
