import { newID } from "./id";
import { safeSlideIDs } from "./slide-ids";

// A presentation as the Mac app defines it (ProjectModel.swift, Slide.swift, Block.swift, SlideAnimation.swift; see
// docs/FILE-FORMAT.md). Unknown fields and values are kept, so saving here never drops what a newer version wrote.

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

/**
 * An element on a slide. These fields are the same for every type; what the properties mean only the type's definition
 * in src/blocks knows.
 */
export interface Block extends Frame {
    /** Stays the same for the life of the block, because animation steps refer to it. */
    id: string;
    type: string;
    /** Clockwise in degrees. */
    rotation?: number;
    /** 0 to 1. */
    opacity?: number;
    properties: Record<string, unknown>;
}

/** One animation step. A step whose element does not exist is skipped. */
export interface SlideAnimation {
    id: string;
    /** Id of the block. */
    element: string;
    /** To appear or disappear: "fade", "move", "scale" or "wipe". As emphasis: "pulse" or "dim" (dims all others). */
    effect: string;
    /** "in", "out", "change" (goes to `to`) or "emphasis". */
    kind: string;
    /** "click", "withPrevious" or "afterPrevious". */
    trigger: string;
    direction?: string;
    durationMs: number;
    delayMs: number;
    /** "linear", "easeIn", "easeOut", "easeInOut" or "spring". */
    curve: string;
    /**
     * Where a "change" ends, relative to the element as it was designed: `dx` and `dy` in percent of the slide, factors
     * for size and opacity. Missing values stay as they are.
     */
    to?: { dx?: number; dy?: number; scale?: number; opacity?: number };
    /** The parts of the element, e.g. the lines of a text, appear one after the other. */
    byPart?: boolean;
}

/** How a slide replaces the one before it. */
export interface SlideTransition {
    /** "none", "fade", "push", "cover", "wipe" or "magic" (blocks on both slides move to their new place). */
    effect: string;
    /** The side the new slide comes from: "left", "right" (default), "top" or "bottom". */
    direction?: string;
    /** Otherwise the presentation's fade time. */
    durationMs?: number;
    curve?: string;
}

export interface Slide {
    id: string;
    /** Full-slide picture inside the file, e.g. "media/<hash>.svg". Without one the slide shows its background. */
    picture?: string;
    background?: { color?: string };
    notes: string;
    hidden: boolean;
    blocks: Block[];
    /** Steps in the order they run. */
    animations?: SlideAnimation[];
    transition?: SlideTransition;
    /** Goes on to the next slide by itself this long after the last step; otherwise on click. */
    advanceAfterMs?: number;
    /**
     * Content of a slide file that could not be read, empty if the file was missing. The slide then stands in for it.
     * Never part of the slide's JSON.
     */
    damagedContent?: Uint8Array<ArrayBuffer>;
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
    theme?: { colors?: Record<string, string>; fonts?: Record<string, string> };
    /** Of results.json. */
    unknownResultFields?: Record<string, unknown>;
}

// MARK: - Reading and writing

type Json = Record<string, unknown>;

const isObject = (value: unknown): value is Json =>
    typeof value === "object" && value !== null && !Array.isArray(value) && !ArrayBuffer.isView(value);
const objectOr = (value: unknown): Json => (isObject(value) ? value : {});
const number = <T>(value: unknown, fallback: T): number | T =>
    typeof value === "number" && Number.isFinite(value) ? value : fallback;
const string = (value: unknown, fallback = ""): string => (typeof value === "string" ? value : fallback);

/** Known fields whose value was not readable, with what stands in for it. Only in memory, see `restored`. */
const replacedField = "~replaced";
/** List and dictionary entries that are broken go to this field of the same object, by the field they come from. */
const unreadableField = "unreadable";

const isSame = (a: unknown, b: unknown) => a === b || encodeValue(a) === encodeValue(b);

