"use client";

import { edit } from "@/state/deck-store";
import { useCurrentSlide, useSlideIndex } from "@/state/editor-store";

export function SlideNotes() {
    const slide = useCurrentSlide();
    const index = useSlideIndex();
    return (
        <label className="flex h-32 flex-none flex-col gap-1 border-t border-line bg-panel px-3 py-2">
            <span className="text-muted">Notizen</span>
            <textarea
                className="flex-1 resize-none outline-none"
                placeholder="Sprechernotizen zu dieser Folie …"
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
