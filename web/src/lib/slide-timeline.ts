import { slideHeight, slideWidth, type Block, type SlideAnimation } from "./project";

// The animation steps of a slide in time: which run together, how every block looks at any moment, and what "next" and
// "back" do. Knows blocks only by their id and shared fields. Same rules as SlideTimeline.swift in the Mac app; both are
// tested with docs/animation-cases.json.
//
// Steps form groups. Group 0 runs when the slide appears; each step started by a click opens another one.

interface Step {
    animation: SlideAnimation;
    /** Which part of the element; undefined is all of it. */
    part?: number;
    /** Seconds from the start of the group. */
    start: number;
    end: number;
}

/** An element, or one part of it if its parts are animated separately. */
export interface Layer {
    element: string;
    part?: number;
}

/** Where a slide is: the last group that was started, and when. Times are seconds of any clock. */
export interface Position {
    step: number;
    /** null once the group has ended. */
    startedAt: number | null;
}

/** How a block looks at one moment, relative to how it was designed. */
export interface Look {
    isVisible: boolean;
    /** Factor of the block's own opacity. */
    opacity: number;
    /** Percent of the slide's width and height. */
    dx: number;
    dy: number;
    /** Around the block's center. */
    scale: number;
    /** While the block is uncovered: the visible fraction, counted from an edge. */
    reveal?: { edge: string; amount: number };
}

export interface Looks {
    layers: Map<string, Look>;
    /** 0 to 1: how much everything behind the blocks is dimmed. */
    dimming: number;
}

const kinds = ["in", "out", "change", "emphasis"];
const automaticTriggers = ["withPrevious", "afterPrevious"];
/** Blocks that are dimmed keep this much of their opacity. */
export const dimmedOpacity = 0.25;
const designed: Look = { isVisible: true, opacity: 1, dx: 0, dy: 0, scale: 1 };

export const layerKey = ({ element, part }: Layer) => JSON.stringify([element, part ?? null]);
const clamp = (value: number) => Math.min(Math.max(value, 0), 1);
const isClick = ({ trigger }: SlideAnimation) => !automaticTriggers.includes(trigger);
const isDim = ({ animation }: Step) => animation.kind === "emphasis" && animation.effect === "dim";

export class SlideTimeline {
    readonly groups: Step[][] = [[]];
    /** Number of parts of the elements whose parts are animated separately. */
    private readonly parts = new Map<string, number>();

    /** `partCount` tells how many parts a block has that can appear one by one. */
    constructor(
        animations: SlideAnimation[],
        private readonly blocks: Block[],
        partCount: (block: Block) => number = () => 1,
    ) {
        for (const { byPart, kind, element } of animations) {
            const block = blocks.find(({ id }) => id === element);
            const count = byPart === true && kind === "in" && block ? partCount(block) : 1;
            if (count > 1) this.parts.set(element, count);
        }
        const groups: SlideAnimation[][] = [[]];
        const partsOf = new Map<SlideAnimation, number>();
        for (const animation of animations) {
            if (isClick(animation)) groups.push([]);
            if (!blocks.some(({ id }) => id === animation.element) || !kinds.includes(animation.kind)) continue;
            const count =
                animation.byPart === true && animation.kind === "in" ? this.parts.get(animation.element) : undefined;
            if (!count) {
                groups[groups.length - 1].push(animation);
                continue;
            }
            for (let part = 0; part < count; part += 1) {
                if (part > 0 && isClick(animation)) groups.push([]);
                const single = { ...animation };
                if (part > 0 && !isClick(animation)) single.trigger = "afterPrevious";
                partsOf.set(single, part);
                groups[groups.length - 1].push(single);
            }
        }
        this.groups = groups
            .filter((group, index) => index === 0 || group.length > 0)
            .map((group) => {
                let base = 0;
                let latestEnd = 0;
                return group.map((animation) => {
                    if (animation.trigger === "afterPrevious") base = latestEnd;
                    const start = base + Math.max(animation.delayMs, 0) / 1000;
                    const end = start + Math.max(animation.durationMs, 0) / 1000;
                    latestEnd = Math.max(latestEnd, end);
                    return { animation, part: partsOf.get(animation), start, end };
                });
            });
    }

    // MARK: - Going through the steps

    /** Number of clicks the slide needs before the next one. */
    get clicks(): number {
        return this.groups.length - 1;
    }

    /** Everything has happened. */
    get end(): Position {
        return { step: this.clicks, startedAt: null };
    }

    start(time: number): Position {
        return { step: 0, startedAt: this.duration(0) > 0 ? time : null };
    }

