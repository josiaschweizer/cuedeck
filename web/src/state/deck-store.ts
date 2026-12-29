import { create } from "zustand";
import { deckMimeType, pictureFormat, readDeck, writeDeck } from "@/lib/deck-file";
import { download, errorMessage, isAbort } from "@/lib/browser";
import { newID } from "@/lib/id";
import { emptyProject, naturalCompare, type Project, type Results } from "@/lib/project";
import type { Entries } from "@/lib/zip";
import type { Role } from "@/online/online-decks";
import type { DeckContent } from "@/online/deck-changes";
import { deckRepository, type StoredDeck } from "@/storage/deck-repository";
import { readJournal, removeJournal, writeJournal } from "@/storage/results-journal";

export type SyncState = "saved" | "saving" | "failed";

/** Set while an online presentation is open. */
export interface OnlineState {
    deckID: string;
    role: Role;
    state: SyncState;
}

interface UndoStep {
    name: string;
    project: Project;
    assets: Entries;
    mergeKey?: string;
}

interface DeckState {
    /** null while no deck is open. */
    id: string | null;
    name: string;
    /** Replaced on every edit, never mutated, so undo is a stack of references. */
    project: Project;
    /** Archive entries except project.json. */
    assets: Entries;
    /** Kept outside `project`, so undo never changes a stopped time (same rule as on the Mac). */
    results: Results;
    resultsRevision: number;
    /** Changes that are not in the .cuedeck file yet. */
    isDirty: boolean;
    status: { text: string; isError: boolean };
    /** null for a deck that is only in this browser. */
    online: OnlineState | null;
    undoStack: UndoStep[];
    redoStack: UndoStep[];
}

const closed: DeckState = {
    id: null,
    name: "",
    project: emptyProject(),
    assets: {},
    results: {},
    resultsRevision: 0,
    isDirty: false,
    status: { text: "", isError: false },
    online: null,
    undoStack: [],
    redoStack: [],
};

export const useDeck = create<DeckState>()(() => closed);
const { getState: get, setState: set } = useDeck;

/** Whether the open deck may be changed; a deck shared for viewing may not. */
export const useCanEdit = () => useDeck((state) => state.online?.role !== "view");

export const report = (text: string, isError = false) => set({ status: { text, isError } });

/** Runs an action and shows its error in the status bar. */
export async function attempt<T>(action: () => Promise<T>): Promise<T | undefined> {
    try {
        return await action();
    } catch (error) {
        report(errorMessage(error), true);
    }
}

// MARK: - Editing and undo

/**
 * Runs `change` on copies as one undo step and returns its result. Consecutive edits with the same `mergeKey` (typing
 * notes) share a step.
 */
export function edit<T>(change: (project: Project, assets: Entries) => T, mergeKey?: string): T {
    const { name, project: before, assets: assetsBefore, undoStack, online } = get();
    const project = structuredClone(before);
    const assets = { ...assetsBefore };
    const result = change(project, assets);
    // The controls are hidden when viewing; this also covers shortcuts and dropped files.
    if (online?.role === "view") {
        report("Diese Präsentation ist nur zum Ansehen geteilt.", true);
        return result;
    }
    const isMerged = mergeKey !== undefined && undoStack.at(-1)?.mergeKey === mergeKey;
    set({
        project,
        assets,
        redoStack: [],
        undoStack: isMerged
            ? undoStack
            : [...undoStack, { name, project: before, assets: assetsBefore, mergeKey }].slice(-200),
    });
    changed();
    return result;
}

export function undo() {
    const { name, project, assets, undoStack, redoStack } = get();
    const step = undoStack.at(-1);
    if (!step) return;
    set({
        project: step.project,
        assets: step.assets,
        undoStack: undoStack.slice(0, -1),
        redoStack: [...redoStack, { name, project, assets }],
    });
    changed();
}

export function redo() {
    const { name, project, assets, undoStack, redoStack } = get();
    const step = redoStack.at(-1);
    if (!step) return;
    set({
        project: step.project,
        assets: step.assets,
        redoStack: redoStack.slice(0, -1),
        undoStack: [...undoStack, { name, project, assets }],
    });
    changed();
}

export function setResults(results: Results) {
    const resultsRevision = get().resultsRevision + 1;
    writeJournal(get().project.projectId, { revision: resultsRevision, results });
    set({ results, resultsRevision });
    // Results are not shared online; the journal keeps them on this device.
    if (!get().online) changed();
}

export const clearResults = () =>
    setResults(Object.fromEntries(Object.keys(get().project.timers).map((id) => [id, null])));

export function rename(name: string) {
    if (!name.trim() || name === get().name) return;
    set({ name: name.trim() });
    changed();
}

