import { mediaIn } from "@/lib/media";
import type { Project, Slide } from "@/lib/project";
import type { Entries } from "@/lib/zip";

/** What is shared online. Timer results are not: several people rehearse, each with their own times. */
export interface DeckContent {
    name: string;
    project: Project;
    /** Media are named by their content, so equal paths mean equal pictures. */
    assets: Entries;
}

export interface SlideChange {
    slide: Slide;
    position: number;
}

export interface DeckChanges {
    name?: string;
    /** Changed top-level fields of the project; null for a removed one. */
    project: Record<string, unknown>;
    slides: SlideChange[];
    removedSlides: string[];
    /** Paths of media that are not online yet. */
    newMedia: string[];
}

/** Fields that belong to one device or are stored elsewhere. */
const localFields = ["projectId", "slides", "results", "resultsRevision", "unknownResultFields"];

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

const mediaOf = ({ project }: DeckContent) => mediaIn([sharedFields(project), project.slides]);

/** What has to be saved to turn `base` into `current`. */
export function changesBetween(base: DeckContent, current: DeckContent): DeckChanges {
    const baseSlides = new Map(base.project.slides.map((slide, position) => [slide.id, { slide, position }]));
    const baseFields = Object.fromEntries(sharedFields(base.project));
    const currentFields = Object.fromEntries(sharedFields(current.project));
    const removedFields = Object.keys(baseFields).filter((field) => !(field in currentFields));
    const kept = new Set(current.project.slides.map(({ id }) => id));
    const baseMedia = mediaOf(base);
    return {
        name: current.name === base.name ? undefined : current.name,
        project: {
            ...Object.fromEntries(
                Object.entries(currentFields).filter(([field, value]) => !isEqual(value, baseFields[field])),
            ),
            ...Object.fromEntries(removedFields.map((field) => [field, null])),
        },
        slides: current.project.slides.flatMap((slide, position) => {
            const before = baseSlides.get(slide.id);
            const isUnchanged = before?.position === position && isEqual(before.slide, slide);
            return isUnchanged ? [] : [{ slide, position }];
        }),
        removedSlides: [...baseSlides.keys()].filter((id) => !kept.has(id)),
        newMedia: [...mediaOf(current)].filter((path) => !baseMedia.has(path)),
    };
}

export const hasChanges = ({ name, project, slides, removedSlides }: Omit<DeckChanges, "newMedia">) =>
    name !== undefined || Object.keys(project).length > 0 || slides.length > 0 || removedSlides.length > 0;

/** Unsaved changes with the state they are based on, so they can be merged into a newer one. */
export interface Draft {
    base: DeckContent;
    mine: DeckContent;
}

/**
 * The difference as a draft, or null without one. It contains only the media of changed slides; `mergeRemote` takes
 * the others from the online state.
 */
export function draftOf(base: DeckContent, mine: DeckContent): Draft | null {
    const changes = changesBetween(base, mine);
    if (!hasChanges(changes)) return null;
    const assets: Entries = {};
    for (const path of [...mediaIn(changes.slides), ...changes.newMedia]) {
        if (mine.assets[path]) assets[path] = mine.assets[path];
    }
    return { base: { ...base, assets: {} }, mine: { ...mine, assets } };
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
        if (!keepsMine || !(field in local.project)) Object.assign(project, { [field]: value ?? undefined });
    }

    const mySlides = new Map(mine.project.slides.map((slide) => [slide.id, slide]));
    const inBase = new Set(base.project.slides.map(({ id }) => id));
    const isMyChange = (id: string) => local.slides.some(({ slide }) => slide.id === id);
    const isTheirChange = (id: string) => others.slides.some(({ slide }) => slide.id === id);
    const slides: Slide[] = [];
    for (const theirs of remote.project.slides) {
        const own = mySlides.get(theirs.id);
        const wasRemovedByMe = !own && inBase.has(theirs.id) && !(isTheirChange(theirs.id) && !keepsMine);
        if (wasRemovedByMe) continue;
        const usesMine = own && isMyChange(theirs.id) && (keepsMine || !isTheirChange(theirs.id));
        slides.push(usesMine ? own : theirs);
    }
    const inRemote = new Set(remote.project.slides.map(({ id }) => id));
    for (const slide of mine.project.slides) {
        const isNew = !inBase.has(slide.id) && !inRemote.has(slide.id);
        if (isNew) slides.push(slide);
    }
    const name = others.name !== undefined && (!keepsMine || local.name === undefined) ? others.name : mine.name;
    return { name, project: { ...project, slides }, assets: { ...remote.assets, ...mine.assets } };
}
