"use client";

import { useLayoutEffect, useRef, useState } from "react";
import type { Block } from "@/lib/project";
import { slideBitmap } from "@/lib/slide-bitmaps";
import { BlockView } from "./block-view";

type PictureBytes = Uint8Array<ArrayBuffer>;

interface SlideStageProps {
    /** Changes with the slide and starts the cross-fade; undefined shows black. */
    slideID: string | undefined;
    bytes: PictureBytes | undefined;
    /** Shown without a picture. */
    background?: string;
    blocks: Block[];
    fadeMs?: number;
    /** Small previews get a small bitmap; letting CSS shrink a 4K one leaves jagged text. */
    maxWidth?: number;
}

interface Layer {
    id: number;
    slideID: string | undefined;
    bytes: PictureBytes | undefined;
    background: string | undefined;
    blocks: Block[];
}

/** 16:9 stage with a slide and its live blocks, shared by editor, presenter view and projector. */
export function SlideStage({ slideID, bytes, background, blocks, fadeMs = 0, maxWidth = Infinity }: SlideStageProps) {
    // The last layer is the current slide; earlier ones stay below it until it has faded in.
    const [layers, setLayers] = useState<Layer[]>([{ id: 0, slideID, bytes, background, blocks }]);
    const top = layers[layers.length - 1];
    if (top.slideID !== slideID || top.bytes !== bytes) {
        setLayers([...layers, { id: top.id + 1, slideID, bytes, background, blocks }]);
    } else if (top.blocks !== blocks || top.background !== background) {
        setLayers([...layers.slice(0, -1), { ...top, background, blocks }]);
    }
    return (
        <div className="stage relative aspect-video overflow-hidden bg-black" data-testid="stage">
            {layers.map((layer) => (
                <StageLayer
                    key={layer.id}
                    layer={layer}
                    fadeMs={layer.id === 0 ? 0 : fadeMs}
                    maxWidth={maxWidth}
                    onShown={() => setLayers((current) => current.filter(({ id }) => id >= layer.id))}
                />
            ))}
        </div>
    );
}

interface StageLayerProps {
    layer: Layer;
    fadeMs: number;
    maxWidth: number;
    onShown: () => void;
}

/** Appears once its bitmap is drawn, fading in on top of the old slide, so there is no dip to black. */
function StageLayer({ layer, fadeMs, maxWidth, onShown }: StageLayerProps) {
    const element = useRef<HTMLDivElement>(null);
    const canvas = useRef<HTMLCanvasElement>(null);
    const shown = useRef(onShown);
    const { bytes } = layer;

    useLayoutEffect(() => {
        let isCurrent = true;
        const show = (source: HTMLCanvasElement | null) => {
            const target = canvas.current;
            if (!isCurrent || !target || !element.current) return;
            if (source) {
                target.width = Math.min(source.width, maxWidth);
                target.height = Math.round((target.width * 9) / 16);
                const context = target.getContext("2d");
                if (context) context.imageSmoothingQuality = "high";
                context?.drawImage(source, 0, 0, target.width, target.height);
            }
            element.current.style.visibility = "visible";
            const finish = () => {
                if (isCurrent) shown.current();
            };
            if (fadeMs === 0) finish();
            else {
                element.current
                    .animate([{ opacity: 0 }, { opacity: 1 }], { duration: fadeMs, easing: "ease-in-out" })
                    .finished.then(finish, finish);
            }
        };
        const source = bytes ? slideBitmap(bytes) : null;
        if (source instanceof Promise) source.then(show);
        else show(source);
        return () => {
            isCurrent = false;
        };
    }, [bytes, fadeMs, maxWidth]);

    return (
        <div
            ref={element}
            className="invisible absolute inset-0 bg-black"
            style={bytes ? undefined : { background: layer.background }}
        >
            <canvas ref={canvas} className="absolute inset-0 size-full" />
            {layer.blocks.map((block) => (
                <BlockView key={block.id} block={block} />
            ))}
        </div>
    );
}
