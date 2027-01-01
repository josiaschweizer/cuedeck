import type { SupabaseClient } from "@supabase/supabase-js";
import { errorMessage } from "@/lib/browser";
import { openShared, rebaseDeck, report, useDeck, type SyncState } from "@/state/deck-store";
import { changesBetween, draftOf, hasChanges, mergeRemote, type DeckContent } from "./deck-changes";
import { joinDeck, loadDeck, roleIn, saveChanges, watchDeck } from "./online-decks";
import { loadDraft, removeDraft, saveDraft } from "./online-drafts";
import { linkClient, requireSupabase, supabase } from "./supabase";

const linkKey = (deckID: string) => `cuedeck.link.${deckID}`;

/** Remembers a link's token for this tab, so a reload still works without an account. */
export const rememberLink = (deckID: string, token: string) => sessionStorage.setItem(linkKey(deckID), token);

/** Id of an online deck in the deck store. A local deck from an exported file has the same project id. */
export const onlineID = (deckID: string) => `online:${deckID}`;

interface Session {
    client: SupabaseClient;
    deckID: string;
    /** The state both sides last agreed on; own and other people's changes are relative to it. */
    base: DeckContent;
    /** The editor's state, kept here because the editor may switch decks before it is saved. */
    latest: DeckContent;
    revision: number;
    stopWatching: () => void;
}

let session: Session | null = null;
/** Saves and loads run one after the other, because both move `base`. */
let queue: Promise<void> = Promise.resolve();
/** Drafts are written in order too, so an old one never replaces a newer one. */
let draftQueue: Promise<unknown> = Promise.resolve();
let isPaused = false;
let needsRefresh = false;
let retry: ReturnType<typeof setTimeout> | undefined;

function enqueue(work: () => Promise<void>): Promise<void> {
    const result = queue.then(work);
    queue = result.catch(() => {});
    return result;
}

const isOpen = ({ deckID }: Session) => useDeck.getState().id === onlineID(deckID);

function current(): DeckContent {
    const { name, project, assets } = useDeck.getState();
    return { name, project, assets };
}

/** Opens an online deck in the editor; returns false when it does not exist or is not shared. */
export async function openOnline(deckID: string): Promise<boolean> {
    if (session?.deckID === deckID && isOpen(session)) return true;
    await closeOnline();
    const token = sessionStorage.getItem(linkKey(deckID));
    const isSignedIn = Boolean((await supabase?.auth.getSession())?.data.session);
    if (token && isSignedIn) {
        await joinDeck(token);
        sessionStorage.removeItem(linkKey(deckID));
    }
    const client = token && !isSignedIn ? linkClient(token) : requireSupabase();
    const [deck, role] = await Promise.all([loadDeck(client, deckID), roleIn(client, deckID)]);
    if (!deck) return false;
    const { content, revision } = deck;
    const draft = role === "view" ? undefined : await loadDraft(deckID).catch(() => undefined);
    const latest = draft ? mergeRemote(draft.mine, draft.base, content) : content;
    const opened: Session = { client, deckID, base: content, latest, revision, stopWatching: () => {} };
    session = opened;
    openShared(onlineID(deckID), latest, { deckID, role, state: draft ? "saving" : "saved" }, save);
    if (draft) {
        report("Änderungen vom letzten Mal wiederhergestellt.");
        save();
    }
    opened.stopWatching = watchDeck(client, deckID, (announced) => {
        if (announced === null || announced > opened.revision) refresh();
    });
    return true;
}

/** Saves what is left and stops listening. Fails when saving fails, so nothing gets lost silently. */
export async function closeOnline() {
    const closing = session;
    if (!closing) return;
    clearTimeout(retry);
    await queue;
    if (hasChanges(changesBetween(closing.base, closing.latest))) await enqueue(() => push(closing));
    closing.stopWatching();
    if (session === closing) session = null;
}

/** While presenting, changes by others wait, so the slides do not change in front of the audience. */
export function pauseRefresh(paused: boolean) {
    isPaused = paused;
    if (!paused && needsRefresh) refresh();
}

function setSyncState(active: Session, state: SyncState) {
    const { online } = useDeck.getState();
    if (online && isOpen(active)) useDeck.setState({ online: { ...online, state } });
}

/** Keeps what is not saved online in this browser; returns whether that worked. */
function keepDraft(active: Session): Promise<boolean> {
    const result = draftQueue
        .then(() => {
            const draft = draftOf(active.base, active.latest);
            return draft ? saveDraft(active.deckID, draft) : removeDraft(active.deckID);
        })
        .then(
            () => true,
            () => false,
        );
    draftQueue = result;
    return result;
}

/** Called by the deck store shortly after every change. */
async function save(): Promise<void> {
    const active = session;
    if (!active) return;
    if (isOpen(active)) active.latest = current();
    clearTimeout(retry);
    const isKept = keepDraft(active);
    try {
        await enqueue(() => push(active));
    } catch (error) {
        setSyncState(active, "failed");
        const hint = (await isKept) ? " Die Änderungen sind in diesem Browser gesichert." : "";
        report(`Online sichern fehlgeschlagen: ${errorMessage(error)}${hint}`, true);
        const isForbidden = (error as { code?: string }).code === "42501";
        if (!isForbidden) retry = setTimeout(save, 5000);
    }
}

async function push(active: Session) {
    const content = active.latest;
    const changes = changesBetween(active.base, content);
    if (hasChanges(changes)) {
        setSyncState(active, "saving");
        const revision = await saveChanges(active.client, active.deckID, changes, content.assets);
        active.base = content;
        await keepDraft(active);
        // Otherwise somebody else saved in between, and their changes still have to be loaded.
        if (revision === active.revision + 1) active.revision = revision;
        else refresh();
        if (useDeck.getState().status.isError) report("");
    }
    setSyncState(active, "saved");
}

function refresh(): Promise<void> {
    const active = session;
    if (isPaused) needsRefresh = true;
    if (isPaused || !active) return Promise.resolve();
    needsRefresh = false;
    return enqueue(() => pull(active)).catch((error) =>
        report(`Änderungen laden fehlgeschlagen: ${errorMessage(error)}`, true),
    );
}

async function pull(active: Session) {
    const deck = await loadDeck(active.client, active.deckID, { ...active.base.assets, ...active.latest.assets });
    if (session !== active || !isOpen(active)) return;
    if (!deck) {
        report("Diese Präsentation wurde gelöscht oder ist nicht mehr geteilt.", true);
        return;
    }
    if (isPaused) {
        needsRefresh = true;
        return;
    }
    rebaseDeck((content, isUndoStep) => mergeRemote(content, active.base, deck.content, !isUndoStep));
    active.base = deck.content;
    active.latest = current();
    active.revision = deck.revision;
}
