"use client";

import { use, useEffect, useState } from "react";
import type { Block } from "@/lib/project";
import { decodedImage, loadImage } from "@/lib/slide-bitmaps";
import { BlockContext } from "../block-context";
import type { BlockDefinition } from "../definition";
import { px } from "../shared/css";
import { imagePlacement, type ImageProperties } from "./image-placement";

function ImageView({ block, properties }: { block: Block; properties: ImageProperties }) {
    const bytes = use(BlockContext).media[properties.media ?? ""];
    const [loaded, setLoaded] = useState<{
        bytes: typeof bytes;
        image: HTMLImageElement | null;
    } | null>(null);
    useEffect(() => {
        if (!bytes || decodedImage(bytes)) return;
        let isCurrent = true;
        const show = (image: HTMLImageElement | null) => {
            if (isCurrent) setLoaded({ bytes, image });
        };
        loadImage(bytes).then(show, () => show(null));
        return () => {
            isCurrent = false;
        };
    }, [bytes]);
    const image = decodedImage(bytes) ?? (loaded?.bytes === bytes ? loaded?.image : undefined);
    if (bytes && image === undefined) return null;
    if (!image) {
        return (
            <div
                className="flex size-full items-center justify-center bg-[#8e8e93]/30 text-white/60"
                style={{ fontSize: px(24) }}
            >
                Bild fehlt
            </div>
        );
    }
    const { picture, visible } = imagePlacement(block, properties, {
        width: image.naturalWidth,
        height: image.naturalHeight,
    });
    return (
        <div
            className="absolute overflow-hidden"
            style={{
                left: px(visible.x),
                top: px(visible.y),
                width: px(visible.width),
                height: px(visible.height),
                borderRadius: px(Math.min(Math.max(properties.radius ?? 0, 0), visible.width / 2, visible.height / 2)),
            }}
        >
            {/* eslint-disable-next-line @next/next/no-img-element -- the picture comes from the file, not a server */}
            <img
                src={image.src}
                alt=""
                draggable={false}
                className="absolute max-w-none"
                style={{
                    left: px(picture.x - visible.x),
                    top: px(picture.y - visible.y),
                    width: px(picture.width),
                    height: px(picture.height),
                }}
            />
        </div>
    );
}

export const imageBlock: BlockDefinition<ImageProperties> = {
    type: "image",
    presets: [],
    properties: [
        { name: "media", kind: "media" },
        { name: "fill", kind: "choice", standard: "fill" },
        { name: "crop", kind: "area" },
        { name: "radius", kind: "number", standard: 0 },
    ],
    View: ImageView,
    title: () => "Bild",
};
