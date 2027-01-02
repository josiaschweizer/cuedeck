import { partCount } from "@/blocks/registry";
import type { Block, Slide } from "./project";
import { SlideTimeline, type Position } from "./slide-timeline";

/** Where the animations of a shown slide are. Every window draws it from the same clock. */
export interface SlideMotion {
    timeline: SlideTimeline;
    position: Position;
}

/** The clock of all animations. */
export const seconds = () => Date.now() / 1000;

export const timelineOf = ({ animations, blocks }: Pick<Slide, "animations" | "blocks">) =>
    new SlideTimeline(animations ?? [], blocks, partCount);

/** A slide after all its animations, as thumbnails show it. */
export function finalMotion(animations: Slide["animations"], blocks: Block[]): SlideMotion | undefined {
    if (!animations?.length) return undefined;
    const timeline = timelineOf({ animations, blocks });
    // One step further than presenting goes, so that nothing is dimmed any more.
    return { timeline, position: { step: timeline.clicks + 1, startedAt: null } };
}
