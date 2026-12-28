// Small wrappers around browser features. The file system and screen APIs exist only in Chromium browsers and are
// missing from TypeScript's DOM types.

interface FilePickerOptions {
    suggestedName?: string;
    types: { description: string; accept: Record<string, string[]> }[];
}

export interface ScreenInfo {
    availLeft: number;
    availTop: number;
    availWidth: number;
    availHeight: number;
}

declare global {
    interface Window {
        showOpenFilePicker?: (options: FilePickerOptions) => Promise<FileSystemFileHandle[]>;
        showSaveFilePicker?: (options: FilePickerOptions) => Promise<FileSystemFileHandle>;
        getScreenDetails?: () => Promise<{ screens: ScreenInfo[]; currentScreen: ScreenInfo }>;
    }
    interface Screen {
        isExtended?: boolean;
    }
    interface Navigator {
        keyboard?: { lock?: (keys: string[]) => Promise<void>; unlock?: () => void };
    }
    interface DataTransferItem {
        getAsFileSystemHandle?: () => Promise<FileSystemHandle | null>;
    }
}

export const isMac = () => /Mac|iPhone|iPad/.test(navigator.platform);

/** "⌘S" on a Mac, "Ctrl+S" elsewhere. */
export const shortcut = (key: string) => (isMac() ? `⌘${key}` : `Ctrl+${key === "↩" ? "Enter" : key}`);

/** Database errors are plain objects with a message; a lost connection has a different text in every browser. */
export function errorMessage(error: unknown): string {
    const message = (error as { message?: unknown } | null)?.message;
    const text = typeof message === "string" ? message : String(error);
    return /failed to fetch|load failed|networkerror/i.test(text) ? "Keine Verbindung zum Server." : text;
}
export const isAbort = (error: unknown) => error instanceof DOMException && error.name === "AbortError";

/** File picker; resolves to the chosen files, empty when cancelled. */
export function pickFiles(options: { accept?: string; multiple?: boolean; folder?: boolean } = {}): Promise<File[]> {
    return new Promise((resolve) => {
        const input = document.createElement("input");
        input.type = "file";
        input.accept = options.accept ?? "";
        input.multiple = options.multiple ?? false;
        input.webkitdirectory = options.folder ?? false;
        input.addEventListener("change", () => resolve([...(input.files ?? [])]));
        input.addEventListener("cancel", () => resolve([]));
        input.click();
    });
}

export function download(blob: Blob, name: string) {
    const url = URL.createObjectURL(blob);
    const link = document.createElement("a");
    link.href = url;
    link.download = name;
    link.click();
    setTimeout(() => URL.revokeObjectURL(url), 60_000);
}
