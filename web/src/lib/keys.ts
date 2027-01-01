import { groupTitle, keyField, keyList, slotTitle, timerTitle, type KeyField, type Project } from "./project";

// Key names are the ones the Mac app stores in presentations and settings.json (PresentationKey.swift).

const namesByEventKey: Record<string, string> = {
    " ": "space",
    Enter: "return",
    Tab: "tab",
    Escape: "esc",
    Backspace: "delete",
    ArrowLeft: "left",
    ArrowRight: "right",
    ArrowDown: "down",
    ArrowUp: "up",
    PageUp: "pageup",
    PageDown: "pagedown",
    Home: "home",
    End: "end",
};

const displayNames: Record<string, string> = {
    space: "Leertaste",
    return: "↩",
    enter: "Enter",
    tab: "⇥",
    esc: "Esc",
    delete: "⌫",
    left: "←",
    right: "→",
    down: "↓",
    up: "↑",
    pageup: "Bild ↑",
    pagedown: "Bild ↓",
    home: "Pos1",
    end: "Ende",
};

type KeyPress = Pick<KeyboardEvent, "key" | "code" | "metaKey" | "ctrlKey" | "altKey">;

/** Names of a key press, most specific first ("num1" before "1"); empty for shortcuts and dead keys. */
export function keyNames(event: KeyPress): string[] {
    if (event.metaKey || event.ctrlKey || event.altKey) return [];
    if (event.code === "NumpadEnter") return ["enter"];
    if (/^F([1-9]|1[0-2])$/.test(event.key)) return [event.key.toLowerCase()];
    if (namesByEventKey[event.key]) return [namesByEventKey[event.key]];
    if (event.key.length !== 1) return [];
    const character = event.key.toLowerCase();
    const isKeypadDigit = /^Numpad\d$/.test(event.code) && /\d/.test(character);
    return isKeypadDigit ? [`num${event.code.slice(6)}`, character] : [character];
}

export function displayKey(name: string): string {
    const lower = name.toLowerCase();
    if (displayNames[lower]) return displayNames[lower];
    return /^num\d$/.test(lower) ? `Ziffernblock ${lower[3]}` : name.toUpperCase();
}

function isKeyName(name: unknown): name is string {
    if (typeof name !== "string") return false;
    const lower = name.trim().toLowerCase();
    return lower.length === 1 || lower in displayNames || /^(num\d|f([1-9]|1[0-2]))$/.test(lower);
}

const isSameKey = (a: string, b: string) => a.trim().toLowerCase() === b.trim().toLowerCase();

// MARK: - App-wide actions

export const globalActions = {
    next: { title: "Weiter", keys: ["right", "down", "pagedown", "space"] },
    previous: { title: "Zurück", keys: ["left", "up", "pageup"] },
    jump: { title: "Springen (Nummer, dann diese Taste)", keys: ["return", "enter"] },
    end: { title: "Beenden (verwirft zuerst eine getippte Nummer)", keys: ["esc"] },
    toggleProjector: { title: "Beamer schwarz / ausblenden", keys: ["b", "."] },
    swapScreens: { title: "Bildschirme tauschen", keys: ["s"] },
};

export type GlobalAction = keyof typeof globalActions;
export type KeyBindings = Record<GlobalAction, string[]>;
export const globalActionNames = Object.keys(globalActions) as GlobalAction[];

/** Actions missing from stored or imported data keep their default keys. */
export function readBindings(raw: unknown): KeyBindings {
    const stored = (raw ?? {}) as Record<string, unknown>;
    return Object.fromEntries(
        globalActionNames.map((action) => {
            const keys = stored[action];
            return [action, Array.isArray(keys) ? keys.filter(isKeyName) : globalActions[action].keys];
        }),
    ) as KeyBindings;
}

// MARK: - Project actions

export type ProjectActionType = "toggleTimer" | "startGroup" | "resetGroup" | "switchSource" | "resetResults";

export interface ProjectAction {
    type: ProjectActionType;
    /** Timer, group or slot; empty for "resetResults". */
    id: string;
    title: string;
    keys: string[];
}

/** Actions of a project with their keys, in the order in which keys bound twice resolve. */
export function projectActions(project: Project): ProjectAction[] {
    const action = (type: ProjectActionType, id: string, keys: KeyField | undefined, title: string) => ({
        type,
        id,
        title,
        keys: keyList(keys),
    });
    const sorted = <T>(items: Record<string, T>) => Object.entries(items).sort(([a], [b]) => (a < b ? -1 : 1));
    return [
        ...sorted(project.timers).map(([id, timer]) =>
            action("toggleTimer", id, timer.stopKey, `Timer «${timerTitle(project, id)}» stoppen / weiter`),
        ),
        ...sorted(project.timerGroups).flatMap(([id, group]) => [
            action("startGroup", id, group.startKey, `Gruppe «${groupTitle(project, id)}» starten`),
            action("resetGroup", id, group.resetKey, `Gruppe «${groupTitle(project, id)}» zurücksetzen`),
        ]),
        ...sorted(project.sources).map(([id, slot]) =>
            action("switchSource", id, slot.switchKey, `Quelle von «${slotTitle(project, id)}» wechseln`),
        ),
        action("resetResults", "", project.settings.resetResultsKey, "Ergebnisse zurücksetzen"),
    ];
}

export function setProjectKeys(project: Project, type: ProjectActionType, id: string, keys: string[]) {
    const value = keyField(keys);
    switch (type) {
        case "toggleTimer":
            project.timers[id].stopKey = value;
            break;
        case "startGroup":
            project.timerGroups[id].startKey = value;
            break;
        case "resetGroup":
            project.timerGroups[id].resetKey = value;
            break;
        case "switchSource":
            project.sources[id].switchKey = value;
            break;
        case "resetResults":
            project.settings.resetResultsKey = value;
            break;
    }
}

/** Identifies an action in conflict checks. */
export const actionRef = (type: GlobalAction | ProjectActionType, id = "") => `${type}:${id}`;

/** Titles of the other actions that use `key`. */
export function keyConflicts(bindings: KeyBindings, project: Project | null, key: string, self: string): string[] {
    const entries = [
        ...globalActionNames.map((action) => ({
            ref: actionRef(action),
            title: globalActions[action].title,
            keys: bindings[action],
        })),
        ...(project ? projectActions(project) : []).map(({ type, id, title, keys }) => ({
            ref: actionRef(type, id),
            title,
            keys,
        })),
    ];
    return entries
        .filter(({ ref, keys }) => ref !== self && keys.some((other) => isSameKey(other, key)))
        .map(({ title }) => title);
}

// MARK: - Routing

export type PresentationAction =
    { type: GlobalAction } | { type: ProjectActionType; id: string } | { type: "digit"; digit: string };

/**
 * The action for a key press, or null. Project keys win, but only while their action makes sense (`isApplicable`), so
 * "1" stops a running timer and types a slide number otherwise.
 */
export function resolveKey(
    event: KeyPress,
    bindings: KeyBindings,
    project: Project,
    isApplicable: (action: ProjectAction) => boolean,
): PresentationAction | null {
    const names = keyNames(event);
    const actions = projectActions(project);
    for (const name of names) {
        const action = actions.find(
            (candidate) => candidate.keys.some((key) => isSameKey(key, name)) && isApplicable(candidate),
        );
        if (action) return { type: action.type, id: action.id };
    }
    for (const name of names) {
        const action = globalActionNames.find((candidate) => bindings[candidate].some((key) => isSameKey(key, name)));
        if (action) return { type: action };
        if (/^\d$/.test(name)) return { type: "digit", digit: name };
    }
    return null;
}
