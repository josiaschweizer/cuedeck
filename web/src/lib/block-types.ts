import { newID } from "./id";
import { addSlot, addTimer, slideHeight, slideWidth, type Block, type Project, type TextStyle } from "./project";

interface BlockType {
    title: string;
    /** Size in slide pixels when added. */
    width: number;
    height: number;
    /** Type-specific fields; may add a timer or source slot, so a new block works at once. */
    configure: (project: Project) => Partial<Block>;
}

const textStyle = (weight: string, letterSpacing: number, size: number): TextStyle => ({
    font: "Geist Mono",
    weight,
    letterSpacing,
    size,
    color: "#FFFFFF",
    align: "center",
});
const anyTimer = (project: Project) => Object.keys(project.timers).sort()[0] ?? addTimer(project);
const anySlot = (project: Project) => Object.keys(project.sources).sort()[0] ?? addSlot(project);

/** Palette entries. A new block type needs one entry here and one view in components/stage/block-view.tsx. */
export const blockTypes: Record<string, BlockType> = {
    timer: {
        title: "Timer",
        width: 400,
        height: 84,
        configure: (project) => ({ timer: anyTimer(project), style: textStyle("medium", -2, 72) }),
    },
    timerResult: {
        title: "Ergebnis",
        width: 400,
        height: 160,
        configure: (project) => ({ timer: anyTimer(project), placeholder: "?:??", style: textStyle("light", -3, 120) }),
    },
    screen: {
        title: "Bildschirm",
        width: 348,
        height: 748,
        configure: (project) => ({ source: anySlot(project), fill: "fill", radius: 54, island: true }),
    },
};

export const blockTitle = (type: string) => blockTypes[type]?.title ?? type;

/** A new block centered on a point in percent, kept inside the slide. */
export function makeBlock(project: Project, type: string, centerX = 50, centerY = 50): Block {
    const { width, height, configure } = blockTypes[type];
    const w = (width / slideWidth) * 100;
    const h = (height / slideHeight) * 100;
    const x = Math.min(Math.max(centerX - w / 2, 0), 100 - w);
    const y = Math.min(Math.max(centerY - h / 2, 0), 100 - h);
    return { id: newID(), type, x, y, w, h, ...configure(project) };
}
