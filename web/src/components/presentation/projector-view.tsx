"use client";

import { useState, type MouseEvent } from "react";
import { SlideStage } from "@/components/stage/slide-stage";
import type { PresentationAction } from "@/lib/keys";
import { backgroundOf, type Slide } from "@/lib/project";
import { enterFullscreen } from "@/lib/projector-window";

interface ProjectorViewProps {
    slide: Slide;
    bytes: Uint8Array<ArrayBuffer> | undefined;
    fadeMs: number;
    isBlack: boolean;
    /** Shown in one of two windows instead of covering the presenter view. */
    isWindow: boolean;
    isHidden: boolean;
    onAction: (action: PresentationAction) => void;
}

/** The slide alone on black. Left click goes on, right click back. */
export function ProjectorView({ slide, bytes, fadeMs, isBlack, isWindow, isHidden, onAction }: ProjectorViewProps) {
    const [needsClick, setNeedsClick] = useState(isWindow);

    function press(event: MouseEvent<HTMLElement>) {
        const { ownerDocument } = event.currentTarget;
        // Browsers allow full screen only after a click in that window.
        if (needsClick && !ownerDocument.fullscreenElement) enterFullscreen(ownerDocument);
        else if (event.button === 0) onAction({ type: "next" });
        else if (event.button === 2) onAction({ type: "previous" });
        setNeedsClick(false);
    }

    return (
        <div
            className="absolute inset-0 cursor-none bg-black select-none"
            hidden={isHidden}
            data-testid="projector"
            onMouseDown={press}
            onContextMenu={(event) => event.preventDefault()}
        >
            <div className="stage-fit flex size-full items-center justify-center">
                <div>
                    <SlideStage
                        slideID={slide.id}
                        bytes={bytes}
                        background={backgroundOf(slide)}
                        blocks={slide.blocks}
                        fadeMs={fadeMs}
                    />
                </div>
            </div>
            <div
                className="pointer-events-none absolute inset-0 bg-black transition-opacity"
                data-testid="blackout"
                style={{ opacity: isBlack ? 1 : 0, transitionDuration: `${fadeMs}ms` }}
            />
            {needsClick && (
                <p className="absolute bottom-6 left-1/2 -translate-x-1/2 rounded-lg bg-black/75 px-3.5 py-2 text-base text-white">
                    Auf den Beamer ziehen und klicken für Vollbild
                </p>
            )}
        </div>
    );
}
