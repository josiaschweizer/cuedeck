"use client";

import { edit, useCanEdit } from "@/state/deck-store";
import { useCurrentSlide, useSlideIndex } from "@/state/editor-store";

export function SlideNotes() {
    const slide = useCurrentSlide();
    const index = useSlideIndex();
    const canEdit = useCanEdit();
    return (
        <label className="flex h-32 flex-none flex-col gap-1 border-t border-line bg-panel px-4 py-3">
            <span className="text-xs font-semibold text-muted">Notizen</span>
            <textarea
                className="flex-1 resize-none outline-none"
                placeholder={canEdit ? "Sprechernotizen zu dieser Folie …" : "Keine Notizen"}
                readOnly={!canEdit}
                disabled={!slide}
                value={slide?.notes ?? ""}
                onChange={(event) => {
                    const notes = event.target.value;
                    edit((project) => {
                        project.slides[index].notes = notes;
                    }, `notes-${slide?.id}`);
                }}
            />
        </label>
    );
}
