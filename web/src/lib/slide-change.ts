import type { Block, SlideTransition } from "./project";
import { eased, type Look } from "./slide-timeline";

// How one slide replaces another over time, and which blocks belong together in a magic move. Knows blocks only by their
// shared fields. Same rules as SlideChange.swift in the Mac app; both are tested with docs/transition-cases.json.
//
// "Earlier" and "later" stand for the order in the presentation. Going back plays the later slide's transition
// backwards, so everything is described by one progress from 0 (earlier) to 1 (later).

const effects = ["none", "fade", "push", "cover", "wipe", "magic"];

/** Where a whole slide is. The later slide lies above the earlier one. */
export interface Pane {
    /** Percent of the stage. */
    dx: number;
    dy: number;
    /** Of the picture or background. */
    opacity: number;
    /** Of the blocks that do not move over to the other slide. */
    blockOpacity: number;
    /** The visible part in percent of the slide: x, y, width and height. */
    visible: [x: number, y: number, w: number, h: number];
}

export const wholePane: Pane = {
    dx: 0,
    dy: 0,
    opacity: 1,
    blockOpacity: 1,
    visible: [0, 0, 100, 100],
};

const clamp = (value: number) => Math.min(Math.max(value, 0), 1);

export class SlideChange {
    readonly effect: string;
    private readonly direction: string;
    private readonly curve: string;
    /** Seconds. */
    readonly duration: number;

    /** The transition belongs to the later slide. Without one, the presentation's cross-fade is used. */
    constructor(
        transition: SlideTransition | undefined,
        fadeMs: number,
        readonly isBack = false,
    ) {
        const effect = transition?.effect ?? "fade";
        this.effect = effects.includes(effect) ? effect : "fade";
        this.direction = transition?.direction ?? "right";
        this.curve = transition?.curve ?? "easeInOut";
        const milliseconds = typeof transition?.durationMs === "number" ? transition.durationMs : fadeMs;
        this.duration = this.effect === "none" ? 0 : Math.max(milliseconds, 0) / 1000;
    }

    get isMagic(): boolean {
        return this.effect === "magic";
    }

    /** `time` is in seconds from the start. Goes a little beyond 1 with a spring. */
    progressAt(time: number): number {
        const value = time >= this.duration ? 1 : time <= 0 ? 0 : eased(time / this.duration, this.curve);
        return this.isBack ? 1 - value : value;
    }

    panesAt(progress: number): { earlier: Pane; later: Pane } {
        const p = clamp(progress);
        const away = 100 * (1 - p);
        const [x, y] = { left: [-1, 0], top: [0, -1], bottom: [0, 1] }[this.direction] ?? [1, 0];
        const arriving = { ...wholePane, dx: x * away, dy: y * away };
        switch (this.effect) {
            case "push":
                return {
                    earlier: { ...wholePane, dx: -x * 100 * p, dy: -y * 100 * p },
                    later: arriving,
                };
            case "cover":
                return { earlier: wholePane, later: arriving };
            case "wipe": {
                const size = (isAcross: boolean) => (isAcross ? 100 * p : 100);
                return {
                    earlier: wholePane,
                    later: {
                        ...wholePane,
                        visible: [x > 0 ? away : 0, y > 0 ? away : 0, size(x !== 0), size(y !== 0)],
                    },
                };
            }
            case "magic":
                return {
                    earlier: { ...wholePane, blockOpacity: 1 - p },
                    later: { ...wholePane, opacity: p, blockOpacity: p },
                };
            default:
                return {
                    earlier: wholePane,
                    later: { ...wholePane, opacity: p, blockOpacity: p },
                };
        }
    }
}

// MARK: - Magic move

/** A visible block as far as matching needs it. */
export interface Candidate {
    id: string;
    type: string;
    /** What the block shows, regardless of place and look; undefined if that says nothing. */
    content?: string;
}

export interface Pair {
    earlier: string;
    later: string;
}

/**
 * Blocks with the same id and type belong together. Of the others those with the same content, if there is only one of
 * them on either slide.
 */
export function matchBlocks(earlier: Candidate[], later: Candidate[]): Pair[] {
    const matched = new Set(
        later
            .filter(({ id, type }) => earlier.some((block) => block.id === id && block.type === type))
            .map(({ id }) => id),
    );
    const twins = (block: Candidate, blocks: Candidate[]) =>
        blocks.filter(({ id, type, content }) => !matched.has(id) && type === block.type && content === block.content);
    return later.flatMap((block) => {
        if (matched.has(block.id)) return { earlier: block.id, later: block.id };
        if (block.content === undefined || twins(block, later).length !== 1) return [];
        const before = twins(block, earlier);
        return before.length === 1 ? { earlier: before[0].id, later: block.id } : [];
    });
}

/** A block of one slide only, or one of both. */
export type Entry = { earlier?: string; later?: string };

/**
 * Everything in a magic move from back to front: the later slide's order, with blocks that only the earlier one has right
 * above the block they followed there.
 */
export function stackingOrder(earlier: string[], later: string[], pairs: Pair[]): Entry[] {
    const following = new Map<string | null, Entry[]>();
    let anchor: string | null = null;
    for (const id of earlier) {
        const pair = pairs.find((pair) => pair.earlier === id);
        if (pair) anchor = pair.later;
        else following.set(anchor, [...(following.get(anchor) ?? []), { earlier: id }]);
    }
    return [
        ...(following.get(null) ?? []),
        ...later.flatMap((id) => [
            pairs.find((pair) => pair.later === id) ?? { later: id },
            ...(following.get(id) ?? []),
        ]),
    ];
}

/** The later block on its way from the earlier one: place, size, rotation and opacity. */
export function blendFrames(earlier: Block, later: Block, progress: number): Block {
    const between = (a: number, b: number) => a + (b - a) * progress;
    // The center moves, so that a rotated block that grows stays on its way.
    const w = Math.max(between(earlier.w, later.w), 0);
    const h = Math.max(between(earlier.h, later.h), 0);
    const turn = (later.rotation ?? 0) - (earlier.rotation ?? 0);
    return {
        ...later,
        w,
        h,
        x: between(earlier.x + earlier.w / 2, later.x + later.w / 2) - w / 2,
        y: between(earlier.y + earlier.h / 2, later.y + later.h / 2) - h / 2,
        // The shorter way around.
        rotation: (earlier.rotation ?? 0) + (turn - 360 * Math.round(turn / 360)) * progress,
        opacity: clamp(between(earlier.opacity ?? 1, later.opacity ?? 1)),
    };
}

export function blendLooks(earlier: Look, later: Look, progress: number): Look {
    const between = (a: number, b: number) => a + (b - a) * progress;
    return {
        isVisible: true,
        opacity: clamp(between(earlier.opacity, later.opacity)),
        dx: between(earlier.dx, later.dx),
        dy: between(earlier.dy, later.dy),
        scale: Math.max(between(earlier.scale, later.scale), 0),
    };
}
