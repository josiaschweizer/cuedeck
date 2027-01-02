import type { Block } from "@/lib/project";
import type { BlockDefinition } from "../definition";
import { hexColor } from "../shared/css";
import { Drawing } from "../shared/drawing";
import { strokeProperty, strokeStyle } from "../shared/stroke";
import { lineGeometry, type LineProperties } from "./line-geometry";

function LineView({ block, properties }: { block: Block; properties: LineProperties }) {
    const { start, end, heads } = lineGeometry(block, properties);
    return (
        <Drawing>
            <line x1={start.x} y1={start.y} x2={end.x} y2={end.y} {...strokeStyle(properties.stroke)} />
            {heads.map((points, i) => (
                <polygon
                    key={i}
                    points={points.map(({ x, y }) => `${x},${y}`).join(" ")}
                    fill={hexColor(properties.stroke?.color, "#fff")}
                />
            ))}
        </Drawing>
    );
}

export const lineBlock: BlockDefinition<LineProperties> = {
    type: "line",
    presets: [],
    properties: [
        strokeProperty,
        { name: "startCap", kind: "choice", standard: "none" },
        { name: "endCap", kind: "choice", standard: "none" },
        { name: "flipped", kind: "toggle", standard: false },
    ],
    View: LineView,
    title: ({ startCap, endCap }) => (startCap === "arrow" || endCap === "arrow" ? "Pfeil" : "Linie"),
    // A straight line has no width or height.
    minimumSize: 0,
};
