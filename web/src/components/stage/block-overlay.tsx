"use client";

import type { CSSProperties } from "react";
import { definitionOf, propertiesOf } from "@/blocks/registry";
import { frameStyle, px } from "@/blocks/shared/css";
import type { Block } from "@/lib/project";
import type { SlideMotion } from "@/lib/slide-motion";
import { dimmedOpacity, layerKey, type Look, type Looks } from "@/lib/slide-timeline";

interface BlockOverlayProps {
    blocks: Block[];
    /** Without one the blocks show as they were designed. */
    motion?: SlideMotion;
    /** Whether dimming also darkens what is behind the blocks. */
    dimsPicture?: boolean;
}

/** The blocks above the slide picture in the editor and in thumbnails, where nothing moves. */
export function BlockOverlay({ blocks, motion, dimsPicture = false }: BlockOverlayProps) {
    const looks = motion?.timeline.looksAt(motion.position, Infinity);
    return (
        <>
            {looks && dimsPicture && <div className="absolute inset-0 bg-black" style={shadeStyle(looks)} />}
            {blocks.flatMap((block) => {
                // Unknown types render nothing, so a file from a newer version still presents.
                const View = definitionOf(block)?.View;
                if (!View) return [];
                return (motion?.timeline.layersOf(block) ?? [{ element: block.id, part: undefined }]).map((layer) => {
                    const key = layerKey(layer);
                    return (
                        <div
                            key={key}
                            className="absolute"
                            data-block={block.id}
                            style={{
                                ...frameStyle(block),
                                rotate: block.rotation ? `${block.rotation}deg` : undefined,
                                ...lookStyle(block, looks?.layers.get(key)),
                            }}
                        >
                            <View block={block} properties={propertiesOf(block)} part={layer.part} />
                        </div>
                    );
                });
            })}
        </>
    );
}

export const shadeStyle = ({ dimming }: Looks): CSSProperties => ({ opacity: (1 - dimmedOpacity) * dimming });

/** `opacity` is that of the slide the block is on. */
export function lookStyle(block: Block, look: Look | undefined, opacity = 1): CSSProperties {
    return {
        opacity: (block.opacity ?? 1) * (look?.opacity ?? 1) * opacity,
        // Not "visible", which would show blocks of a slide that is still hidden.
        visibility: look?.isVisible === false ? "hidden" : undefined,
        // Percent of the slide; a height is 9/16 of the width.
        translate: look && (look.dx || look.dy) ? `${look.dx}cqw ${(look.dy * 9) / 16}cqw` : undefined,
        scale: look && look.scale !== 1 ? `${look.scale}` : undefined,
        clipPath: look?.reveal ? revealPath(look.reveal) : undefined,
    };
}

/** Arrow heads and long texts reach out of the frame: a little along the way, more across it. Same as in the Mac app. */
function revealPath({ edge, amount }: NonNullable<Look["reveal"]>): string {
    const margin = px(24);
    const open = px(-1000);
    const hidden = `calc(100% + ${margin} - (100% + 2 * ${margin}) * ${amount})`;
    switch (edge) {
        case "right":
            return `inset(${open} ${px(-24)} ${open} ${hidden})`;
        case "top":
            return `inset(${px(-24)} ${open} ${hidden} ${open})`;
        case "bottom":
            return `inset(${hidden} ${open} ${px(-24)} ${open})`;
        default:
            return `inset(${open} ${hidden} ${open} ${px(-24)})`;
    }
}
