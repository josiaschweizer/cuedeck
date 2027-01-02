import assert from "node:assert/strict";
import { describe, expect, test } from "vitest";
import type { PropertyDescription } from "@/blocks/definition";
import { blendProperties } from "@/blocks/property-blending";
import { readProject, type SlideTransition } from "@/lib/project";
import {
    blendFrames,
    matchBlocks,
    SlideChange,
    stackingOrder,
    type Candidate,
    type Entry,
    type Pane,
} from "@/lib/slide-change";
import cases from "../../docs/transition-cases.json";

// The cases shared with the Mac app.

interface ChangeCase {
    name: string;
    transition?: SlideTransition;
    isBack?: boolean;
    fadeMs: number;
    duration: number;
    moments: {
        time: number;
        progress?: number;
        earlier?: Partial<Pane>;
        later?: Partial<Pane>;
    }[];
}

function expectPane(actual: Pane, { visible, ...numbers }: Partial<Pane> = {}) {
    for (const key of ["dx", "dy", "opacity", "blockOpacity"] as const) {
        if (numbers[key] !== undefined) expect(actual[key], key).toBeCloseTo(numbers[key], 3);
    }
    visible?.forEach((value, i) => expect(actual.visible[i], `visible ${i}`).toBeCloseTo(value, 3));
}

describe("changing slides", () => {
    test.each(cases.changes as ChangeCase[])("$name", ({ transition, fadeMs, isBack, duration, moments }) => {
        const change = new SlideChange(transition, fadeMs, isBack);
        expect(change.duration).toBeCloseTo(duration, 3);
        for (const { time, progress, earlier, later } of moments) {
            const actual = change.progressAt(time);
            if (progress !== undefined) expect(actual).toBeCloseTo(progress, 3);
            const panes = change.panesAt(actual);
            expectPane(panes.earlier, earlier);
            expectPane(panes.later, later);
        }
    });
});

interface MatchCase {
    name: string;
    earlier: Candidate[];
    later: Candidate[];
    pairs: string[][];
    order: string[];
}

const nameOf = ({ earlier, later }: Entry) =>
    earlier !== undefined && later !== undefined
        ? `${earlier}=${later}`
        : later === undefined
          ? `-${earlier}`
          : `+${later}`;

describe("matching blocks", () => {
    test.each(cases.matches as MatchCase[])("$name", ({ earlier, later, pairs, order }) => {
        const matched = matchBlocks(earlier, later);
        assert.deepEqual(
            matched.map((pair) => [pair.earlier, pair.later]),
            pairs,
        );
        const ids = (blocks: Candidate[]) => blocks.map(({ id }) => id);
        assert.deepEqual(stackingOrder(ids(earlier), ids(later), matched).map(nameOf), order);
    });
});

describe("blocks on their way", () => {
    test.each(cases.blends)("$name", ({ earlier, later, at, result }) => {
        const [from, to] = readProject({
            slides: [{ id: "s", blocks: [earlier, later] }],
        }).slides[0].blocks;
        const block = blendFrames(from, to, at);
        for (const [name, value] of Object.entries(result)) {
            expect(block[name as "x"], name).toBeCloseTo(value as number, 3);
        }
    });
});

interface PropertyCase {
    name: string;
    at: number;
    descriptions: PropertyDescription[];
    earlier: Record<string, unknown>;
    later: Record<string, unknown>;
    result: Record<string, unknown> | null;
}

describe("properties on their way", () => {
    test.each(cases.properties as PropertyCase[])("$name", ({ descriptions, earlier, later, at, result }) => {
        assert.deepEqual(blendProperties(descriptions, earlier, later, at), result);
    });
});
