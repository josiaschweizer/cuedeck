"use client";

import { use } from "react";
import { Field } from "@/components/ui/fields";
import { displayKey } from "@/lib/keys";
import { anyTimer, keyList, timerTitle, type Block } from "@/lib/project";
import { useTicking } from "@/lib/use-ticking";
import { useDeck } from "@/state/deck-store";
import { BlockContext } from "../block-context";
import type { BlockDefinition } from "../definition";
import { BlockText } from "../shared/block-text";
import { GroupField } from "../shared/group-field";
import { styleProperty, type TextStyle } from "../shared/text-style";

interface TimerProperties {
    timer?: string;
    style?: TextStyle;
}

interface Props {
    block: Block;
    properties: TimerProperties;
}

function TimerView({ block, properties: { timer, style } }: Props) {
    const { timerText } = use(BlockContext);
    return <BlockText block={block} style={style} text={useTicking(() => timerText(timer))} />;
}

/** Settings that belong to the timer and not to the block. */
function TimerExtra({ properties }: Props) {
    const timer = useDeck((state) => state.project.timers[properties.timer ?? ""]);
    if (!timer || !properties.timer) return null;
    const keys = keyList(timer.stopKey);
    return (
        <>
            <GroupField timer={properties.timer} />
            <Field title="Stopp / weiter">
                <span className="text-muted">
                    {keys.length > 0 ? keys.map(displayKey).join(", ") : "keine Taste (Reiter «Timer»)"}
                </span>
            </Field>
        </>
    );
}

/** The running time of a timer. */
export const timerBlock: BlockDefinition<TimerProperties> = {
    type: "timer",
    presets: [
        {
            id: "timer",
            title: "Timer",
            width: 400,
            height: 84,
            configure: (project): TimerProperties => ({
                timer: anyTimer(project),
                style: {
                    font: "Geist Mono",
                    weight: "medium",
                    letterSpacing: -2,
                    size: 72,
                    color: "#FFFFFF",
                    align: "center",
                },
            }),
        },
    ],
    properties: [{ name: "timer", title: "Timer", kind: "timer" }, styleProperty],
    View: TimerView,
    Extra: TimerExtra,
    title: () => "Timer",
    summary: ({ timer }, project) => `Timer · ${timer ? timerTitle(project, timer) : "kein Timer"}`,
    hasDashedOutline: true,
    controlledTimers: ({ timer }) => [timer],
};
