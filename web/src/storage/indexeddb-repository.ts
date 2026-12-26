import { readProject, type Project } from "@/lib/project";
import type { Entries } from "@/lib/zip";
import type { DeckInfo, DeckRepository, StoredDeck } from "./deck-repository";

type StoreName = "decks" | "assets";

interface DeckRecord {
    info: DeckInfo;
    project: Project;
}

/** Keeps decks in this browser. Slides live in their own store, so saving a note does not rewrite them. */
export class IndexedDBRepository implements DeckRepository {
    async list(): Promise<DeckInfo[]> {
        const records = await this.run<DeckRecord[]>("readonly", (store) => store("decks").getAll());
        return records.map(({ info }) => info).sort((a, b) => b.updatedAt - a.updatedAt);
    }

    async load(id: string): Promise<StoredDeck | null> {
        const record = await this.run<DeckRecord | undefined>("readonly", (store) => store("decks").get(id));
        const assets = await this.run<Entries | undefined>("readonly", (store) => store("assets").get(id));
        return record && assets ? { info: record.info, project: readProject(record.project), assets } : null;
    }

    async save(info: DeckInfo, project: Project, assets?: Entries): Promise<void> {
        await this.run("readwrite", (store) => {
            if (assets) store("assets").put(assets, info.id);
            return store("decks").put({ info, project }, info.id);
        });
    }

    async remove(id: string): Promise<void> {
        await this.run("readwrite", (store) => {
            store("assets").delete(id);
            return store("decks").delete(id);
        });
    }

    private async run<T>(
        mode: IDBTransactionMode,
        work: (store: (name: StoreName) => IDBObjectStore) => IDBRequest,
    ): Promise<T> {
        const database = await this.open();
        try {
            return await new Promise<T>((resolve, reject) => {
                const transaction = database.transaction(["decks", "assets"], mode);
                const request = work((name) => transaction.objectStore(name));
                transaction.oncomplete = () => resolve(request.result);
                transaction.onerror = transaction.onabort = () => reject(transaction.error);
            });
        } finally {
            database.close();
        }
    }

    private open(): Promise<IDBDatabase> {
        return new Promise((resolve, reject) => {
            const request = indexedDB.open("cuedeck", 1);
            request.onupgradeneeded = () => {
                request.result.createObjectStore("decks");
                request.result.createObjectStore("assets");
            };
            request.onsuccess = () => resolve(request.result);
            request.onerror = () => reject(request.error);
        });
    }
}
