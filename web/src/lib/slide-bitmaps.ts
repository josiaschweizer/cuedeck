/**
 * Slides rendered to bitmaps. Figma's full-slide blur filters are too slow to redraw on every change, so each slide
 * is drawn once and views copy the bitmap. Slides are identified by their bytes object, which is never mutated.
 */
import { mimeTypeOf, pictureFormat } from "./media";

type PictureBytes = Uint8Array<ArrayBuffer>;

const maxCached = 8;
const images = new WeakMap<PictureBytes, Promise<HTMLImageElement>>();
const decodedImages = new WeakMap<PictureBytes, HTMLImageElement>();
/** By width. */
const thumbnails = new WeakMap<PictureBytes, Map<number, Promise<HTMLCanvasElement>>>();
/** Least recently used first. */
const cache = new Map<PictureBytes, HTMLCanvasElement | Promise<HTMLCanvasElement>>();

/** Wide enough for full screen on the current screen, limited to 4K. */
function pixelWidth(): number {
    const fitted = Math.min(screen.width, (screen.height * 16) / 9) * devicePixelRatio;
    return Math.round(Math.min(3840, Math.max(1920, fitted)));
}

function svgSize(tag: string): string {
    const box = /\sviewBox=["']\s*\S+?[\s,]+\S+?[\s,]+([\d.]+)[\s,]+([\d.]+)/.exec(tag);
    return box ? `width="${box[1]}" height="${box[2]}"` : 'width="1920" height="1080"';
}

/** The decoded picture. Its address works in every window of this page. */
export function loadImage(bytes: PictureBytes): Promise<HTMLImageElement> {
    let loading = images.get(bytes);
    if (!loading) {
        // Browsers cannot draw an SVG without a size to a canvas, and report a made-up one.
        const isPNG = pictureFormat(bytes) === "png";
        const tag = isPNG ? "" : (new TextDecoder().decode(bytes.subarray(0, 4096)).match(/<svg\b[^>]*>/)?.[0] ?? "");
        const part =
            !tag || /\swidth=/.test(tag)
                ? bytes
                : new TextDecoder().decode(bytes).replace("<svg", `<svg ${svgSize(tag)}`);
        const image = new Image();
        image.src = URL.createObjectURL(new Blob([part], { type: mimeTypeOf(bytes) }));
        loading = image.decode().then(() => {
            decodedImages.set(bytes, image);
            return image;
        });
        images.set(bytes, loading);
    }
    return loading;
}

/** The picture if it is decoded already, so that it can be shown without a moment of emptiness. */
export const decodedImage = (bytes: PictureBytes | undefined) => bytes && decodedImages.get(bytes);

async function draw(bytes: PictureBytes, width: number): Promise<HTMLCanvasElement> {
    const canvas = document.createElement("canvas");
    canvas.width = width;
    canvas.height = Math.round((width * 9) / 16);
    const context = canvas.getContext("2d");
    if (!context) return canvas;
    try {
        const image = await loadImage(bytes);
        const scale = Math.min(canvas.width / image.naturalWidth, canvas.height / image.naturalHeight);
        const w = image.naturalWidth * scale;
        const h = image.naturalHeight * scale;
        context.drawImage(image, (canvas.width - w) / 2, (canvas.height - h) / 2, w, h);
    } catch {
        context.fillStyle = "#999";
        context.font = `${width / 40}px sans-serif`;
        context.textAlign = "center";
        context.fillText("Folie lässt sich nicht anzeigen", width / 2, canvas.height / 2);
    }
    return canvas;
}

/** The slide's bitmap, or a promise while it is being drawn. */
export function slideBitmap(bytes: PictureBytes): HTMLCanvasElement | Promise<HTMLCanvasElement> {
    let entry = cache.get(bytes);
    if (!entry) {
        const drawing = draw(bytes, pixelWidth()).then((canvas) => {
            if (cache.get(bytes) === drawing) cache.set(bytes, canvas);
            return canvas;
        });
        entry = drawing;
    }
    cache.delete(bytes);
    cache.set(bytes, entry);
    for (const oldest of cache.keys()) {
        if (cache.size <= maxCached) break;
        cache.delete(oldest);
    }
    return entry;
}

/** `images` are the pictures of image blocks. */
export async function prefetchBitmaps(slides: (PictureBytes | undefined)[], images: (PictureBytes | undefined)[]) {
    for (const bytes of images) if (bytes) await loadImage(bytes).catch(() => {});
    for (const bytes of slides) if (bytes) await slideBitmap(bytes);
}

let thumbnailQueue: Promise<unknown> = Promise.resolve();

/** Small picture; drawn one after the other to keep the page responsive. */
export function slideThumbnail(bytes: PictureBytes, width: number): Promise<HTMLCanvasElement> {
    const sizes = thumbnails.get(bytes) ?? new Map<number, Promise<HTMLCanvasElement>>();
    thumbnails.set(bytes, sizes);
    let drawing = sizes.get(width);
    if (!drawing) {
        drawing = thumbnailQueue.then(() => draw(bytes, width));
        thumbnailQueue = drawing;
        sizes.set(width, drawing);
    }
    return drawing;
}
