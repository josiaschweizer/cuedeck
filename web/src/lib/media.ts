// Pictures and videos inside a presentation: "media/<SHA-256 of the content>.<ending>". Equal files have the same path,
// so each is stored once, and the content behind a path never changes. Same rules as MediaPath.swift in the Mac app.

export type MediaBytes = Uint8Array<ArrayBuffer>;

const mediaPath = /^media\/([0-9a-f]{64})\.[0-9a-z]{1,8}$/;
const hashes = new WeakMap<MediaBytes, Promise<string>>();

/** SHA-256 as hex. Bytes are never mutated, so each object is hashed once. */
export function hashOf(bytes: MediaBytes): Promise<string> {
    let hash = hashes.get(bytes);
    if (!hash) {
        hash = crypto.subtle
            .digest("SHA-256", bytes)
            .then((digest) =>
                new Uint8Array(digest).reduce((hex, byte) => hex + byte.toString(16).padStart(2, "0"), ""),
            );
        hashes.set(bytes, hash);
    }
    return hash;
}

/** The hash in a media path, or undefined for any other text. */
export const hashInPath = (path: string): string | undefined => mediaPath.exec(path)?.[1];

export const isMediaPath = (path: string) => mediaPath.test(path);

/** The path for a picture or video; `name` gives the ending if the content does not tell it. */
export async function pathFor(bytes: MediaBytes, name = ""): Promise<string> {
    const ending = /\.([0-9a-z]{1,8})$/.exec(name.toLowerCase())?.[1] ?? "bin";
    return `media/${await hashOf(bytes)}.${pictureFormat(bytes) ?? ending}`;
}

/** All media that `value` refers to, also in fields and blocks this app does not know. */
export function mediaIn(value: unknown, found = new Set<string>()): Set<string> {
    if (typeof value === "string") {
        if (isMediaPath(value)) found.add(value);
    } else if (typeof value === "object" && value && !ArrayBuffer.isView(value)) {
        for (const entry of Object.values(value)) mediaIn(entry, found);
    }
    return found;
}

const startsWith = (bytes: Uint8Array, signature: number[]) => signature.every((byte, i) => bytes[i] === byte);
const textAt = (bytes: Uint8Array, from: number, to: number) => String.fromCharCode(...bytes.subarray(from, to));

/** The format of a slide picture, recognized by its content; null for anything that cannot be a slide. */
export function pictureFormat(bytes: Uint8Array): "svg" | "png" | null {
    if (startsWith(bytes, [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) return "png";
    return new TextDecoder().decode(bytes.subarray(0, 4096)).includes("<svg") ? "svg" : null;
}

/** By content; an unknown one counts as SVG, which the storage accepts or the slide then reports. */
export function mimeTypeOf(bytes: Uint8Array): string {
    if (pictureFormat(bytes) === "png") return "image/png";
    if (startsWith(bytes, [0xff, 0xd8, 0xff])) return "image/jpeg";
    if (textAt(bytes, 0, 4) === "GIF8") return "image/gif";
    if (textAt(bytes, 0, 4) === "RIFF" && textAt(bytes, 8, 12) === "WEBP") return "image/webp";
    if (textAt(bytes, 4, 8) === "ftyp") return textAt(bytes, 8, 12) === "qt  " ? "video/quicktime" : "video/mp4";
    return "image/svg+xml";
}

/** Formats that are compressed already. Compressing them again costs time and saves nothing. */
export const isCompressed = (name: string) => /\.(png|jpe?g|gif|webp|heic|mp4|mov|m4v|webm|mp3|m4a)$/i.test(name);
