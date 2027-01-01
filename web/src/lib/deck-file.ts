import { isMediaPath, mediaIn, pathFor } from "./media";
import {
    damagedSlide,
    encodeJson,
    isUntouchedDamage,
    readProject,
    type Project,
    type Slide,
} from "./project";
import { readZip, writeZip, type Entries } from "./zip";

// The files in a .cuedeck archive, see docs/FILE-FORMAT.md. Same rules as DeckPackage.swift in the Mac app.

const presentationEntry = "presentation.json";
const resultsEntry = "results.json";
const legacyEntry = "project.json";
const damagedFolder = "damaged/";
export const deckMimeType = "application/x-cuedeck";

const slideEntry = (id: string) => `slides/${id}.json`;
const encode = (value: unknown) => new TextEncoder().encode(encodeJson(value));

function parse(bytes: Uint8Array): Record<string, unknown> | undefined {
    try {
        const value = JSON.parse(new TextDecoder().decode(bytes));
        return typeof value === "object" && value && !Array.isArray(value) ? value : undefined;
    } catch {
        return undefined;
    }
}

// MARK: - Reading

/** Reads a .cuedeck file in the new or the old format; `assets` are media and files this app does not know. */
export async function readDeck(file: Blob): Promise<{ project: Project; assets: Entries }> {
    const { entries, damaged } = await readZip(new Uint8Array(await file.arrayBuffer()));
    const files = { ...entries };
    for (const [name, bytes] of Object.entries(damaged)) files[`${damagedFolder}${name}.raw`] = bytes;
    const take = (name: string) => {
        const bytes = files[name];
        delete files[name];
        return bytes;
    };

    const header = take(presentationEntry);
    const main = header ?? take(legacyEntry);
    if (!main) throw new Error("Projektdatei ist beschädigt: presentation.json fehlt");
    const raw = parse(main);
    if (!raw) throw new Error("Projektdatei ist beschädigt");
    if (!header) return adoptPictures(readProject(raw), files);

    const order = Array.isArray(raw.slides) ? raw.slides : [];
    const isID = (id: unknown): id is string => typeof id === "string";
    const slides = order.map((id) => {
        // `readProject` keeps what is no slide.
        if (!isID(id)) return id;
        const bytes = files[slideEntry(id)];
        const slide = bytes && parse(bytes);
        return slide ? { ...slide, id } : damagedSlide(id, bytes);
    });
    for (const id of order.filter(isID)) delete files[slideEntry(id)];

    const resultsBytes = take(resultsEntry);
    const { results, revision, ...unknownResultFields } = (resultsBytes && parse(resultsBytes)) ?? {};
    if (resultsBytes && !parse(resultsBytes)) files[damagedFolder + resultsEntry] = resultsBytes;
    const project = readProject({ ...raw, slides, results, resultsRevision: revision });
    if (Object.keys(unknownResultFields).length > 0) project.unknownResultFields = unknownResultFields;
    return adoptPictures(project, files);
}

/** Moves slide pictures with any other name to their media path. */
export async function adoptPictures(
    project: Project,
    assets: Entries,
): Promise<{ project: Project; assets: Entries }> {
    const moved = new Map<string, string>();
    const files = { ...assets };
    for (const { picture } of project.slides) {
        if (!picture || isMediaPath(picture) || moved.has(picture) || !assets[picture]) continue;
        const path = await pathFor(assets[picture], picture);
        files[path] ??= assets[picture];
        moved.set(picture, path);
    }
    if (moved.size === 0) return { project, assets };
    for (const old of moved.keys()) delete files[old];
    const slides = project.slides.map((slide) => {
        const path = slide.picture && moved.get(slide.picture);
        return path ? { ...slide, picture: path } : slide;
    });
    return { project: { ...project, slides }, assets: files };
}

// MARK: - Writing

export async function writeDeck(project: Project, assets: Entries): Promise<Blob> {
    return new Blob([await writeZip(deckEntries(project, assets))], { type: deckMimeType });
}

function deckEntries(project: Project, assets: Entries): Entries {
    const { slides, results, resultsRevision, unknownResultFields, ...shared } = project;
    const isIntact =
        slides.every(({ damagedContent }) => !damagedContent) &&
        !Object.keys(assets).some((name) => name.startsWith(damagedFolder));
    const used = mediaIn([shared, slides]);
    // What a damaged file referred to is unknown, so unused media go only without one.
    const files: Entries = Object.fromEntries(
        Object.entries(assets).filter(([name]) => !isIntact || !isMediaPath(name) || used.has(name)),
    );
    for (const slide of slides) Object.assign(files, slideEntries(slide));
    files[presentationEntry] = encode({ ...shared, slides: slides.map(({ id }) => id) });
    files[resultsEntry] = encode({ ...unknownResultFields, results, revision: resultsRevision });
    return files;
}

function slideEntries(slide: Slide): Entries {
    const { damagedContent, ...content } = slide;
    const name = slideEntry(slide.id);
    if (!damagedContent) return { [name]: encode(content) };
    const original: Entries = damagedContent.length > 0 ? { [name]: damagedContent } : {};
    if (isUntouchedDamage(slide)) return original;
    const kept: Entries = damagedContent.length > 0 ? { [`${damagedFolder}${slide.id}.json`]: damagedContent } : {};
    return { ...kept, [name]: encode(content) };
}
