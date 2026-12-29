import type { Project, Slide } from "@/lib/project";
import type { Entries } from "@/lib/zip";

type PictureBytes = Uint8Array<ArrayBuffer>;

/** What is shared online. Timer results are not: several people rehearse, each with their own times. */
export interface DeckContent {
    name: string;
    project: Project;
    /** Bytes are never mutated, so equal references mean equal pictures. */
    assets: Entries;
}

export interface SlideChange {
    slide: Slide;
    position: number;
    bytes: PictureBytes | undefined;
}

export interface DeckChanges {
    name?: string;
    /** Changed top-level fields of project.json. */
    project: Record<string, unknown>;
    slides: SlideChange[];
    removedSlides: string[];
}

/** Fields that belong to one device or are stored elsewhere. */
const localFields = ["projectId", "slides", "results", "resultsRevision"];

function isEqual(a: unknown, b: unknown): boolean {
    if (a === b) return true;
    if (typeof a !== "object" || typeof b !== "object" || !a || !b) return false;
    if (Array.isArray(a) !== Array.isArray(b)) return false;
    // Undefined fields do not reach the database, so they count as missing.
    const keysOf = (value: object) => Object.entries(value).filter(([, entry]) => entry !== undefined);
    const entries = keysOf(a);
    return (
        entries.length === keysOf(b).length &&
        entries.every(([key, value]) => isEqual(value, (b as Record<string, unknown>)[key]))
    );
}

const sharedFields = (project: Project) =>
    Object.entries(project).filter(([field, value]) => !localFields.includes(field) && value !== undefined);

const isSameSlide = (a: Slide, assetsA: Entries, b: Slide, assetsB: Entries) =>
    assetsA[a.file] === assetsB[b.file] && isEqual(a, b);

/** What has to be saved to turn `base` into `current`. */
export function changesBetween(base: DeckContent, current: DeckContent): DeckChanges {
    const baseSlides = new Map(base.project.slides.map((slide, position) => [slide.id, { slide, position }]));
    const baseFields = Object.fromEntries(sharedFields(base.project));
    const kept = new Set(current.project.slides.map(({ id }) => id));
    return {
        name: current.name === base.name ? undefined : current.name,
        project: Object.fromEntries(
            sharedFields(current.project).filter(([field, value]) => !isEqual(value, baseFields[field])),
        ),
        slides: current.project.slides.flatMap((slide, position) => {
            const before = baseSlides.get(slide.id);
            const isUnchanged =
                before?.position === position && isSameSlide(before.slide, base.assets, slide, current.assets);
            return isUnchanged ? [] : [{ slide, position, bytes: current.assets[slide.file] }];
        }),
        removedSlides: [...baseSlides.keys()].filter((id) => !kept.has(id)),
    };
}

export const hasChanges = ({ name, project, slides, removedSlides }: DeckChanges) =>
    name !== undefined || Object.keys(project).length > 0 || slides.length > 0 || removedSlides.length > 0;

/** Unsaved changes with the state they are based on, so they can be merged into a newer one. */
export interface Draft {
    base: DeckContent;
    mine: DeckContent;
}

/**
 * The difference as a draft, or null without one. It contains only the pictures of changed slides; `mergeRemote` takes
 * the others from the online state.
 */
export function draftOf(base: DeckContent, mine: DeckContent): Draft | null {
    const changes = changesBetween(base, mine);
    if (!hasChanges(changes)) return null;
    const assets: Entries = {};
    for (const { slide, bytes } of changes.slides) if (bytes) assets[slide.file] = bytes;
    return { base: { ...base, assets: {} }, mine: { ...mine, assets } };
}

/** A path no other slide uses, because two people may import files with the same name. */
export function freePath(path: string, assets: Entries): string {
    const name = path.replace(/^slides\//, "");
    let free = path;
    for (let suffix = 2; assets[free]; suffix++) free = `slides/${suffix}-${name}`;
    return free;
}

/**
 * Brings changes made by others (`base` → `remote`) into `mine`. Where both changed the same slide or field, mine
 * stays; saving it afterwards makes the last change win. With `keepsMine` false the others win, for undo steps: going
 * back must not take away their work.
 */
export function mergeRemote(mine: DeckContent, base: DeckContent, remote: DeckContent, keepsMine = true): DeckContent {
    const local = changesBetween(base, mine);
    const others = changesBetween(base, remote);
    const project = { ...mine.project };
    for (const [field, value] of Object.entries(others.project)) {
        if (!keepsMine || !(field in local.project)) Object.assign(project, { [field]: value });
    }

    const mySlides = new Map(mine.project.slides.map((slide) => [slide.id, slide]));
    const inBase = new Set(base.project.slides.map(({ id }) => id));
    const isMyChange = (id: string) => local.slides.some(({ slide }) => slide.id === id);
    const isTheirChange = (id: string) => others.slides.some(({ slide }) => slide.id === id);
    // Files that are no slides stay; those of slides are collected again.
    const assets: Entries = { ...mine.assets };
    for (const { file } of [...mine.project.slides, ...base.project.slides]) delete assets[file];
    const slides: Slide[] = [];
    const add = (slide: Slide, bytes: PictureBytes | undefined) => {
        const file = freePath(slide.file, assets);
        if (bytes) assets[file] = bytes;
        slides.push(file === slide.file ? slide : { ...slide, file });
    };
    for (const theirs of remote.project.slides) {
        const own = mySlides.get(theirs.id);
        const wasRemovedByMe = !own && inBase.has(theirs.id) && !(isTheirChange(theirs.id) && !keepsMine);
        if (wasRemovedByMe) continue;
        const usesMine = own && isMyChange(theirs.id) && (keepsMine || !isTheirChange(theirs.id));
        if (usesMine) add(own, mine.assets[own.file]);
        else add(theirs, remote.assets[theirs.file]);
    }
    const inRemote = new Set(remote.project.slides.map(({ id }) => id));
    for (const slide of mine.project.slides) {
        const isNew = !inBase.has(slide.id) && !inRemote.has(slide.id);
        if (isNew) add(slide, mine.assets[slide.file]);
    }
    const name = others.name !== undefined && (!keepsMine || local.name === undefined) ? others.name : mine.name;
    return { name, project: { ...project, slides }, assets };
}
