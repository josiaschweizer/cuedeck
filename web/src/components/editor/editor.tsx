"use client";

import { useEffect, useEffectEvent, useMemo, useRef, useState, type DragEvent } from "react";
import { Presentation, blockedNotice, type PresentationStart } from "@/components/presentation/presentation";
import { BlockContext, type BlockContextValue } from "@/blocks/block-context";
import { SettingsDialog } from "@/components/ui/settings-dialog";
import { slotTitle } from "@/lib/project";
import { enterFullscreen, openProjectorWindow } from "@/lib/projector-window";
import { useDeckOpener } from "@/lib/use-deck-opener";
import { pauseRefresh } from "@/online/online-sync";
import {
    attempt,
    hasUnstoredChanges,
    redo,
    report,
    saveFile,
    storeNow,
    undo,
    useCanEdit,
    useDeck,
} from "@/state/deck-store";
import { duplicateSelection, goTo, select, useCurrentSlide, useEditor, useSlideIndex } from "@/state/editor-store";
import { BlockPalette } from "./block-palette";
import { Inspector } from "./inspector";
import { addSlideFiles, pickSlides } from "./slide-actions";
import { SlideCanvas } from "./slide-canvas";
import { SlideList } from "./slide-list";
import { NotesDivider } from "./notes-divider";
import { SlideNotes } from "./slide-notes";
import { Toolbar } from "./toolbar";
import { Button } from "../ui/button";

/** Editor window: slide list, slide with block palette and notes, inspector. */
export function Editor() {
    const name = useDeck((state) => state.name);
    const isDirty = useDeck((state) => state.isDirty);
    const status = useDeck((state) => state.status);
    const project = useDeck((state) => state.project);
    const results = useDeck((state) => state.results);
    const assets = useDeck((state) => state.assets);
    const canEdit = useCanEdit();
    const showsInspector = useEditor((state) => state.showsInspector);
    const index = useSlideIndex();
    const slide = useCurrentSlide();
    const canvas = useRef<HTMLDivElement>(null);
    const [presentation, setPresentation] = useState<PresentationStart | null>(null);
    const [showsSettings, setShowsSettings] = useState(false);
    const { openDropped } = useDeckOpener(report);

    const blockContext = useMemo<BlockContextValue>(
        () => ({
            timerText: () => "0:00",
            result: (id) => (id ? (results[id] ?? null) : null),
            sourceTitle: (id) => (id ? project.sources[id]?.label || slotTitle(project, id) : "Bildschirm"),
            media: assets,
        }),
        [project, results, assets],
    );

    /** Full screen and new windows are only allowed directly in the click, so they start here. */
    function present(isRehearsal: boolean) {
        if (!slide || presentation) return;
        select(null);
        let secondWindow: Window | null = null;
        let isBlocked = false;
        if (!isRehearsal) {
            if (screen.isExtended) {
                secondWindow = openProjectorWindow();
                isBlocked = !secondWindow;
            } else enterFullscreen();
        }
        // Without its window the projector would cover the notice.
        setPresentation({
            index,
            isRehearsal: isRehearsal || isBlocked,
            secondWindow,
            notice: isBlocked ? blockedNotice : "",
        });
    }

    const keydown = useEffectEvent((event: KeyboardEvent) => {
        if (presentation || showsSettings || !(event.metaKey || event.ctrlKey) || event.altKey) return;
        const isTyping =
            event.target instanceof Element && event.target.matches("textarea, input[type=text], input[type=number]");
        const key = event.key.toLowerCase();
        if (key === "s") attempt(saveFile);
        else if (key === "enter") present(false);
        else if (isTyping) return;
        else if (key === "z") (event.shiftKey ? redo : undo)();
        else if (key === "y") redo();
        else if (key === "d") duplicateSelection();
        else return;
        event.preventDefault();
    });

    useEffect(() => {
        const onKeydown = (event: KeyboardEvent) => keydown(event);
        const beforeUnload = (event: BeforeUnloadEvent) => {
            if (hasUnstoredChanges()) event.preventDefault();
        };
        addEventListener("keydown", onKeydown);
        addEventListener("beforeunload", beforeUnload);
        return () => {
            removeEventListener("keydown", onKeydown);
            removeEventListener("beforeunload", beforeUnload);
            storeNow();
        };
    }, []);

    const isPresenting = presentation !== null;
    useEffect(() => {
        pauseRefresh(isPresenting);
        return () => pauseRefresh(false);
    }, [isPresenting]);

    function drop(event: DragEvent) {
        if (!event.dataTransfer.types.includes("Files")) return;
        event.preventDefault();
        const files = [...event.dataTransfer.files];
        const data = event.dataTransfer;
        attempt(async () => {
            if (!(await openDropped(data))) await addSlideFiles(files);
        });
    }

    return (
        <BlockContext value={blockContext}>
            <title>{`${isDirty ? "• " : ""}${name} – Cuedeck`}</title>
            <div
                className="flex h-full flex-col overflow-hidden"
                onDrop={drop}
                onDragOver={(event) => {
                    if (event.dataTransfer.types.includes("Files")) event.preventDefault();
                }}
            >
                <Toolbar onPresent={present} onShowSettings={() => setShowsSettings(true)} />
                <main className="flex min-h-0 flex-1">
                    <SlideList onPick={() => canvas.current?.focus()} />
                    <div className="flex min-w-0 flex-1 flex-col">
                        {canEdit && <BlockPalette isDisabled={!slide} />}
                        {slide ? <SlideCanvas ref={canvas} slide={slide} /> : <EmptyDeck canEdit={canEdit} />}
                        <NotesDivider />
                        <SlideNotes />
                        <footer className="flex justify-between gap-4 border-t border-line px-4 py-2 text-xs">
                            <span>{slide ? `Folie ${index + 1} von ${project.slides.length}` : "Keine Folien"}</span>
                            <span role="status" className={status.isError ? "text-danger" : "text-muted"}>
                                {status.text}
                            </span>
                        </footer>
                    </div>
                    {canEdit && showsInspector && <Inspector />}
                </main>
            </div>
            {showsSettings && <SettingsDialog onClose={() => setShowsSettings(false)} />}
            {presentation && (
                <Presentation
                    start={presentation}
                    onEnd={(last) => {
                        setPresentation(null);
                        report("");
                        goTo(last);
                        canvas.current?.focus();
                    }}
                />
            )}
        </BlockContext>
    );
}

function EmptyDeck({ canEdit }: { canEdit: boolean }) {
    if (!canEdit) return <p className="m-auto text-muted">Noch keine Folien</p>;
    return (
        <div className="flex flex-1 flex-col items-center justify-center gap-3">
            <h2 className="text-base font-semibold">Noch keine Folien</h2>
            <p>SVG- oder PNG-Dateien oder einen Ordner importieren oder hierher ziehen.</p>
            <div className="flex gap-2">
                <Button variant="primary" onClick={() => pickSlides(false)}>
                    Dateien wählen …
                </Button>
                <Button onClick={() => pickSlides(true)}>Ordner wählen …</Button>
            </div>
        </div>
    );
}
