"use client";

import { memo, useEffect, useMemo, useRef } from "react";
import type { Block, SlideAnimation } from "@/lib/project";
import { slideThumbnail } from "@/lib/slide-bitmaps";
import { finalMotion } from "@/lib/slide-motion";
import { BlockOverlay } from "./block-overlay";

interface SlideThumbnailProps {
    bytes: Uint8Array<ArrayBuffer> | undefined;
    /** Shown without a picture. */
    background?: string;
    blocks: Block[];
    /** The slide shows as it looks after them. */
    animations?: SlideAnimation[];
    /** In bitmap pixels. */
    width?: number;
}

/** Drawn again only when the slide changes; a list has dozens of them. */
export const SlideThumbnail = memo(function SlideThumbnail({
    bytes,
    background,
    blocks,
    animations,
    width = 320,
}: SlideThumbnailProps) {
    const motion = useMemo(() => finalMotion(animations, blocks), [animations, blocks]);
    const canvas = useRef<HTMLCanvasElement>(null);
    useEffect(() => {
        let isCurrent = true;
        if (!bytes) canvas.current?.getContext("2d")?.clearRect(0, 0, width, width);
        else {
            slideThumbnail(bytes, width).then((source) => {
                if (isCurrent) canvas.current?.getContext("2d")?.drawImage(source, 0, 0);
            });
        }
        return () => {
            isCurrent = false;
        };
    }, [bytes, width]);
    return (
        <span
            className="stage relative block aspect-video w-full overflow-hidden rounded-sm bg-black text-left"
            style={bytes ? undefined : { background }}
        >
            <canvas ref={canvas} width={width} height={(width * 9) / 16} className="absolute inset-0 size-full" />
            <BlockOverlay blocks={blocks} motion={motion} dimsPicture={bytes !== undefined} />
        </span>
    );
});
