import { readableProperties, type PropertyDescription } from "./definition";

// How properties change from one block to another in a magic move, derived from their descriptions alone. Same rules as
// PropertyBlending.swift in the Mac app; both are tested with docs/transition-cases.json.

type Values = Record<string, unknown>;

const wholePicture = { x: 0, y: 0, w: 100, h: 100 };
const isSame = (a: unknown, b: unknown) => JSON.stringify(sorted(a)) === JSON.stringify(sorted(b));

/** With the names of all objects in the same order. */
function sorted(value: unknown): unknown {
    if (Array.isArray(value)) return value.map(sorted);
    if (typeof value !== "object" || value === null) return value;
    return Object.fromEntries(
        Object.entries(value)
            .sort(([a], [b]) => (a < b ? -1 : 1))
            .map(([name, entry]) => [name, sorted(entry)]),
    );
}

/**
 * The later values on their way from the earlier ones. Null if a difference cannot change gradually, such as another
 * text or font.
 */
export function blendProperties(
    descriptions: PropertyDescription[],
    earlier: Values,
    later: Values,
    progress: number,
): Values | null {
    const p = Math.min(Math.max(progress, 0), 1);
    const result = { ...later };
    for (const property of descriptions) {
        if (property.kind === "automatic") continue;
        const [old, next] = [meaning(property, earlier), meaning(property, later)];
        if (isSame(old, next)) continue;
        const value = old === undefined || next === undefined ? null : blend(property, old, next, p);
        if (value === null) return null;
        result[property.name] = value;
    }
    return result;
}

/** The value in a form that can be compared; what is missing or unreadable counts as the standard. */
function meaning(property: PropertyDescription, values: Values): unknown {
    const value = readableProperties([property], values)[property.name] ?? property.standard;
    switch (property.kind) {
        case "color":
            return typeof value === "string" ? value.toUpperCase() : undefined;
        case "area":
            return value ?? wholePicture;
        case "group":
            return value ?? (property.isOptional ? undefined : {});
        default:
            return value;
    }
}

function blend({ kind, properties = [] }: PropertyDescription, old: unknown, next: unknown, p: number): unknown {
    const between = (a: number, b: number) => a + (b - a) * p;
    switch (kind) {
        case "number":
            return between(Number(old), Number(next));
        case "color": {
            const [from, to] = [channels(String(old)), channels(String(next))];
            if (!from || !to) return null;
            const mixed = from.map((value, i) => Math.round(between(value, to[i])));
            return `#${mixed.map((value) => value.toString(16).padStart(2, "0")).join("")}`.toUpperCase();
        }
        case "area": {
            const [from, to] = [old as typeof wholePicture, next as typeof wholePicture];
            return {
                ...to,
                x: between(from.x, to.x),
                y: between(from.y, to.y),
                w: between(from.w, to.w),
                h: between(from.h, to.h),
            };
        }
        case "group":
            return blendProperties(properties, old as Values, next as Values, p);
        default:
            return null;
    }
}

/** Red, green, blue and opacity. */
function channels(hex: string): number[] | null {
    const digits = /^#([0-9A-F]{6})([0-9A-F]{2})?$/.exec(hex);
    if (!digits) return null;
    return ((digits[1] + (digits[2] ?? "FF")).match(/../g) ?? []).map((pair) => parseInt(pair, 16));
}

/** What a block shows, regardless of its look: its texts, files, timers and devices, or everything if it has none. */
export function contentOfProperties(
    descriptions: PropertyDescription[] | undefined,
    values: Values,
): string | undefined {
    if (!descriptions) return undefined;
    const parts = descriptions
        .filter(({ kind }) => ["text", "timer", "source", "media"].includes(kind))
        .map(({ name }) => (typeof values[name] === "string" ? values[name] : ""));
    if (parts.length > 0) return parts.every((part) => !part) ? undefined : parts.join("\n");
    return JSON.stringify(sorted(Object.fromEntries(descriptions.map(({ name }) => [name, values[name]]))));
}
