"use client";

import { useLayoutEffect, useRef } from "react";
import { slideHeight, type Block } from "@/lib/project";
import { fontFamily, fontWeights, hexColor, px } from "./css";
import type { TextStyle } from "./text-style";

const justify: Record<string, string> = {
    left: "flex-start",
    right: "flex-end",
};

/** Text styled by the block. Too long texts shrink instead of being cut off, down to a fifth like on the Mac. */
export function BlockText({ block, style = {}, text }: { block: Block; style?: TextStyle; text: string }) {
    const box = useRef<HTMLDivElement>(null);
    const span = useRef<HTMLSpanElement>(null);
    // Without an explicit size the text fills about three quarters of the block height.
    const size = style.size ?? (block.h / 100) * slideHeight * 0.75;
    const { letterSpacing = 0, font, weight } = style;

    useLayoutEffect(() => {
        const container = box.current;
        const element = span.current;
        if (!container || !element) return;
        let isCurrent = true;
        const fit = () => {
            if (!isCurrent || container.clientWidth === 0) return;
            element.style.fontSize = px(size);
            const ratio = container.clientWidth / element.offsetWidth;
            if (ratio < 1) element.style.fontSize = px(size * Math.max(ratio * 0.995, 0.2));
        };
        fit();
        // The width is only right once the font has loaded. Each window has its own fonts.
        const { fontWeight, fontFamily: family } = getComputedStyle(element);
        container.ownerDocument.fonts.load(`${fontWeight} 20px ${family}`).then(fit, () => {});
        // Also runs when a hidden stage becomes visible.
        const observer = new ResizeObserver(fit);
        observer.observe(container);
        return () => {
            isCurrent = false;
            observer.disconnect();
        };
    }, [size, letterSpacing, font, weight, block.w, text.length]);

    return (
        <div
            ref={box}
            className="flex size-full items-center whitespace-pre tabular-nums"
            data-testid="block-text"
            style={{
                justifyContent: justify[style.align ?? ""] ?? "center",
                lineHeight: "normal",
            }}
        >
            <span
                ref={span}
                className="flex-none"
                style={{
                    fontFamily: fontFamily(font),
                    fontWeight: fontWeights[weight?.toLowerCase() ?? ""] ?? 400,
                    letterSpacing: `${letterSpacing / 100}em`,
                    color: hexColor(style.color, "#fff"),
                }}
            >
                {text}
            </span>
        </div>
    );
}