    isRunning({ step, startedAt }: Position, time: number): boolean {
        return startedAt !== null && time < startedAt + this.duration(step);
    }

    /** A running step is finished first; null means that the next slide follows. */
    next(position: Position, time: number): Position | null {
        if (this.isRunning(position, time)) return { step: position.step, startedAt: null };
        if (position.step >= this.clicks) return null;
        const step = position.step + 1;
        return { step, startedAt: this.duration(step) > 0 ? time : null };
    }

    /** The state before the last step; null means that the previous slide follows. */
    previous({ step }: Position): Position | null {
        return step > 0 ? { step: step - 1, startedAt: null } : null;
    }

    /** Seconds until everything in a group has come to rest. */
    duration(group: number): number {
        const steps = this.groups[group];
        return steps ? Math.max(0, ...steps.map(({ end }) => end), this.releaseDuration(group) ?? 0) : 0;
    }

    // MARK: - Looks

    /** The layers a block is drawn in: one, or one for each part. */
    layersOf({ id }: Block): Layer[] {
        const count = this.parts.get(id);
        return count ? Array.from({ length: count }, (_, part) => ({ element: id, part })) : [{ element: id }];
    }

    /** The looks after everything has happened. */
    get finalLooks(): Looks {
        return this.looks(this.groups.length, 0);
    }

    looksAt({ step, startedAt }: Position, time: number): Looks {
        return this.looks(step, startedAt === null ? Infinity : time - startedAt);
    }

    /** `time` is in seconds from the start of the group; infinite is its end. */
    looks(group: number, time: number): Looks {
        const states = this.blocks
            .flatMap((block) => this.layersOf(block))
            .map((layer) => ({ layer, state: new State(this.startsVisible(layer)) }));
        let dimming = 0;
        for (let index = 0; index <= Math.max(group, 0); index += 1) {
            const now = index < group ? Infinity : time;
            // The dimming ends with the next click.
            const release = this.releaseDuration(index);
            if (release !== null) {
                const rest = 1 - progressAt(now, 0, release, "easeInOut").value;
                dimming *= rest;
                for (const { state } of states) state.dimming *= rest;
            }
            for (const step of this.groups[index] ?? []) {
                if (now < step.start) continue;
                const { animation } = step;
                const progress = progressAt(now, step.start, step.end, animation.curve);
                if (isDim(step)) {
                    dimming += (1 - dimming) * clamp(progress.value);
                    for (const { layer, state } of states) {
                        const goal = layer.element === animation.element ? 0 : 1;
                        state.dimming += (goal - state.dimming) * clamp(progress.value);
                    }
                    continue;
                }
                for (const { layer, state } of states) {
                    if (layer.element !== animation.element) continue;
                    if (step.part !== undefined && layer.part !== step.part) continue;
                    state.apply(animation, progress, this.offstage(animation, state));
                }
            }
        }
        return { layers: new Map(states.map(({ layer, state }) => [layerKey(layer), state.look])), dimming };
    }

    /** A block that appears later is invisible from the start. */
    private startsVisible({ element, part }: Layer): boolean {
        const first = this.groups
            .flat()
            .find(
                (step) =>
                    step.animation.element === element &&
                    (step.part === undefined || step.part === part) &&
                    ["in", "out"].includes(step.animation.kind),
            );
        return first?.animation.kind !== "in";
    }

    /** How long the dimming of the group before takes to end in this one; null if nothing ends here. */
    private releaseDuration(group: number): number | null {
        const last = this.groups[group - 1]?.findLast(isDim);
        if (!last) return null;
        if (!this.groups[group]) return 0;
        return this.groups[group].some(isDim) ? null : last.end - last.start;
    }

    /** The way, in percent, from a block's place to just outside the slide. */
    private offstage({ element, direction }: SlideAnimation, state: State): { dx: number; dy: number } {
        const block = this.blocks.find(({ id }) => id === element);
        if (!block) return { dx: 0, dy: 0 };
        const angle = ((block.rotation ?? 0) * Math.PI) / 180;
        const width = (block.w / 100) * slideWidth;
        const height = (block.h / 100) * slideHeight;
        // Arrow heads and outlines may reach out of the frame.
        const margin = 48;
        const [cos, sin] = [Math.cos(angle), Math.sin(angle)];
        const halfWidth = ((Math.abs(width * cos) + Math.abs(height * sin)) / 2) * state.scale + margin;
        const halfHeight = ((Math.abs(width * sin) + Math.abs(height * cos)) / 2) * state.scale + margin;
        const x = ((block.x + block.w / 2 + state.dx) / 100) * slideWidth;
        const y = ((block.y + block.h / 2 + state.dy) / 100) * slideHeight;
        switch (direction) {
            case "right":
                return { dx: ((slideWidth - x + halfWidth) / slideWidth) * 100, dy: 0 };
            case "top":
                return { dx: 0, dy: (-(y + halfHeight) / slideHeight) * 100 };
            case "bottom":
                return { dx: 0, dy: ((slideHeight - y + halfHeight) / slideHeight) * 100 };
            default:
                return { dx: (-(x + halfWidth) / slideWidth) * 100, dy: 0 };
        }
    }
}

