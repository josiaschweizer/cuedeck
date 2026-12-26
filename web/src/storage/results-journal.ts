import type { Results } from "@/lib/project";

/**
 * Copy of the timer results, written synchronously on every stop, so a time survives a crash right after the key
 * press. When a deck opens, the copy with the higher revision wins.
 */
interface JournalEntry {
    revision: number;
    results: Results;
}

const key = (projectId: string) => `cuedeck.results.${projectId}`;

export function writeJournal(projectId: string, entry: JournalEntry) {
    try {
        localStorage.setItem(key(projectId), JSON.stringify(entry));
    } catch {
        // The deck repository stores the results a moment later anyway.
    }
}

export function readJournal(projectId: string): JournalEntry | null {
    try {
        return JSON.parse(localStorage.getItem(key(projectId)) ?? "null");
    } catch {
        return null;
    }
}

export function removeJournal(projectId: string) {
    localStorage.removeItem(key(projectId));
}
