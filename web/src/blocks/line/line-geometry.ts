import { slideHeight, slideWidth, type Frame } from "@/lib/project";
import { defaultStrokeWidth, type Stroke } from "../shared/stroke";

export interface LineProperties {
    stroke?: Stroke;
    /** From bottom left to top right instead of top left to bottom right. */
    flipped?: boolean;
    /** "none" or "arrow". */
    startCap?: string;
    endCap?: string;
}

interface Point {
    x: number;
    y: number;
}

export interface LineGeometry {
    /** The drawn part: it ends inside the arrow heads, so that their points stay sharp. */
    start: Point;
    end: Point;
    /** Triangles. */
    heads: Point[][];
}

const move = (point: Point, direction: Point, distance: number): Point => ({
    x: point.x + direction.x * distance,
    y: point.y + direction.y * distance,
});

/** `direction` goes from the tip into the line. */
function head(tip: Point, direction: Point, length: number): Point[] {
    const base = move(tip, direction, length);
    const side = { x: -direction.y, y: direction.x };
    return [tip, move(base, side, length * 0.45), move(base, side, -length * 0.45)];
}

/** A line with its arrow heads in slide pixels, relative to the block. Same rules as LineGeometry in the Mac app. */
export function lineGeometry(block: Frame, properties: LineProperties): LineGeometry {
    const width = (block.w / 100) * slideWidth;
    const height = (block.h / 100) * slideHeight;
    const isFlipped = properties.flipped === true;
    const start = { x: 0, y: isFlipped ? height : 0 };
    const end = { x: width, y: isFlipped ? 0 : height };
    const line: LineGeometry = { start, end, heads: [] };
    const distance = Math.hypot(width, height);
    if (distance === 0) return line;
    const direction = {
        x: (end.x - start.x) / distance,
        y: (end.y - start.y) / distance,
    };
    const length = Math.max((properties.stroke?.width ?? defaultStrokeWidth) * 3.5, 14);
    const shortening = Math.min(length * 0.8, distance / 2);
    if (properties.startCap === "arrow") {
        line.heads.push(head(start, direction, length));
        line.start = move(start, direction, shortening);
    }
    if (properties.endCap === "arrow") {
        line.heads.push(head(end, { x: -direction.x, y: -direction.y }, length));
        line.end = move(end, direction, -shortening);
    }
    return line;
}