/** `result`, which was read from `raw`, with a note of the values that were replaced because they are not readable. */
function noting<T extends object>(result: T, raw: Json, fields: (keyof T & string)[]): T {
    const replaced = fields.filter((field) => raw[field] !== undefined && !isSame(raw[field], result[field]));
    if (replaced.length === 0) return result;
    const notes = Object.fromEntries(replaced.map((field) => [field, { value: raw[field], standIn: result[field] }]));
    return { ...result, [replacedField]: notes };
}

/** A value as it belongs in a file or the database: unreadable values are back unless they were changed since. */
export function restored(value: unknown): unknown {
    if (Array.isArray(value)) return value.map(restored);
    if (!isObject(value)) return value;
    const { [replacedField]: notes, damagedContent, ...fields } = value;
    if (damagedContent !== undefined && !ArrayBuffer.isView(damagedContent)) fields.damagedContent = damagedContent;
    const result: Json = Object.fromEntries(Object.entries(fields).map(([key, entry]) => [key, restored(entry)]));
    for (const [field, note] of Object.entries(objectOr(notes))) {
        if (isObject(note) && isSame(fields[field], note.standIn)) result[field] = note.value;
    }
    return result;
}

/** Puts broken entries of `field` where the Mac app puts them too. */
function keepUnreadable(target: object, field: string, broken: unknown[] | Json) {
    if (Object.keys(broken).length === 0) return;
    const all = { ...objectOr((target as Json)[unreadableField]) };
    const before = all[field];
    if (Array.isArray(broken)) all[field] = [...(Array.isArray(before) ? before : []), ...broken];
    else all[field] = { ...objectOr(before), ...broken };
    Object.assign(target, { [unreadableField]: all });
}

/** Reads a list; one broken entry does not hide the others. */
function readList<T>(target: Json, field: string, isValid: (entry: Json) => boolean, read: (entry: Json) => T): T[] {
    const list = target[field];
    if (!Array.isArray(list)) return [];
    const isReadable = (entry: unknown): entry is Json => isObject(entry) && isValid(entry);
    keepUnreadable(
        target,
        field,
        list.filter((entry) => !isReadable(entry)),
    );
    // So that only an unreadable list as a whole counts as replaced.
    return (target[field] = list.filter(isReadable).map(read));
}

function readDictionary<T>(target: Json, field: string, read: (entry: Json) => T): Record<string, T> {
    const entries = Object.entries(objectOr(target[field]));
    if (!isObject(target[field])) return {};
    keepUnreadable(target, field, Object.fromEntries(entries.filter(([, entry]) => !isObject(entry))));
    const result = Object.fromEntries(
        entries.flatMap(([key, entry]) => (isObject(entry) ? [[key, read(entry)]] : [])),
    );
    target[field] = result;
    return result;
}

export function keyList(value: unknown): string[] {
    if (typeof value === "string") return [value];
    return Array.isArray(value) ? value.filter((key) => typeof key === "string") : [];
}

/** Undefined for no keys, so a cleared key disappears from the file. */
export function keyField(keys: string[]): KeyField | undefined {
    return keys.length > 1 ? keys : keys[0];
}

const sharedFields = ["id", "type", "x", "y", "w", "h", "rotation", "opacity"];

const pick = (fields: Json, isWanted: (name: string) => boolean): Json =>
    Object.fromEntries(Object.entries(fields).filter(([name]) => isWanted(name)));

function readBlock(raw: Json): Block {
    // The older flat form has the properties next to the shared fields.
    const shared = isObject(raw.properties) ? raw : pick(raw, (name) => sharedFields.includes(name));
    const properties = isObject(raw.properties) ? raw.properties : pick(raw, (name) => !sharedFields.includes(name));
    const block: Block = {
        ...shared,
        type: string(raw.type),
        id: string(raw.id) || newID(),
        x: number(raw.x, 0),
        y: number(raw.y, 0),
        w: number(raw.w, 20),
        h: number(raw.h, 10),
        rotation: number(raw.rotation, undefined),
        opacity: number(raw.opacity, undefined),
        properties: { ...properties },
    };
    return noting(block, raw, ["x", "y", "w", "h", "rotation", "opacity"]);
}

