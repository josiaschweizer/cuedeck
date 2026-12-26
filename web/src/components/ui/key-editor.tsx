"use client";

import { X } from "lucide-react";
import { useEffect, useEffectEvent, useState } from "react";
import {
    actionRef,
    displayKey,
    keyConflicts,
    keyNames,
    projectActions,
    setProjectKeys,
    type ProjectActionType,
} from "@/lib/keys";
import { edit, useDeck } from "@/state/deck-store";
import { useKeyBindings } from "@/state/key-bindings-store";
import { Button } from "./button";

const modifierKeys = ["Shift", "Control", "Alt", "Meta", "CapsLock"];

/** Waits for one key press; any click cancels. */
function KeyRecorder({ onKey, onCancel }: { onKey: (name: string) => void; onCancel: () => void }) {
    const finish = useEffectEvent((name: string | null) => (name ? onKey(name) : onCancel()));
    useEffect(() => {
        const keydown = (event: KeyboardEvent) => {
            if (modifierKeys.includes(event.key)) return;
            event.preventDefault();
            event.stopImmediatePropagation();
            const [name] = keyNames(event);
            if (name) finish(name);
        };
        const cancel = () => finish(null);
        addEventListener("keydown", keydown, true);
        addEventListener("pointerdown", cancel, true);
        return () => {
            removeEventListener("keydown", keydown, true);
            removeEventListener("pointerdown", cancel, true);
        };
    }, []);
    return <span className="rounded-md bg-selection px-2 py-0.5 text-white">Taste drücken …</span>;
}

interface KeyEditorProps {
    keys: string[];
    /** `actionRef` of the edited action, to find other uses of its keys. */
    self: string;
    onEdit: (keys: string[]) => void;
}

/** Keys of one action as removable chips; keys used elsewhere too are marked. */
export function KeyEditor({ keys, self, onEdit }: KeyEditorProps) {
    const [isRecording, setIsRecording] = useState(false);
    const bindings = useKeyBindings((state) => state.bindings);
    const project = useDeck((state) => (state.id ? state.project : null));
    return (
        <div className="flex flex-wrap justify-end gap-1">
            {keys.map((key) => {
                const conflicts = keyConflicts(bindings, project, key, self);
                return (
                    <span
                        key={key}
                        data-testid="key"
                        title={conflicts.length > 0 ? `Auch belegt für: ${conflicts.join(", ")}` : undefined}
                        className={`inline-flex items-center gap-1 rounded-md border pl-2 font-semibold
                            ${conflicts.length > 0 ? "border-warning text-warning" : "border-line"}`}
                    >
                        {displayKey(key)}
                        <button
                            type="button"
                            aria-label={`${displayKey(key)} entfernen`}
                            className="p-1 opacity-60 hover:opacity-100"
                            onClick={() => onEdit(keys.filter((other) => other !== key))}
                        >
                            <X size={12} />
                        </button>
                    </span>
                );
            })}
            {isRecording ? (
                <KeyRecorder
                    onCancel={() => setIsRecording(false)}
                    onKey={(name) => {
                        setIsRecording(false);
                        if (!keys.includes(name)) onEdit([...keys, name]);
                    }}
                />
            ) : (
                <Button className="py-0.5" onClick={() => setIsRecording(true)}>
                    + Taste
                </Button>
            )}
        </div>
    );
}

/** Keys of a project action, saved in the deck. */
export function ProjectKeyField({ title, type, id = "" }: { title: string; type: ProjectActionType; id?: string }) {
    const project = useDeck((state) => state.project);
    const action = projectActions(project).find((candidate) => candidate.type === type && candidate.id === id);
    return (
        <div className="flex items-center justify-between gap-2.5">
            <span>{title}</span>
            <KeyEditor
                keys={action?.keys ?? []}
                self={actionRef(type, id)}
                onEdit={(keys) => edit((copy) => setProjectKeys(copy, type, id, keys))}
            />
        </div>
    );
}
