"use client";

import { useEffect, useRef } from "react";
import { slideThumbnail } from "@/lib/slide-bitmaps";

export function SlideThumbnail({ bytes }: { bytes: Uint8Array<ArrayBuffer> | undefined }) {
    const canvas = useRef<HTMLCanvasElement>(null);
    useEffect(() => {
        let isCurrent = true;
        if (bytes) {
            slideThumbnail(bytes).then((source) => {
                if (isCurrent) canvas.current?.getContext("2d")?.drawImage(source, 0, 0);
            });
        }
        return () => {
            isCurrent = false;
        };
    }, [bytes]);
    return <canvas ref={canvas} width={320} height={180} className="aspect-video w-full rounded-sm bg-black" />;
}
