import { newID } from "./id";

// project.json as the Mac app defines it (ProjectModel.swift). Unknown fields are kept, so saving here never drops
// what a newer Mac version wrote.

export const slideWidth = 1920;
export const slideHeight = 1080;

/** One key as a string or several as an array. */
export type KeyField = string | string[];

/** Position and size in percent of the slide. */
export interface Frame {
    x: number;
    y: number;
    w: number;
    h: number;
}

export interface TextStyle {
    font?: string;
    weight?: string;
    /** Percent of the font size, as in Figma. */
    letterSpacing?: number;
    /** Slide pixels; without it the text follows the block height. */
    size?: number;
    color?: string;
    align?: string;
}

/** `type` decides which of the optional fields are used. */
export interface Block extends Frame {
    id: string;
    type: string;
    timer?: string;
    placeholder?: string;
    style?: TextStyle;
    source?: string;
    fill?: string;
    radius?: number;
    island?: boolean;
    background?: string;
}

export interface Slide {
    id: string;
    /** Path inside the archive, e.g. "slides/02.svg". */
    file: string;
    notes: string;
    hidden: boolean;
    blocks: Block[];
}

export interface TimerGroup {
    label?: string;
    startKey?: KeyField;
    resetKey?: KeyField;
}

export interface Timer {
    label: string;
    group: string;
    mode: string;
    stopKey?: KeyField;
}

export interface SourceSlot {
    label: string;
    sources: unknown[];
    switchKey?: KeyField;
}

/** Stopped times in seconds; null means not stopped yet. */
export type Results = Record<string, number | null>;

export interface Project {
    version: number;
    projectId: string;
    settings: { fadeMs: number; presentationScreen: string; resetResultsKey?: KeyField };
    slides: Slide[];
    timerGroups: Record<string, TimerGroup>;
    timers: Record<string, Timer>;
    sources: Record<string, SourceSlot>;
    results: Results;
    /** Incremented on every change of results; the newer copy wins. */
    resultsRevision: number;
}

// MARK: - Reading and writing

type Json = Record<string, unknown>;

const isObject = (value: unknown): value is Json =>
    typeof value === "object" && value !== null && !Array.isArray(value);
const objectOr = (value: unknown): Json => (isObject(value) ? value : {});
const number = <T>(value: unknown, fallback: T): number | T =>
    typeof value === "number" && Number.isFinite(value) ? value : fallback;
const string = (value: unknown, fallback = ""): string => (typeof value === "string" ? value : fallback);

function mapObjects<T>(value: unknown, change: (entry: Json) => T): Record<string, T> {
    return Object.fromEntries(
        Object.entries(objectOr(value)).flatMap(([key, entry]) => (isObject(entry) ? [[key, change(entry)]] : [])),
    );
}

export function keyList(value: unknown): string[] {
    if (typeof value === "string") return [value];
    return Array.isArray(value) ? value.filter((key) => typeof key === "string") : [];
}

/** Undefined for no keys, so a cleared key disappears from project.json. */
export function keyField(keys: string[]): KeyField | undefined {
    return keys.length > 1 ? keys : keys[0];
}

function readBlocks(value: unknown): Block[] {
    if (!Array.isArray(value)) return [];
    // One malformed block must not make the whole file unreadable.
    return value
        .filter((block) => isObject(block) && typeof block.type === "string")
        .map((block) => ({
            ...block,
            id: string(block.id) || newID(),
            x: number(block.x, 0),
            y: number(block.y, 0),
            w: number(block.w, 20),
            h: number(block.h, 10),
            style: isObject(block.style) ? block.style : undefined,
        }));
}

const readGroups = (value: unknown) => mapObjects<TimerGroup>(value, (group) => ({ ...group }));
const readTimers = (value: unknown) =>
    mapObjects<Timer>(value, (timer) => ({
        ...timer,
        label: string(timer.label),
        group: string(timer.group),
        mode: string(timer.mode, "stopwatch"),
    }));
const readSources = (value: unknown) =>
    mapObjects<SourceSlot>(value, (slot) => ({
        ...slot,
        label: string(slot.label),
        sources: Array.isArray(slot.sources) ? slot.sources : [],
    }));

