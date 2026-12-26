import { slideHeight, slideWidth, type Frame } from "./project";

export interface Edges {
    left?: boolean;
    right?: boolean;
    top?: boolean;
    bottom?: boolean;
}

export interface Guide {
    axis: "x" | "y";
    position: number;
}

function nearest(points: number[], targets: number[], threshold: number) {
    let best: { shift: number; target: number } | null = null;
    for (const point of points) {
        for (const target of targets) {
            const shift = target - point;
            if (Math.abs(shift) <= threshold && Math.abs(shift) < Math.abs(best?.shift ?? Infinity)) {
                best = { shift, target };
            }
        }
    }
    return best;
}

/** Aligns a frame with the slide and the other blocks. `edges` are the ones being resized, null for a move. */
export function snapFrame(
    frame: Frame,
    others: Frame[],
    thresholdX: number,
    thresholdY: number,
    edges: Edges | null = null,
): { frame: Frame; guides: Guide[] } {
    const result = { ...frame };
    const guides: Guide[] = [];
    const axes = [
        { start: "x", size: "w", threshold: thresholdX, first: edges?.left, last: edges?.right },
        { start: "y", size: "h", threshold: thresholdY, first: edges?.top, last: edges?.bottom },
    ] as const;
    for (const { start, size, threshold, first, last } of axes) {
        const targets = [0, 50, 100, ...others.flatMap((o) => [o[start], o[start] + o[size] / 2, o[start] + o[size]])];
        const end = frame[start] + frame[size];
        let points = [frame[start], frame[start] + frame[size] / 2, end];
        if (edges) points = first ? [frame[start]] : last ? [end] : [];
        const snap = nearest(points, targets, threshold);
        if (!snap) continue;
        if (!edges || first) result[start] += snap.shift;
        if (edges) result[size] += first ? -snap.shift : snap.shift;
        guides.push({ axis: start, position: snap.target });
    }
    return { frame: result, guides };
}

/** Moves the given edges by a delta in percent; the opposite edges stay and the size never drops below 10 px. */
export function resizeFrame(frame: Frame, edges: Edges, dx: number, dy: number): Frame {
    const minW = (10 / slideWidth) * 100;
    const minH = (10 / slideHeight) * 100;
    const result = { ...frame };
    if (edges.left) {
        result.x = Math.min(frame.x + dx, frame.x + frame.w - minW);
        result.w = frame.x + frame.w - result.x;
    }
    if (edges.right) result.w = Math.max(frame.w + dx, minW);
    if (edges.top) {
        result.y = Math.min(frame.y + dy, frame.y + frame.h - minH);
        result.h = frame.y + frame.h - result.y;
    }
    if (edges.bottom) result.h = Math.max(frame.h + dy, minH);
    return result;
}
