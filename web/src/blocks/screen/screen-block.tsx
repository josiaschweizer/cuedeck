"use client";

import { use } from "react";
import { Note } from "@/components/ui/fields";
import { anySlot, slotTitle, type Block } from "@/lib/project";
import { BlockContext } from "../block-context";
import type { BlockDefinition } from "../definition";
import { hexColor, px } from "../shared/css";

interface ScreenProperties {
    source?: string;
    /** How the picture fits its frame, not a color: "fill" or "fit". */
    fill?: string;
    radius?: number;
    island?: boolean;
    background?: string;
}

function ScreenView({
    properties: { source, radius, island, background },
}: {
    block: Block;
    properties: ScreenProperties;
}) {
    const { sourceTitle } = use(BlockContext);
    return (
        // 1 slide pixel larger than the block, so no hairline of the slide's own placeholder shows.
        <div
            className="absolute flex items-center justify-center overflow-hidden text-center font-mono text-[#f3f6ec]/60"
            style={{
                inset: px(-1),
                borderRadius: px((radius ?? 0) + 1),
                fontSize: px(22),
                background: hexColor(background, "#000"),
            }}
        >
            <div style={{ padding: px(16) }}>
                {sourceTitle(source)}
                <div className="opacity-75" style={{ fontSize: "0.75em", marginTop: "0.6em" }}>
                    Live-Bild nur in der Mac-App
                </div>
            </div>
            {island && (
                <div
                    className="absolute left-1/2 -translate-x-1/2 rounded-full bg-black"
                    style={{ top: px(21), width: px(120), height: px(34) }}
                />
            )}
        </div>
    );
}

/** The live picture of an iPhone; in the browser only its place. */
export const screenBlock: BlockDefinition<ScreenProperties> = {
    type: "screen",
    presets: [
        {
            id: "screen",
            title: "Bildschirm",
            width: 348,
            height: 748,
            configure: (project): ScreenProperties => ({
                source: anySlot(project),
                fill: "fill",
                radius: 54,
                island: true,
            }),
        },
    ],
    properties: [
        { name: "source", title: "Quelle", kind: "source" },
        {
            name: "fill",
            title: "Darstellung",
            kind: "choice",
            choices: [
                ["fill", "Füllen"],
                ["fit", "Einpassen"],
            ],
            standard: "fill",
        },
        {
            name: "radius",
            title: "Eckenradius",
            kind: "number",
            unit: "px",
            minimum: 0,
            standard: 0,
        },
        {
            name: "island",
            title: "Dynamic Island",
            kind: "toggle",
            standard: false,
        },
        {
            name: "background",
            title: "Hintergrund",
            kind: "color",
            standard: "#000000",
        },
    ],
    View: ScreenView,
    Extra: () => <Note>Das Live-Bild des iPhones gibt es nur in der Mac-App. Hier steht ein Platzhalter.</Note>,
    title: () => "Bildschirm",
    summary: ({ source }, project) => `Bildschirm · ${source ? slotTitle(project, source) : "keine Quelle"}`,
    hasDashedOutline: true,
};