export function readProject(raw: unknown): Project {
    if (!isObject(raw)) throw new Error("Projektdatei ist beschädigt: project.json");
    const settings = objectOr(raw.settings);
    return {
        ...raw,
        version: number(raw.version, 1),
        projectId: string(raw.projectId) || newID(),
        settings: {
            ...settings,
            fadeMs: number(settings.fadeMs, 300),
            presentationScreen: string(settings.presentationScreen, "auto"),
        },
        slides: (Array.isArray(raw.slides) ? raw.slides : []).filter(isObject).map((slide) => ({
            ...slide,
            id: string(slide.id) || newID(),
            file: string(slide.file),
            notes: string(slide.notes),
            hidden: slide.hidden === true,
            blocks: readBlocks(slide.blocks),
        })),
        timerGroups: readGroups(raw.timerGroups),
        timers: readTimers(raw.timers),
        sources: readSources(raw.sources),
        results: Object.fromEntries(
            Object.entries(objectOr(raw.results)).map(([id, seconds]) => [id, number(seconds, null)]),
        ),
        resultsRevision: number(raw.resultsRevision, 0),
    };
}

export const emptyProject = (): Project => readProject({});

/** Pretty-printed with sorted keys, like the Mac app writes it. */
export function encodeProject(project: Project): string {
    const sortKeys = (_: string, value: unknown) =>
        isObject(value)
            ? Object.fromEntries(
                  Object.keys(value)
                      .sort()
                      .map((key) => [key, value[key]]),
              )
            : value;
    return JSON.stringify(project, sortKeys, 2);
}

/** Applies a block JSON file (see docs/BLOCKS-EXAMPLE.md) to the project; returns the number of blocks. */
export function importBlocks(project: Project, raw: unknown): number {
    if (!isObject(raw)) throw new Error("Die Datei lässt sich nicht lesen: kein JSON-Objekt");
    const slides = Object.entries(objectOr(raw.slides));
    for (const [position] of slides) {
        if (!project.slides[Number(position) - 1]) {
            throw new Error(`Folie ${position} gibt es nicht (das Projekt hat ${project.slides.length} Folien).`);
        }
    }
    let count = 0;
    for (const [position, value] of slides) {
        const blocks = readBlocks(value);
        project.slides[Number(position) - 1].blocks = blocks;
        count += blocks.length;
    }
    if (raw.timerGroups) project.timerGroups = readGroups(raw.timerGroups);
    if (raw.timers) project.timers = readTimers(raw.timers);
    if (raw.sources) project.sources = readSources(raw.sources);
    if (raw.resetResultsKey) project.settings.resetResultsKey = keyField(keyList(raw.resetResultsKey));
    return count;
}

// MARK: - Titles

const collator = new Intl.Collator("de", { numeric: true });
export const naturalCompare = (a: string, b: string) => collator.compare(a, b);

export const groupTitle = (project: Project, id: string) => project.timerGroups[id]?.label || id;
export const timerTitle = (project: Project, id: string) => project.timers[id]?.label || id;
export const sortedSlots = (project: Project) => Object.keys(project.sources).sort(naturalCompare);

export function slotTitle(project: Project, id: string): string {
    const position = sortedSlots(project).indexOf(id);
    return position < 0 ? id : `Gerät ${position + 1}`;
}

export function sortedTimers(project: Project): string[] {
    const sortKey = (id: string) => `${project.timers[id].group}\u0000${id}`;
    return Object.keys(project.timers).sort((a, b) => (sortKey(a) < sortKey(b) ? -1 : 1));
}

// MARK: - Editing (on a copy, see `edit` in the deck store)

function uniqueID(prefix: string, existing: Record<string, unknown>): string {
    let count = Object.keys(existing).length + 1;
    while (existing[prefix + count]) count++;
    return prefix + count;
}

export function addGroup(project: Project): string {
    const id = uniqueID("group", project.timerGroups);
    project.timerGroups[id] = { label: `Gruppe ${Object.keys(project.timerGroups).length + 1}` };
    return id;
}

export function addTimer(project: Project, group?: string): string {
    const groupID = group || Object.keys(project.timerGroups).sort()[0] || addGroup(project);
    const id = uniqueID("timer", project.timers);
    project.timers[id] = {
        label: `Timer ${Object.keys(project.timers).length + 1}`,
        group: groupID,
        mode: "stopwatch",
    };
    return id;
}

export function addSlot(project: Project): string {
    const id = uniqueID("slot", project.sources);
    project.sources[id] = { label: "", sources: [{ type: "usb" }] };
    return id;
}
