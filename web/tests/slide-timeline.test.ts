import assert from "node:assert/strict";
import { describe, expect, test } from "vitest";
import { readProject, type SlideAnimation } from "@/lib/project";
import { layerKey, SlideTimeline, withoutAnimations, type Position } from "@/lib/slide-timeline";
import cases from "../../docs/animation-cases.json";

interface ExpectedLook {
    isVisible?: boolean;
    opacity?: number;
    dx?: number;
    dy?: number;
    scale?: number;
    reveal?: { edge: string; amount: number };
}

interface Case {
    name: string;
    blocks: object[];
    parts?: Record<string, number>;
    animations: object[];
    clicks: number;
    durations: number[];
    looks: {
        group: number;
        time: number | string;
        dimming?: number;
        blocks: Record<string, ExpectedLook>;
    }[];
    presses?: {
        press: string;
        at: number;
        step?: number;
        isRunning?: boolean;
        leaves?: boolean;
    }[];
}

describe("the cases shared with the Mac app", () => {
    test.each(cases as Case[])("$name", ({ blocks, parts, animations, clicks, durations, looks, presses = [] }) => {
        const slide = readProject({ slides: [{ id: "s", blocks, animations }] }).slides[0];
        const timeline = new SlideTimeline(slide.animations ?? [], slide.blocks, ({ id }) => parts?.[id] ?? 1);
        assert.equal(timeline.clicks, clicks);
        assert.equal(timeline.groups.length, durations.length);
        durations.forEach((duration, group) => expect(timeline.duration(group)).toBeCloseTo(duration, 3));
        for (const { group, time, dimming, blocks } of looks) {
            const actual = timeline.looks(group, typeof time === "number" ? time : Infinity);
            if (dimming !== undefined) expect(actual.dimming).toBeCloseTo(dimming, 3);
            for (const [name, { isVisible, reveal, ...numbers }] of Object.entries(blocks)) {
                const [element, part] = name.split("/");
                const look = actual.layers.get(layerKey({ element, part: part ? Number(part) : undefined }));
                assert(look);
                if (isVisible !== undefined) assert.equal(look.isVisible, isVisible, name);
                for (const key of ["opacity", "dx", "dy", "scale"] as const) {
                    if (numbers[key] !== undefined) expect(look[key], `${name} ${key}`).toBeCloseTo(numbers[key], 2);
                }
                if (reveal) {
                    assert.equal(look.reveal?.edge, reveal.edge);
                    expect(look.reveal?.amount).toBeCloseTo(reveal.amount, 3);
                }
            }
        }
        let position: Position = { step: 0, startedAt: null };
        for (const { press, at, step, isRunning, leaves = false } of presses) {
            const next =
                press === "start"
                    ? timeline.start(at)
                    : press === "next"
                      ? timeline.next(position, at)
                      : timeline.previous(position);
            assert.equal(next === null, leaves, `${press} at ${at}`);
            if (!next) continue;
            position = next;
            assert.deepEqual([next.step, timeline.isRunning(next, at)], [step, isRunning], `${press} at ${at}`);
        }
    });
});

test("removing a step keeps the click that started the others", () => {
    const steps = [
        ["a", "click"],
        ["b", "withPrevious"],
        ["a", "afterPrevious"],
        ["a", "click"],
        ["b", "click"],
    ].map(([element, trigger], i) => ({ id: `${i}`, element, trigger }) as SlideAnimation);
    const kept = withoutAnimations(steps, ({ element }) => element === "a");
    assert.deepEqual(
        kept?.map(({ trigger }) => trigger),
        ["click", "click"],
    );
});
