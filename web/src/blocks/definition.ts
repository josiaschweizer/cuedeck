import type { ReactNode } from "react";
import type { Block, Project } from "@/lib/project";

/** One property of a block type, described as data. Same names and kinds as in the Mac app, see docs/BLOCKS.md. */
export interface PropertyDescription {
    name: string;
    /** Label in the inspector; without one the property is not shown there. */
    title?: string;
    kind:
        | "text"
        | "number"
        | "numbers"
        | "toggle"
        | "color"
        | "font"
        | "choice"
        /** Id of a timer. */
        | "timer"
        /** Id of a source slot. */
        | "source"
        /** Path of a file in the presentation. */
        | "media"
        /** x, y, w and h in percent. */
        | "area"
        /** Nested values with a section of their own. */
        | "group"
        /** Kept by the app itself. */
        | "automatic";
    choices?: [value: string, title: string][];
    unit?: string;
    minimum?: number;
    /** What a missing value means. */
    standard?: string | number | boolean;
    /** Of a group. */
    properties?: PropertyDescription[];
    /** A group that a block can also have none of, such as an outline. */
    isOptional?: boolean;
}

/** One way to create a block. */
export interface BlockPreset {
    /** Unique among the presets of all types. */
    id: string;
    title: string;
    /** Size in slide pixels when added. */
    width: number;
    height: number;
    /** The properties; may add a timer or source slot, so a new block works at once. */
    configure: (project: Project) => object;
}

/**
 * Everything the web version knows about one block type. Editor, projector and inspector only use this interface; none
 * of them asks for a certain type. Views get the properties without unreadable values.
 */
export interface BlockDefinition<Properties extends object = object> {
    /** `Block.type` in the file. */
    type: string;
    /** Entries of the palette. Without any, the type can only be created in the Mac app. */
    presets: BlockPreset[];
    properties: PropertyDescription[];
    /** With a `part`, only that one of the block's parts shows, at its usual place. */
    View: (props: { block: Block; properties: Properties; part?: number }) => ReactNode;
    /** How many parts can appear one by one, e.g. the lines of a text. Otherwise 1. */
    partCount?: (properties: Properties) => number;
    /**
     * The later block's properties on their way from the earlier one in a magic move, otherwise derived from their
     * descriptions. Null if they cannot change gradually; then one block fades into the other.
     */
    blend?: (earlier: Block, later: Block, progress: number) => Record<string, unknown> | null;
    title: (properties: Properties) => string;
    /** The block's name in the list of blocks; otherwise its title. */
    summary?: (properties: Properties, project: Project) => string;
    /** Below the block's properties in the inspector. */
    Extra?: (props: { block: Block; properties: Properties }) => ReactNode;
    /** Blocks that can be invisible in the editor get a dashed outline. */
    hasDashedOutline?: boolean;
    /** Smallest width and height in slide pixels, otherwise 1. */
    minimumSize?: number;
    /** Timers whose keys work while the block's slide is shown. */
    controlledTimers?: (properties: Properties) => (string | undefined)[];
}

const isObject = (value: unknown): value is Record<string, unknown> =>
    typeof value === "object" && value !== null && !Array.isArray(value);

function isReadable({ kind }: PropertyDescription, value: unknown): boolean {
    switch (kind) {
        case "number":
            return typeof value === "number" && Number.isFinite(value);
        case "numbers":
            return Array.isArray(value) && value.every((entry) => typeof entry === "number");
        case "toggle":
            return typeof value === "boolean";
        case "area":
            return isObject(value) && ["x", "y", "w", "h"].every((name) => typeof value[name] === "number");
        case "group":
            return isObject(value);
        case "automatic":
            return true;
        default:
            return typeof value === "string";
    }
}

/** The described properties whose values can be read. */
export function readableProperties(
    descriptions: PropertyDescription[],
    values: Record<string, unknown>,
): Record<string, unknown> {
    const result: Record<string, unknown> = {};
    for (const description of descriptions) {
        const value = values[description.name];
        if (value === undefined || !isReadable(description, value)) continue;
        result[description.name] =
            description.kind === "group" && isObject(value)
                ? readableProperties(description.properties ?? [], value)
                : value;
    }
    return result;
}
