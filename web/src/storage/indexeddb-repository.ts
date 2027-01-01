import { adoptPictures } from "@/lib/deck-file";
import { readProject, type Project } from "@/lib/project";
import type { Entries } from "@/lib/zip";
import { transact } from "./database";
import type { DeckInfo, DeckRepository, StoredDeck } from "./deck-repository";

interface DeckRecord {
    info: DeckInfo;
    project: Project;
}

/** Keeps decks in this browser. Slides live in their own store, so saving a note does not rewrite them. */
export class IndexedDBRepository implements DeckRepository {
    async list(): Promise<DeckInfo[]> {
        const records = await transact<DeckRecord[]>("readonly", ["decks"], (store) => store("decks").getAll());
        return records.map(({ info }) => info).sort((a, b) => b.updatedAt - a.updatedAt);
    }

    async load(id: string): Promise<StoredDeck | null> {
        const record = await transact<DeckRecord | undefined>("readonly", ["decks"], (store) => store("decks").get(id));
        const assets = await transact<Entries | undefined>("readonly", ["assets"], (store) => store("assets").get(id));
        // Decks stored before pictures were named by their content are converted.
        return record && assets
            ? { info: record.info, ...(await adoptPictures(readProject(record.project), assets)) }
            : null;
    }

    async save(info: DeckInfo, project: Project, assets?: Entries): Promise<void> {
        await transact("readwrite", ["decks", "assets"], (store) => {
            if (assets) store("assets").put(assets, info.id);
            return store("decks").put({ info, project }, info.id);
        });
    }

    async remove(id: string): Promise<void> {
        await transact("readwrite", ["decks", "assets"], (store) => {
            store("assets").delete(id);
            return store("decks").delete(id);
        });
    }
}
