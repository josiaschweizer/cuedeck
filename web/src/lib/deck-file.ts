import { encodeProject, readProject, type Project } from "./project";
import { readZip, writeZip, type Entries } from "./zip";

const projectEntry = "project.json";
export const deckMimeType = "application/x-cuedeck";

/** Reads a .cuedeck file; `assets` are all archive entries except project.json. */
export async function readDeck(file: Blob): Promise<{ project: Project; assets: Entries }> {
    const { [projectEntry]: json, ...assets } = await readZip(new Uint8Array(await file.arrayBuffer()));
    if (!json) throw new Error("Projektdatei ist beschädigt: project.json fehlt");
    return { project: readProject(JSON.parse(new TextDecoder().decode(json))), assets };
}

export async function writeDeck(project: Project, assets: Entries): Promise<Blob> {
    const json = new TextEncoder().encode(encodeProject(project));
    return new Blob([await writeZip({ ...assets, [projectEntry]: json })], { type: deckMimeType });
}

const pngSignature = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];

/** The format of a slide picture, recognized by its content; null for anything that cannot be a slide. */
export function pictureFormat(bytes: Uint8Array): "svg" | "png" | null {
    if (pngSignature.every((byte, i) => bytes[i] === byte)) return "png";
    return new TextDecoder().decode(bytes.subarray(0, 4096)).includes("<svg") ? "svg" : null;
}

export const pictureMimeType = (bytes: Uint8Array) => (pictureFormat(bytes) === "png" ? "image/png" : "image/svg+xml");
