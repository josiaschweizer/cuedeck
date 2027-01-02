"use client";

import { use } from "react";
import { anyTimer, timerTitle, type Block } from "@/lib/project";
import { formatTime } from "@/lib/timers";
import { BlockContext } from "../block-context";
import type { BlockDefinition } from "../definition";
import { BlockText } from "../shared/block-text";
import { styleProperty, type TextStyle } from "../shared/text-style";

interface TimerResultProperties {
    timer?: string;
    placeholder?: string;
    style?: TextStyle;
}

const standardPlaceholder = "?:??";

interface Props {
    block: Block;
    properties: TimerResultProperties;
}

function TimerResultView({ block, properties: { timer, placeholder = standardPlaceholder, style } }: Props) {
    const seconds = use(BlockContext).result(timer);
    return <BlockText block={block} style={style} text={seconds === null ? placeholder : formatTime(seconds)} />;
}

/** The time at which a timer was stopped. */
export const timerResultBlock: BlockDefinition<TimerResultProperties> = {
    type: "timerResult",
    presets: [
        {
            id: "timerResult",
            title: "Ergebnis",
            width: 400,
            height: 160,
            configure: (project): TimerResultProperties => ({
                timer: anyTimer(project),
                placeholder: standardPlaceholder,
                style: {
                    font: "Geist Mono",
                    weight: "light",
                    letterSpacing: -3,
                    size: 120,
                    color: "#FFFFFF",
                    align: "center",
                },
            }),
        },
    ],
    properties: [
        { name: "timer", title: "Timer", kind: "timer" },
        {
            name: "placeholder",
            title: "Platzhalter",
            kind: "text",
            standard: standardPlaceholder,
        },
        styleProperty,
    ],
    View: TimerResultView,
    title: () => "Ergebnis",
    summary: ({ timer }, project) => `Ergebnis · ${timer ? timerTitle(project, timer) : "kein Timer"}`,
    hasDashedOutline: true,
};
