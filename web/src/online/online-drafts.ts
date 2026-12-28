import { transact } from "@/storage/database";
import type { Draft } from "./deck-changes";

/** Online changes that are not saved yet, kept in this browser so that a reload or a crash does not lose them. */
export const saveDraft = (deckID: string, draft: Draft) =>
    transact<void>("readwrite", ["drafts"], (store) => store("drafts").put(draft, deckID));

export const loadDraft = (deckID: string) =>
    transact<Draft | undefined>("readonly", ["drafts"], (store) => store("drafts").get(deckID));

export const removeDraft = (deckID: string) =>
    transact<void>("readwrite", ["drafts"], (store) => store("drafts").delete(deckID));

/** Ids of the decks with unsaved changes. */
export const draftIDs = () => transact<string[]>("readonly", ["drafts"], (store) => store("drafts").getAllKeys());

export const forgetDrafts = () => transact<void>("readwrite", ["drafts"], (store) => store("drafts").clear());