/** Applies other people's changes to the open deck and to every undo step, so undo never takes them back. */
export function rebaseDeck(merge: (content: DeckContent, isUndoStep: boolean) => DeckContent) {
    const { name, project, assets, undoStack, redoStack } = get();
    const mergeStep = (step: UndoStep): UndoStep => ({ ...merge(step, true), mergeKey: step.mergeKey });
    set({
        ...merge({ name, project, assets }, false),
        undoStack: undoStack.map(mergeStep),
        redoStack: redoStack.map(mergeStep),
    });
}

function changed() {
    set({ isDirty: !get().online });
    scheduleStore();
    if (savesAutomatically) scheduleFileSave();
}

// MARK: - Opening

let fileHandle: FileSystemFileHandle | null = null;
/** Writing without a click is allowed only after the first manual save granted permission. */
let savesAutomatically = false;

function open({ info, project, assets }: StoredDeck, handle: FileSystemFileHandle | null) {
    const journal = readJournal(info.id);
    const isJournalNewer = journal !== null && journal.revision > project.resultsRevision;
    fileHandle = handle;
    savesAutomatically = false;
    storedAssets = null;
    saveOnline = null;
    hasPendingStore = true;
    set({
        ...closed,
        id: info.id,
        name: info.name,
        project,
        assets,
        results: isJournalNewer ? journal.results : project.results,
        resultsRevision: isJournalNewer ? journal.revision : project.resultsRevision,
        isDirty: info.isDirty || isJournalNewer,
    });
}

/** Opens an online deck; `save` is called instead of writing to the repository. */
export function openShared(id: string, content: DeckContent, online: OnlineState, save: () => Promise<void>) {
    const journal = readJournal(content.project.projectId);
    clearTimeout(storeTimer);
    clearTimeout(fileTimer);
    fileHandle = null;
    savesAutomatically = false;
    hasPendingStore = false;
    saveOnline = save;
    set({
        ...closed,
        ...content,
        id,
        online,
        results: journal?.results ?? {},
        resultsRevision: journal?.revision ?? 0,
    });
}

/** Closes the open deck without storing it again. */
export function closeDeck() {
    clearTimeout(storeTimer);
    clearTimeout(fileTimer);
    hasPendingStore = false;
    fileHandle = null;
    saveOnline = null;
    set(closed);
}

/**
 * Opens a .cuedeck file and keeps it in the repository; returns its id. `mayReplace` is asked when the repository
 * holds a copy of the same deck with changes that are in no file.
 */
export async function openFile(
    file: File,
    handle: FileSystemFileHandle | null,
    mayReplace: (name: string) => Promise<boolean>,
): Promise<string | null> {
    const { project, assets } = await readDeck(file);
    const id = project.projectId;
    const stored = (await deckRepository.list().catch(() => [])).find((deck) => deck.id === id);
    if (stored?.isDirty && !(await mayReplace(stored.name))) return null;
    const name = file.name.replace(/\.(cuedeck|zip)$/i, "");
    open(
        {
            info: { id, name, updatedAt: Date.now(), slideCount: project.slides.length, isDirty: false },
            project,
            assets,
        },
        handle,
    );
    await storeNow();
    return id;
}

export async function createDeck(): Promise<string> {
    const project = emptyProject();
    const id = project.projectId;
    open(
        { info: { id, name: "Unbenannt", updatedAt: Date.now(), slideCount: 0, isDirty: true }, project, assets: {} },
        null,
    );
    await storeNow();
    return id;
}

/** Opens a deck from the repository unless it is already open; returns whether it exists. */
export async function openStored(id: string): Promise<boolean> {
    if (get().id === id) return true;
    const deck = await deckRepository.load(id);
    if (deck) open(deck, null);
    return deck !== null;
}

/** Removes a deck and its results from this browser. */
export async function forgetDeck(id: string) {
    if (get().id === id) closeDeck();
    removeJournal(id);
    await deckRepository.remove(id);
}

// MARK: - Repository

let storeTimer: ReturnType<typeof setTimeout> | undefined;
let storedAssets: Entries | null = null;
let hasPendingStore = false;
let saveOnline: (() => Promise<void>) | null = null;

const currentProject = (): Project => ({
    ...get().project,
    results: get().results,
    resultsRevision: get().resultsRevision,
});

function scheduleStore() {
    hasPendingStore = true;
    clearTimeout(storeTimer);
    storeTimer = setTimeout(storeNow, saveOnline ? 1000 : 400);
}

/** Writes the open deck to the repository or online. Failures are shown, because the browser may block storage. */
export async function storeNow() {
    clearTimeout(storeTimer);
    const { id, name, project, results, assets, isDirty } = get();
    if (!id || !hasPendingStore) return;
    if (saveOnline) {
        hasPendingStore = false;
        await saveOnline();
        return;
    }
    const info = { id, name, updatedAt: Date.now(), slideCount: project.slides.length, isDirty };
    try {
        await deckRepository.save(info, currentProject(), assets === storedAssets ? undefined : assets);
        storedAssets = assets;
        if (get().project === project && get().results === results) hasPendingStore = false;
    } catch (error) {
        report(`Speichern im Browser fehlgeschlagen: ${errorMessage(error)}`, true);
    }
}

