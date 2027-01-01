"use client";

import { useEffect, useRef } from "react";
import { slideThumbnail } from "@/lib/slide-bitmaps";

interface SlideThumbnailProps {
    bytes: Uint8Array<ArrayBuffer> | undefined;
    /** Shown without a picture. */
    background?: string;
    /** In bitmap pixels. */
    width?: number;
}

export function SlideThumbnail({ bytes, background, width = 320 }: SlideThumbnailProps) {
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
        <canvas
            ref={canvas}
            width={width}
            height={(width * 9) / 16}
            className="aspect-video w-full rounded-sm bg-black"
            style={bytes ? undefined : { background }}
        />
    );
}
