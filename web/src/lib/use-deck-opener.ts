"use client";

import { useRouter } from "next/navigation";
import { confirm } from "@/components/ui/confirm-dialog";
import { createDeck, fileTypes, openFile } from "@/state/deck-store";
import { goTo } from "@/state/editor-store";
import { isAbort, pickFiles } from "./browser";

const mayReplace = (name: string) =>
    confirm({
        title: `Kopie von «${name}» ersetzen?`,
        text: "In diesem Browser liegt dieses Projekt mit Änderungen, die in keiner Datei gesichert sind.",
        action: "Ersetzen",
    });

/** Opening decks from files, followed by the switch to the editor. */
export function useDeckOpener() {
    const router = useRouter();

    async function openDeckFile(file: File, handle: FileSystemFileHandle | null) {
        const id = await openFile(file, handle, mayReplace);
        if (!id) return;
        goTo(0);
        router.push(`/decks/${encodeURIComponent(id)}`);
    }

    async function pickDeck() {
        if (!window.showOpenFilePicker) {
            const [file] = await pickFiles({ accept: ".cuedeck" });
            if (file) await openDeckFile(file, null);
            return;
        }
        try {
            const [handle] = await window.showOpenFilePicker({ types: fileTypes });
            await openDeckFile(await handle.getFile(), handle);
        } catch (error) {
            if (!isAbort(error)) throw error;
        }
    }

    /** Opens the .cuedeck file of a drop; returns whether there was one. */
    async function openDropped(data: DataTransfer): Promise<boolean> {
        const files = [...data.files];
        const position = files.findIndex((file) => /\.cuedeck$/i.test(file.name));
        if (position < 0) return false;
        // Requested before the first await; it allows saving back to the dropped file.
        const handle = [...data.items].filter(({ kind }) => kind === "file")[position]?.getAsFileSystemHandle?.();
        const resolved = await handle?.catch(() => null);
        await openDeckFile(files[position], resolved instanceof FileSystemFileHandle ? resolved : null);
        return true;
    }

    async function newDeck() {
        const id = await createDeck();
        goTo(0);
        router.push(`/decks/${encodeURIComponent(id)}`);
    }

    return { pickDeck, openDropped, newDeck };
}
