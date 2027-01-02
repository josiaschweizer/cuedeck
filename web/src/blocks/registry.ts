import { newID } from "@/lib/id";
import { blendFrames } from "@/lib/slide-change";
import { slideHeight, slideWidth, type Block, type Project } from "@/lib/project";
import { readableProperties, type BlockDefinition, type PropertyDescription } from "./definition";
import { imageBlock } from "./image/image-block";
import { lineBlock } from "./line/line-block";
import { blendProperties, contentOfProperties } from "./property-blending";
import { screenBlock } from "./screen/screen-block";
import { shapeBlock } from "./shape/shape-block";
import { textBlock } from "./text/text-block";
import { timerResultBlock } from "./timer-result/timer-result-block";
import { timerBlock } from "./timer/timer-block";

/** A definition with its own type of properties, which only it gets to see. */
const register = <Properties extends object>(definition: BlockDefinition<Properties>) =>
    definition as unknown as BlockDefinition;

/** All block types. A new one needs one entry here. */
export const blockDefinitions = [
    register(textBlock),
    register(shapeBlock),
    register(lineBlock),
    register(imageBlock),
    register(timerBlock),
    register(timerResultBlock),
    register(screenBlock),
];

const byType = new Map(blockDefinitions.map((definition) => [definition.type, definition]));
const presets = new Map(
    blockDefinitions.flatMap((definition) => definition.presets.map((preset) => [preset.id, { definition, preset }])),
);

/** Undefined for a type from a newer version. */
export const definitionOf = ({ type }: Block): BlockDefinition | undefined => byType.get(type);

export const blockPresets = [...presets.values()].map(({ preset }) => preset);
export const isPreset = (id: string) => presets.has(id);

export const propertiesOf = (block: Block) =>
    readableProperties(definitionOf(block)?.properties ?? [], block.properties);

export const blockTitle = (block: Block) => definitionOf(block)?.title(propertiesOf(block)) ?? block.type;

export const blockSummary = (block: Block, project: Project) =>
    definitionOf(block)?.summary?.(propertiesOf(block), project) ?? blockTitle(block);

export const partCount = (block: Block) => definitionOf(block)?.partCount?.(propertiesOf(block)) ?? 1;

/** The later block on its way from the earlier one; null if one has to fade into the other. */
export function blendBlocks(earlier: Block, later: Block, progress: number): Block | null {
    const definition = definitionOf(later);
    const properties = definition?.blend
        ? definition.blend(earlier, later, progress)
        : definition && blendProperties(definition.properties, earlier.properties, later.properties, progress);
    return properties ? { ...blendFrames(earlier, later, progress), properties } : null;
}

/** What a block shows, regardless of its look, to find it again on another slide. */
export const contentOf = (block: Block) => contentOfProperties(definitionOf(block)?.properties, block.properties);

export const controlledTimers = (block: Block) => definitionOf(block)?.controlledTimers?.(propertiesOf(block)) ?? [];

/** The values of all properties of a kind, e.g. the files a block shows. */
export function referencesOf(block: Block, kind: PropertyDescription["kind"]): string[] {
    const values = propertiesOf(block);
    return (definitionOf(block)?.properties ?? [])
        .filter((property) => property.kind === kind)
        .flatMap(({ name }) => (typeof values[name] === "string" ? [values[name]] : []));
}

/** A new block centered on a point in percent, kept inside the slide. */
export function makeBlock(project: Project, presetID: string, centerX = 50, centerY = 50): Block {
    const entry = presets.get(presetID);
    if (!entry) throw new Error(`Unknown preset ${presetID}`);
    const { definition, preset } = entry;
    const w = (preset.width / slideWidth) * 100;
    const h = (preset.height / slideHeight) * 100;
    const x = Math.min(Math.max(centerX - w / 2, 0), 100 - w);
    const y = Math.min(Math.max(centerY - h / 2, 0), 100 - h);
    return {
        id: newID(),
        type: definition.type,
        x,
        y,
        w,
        h,
        properties: { ...preset.configure(project) },
    };
}
