import { slideHeight, slideWidth, type Block } from "@/lib/project";
import type { BlockDefinition } from "../definition";
import { hexColor } from "../shared/css";
import { Drawing } from "../shared/drawing";
import { strokeProperty, strokeStyle, strokeWidth, type Stroke } from "../shared/stroke";

interface ShapeProperties {
    /** "rectangle" or "ellipse". */
    shape?: string;
    /** Inside the shape; without it the shape is empty. */
    color?: string;
    stroke?: Stroke;
    radius?: number;
}

function ShapeView({
    block,
    properties: { shape: kind, color, stroke, radius: cornerRadius = 0 },
}: {
    block: Block;
    properties: ShapeProperties;
}) {
    const width = Math.max((block.w / 100) * slideWidth, 0);
    const height = Math.max((block.h / 100) * slideHeight, 0);
    /** The stroke lies inside the block, so its middle runs half its width further in. */
    const shape = (inset: number, style: object) => {
        const [w, h] = [Math.max(width - 2 * inset, 0), Math.max(height - 2 * inset, 0)];
        if (kind === "ellipse") return <ellipse cx={width / 2} cy={height / 2} rx={w / 2} ry={h / 2} {...style} />;
        const radius = Math.min(Math.max(cornerRadius, 0), width / 2, height / 2);
        const r = Math.min(Math.max(radius - inset, 0), w / 2, h / 2);
        const arc = (x: number, y: number) => `a${r},${r} 0 0 1 ${x},${y}`;
        // A path that starts on the right like on the Mac, so that dashes lie in the same places.
        const path =
            `M${inset + w},${inset + h / 2} v${h / 2 - r} ${arc(-r, r)} h${2 * r - w} ${arc(-r, -r)} ` +
            `v${2 * r - h} ${arc(r, -r)} h${w - 2 * r} ${arc(r, r)} z`;
        return <path d={path} {...style} />;
    };
    return (
        <Drawing>
            {color && shape(0, { fill: hexColor(color, "none") })}
            {stroke &&
                shape(strokeWidth(stroke) / 2, {
                    fill: "none",
                    ...strokeStyle(stroke),
                })}
        </Drawing>
    );
}

export const shapeBlock: BlockDefinition<ShapeProperties> = {
    type: "shape",
    presets: [],
    properties: [
        { name: "shape", kind: "choice", standard: "rectangle" },
        { name: "color", kind: "color" },
        { ...strokeProperty, isOptional: true },
        { name: "radius", kind: "number", standard: 0 },
    ],
    View: ShapeView,
    title: ({ shape }) => (shape === "ellipse" ? "Ellipse" : "Rechteck"),
};