// MARK: - Progress

interface Progress {
    /** May go beyond 1 with a spring. */
    value: number;
    isDone: boolean;
}

function progressAt(time: number, start: number, end: number, curve: string): Progress {
    if (time >= end) return { value: 1, isDone: true };
    if (time <= start) return { value: 0, isDone: false };
    return { value: eased((time - start) / (end - start), curve), isDone: false };
}

/** `t` runs from 0 to 1. */
export function eased(t: number, curve: string): number {
    switch (curve) {
        case "linear":
            return t;
        case "easeIn":
            return t ** 3;
        case "easeOut":
            return 1 - (1 - t) ** 3;
        case "spring":
            return 1 - Math.exp(-6 * t) * Math.cos(3 * Math.PI * t) * (1 - t);
        default:
            return t < 0.5 ? 4 * t ** 3 : 1 - (2 - 2 * t) ** 3 / 2;
    }
}

const finite = (value: unknown, fallback: number) =>
    typeof value === "number" && Number.isFinite(value) ? value : fallback;

class State {
    dx = 0;
    dy = 0;
    scale = 1;
    opacity = 1;
    dimming = 0;
    /** What only lasts while the block appears, disappears or pulses. */
    private passing = designed;
    private pulse = 1;

    constructor(private isVisible: boolean) {}

    apply(step: SlideAnimation, { value, isDone }: Progress, offstage: { dx: number; dy: number }) {
        switch (step.kind) {
            case "in":
                this.isVisible = true;
                this.passing = isDone ? designed : passingLook(step, value, offstage);
                break;
            case "out":
                this.isVisible = !isDone;
                this.passing = isDone ? designed : passingLook(step, 1 - value, offstage);
                break;
            case "change": {
                const moved = (from: number, goal: unknown) => from + (finite(goal, from) - from) * value;
                this.dx = moved(this.dx, step.to?.dx);
                this.dy = moved(this.dy, step.to?.dy);
                this.scale = Math.max(moved(this.scale, step.to?.scale), 0);
                this.opacity = clamp(moved(this.opacity, step.to?.opacity));
                break;
            }
            default:
                this.pulse = isDone ? 1 : 1 + 0.12 * Math.sin(Math.PI * clamp(value));
        }
    }

    get look(): Look {
        const { passing } = this;
        return {
            isVisible: this.isVisible,
            opacity: this.opacity * passing.opacity * (1 - (1 - dimmedOpacity) * this.dimming),
            dx: this.dx + passing.dx,
            dy: this.dy + passing.dy,
            scale: this.scale * passing.scale * this.pulse,
            reveal: passing.reveal,
        };
    }
}

/** `presence` runs from 0 (away) to 1 (there). */
function passingLook(step: SlideAnimation, presence: number, offstage: { dx: number; dy: number }): Look {
    switch (step.effect) {
        case "move":
            return { ...designed, dx: offstage.dx * (1 - presence), dy: offstage.dy * (1 - presence) };
        case "scale":
            return { ...designed, scale: Math.max(presence, 0) };
        case "wipe":
            return { ...designed, reveal: { edge: step.direction ?? "left", amount: clamp(presence) } };
        default:
            return { ...designed, opacity: clamp(presence) };
    }
}

// MARK: - Changing

/** Without some steps. What ran together with a removed step still starts with a click if that one did. */
export function withoutAnimations(
    animations: SlideAnimation[] | undefined,
    isRemoved: (step: SlideAnimation) => boolean,
): SlideAnimation[] | undefined {
    let needsClick = false;
    const kept = (animations ?? []).flatMap((step) => {
        if (isRemoved(step)) {
            needsClick ||= isClick(step);
            return [];
        }
        const isOpening = needsClick && !isClick(step);
        needsClick = false;
        return [isOpening ? { ...step, trigger: "click" } : step];
    });
    return kept.length > 0 ? kept : undefined;
}
