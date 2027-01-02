import type { PropertyDescription } from "../definition";
import { fontWeights } from "./css";

export interface TextStyle {
    font?: string;
    weight?: string;
    /** Percent of the font size, as in Figma. */
    letterSpacing?: number;
    /** Slide pixels. */
    size?: number;
    color?: string;
    align?: string;
    /** "top", "middle" or "bottom". */
    verticalAlign?: string;
    /** Percent of the font size, as in Figma. */
    lineHeight?: number;
}

const weightTitles = ["Thin", "ExtraLight", "Light", "Regular", "Medium", "SemiBold", "Bold", "ExtraBold", "Black"];

/** The style of a text with one line. */
export const styleProperty: PropertyDescription = {
    name: "style",
    title: "Text",
    kind: "group",
    properties: [
        { name: "font", title: "Schrift", kind: "font", standard: "" },
        {
            name: "weight",
            title: "Schnitt",
            kind: "choice",
            choices: Object.keys(fontWeights).map((name, position) => [name, weightTitles[position]]),
            standard: "regular",
        },
        { name: "size", title: "Grösse", kind: "number", unit: "px", minimum: 1 },
        { name: "color", title: "Farbe", kind: "color", standard: "#ffffff" },
        {
            name: "letterSpacing",
            title: "Laufweite",
            kind: "number",
            unit: "%",
            standard: 0,
        },
        {
            name: "align",
            title: "Ausrichtung",
            kind: "choice",
            choices: [
                ["left", "Links"],
                ["center", "Mitte"],
                ["right", "Rechts"],
            ],
            standard: "center",
        },
    ],
};

/** The style of a text with several lines. */
export const richStyleProperty: PropertyDescription = {
    ...styleProperty,
    properties: [
        ...(styleProperty.properties ?? []).map((property) => ({
            ...property,
            standard: { size: 48, align: "left" }[property.name] ?? property.standard,
        })),
        { name: "verticalAlign", kind: "choice", standard: "top" },
        { name: "lineHeight", kind: "number", standard: 120 },
    ],
};
