import { referencesOf } from "@/blocks/registry";
import type { Block } from "@/lib/project";
import { decodedImage, loadImage } from "@/lib/slide-bitmaps";

/** Waits for pictures on a slide that are not decoded yet, so that it appears together with them; null if all are. */
export function undecodedImages(blocks: Block[], media: Record<string, Uint8Array<ArrayBuffer>>) {
    const files = blocks
        .flatMap((block) => referencesOf(block, "media"))
        .flatMap((path) => media[path] ?? [])
        .filter((file) => !decodedImage(file));
    return files.length > 0 ? Promise.allSettled(files.map(loadImage)) : null;
}
