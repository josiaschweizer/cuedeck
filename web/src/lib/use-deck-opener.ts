"use client";

import { useRouter } from "next/navigation";
import { confirm } from "@/components/ui/confirm-dialog";
import { useAccount } from "@/online/account-store";
import { createDeck as createOnlineDeck } from "@/online/online-decks";
import { createDeck, fileTypes, openFile, report } from "@/state/deck-store";
import { goTo } from "@/state/editor-store";
import { errorMessage, isAbort, pickFiles } from "./browser";
import { readDeck } from "./deck-file";
import { emptyProject, type Project } from "./project";
import type { Entries } from "./zip";

const mayReplace = (name: string) =>
    confirm({
        title: `Kopie von «${name}» ersetzen?`,
        text: "In diesem Browser liegt dieses Projekt mit Änderungen, die in keiner Datei gesichert sind.",
        action: "Ersetzen",
    });

/**
 * Opening and creating decks, followed by the switch to the editor. With an account they go online, otherwise they stay
 * in this browser. `onProgress` gets a text while a deck is uploaded, and an empty one afterwards.
 */
export function useDeckOpener(onProgress: (text: string) => void) {
    const router = useRouter();

    function show(address: string) {
        goTo(0);
        router.push(address);
    }

    /** Opens `openLocally`'s deck instead when the upload fails, so presenting never depends on the internet. */
    async function openPreferablyOnline(
        name: string,
        read: () => Promise<{ project: Project; assets: Entries }>,
        openLocally: () => Promise<string | null>,
    ) {
        let problem = "";
        if (useAccount.getState().email) {
            const { project, assets } = await read();
            onProgress(`«${name}» wird hochgeladen …`);
            try {
                show(`/online/${await createOnlineDeck(name, project, assets)}`);
                return;
            } catch (error) {
                problem = errorMessage(error);
            } finally {
                onProgress("");
            }
        }
        const id = await openLocally();
        if (!id) return;
        if (problem) report(`Hochladen fehlgeschlagen: ${problem} Das Projekt ist nur in diesem Browser.`, true);
        show(`/decks/${encodeURIComponent(id)}`);
    }

    const openDeckFile = (file: File, handle: FileSystemFileHandle | null) =>
        openPreferablyOnline(
            file.name.replace(/\.(cuedeck|zip)$/i, ""),
            () => readDeck(file),
            () => openFile(file, handle, mayReplace),
        );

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

    const newDeck = () =>
        openPreferablyOnline("Unbenannt", async () => ({ project: emptyProject(), assets: {} }), createDeck);

    return { pickDeck, openDropped, newDeck };
}
