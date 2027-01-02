import { slideHeight, slideWidth, type Frame } from "@/lib/project";

export interface ImageProperties {
    /** Path inside the file, e.g. "media/<hash>.png". */
    media?: string;
    /** How the picture fits its frame, not a color: "fill" or "fit". */
    fill?: string;
    /** The shown part in percent of the picture; without it the whole picture. */
    crop?: Frame;
    radius?: number;
}

interface Rect {
    x: number;
    y: number;
    width: number;
    height: number;
}

/**
 * Where a picture lies in its block, in slide pixels relative to the block: the whole picture and what can be seen of
 * it. Same rules as ImagePlacement in the Mac app.
 */
export function imagePlacement(
    block: Frame,
    properties: ImageProperties,
    size: { width: number; height: number },
): { picture: Rect; visible: Rect } {
    const width = (block.w / 100) * slideWidth;
    const height = (block.h / 100) * slideHeight;
    const crop = properties.crop ?? { x: 0, y: 0, w: 100, h: 100 };
    const partWidth = Math.max((crop.w / 100) * size.width, 1);
    const partHeight = Math.max((crop.h / 100) * size.height, 1);
    const isFit = properties.fill === "fit";
    const scale = (isFit ? Math.min : Math.max)(width / partWidth, height / partHeight);
    const centerX = (crop.x / 100) * size.width + partWidth / 2;
    const centerY = (crop.y / 100) * size.height + partHeight / 2;
    return {
        picture: {
            x: width / 2 - centerX * scale,
            y: height / 2 - centerY * scale,
            width: size.width * scale,
            height: size.height * scale,
        },
        visible: isFit
            ? {
                  x: (width - partWidth * scale) / 2,
                  y: (height - partHeight * scale) / 2,
                  width: partWidth * scale,
                  height: partHeight * scale,
              }
            : { x: 0, y: 0, width, height },
    };
}
