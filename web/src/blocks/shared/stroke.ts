import type { PropertyDescription } from "../definition";
import { hexColor } from "./css";

/** Outline of a shape, or a line itself; lengths in slide pixels. */
export interface Stroke {
    color?: string;
    width?: number;
    dash?: number[];
}

export const defaultStrokeWidth = 4;

export const strokeWidth = (stroke: Stroke | undefined) => Math.max(stroke?.width ?? defaultStrokeWidth, 0);

export const strokeStyle = (stroke: Stroke | undefined) => ({
    stroke: hexColor(stroke?.color, "#fff"),
    strokeWidth: strokeWidth(stroke),
    strokeDasharray: stroke?.dash?.length ? stroke.dash.map((length) => Math.max(length, 0)).join(" ") : undefined,
});

export const strokeProperty: PropertyDescription = {
    name: "stroke",
    kind: "group",
    properties: [
        { name: "color", kind: "color", standard: "#FFFFFF" },
        { name: "width", kind: "number", standard: defaultStrokeWidth },
        { name: "dash", kind: "numbers" },
    ],
};
