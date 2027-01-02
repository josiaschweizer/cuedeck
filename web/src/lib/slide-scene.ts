import { blendBlocks, contentOf } from "@/blocks/registry";
import type { Slide } from "./project";
import { matchBlocks, SlideChange, type Candidate, type Pair } from "./slide-change";
import { timelineOf } from "./slide-motion";
import { layerKey, type Position, type SlideTimeline } from "./slide-timeline";

/** A slide on stage. */
export interface Scene {
    /** A new one each time a slide is shown, so that both slides of a change can be on stage, even if they are the same. */
    id: number;
    index: number;
    slide: Slide;
    timeline: SlideTimeline;
    position: Position;
    /** Keys of the blocks that came over from the slide before. They keep their elements. */
    keys: Map<string, string>;
}

/** A slide change that is running: from one scene to the one that follows. */
export interface SceneChange {
    from: Scene;
    plan: SlideChange;
    /** Empty unless it is a magic move. */
    pairs: Pair[];
    /** null as long as the new slide's picture is not ready. */
    startedAt: number | null;
    /** Somebody pressed a key while it waited, so it shows the new slide as soon as possible. */
    isHurried: boolean;
}

export interface Stage {
    scene: Scene;
    change: SceneChange | null;
}

/** A slide as it appears, with nothing running. */
const firstPosition: Position = { step: 0, startedAt: null };

export function makeScene(id: number, index: number, slide: Slide, position: Position = firstPosition): Scene {
    return { id, index, slide, timeline: timelineOf(slide), position, keys: new Map() };
}

export const keyOf = (scene: Scene, block: string) => scene.keys.get(block) ?? `${scene.id}/${block}`;

/** The blocks that can take part in a magic move: visible as a whole. */
function candidates({ slide, timeline, position }: Scene): Candidate[] {
    const { layers } = timeline.looksAt(position, -Infinity);
    return slide.blocks
        .filter((block) => timeline.layersOf(block).every((layer) => layers.get(layerKey(layer))?.isVisible))
        .map((block) => ({ id: block.id, type: block.type, content: contentOf(block) }));
}

/** Starts to replace the slide on stage. Blocks that both slides have keep their elements. */
export function changeTo({ scene, change }: Stage, index: number, slide: Slide, plan: SlideChange): Stage {
    // While a change waits for its picture, the slide before it is still on stage.
    const shown = change?.startedAt === null ? change.from : scene;
    const from = { ...shown, position: { ...shown.position, startedAt: null } };
    const next = makeScene(scene.id + 1, index, slide);
    // What runs by itself waits for the end of the transition.
    next.position = plan.isBack ? next.timeline.end : next.timeline.start(Infinity);
    const [earlier, later] = plan.isBack ? [next, from] : [from, next];
    const pairs = plan.isMagic ? matchBlocks(candidates(earlier), candidates(later)) : [];
    for (const pair of pairs) {
        const start = earlier.slide.blocks.find(({ id }) => id === pair.earlier);
        const end = later.slide.blocks.find(({ id }) => id === pair.later);
        if (!start || !end || !blendBlocks(start, end, 0.5)) continue;
        const [own, other] = plan.isBack ? [pair.earlier, pair.later] : [pair.later, pair.earlier];
        next.keys.set(own, keyOf(from, other));
    }
    return { scene: next, change: { from, plan, pairs, startedAt: null, isHurried: false } };
}

/** What runs by itself on a new slide begins at a time. */
function begin(scene: Scene, time: number): Scene {
    return scene.position.startedAt === null ? scene : { ...scene, position: scene.timeline.start(time) };
}

/** Once the new slide's picture is ready. */
export function startChange({ scene, change }: Stage, now: number): Stage {
    const duration = !change || change.isHurried ? 0 : change.plan.duration;
    return {
        scene: begin(scene, now + duration),
        change: change && duration > 0 ? { ...change, startedAt: now } : null,
    };
}

/** For a press during a transition: the new slide is there at once, and what runs by itself begins. */
export function finishChange({ scene, change }: Stage, now: number): Stage {
    if (change?.startedAt === null) return { scene, change: { ...change, isHurried: true } };
    return { scene: begin(scene, now), change: null };
}

export function changeProgress({ startedAt, plan }: SceneChange, now: number): number {
    if (startedAt === null) return plan.isBack ? 1 : 0;
    return plan.progressAt(now - startedAt);
}
