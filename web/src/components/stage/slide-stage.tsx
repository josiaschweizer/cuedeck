"use client";

import { use, useLayoutEffect, useRef, useState } from "react";
import { BlockContext } from "@/blocks/block-context";
import type { Block } from "@/lib/project";
import { slideBitmap } from "@/lib/slide-bitmaps";
import { undecodedImages } from "./undecoded-images";
import { BlockOverlay } from "./block-overlay";

type PictureBytes = Uint8Array<ArrayBuffer>;

interface SlideStageProps {
    /** Changes with the slide; undefined shows black. */
    slideID: string | undefined;
    bytes: PictureBytes | undefined;
    /** Shown without a picture. */
    background?: string;
    blocks: Block[];
}

interface Layer {
    id: number;
    slideID: string | undefined;
    bytes: PictureBytes | undefined;
    background: string | undefined;
    blocks: Block[];
}

/** The editor's 16:9 stage with a slide and its blocks. */
export function SlideStage({ slideID, bytes, background, blocks }: SlideStageProps) {
    // The last layer is the current slide; earlier ones stay below it until it is drawn.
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
                    onShown={() => setLayers((current) => current.filter(({ id }) => id >= layer.id))}
                />
            ))}
        </div>
    );
}

interface StageLayerProps {
    layer: Layer;
    onShown: () => void;
}

/** Appears once its bitmap is drawn, on top of the old slide, so there is no dip to black. */
function StageLayer({ layer, onShown }: StageLayerProps) {
    const element = useRef<HTMLDivElement>(null);
    const canvas = useRef<HTMLCanvasElement>(null);
    const shown = useRef(onShown);
    const { bytes } = layer;
    const { media } = use(BlockContext);
    const loadImages = useRef(() => undecodedImages(layer.blocks, media));

    useLayoutEffect(() => {
        let isCurrent = true;
        const show = (source: HTMLCanvasElement | null) => {
            const target = canvas.current;
            if (!isCurrent || !target || !element.current) return;
            if (source) {
                target.width = source.width;
                target.height = Math.round((target.width * 9) / 16);
                const context = target.getContext("2d");
                if (context) context.imageSmoothingQuality = "high";
                context?.drawImage(source, 0, 0, target.width, target.height);
            }
            element.current.style.visibility = "visible";
            shown.current();
        };
        const source = bytes ? slideBitmap(bytes) : null;
        const images = loadImages.current();
        if (source instanceof Promise || images) Promise.all([source, images]).then(([drawn]) => show(drawn));
        else show(source);
        return () => {
            isCurrent = false;
        };
    }, [bytes]);

    return (
        <div
            ref={element}
            className="invisible absolute inset-0 bg-black"
            style={bytes ? undefined : { background: layer.background }}
        >
            <canvas ref={canvas} className="absolute inset-0 size-full" />
            <BlockOverlay blocks={layer.blocks} />
        </div>
    );
}
