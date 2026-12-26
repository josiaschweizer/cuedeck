"use client";

import { use, useLayoutEffect, useRef, type CSSProperties, type ReactNode } from "react";
import { slideHeight, type Block, type Frame } from "@/lib/project";
import { formatTime } from "@/lib/timers";
import { useTicking } from "@/lib/use-ticking";
import { BlockContext } from "./block-context";

export const fontWeights: Record<string, number> = {
    thin: 100,
    extralight: 200,
    light: 300,
    regular: 400,
    medium: 500,
    semibold: 600,
    bold: 700,
    extrabold: 800,
    black: 900,
};

/** Slide pixels, see `.stage` in globals.css. */
const px = (pixels: number) => `calc(${pixels} * 100cqw / 1920)`;

export const frameStyle = ({ x, y, w, h }: Frame): CSSProperties => ({
    left: `${x}%`,
    top: `${y}%`,
    width: `${w}%`,
    height: `${h}%`,
});

const hexColor = (value: string | undefined, fallback: string) =>
    value && /^#([0-9a-f]{6}|[0-9a-f]{8})$/i.test(value) ? value : fallback;

/** next/font loads Geist under generated names, so the names in project.json are mapped to its variables. */
function fontFamily(name: string | undefined): string {
    if (name === "Geist Mono") return "var(--font-geist-mono), ui-monospace, monospace";
    if (name === "Geist") return "var(--font-geist-sans), system-ui, sans-serif";
    if (!name) return "system-ui, sans-serif";
    return `${JSON.stringify(name)}, ${/mono/i.test(name) ? "ui-monospace, monospace" : "system-ui, sans-serif"}`;
}

const justify: Record<string, string> = { left: "flex-start", right: "flex-end" };

/** Text styled by the block. Too long texts shrink instead of being cut off, down to a fifth like on the Mac. */
function BlockText({ block, text }: { block: Block; text: string }) {
    const box = useRef<HTMLDivElement>(null);
    const span = useRef<HTMLSpanElement>(null);
    const style = block.style ?? {};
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
            style={{ justifyContent: justify[style.align ?? ""] ?? "center", lineHeight: "normal" }}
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

function TimerView({ block }: { block: Block }) {
    const { timerText } = use(BlockContext);
    return <BlockText block={block} text={useTicking(() => timerText(block.timer))} />;
}

function ResultView({ block }: { block: Block }) {
    const seconds = use(BlockContext).result(block.timer);
    return <BlockText block={block} text={seconds === null ? (block.placeholder ?? "?:??") : formatTime(seconds)} />;
}

function ScreenView({ block }: { block: Block }) {
    const { sourceTitle } = use(BlockContext);
    return (
        // 1 slide pixel larger than the block, so no hairline of the slide's own placeholder shows.
        <div
            className="absolute flex items-center justify-center overflow-hidden text-center font-mono text-[#f3f6ec]/60"
            style={{
                inset: px(-1),
                borderRadius: px((block.radius ?? 0) + 1),
                fontSize: px(22),
                background: hexColor(block.background, "#000"),
            }}
        >
            <div style={{ padding: px(16) }}>
                {sourceTitle(block.source)}
                <div className="opacity-75" style={{ fontSize: "0.75em", marginTop: "0.6em" }}>
                    Live-Bild nur in der Mac-App
                </div>
            </div>
            {block.island && (
                <div
                    className="absolute left-1/2 -translate-x-1/2 rounded-full bg-black"
                    style={{ top: px(21), width: px(120), height: px(34) }}
                />
            )}
        </div>
    );
}

const views: Record<string, (props: { block: Block }) => ReactNode> = {
    timer: TimerView,
    timerResult: ResultView,
    screen: ScreenView,
};

/** Unknown types render nothing, so a file from a newer version still presents. */
export function BlockView({ block }: { block: Block }) {
    const View = Object.hasOwn(views, block.type) ? views[block.type] : null;
    return (
        View && (
            <div className="absolute" style={frameStyle(block)}>
                <View block={block} />
            </div>
        )
    );
}