/**
 * A block in the older flat form, which every app version can read. Stays as it is where the flat form would be
 * ambiguous. Same rule as `Block.flat` in the Mac app.
 */
export function flatBlock(block: Block): object {
    const { properties, ...shared } = block;
    const isAmbiguous =
        Object.keys(shared).some((name) => !sharedFields.includes(name)) ||
        Object.keys(properties).some((name) => name === "properties" || sharedFields.includes(name));
    return isAmbiguous ? block : { ...shared, ...properties };
}

const isBlock = (entry: Json) => typeof entry.type === "string";

function readAnimation(raw: Json): SlideAnimation {
    const step: SlideAnimation = {
        ...raw,
        element: string(raw.element),
        id: string(raw.id) || newID(),
        effect: string(raw.effect, "fade"),
        kind: string(raw.kind, "in"),
        trigger: string(raw.trigger, "click"),
        durationMs: number(raw.durationMs, 400),
        delayMs: number(raw.delayMs, 0),
        curve: string(raw.curve, "easeInOut"),
    };
    return noting(step, raw, ["effect", "kind", "trigger", "durationMs", "delayMs", "curve"]);
}

function readSlide(entry: Json): Slide {
    // Older files and the online state call the picture "file".
    const { file, ...raw } = entry;
    if (file !== undefined && typeof file !== "string") raw.file = file;
    const blocks = readList(raw, "blocks", isBlock, readBlock);
    const animations = readList(raw, "animations", (step) => typeof step.element === "string", readAnimation);
    const slide: Slide = {
        ...raw,
        id: string(raw.id),
        picture: (typeof raw.picture === "string" ? raw.picture : string(file)) || undefined,
        background: isObject(raw.background) ? raw.background : undefined,
        notes: string(raw.notes),
        hidden: raw.hidden === true,
        blocks,
        animations: animations.length > 0 ? animations : undefined,
        transition: isObject(raw.transition)
            ? { ...raw.transition, effect: string(raw.transition.effect, "fade") }
            : undefined,
        advanceAfterMs: number(raw.advanceAfterMs, undefined),
    };
    if (raw.picture === "") delete raw.picture;
    return noting(slide, raw, ["picture", "background", "notes", "hidden", "blocks", "transition", "advanceAfterMs"]);
}

/** An empty slide in place of one that cannot be read. */
export const damagedSlide = (id: string, content: Uint8Array<ArrayBuffer> = new Uint8Array(0)): Json => ({
    id,
    damagedContent: content,
});

/** A damaged slide that nobody has worked on since; its file must stay as it is. */
export function isUntouchedDamage(slide: Slide): boolean {
    if (!slide.damagedContent) return false;
    return isSame({ ...slide, damagedContent: undefined }, { id: slide.id, notes: "", hidden: false, blocks: [] });
}

/** Numbers of slides whose file could not be read. */
export const damagedSlideNumbers = ({ slides }: Project) =>
    slides.flatMap(({ damagedContent }, position) => (damagedContent ? [position + 1] : []));

const readGroup = (group: Json): TimerGroup => ({ ...group });
const readTimer = (timer: Json): Timer =>
    noting(
        { ...timer, label: string(timer.label), group: string(timer.group), mode: string(timer.mode, "stopwatch") },
        timer,
        ["label", "group", "mode"],
    );
function readSource(slot: Json): SourceSlot {
    const sources = readList<unknown>(slot, "sources", (source) => typeof source.type === "string", (source) => source);
    return noting({ ...slot, label: string(slot.label), sources }, slot, ["label", "sources"]);
}

const formatVersion = 2;

