"use client";

import { useEffect, useRef, useState } from "react";
import { SlideThumbnail } from "@/components/stage/slide-thumbnail";
import { Menu, type MenuRequest } from "@/components/ui/menu";
import { backgroundOf, pictureOf } from "@/lib/project";
import { useCanEdit, useDeck } from "@/state/deck-store";
import { goTo, toggleHidden, useSlideIndex } from "@/state/editor-store";
import { pickReplacement } from "./slide-actions";

/** `onPick` runs after a click, to give the slide the keyboard focus. */
export function SlideList({ onPick }: { onPick: () => void }) {
    const slides = useDeck((state) => state.project.slides);
    const assets = useDeck((state) => state.assets);
    const index = useSlideIndex();
    const canEdit = useCanEdit();
    const list = useRef<HTMLElement>(null);
    const [menu, setMenu] = useState<MenuRequest | null>(null);

    useEffect(() => {
        list.current?.children[index]?.scrollIntoView({ block: "nearest" });
    }, [index]);

    return (
        <>
            <nav
                ref={list}
                aria-label="Folien"
                className="w-52 flex-none overflow-y-auto border-r border-line bg-panel p-2"
            >
                {slides.map((slide, i) => (
                    <button
                        key={slide.id}
                        type="button"
                        aria-current={i === index}
                        title={slide.hidden ? "Ausgeblendet: wird beim Präsentieren übersprungen" : undefined}
                        className="flex w-full items-center gap-2 rounded-lg border border-transparent p-1.5
                            transition-colors hover:bg-control
                            aria-[current=true]:border-accent aria-[current=true]:bg-control"
                        onClick={() => {
                            goTo(i);
                            onPick();
                        }}
                        onContextMenu={(event) => {
                            if (!canEdit) return;
                            event.preventDefault();
                            setMenu({
                                x: event.clientX,
                                y: event.clientY,
                                items: [
                                    {
                                        title: slide.hidden ? "Folie einblenden" : "Folie ausblenden",
                                        run: () => toggleHidden(i),
                                    },
                                    { title: "Folie ersetzen …", run: () => pickReplacement(i) },
                                ],
                            });
                        }}
                    >
                        <span
                            className={`w-5 flex-none text-right text-muted tabular-nums ${slide.hidden ? "line-through" : ""}`}
                        >
                            {i + 1}
                        </span>
                        <span className={`min-w-0 flex-1 ${slide.hidden ? "opacity-30" : ""}`}>
                            <SlideThumbnail
                                bytes={pictureOf(slide, assets)}
                                background={backgroundOf(slide)}
                                blocks={slide.blocks}
                                animations={slide.animations}
                            />
                        </span>
                    </button>
                ))}
            </nav>
            {menu && <Menu {...menu} onClose={() => setMenu(null)} />}
        </>
    );
}
