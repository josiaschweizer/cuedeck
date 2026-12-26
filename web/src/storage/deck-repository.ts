import type { Project } from "@/lib/project";
import type { Entries } from "@/lib/zip";
import { IndexedDBRepository } from "./indexeddb-repository";

export interface DeckInfo {
    /** The project's `projectId`. */
    id: string;
    name: string;
    updatedAt: number;
    slideCount: number;
    /** Changes that are not in the user's .cuedeck file yet. */
    isDirty: boolean;
}

export interface StoredDeck {
    info: DeckInfo;
    project: Project;
    assets: Entries;
}

/**
 * Where decks are kept between visits. The app only talks to this interface, so a database can replace or join the
 * browser storage without changes to the editor.
 */
export interface DeckRepository {
    list(): Promise<DeckInfo[]>;
    load(id: string): Promise<StoredDeck | null>;
    /** `assets` is left out when the slides did not change, because they are megabytes. */
    save(info: DeckInfo, project: Project, assets?: Entries): Promise<void>;
    remove(id: string): Promise<void>;
}

export const deckRepository: DeckRepository = new IndexedDBRepository();
