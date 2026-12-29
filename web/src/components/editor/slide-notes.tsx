"use client";

import { useState, type KeyboardEvent, type MouseEvent } from "react";
import { NotesText } from "@/components/presentation/notes-text";
import { sourceOffset, toggleMarker } from "@/lib/notes-markup";
import { edit, useCanEdit } from "@/state/deck-store";
import { useCurrentSlide, useSlideIndex } from "@/state/editor-store";
import { minSlideHeight, useLayout } from "@/state/layout-store";

export function SlideNotes() {
    const slide = useCurrentSlide();
    const canEdit = useCanEdit();
    const height = useLayout((state) => state.notesHeight);
    return (
        <section
            className="flex flex-none flex-col gap-1 bg-panel px-4 py-3"
            style={{ height, maxHeight: `calc(100% - ${minSlideHeight}px)` }}
        >
            <h2 className="text-xs font-semibold text-muted">Notizen</h2>
            {/* A new element per slide, so editing ends and long notes start at the top. */}
            {slide && <NotesField key={slide.id} slideID={slide.id} notes={slide.notes} canEdit={canEdit} />}
        </section>
    );
}

/** Shows the notes formatted; a click turns them into plain text with the Markdown characters for editing. */
function NotesField({ slideID, notes, canEdit }: { slideID: string; notes: string; canEdit: boolean }) {
    const [start, setStart] = useState<{ caret: number; scrollTop: number } | null>(null);
    const index = useSlideIndex();

    if (start && canEdit) {
        return (
            <textarea
                ref={(field) => {
                    if (!field || field === document.activeElement) return;
                    field.focus({ preventScroll: true });
                    field.setSelectionRange(start.caret, start.caret);
                    field.scrollTop = start.scrollTop;
                }}
                aria-label="Notizen"
                className="flex-1 resize-none leading-normal outline-none"
                placeholder="Sprechernotizen zu dieser Folie …"
                value={notes}
                onBlur={() => setStart(null)}
                onKeyDown={formatWithKeys}
                onChange={(event) => {
                    const text = event.target.value;
                    edit((project) => {
                        project.slides[index].notes = text;
                    }, `notes-${slideID}`);
                }}
            />
        );
    }

    const startEditing = (event: MouseEvent<HTMLElement>) => {
        // Text can still be selected for copying.
        if (!canEdit || !getSelection()?.isCollapsed) return;
        const view = event.currentTarget;
        setStart({ caret: clickedOffset(view, event, notes), scrollTop: view.scrollTop });
    };
    return (
        <div
            data-testid="slide-notes"
            role={canEdit ? "button" : undefined}
            aria-label={canEdit ? "Notizen bearbeiten" : undefined}
            tabIndex={0}
            className={`min-h-0 flex-1 overflow-y-auto leading-normal whitespace-pre-wrap outline-none
                focus-visible:ring-1 focus-visible:ring-accent ${canEdit ? "cursor-text" : ""} ${notes ? "" : "text-muted"}`}
            onClick={startEditing}
            onKeyDown={(event) => {
                if (!canEdit || event.key !== "Enter" || event.metaKey || event.ctrlKey) return;
                event.preventDefault();
                setStart({ caret: notes.length, scrollTop: event.currentTarget.scrollTop });
            }}
        >
            {notes ? (
                <NotesText text={notes} />
            ) : canEdit ? (
                "Sprechernotizen zu dieser Folie …"
            ) : (
                "Keine Notizen"
            )}
        </div>
    );
}

function clickedOffset(view: HTMLElement, event: MouseEvent, notes: string): number {
    const position = document.caretPositionFromPoint?.(event.clientX, event.clientY);
    if (!position || !view.contains(position.offsetNode)) return notes.length;
    const range = document.createRange();
    range.setStart(view, 0);
    range.setEnd(position.offsetNode, position.offset);
    return sourceOffset(notes, range.toString());
}

/** ⌘B and ⌘I, or Ctrl on other computers. */
function formatWithKeys(event: KeyboardEvent<HTMLTextAreaElement>) {
    if (!(event.metaKey || event.ctrlKey) || event.altKey || event.shiftKey) return;
    const marker = { b: "**", i: "*" }[event.key.toLowerCase()];
    if (!marker) return;
    event.preventDefault();
    const field = event.currentTarget;
    const change = toggleMarker(field.value, field.selectionStart, field.selectionEnd, marker);
    field.setSelectionRange(change.from, change.to);
    // Outdated, but the only way that keeps the browser's own undo in the field.
    document.execCommand("insertText", false, change.text);
    field.setSelectionRange(change.selection[0], change.selection[1]);
}