export function readProject(entry: unknown): Project {
    // Stored projects carry notes about replaced values.
    const raw = withoutNotes(entry);
    if (!isObject(raw)) throw new Error("Projektdatei ist beschädigt");
    const settings = objectOr(raw.settings);
    const slides = readList(raw, "slides", () => true, readSlide);
    const ids = safeSlideIDs(slides.map(({ id }) => id));
    const isReadableResults = Object.values(objectOr(raw.results)).every(
        (seconds) => seconds === null || typeof seconds === "number",
    );
    const project: Project = {
        ...raw,
        // Higher ones are kept, so a newer app still recognizes its file.
        version: Math.max(number(raw.version, 1), formatVersion),
        projectId: string(raw.projectId) || newID(),
        settings: noting(
            {
                ...settings,
                fadeMs: number(settings.fadeMs, 300),
                presentationScreen: string(settings.presentationScreen, "auto"),
            },
            settings,
            ["fadeMs", "presentationScreen"],
        ),
        slides: slides.map((slide, position) => ({ ...slide, id: ids[position] })),
        timerGroups: readDictionary(raw, "timerGroups", readGroup),
        timers: readDictionary(raw, "timers", readTimer),
        sources: readDictionary(raw, "sources", readSource),
        results: isReadableResults ? (objectOr(raw.results) as Results) : {},
        resultsRevision: number(raw.resultsRevision, 0),
    };
    if (raw.unreadable !== undefined) Object.assign(project, { unreadable: raw.unreadable });
    return noting(project, isObject(raw.settings) ? { ...raw, settings: undefined } : raw, [
        "settings",
        "timerGroups",
        "timers",
        "sources",
        "results",
    ]);
}

/** A copy to read from, with unreadable values back in place and the content of damaged slides kept. */
function withoutNotes(entry: unknown): unknown {
    const raw = restored(entry);
    if (!isObject(raw) || !isObject(entry) || !Array.isArray(entry.slides) || !Array.isArray(raw.slides)) return raw;
    entry.slides.forEach((slide, position) => {
        if (isObject(slide) && ArrayBuffer.isView(slide.damagedContent)) {
            (raw.slides as Json[])[position].damagedContent = slide.damagedContent;
        }
    });
    return raw;
}

export const emptyProject = (): Project => readProject({});

const sortKeys = (_: string, value: unknown) =>
    isObject(value)
        ? Object.fromEntries(
              Object.keys(value)
                  .sort()
                  .map((key) => [key, value[key]]),
          )
        : value;

function encodeValue(value: unknown): string | undefined {
    return JSON.stringify(value, sortKeys);
}

/** Pretty-printed with sorted keys, like the Mac app writes it. */
export const encodeJson = (value: unknown): string => JSON.stringify(restored(value), sortKeys, 2);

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
        const blocks = readList({ blocks: value }, "blocks", isBlock, readBlock);
        project.slides[Number(position) - 1].blocks = blocks;
        count += blocks.length;
    }
    const copy = { ...raw };
    if (raw.timerGroups) project.timerGroups = readDictionary(copy, "timerGroups", readGroup);
    if (raw.timers) project.timers = readDictionary(copy, "timers", readTimer);
    if (raw.sources) project.sources = readDictionary(copy, "sources", readSource);
    if (raw.resetResultsKey) project.settings.resetResultsKey = keyField(keyList(raw.resetResultsKey));
    return count;
}

/** CSS color of a slide without a picture; undefined is black. */
export function backgroundOf(slide: Slide | undefined): string | undefined {
    const color = slide?.background?.color;
    return typeof color === "string" && /^#([0-9a-f]{6}|[0-9a-f]{8})$/i.test(color) ? color : undefined;
}

export const pictureOf = <T>(slide: Slide | undefined, assets: Record<string, T>): T | undefined =>
    slide?.picture === undefined ? undefined : assets[slide.picture];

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

/** The first timer, or a new one if there is none yet. */
export const anyTimer = (project: Project) => Object.keys(project.timers).sort()[0] ?? addTimer(project);
export const anySlot = (project: Project) => Object.keys(project.sources).sort()[0] ?? addSlot(project);
