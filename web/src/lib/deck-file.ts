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

export const isSVG = (bytes: Uint8Array) => new TextDecoder().decode(bytes.subarray(0, 4096)).includes("<svg");