export function hasUnstoredChanges(): boolean {
    const { online, isDirty } = get();
    return online ? hasPendingStore || online.state !== "saved" : hasPendingStore && isDirty;
}

// MARK: - .cuedeck file

export const fileTypes = [{ description: "Cuedeck-Projekt", accept: { [deckMimeType]: [".cuedeck"] } }];

let fileTimer: ReturnType<typeof setTimeout> | undefined;
let fileWrites: Promise<void> = Promise.resolve();

/** Writes one after the other, because two open writers on a file would overwrite each other. */
function writeFile(handle: FileSystemFileHandle): Promise<void> {
    fileWrites = fileWrites
        .catch(() => {})
        .then(async () => {
            const { id, project, results, assets } = get();
            // The deck was switched while this write was waiting.
            if (handle !== fileHandle || !id) return;
            const blob = await writeDeck(currentProject(), assets);
            const stream = await handle.createWritable();
            await stream.write(blob);
            await stream.close();
            // An edit made while writing is not in the file yet.
            if (get().project === project && get().results === results) set({ isDirty: false });
            scheduleStore();
        });
    return fileWrites;
}

/** Writes a copy of the open deck to a file, without connecting the two. */
export async function exportFile() {
    const suggestedName = `${get().name}.cuedeck`;
    const blob = await writeDeck(currentProject(), get().assets);
    download(blob, suggestedName);
    report(`«${suggestedName}» heruntergeladen.`);
}

/** Saves to the opened file, or asks for a place; browsers without file access get a download. */
export async function saveFile() {
    if (get().online) return storeNow();
    clearTimeout(fileTimer);
    if (!fileHandle && window.showSaveFilePicker) {
        try {
            fileHandle = await window.showSaveFilePicker({ suggestedName: `${get().name}.cuedeck`, types: fileTypes });
        } catch (error) {
            if (isAbort(error)) return;
            throw error;
        }
        set({ name: fileHandle.name.replace(/\.cuedeck$/i, "") });
    }
    if (!fileHandle) {
        download(await writeDeck(currentProject(), get().assets), `${get().name}.cuedeck`);
        set({ isDirty: false });
        scheduleStore();
        report("Projekt heruntergeladen.");
        return;
    }
    await writeFile(fileHandle);
    savesAutomatically = true;
    report("Gesichert. Änderungen werden ab jetzt automatisch gesichert.");
}

function scheduleFileSave() {
    clearTimeout(fileTimer);
    fileTimer = setTimeout(async () => {
        if (!fileHandle) return;
        try {
            await writeFile(fileHandle);
        } catch (error) {
            savesAutomatically = false;
            report(`Automatisches Sichern fehlgeschlagen: ${errorMessage(error)}`, true);
        }
    }, 1500);
}

// MARK: - Slides

const bytesOf = async (file: File) => new Uint8Array(await file.arrayBuffer());

/** Appends SVG and PNG files ordered by name; returns the index of the first new slide, or null without any. */
export async function importSlides(files: File[]): Promise<number | null> {
    const found: { name: string; bytes: Uint8Array<ArrayBuffer> }[] = [];
    for (const file of files) {
        if (!/\.(svg|png)$/i.test(file.name)) continue;
        const bytes = await bytesOf(file);
        if (pictureFormat(bytes)) found.push({ name: file.name, bytes });
    }
    if (found.length === 0) return null;
    found.sort((a, b) => naturalCompare(a.name, b.name));
    const first = get().project.slides.length;
    edit((project, assets) => {
        for (const { name, bytes } of found) {
            const path = freeSlidePath(name, assets);
            assets[path] = bytes;
            project.slides.push({ id: newID(), file: path, notes: "", hidden: false, blocks: [] });
        }
    });
    return first;
}

function freeSlidePath(name: string, assets: Entries): string {
    let path = `slides/${name}`;
    for (let suffix = 2; assets[path]; suffix++) path = `slides/${suffix}-${name}`;
    return path;
}

/** Swaps only the picture; notes, hidden flag and blocks belong to the slide and stay. */
export async function replaceSlide(index: number, file: File) {
    const bytes = await bytesOf(file);
    const format = pictureFormat(bytes);
    if (!format) throw new Error(`«${file.name}» ist keine SVG- oder PNG-Datei.`);
    edit((project, assets) => {
        const slide = project.slides[index];
        if (!slide.file.toLowerCase().endsWith(`.${format}`)) {
            delete assets[slide.file];
            const base = slide.file.replace(/^slides\//, "").replace(/\.[^.]*$/, "");
            slide.file = freeSlidePath(`${base}.${format}`, assets);
        }
        assets[slide.file] = bytes;
    });
    report(`Folie ${index + 1} durch «${file.name}» ersetzt.`);
}
