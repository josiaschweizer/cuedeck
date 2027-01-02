import type { CSSProperties } from "react";
import type { Frame } from "@/lib/project";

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
export const px = (pixels: number) => `calc(${pixels} * 100cqw / 1920)`;

export const frameStyle = ({ x, y, w, h }: Frame): CSSProperties => ({
    left: `${x}%`,
    top: `${y}%`,
    width: `${w}%`,
    height: `${h}%`,
});

export const hexColor = (value: string | undefined, fallback: string) =>
    value && /^#([0-9a-f]{6}|[0-9a-f]{8})$/i.test(value) ? value : fallback;

/** next/font loads Geist under generated names, so the names in the file are mapped to its variables. */
export function fontFamily(name: string | undefined): string {
    if (name === "Geist Mono") return "var(--font-geist-mono), ui-monospace, monospace";
    if (name === "Geist") return "var(--font-geist-sans), system-ui, sans-serif";
    if (!name) return "system-ui, sans-serif";
    return `${JSON.stringify(name)}, ${/mono/i.test(name) ? "ui-monospace, monospace" : "system-ui, sans-serif"}`;
}
