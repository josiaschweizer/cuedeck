import { adoptPictures } from "@/lib/deck-file";
import { readProject } from "@/lib/project";
import { transact } from "@/storage/database";
import type { DeckContent, Draft } from "./deck-changes";

/** Online changes that are not saved yet, kept in this browser so that a reload or a crash does not lose them. */
export const saveDraft = (deckID: string, draft: Draft) =>
    transact<void>("readwrite", ["drafts"], (store) => store("drafts").put(draft, deckID));

/** Drafts from before pictures were named by their content are converted. */
const converted = async ({ name, project, assets }: DeckContent): Promise<DeckContent> => ({
    name,
    ...(await adoptPictures(readProject(project), assets)),
});

export async function loadDraft(deckID: string): Promise<Draft | undefined> {
    const draft = await transact<Draft | undefined>("readonly", ["drafts"], (store) => store("drafts").get(deckID));
    return draft && { base: await converted(draft.base), mine: await converted(draft.mine) };
}

export const removeDraft = (deckID: string) =>
    transact<void>("readwrite", ["drafts"], (store) => store("drafts").delete(deckID));

/** Ids of the decks with unsaved changes. */
export const draftIDs = () => transact<string[]>("readonly", ["drafts"], (store) => store("drafts").getAllKeys());

export const forgetDrafts = () => transact<void>("readwrite", ["drafts"], (store) => store("drafts").clear());
