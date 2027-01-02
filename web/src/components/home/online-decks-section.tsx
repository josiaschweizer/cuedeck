"use client";

import { useCallback, useEffect, useState } from "react";
import { confirm } from "@/components/ui/confirm-dialog";
import { leaveDeck, listDecks, loadBlockMedia, loadCover, removeDeck, type OnlineDeckInfo, type Role } from "@/online/online-decks";
import { draftIDs, removeDraft } from "@/online/online-drafts";
import { closeOnline, onlineID } from "@/online/online-sync";
import { closeDeck, storeNow, useDeck } from "@/state/deck-store";
import { DeckGrid, DeckTile } from "./deck-grid";

const roleNotes: Record<Role, string> = { owner: "", edit: "mit dir geteilt", view: "nur ansehen" };

interface OnlineDecksSectionProps {
    title?: string;
    /** Runs an action and shows its error. */
    attempt: (action: () => Promise<unknown>) => Promise<void>;
}

/** The signed-in user's presentations and those shared with them. */
export function OnlineDecksSection({ title, attempt }: OnlineDecksSectionProps) {
    const [decks, setDecks] = useState<OnlineDeckInfo[] | null>(null);
    const [unsaved, setUnsaved] = useState<string[]>([]);

    const refresh = useCallback(async () => {
        // Coming back from the editor, the last change may not be saved yet.
        await storeNow();
        setUnsaved(await draftIDs().catch(() => []));
        setDecks(await listDecks());
    }, []);
    useEffect(() => {
        attempt(refresh);
        // eslint-disable-next-line react-hooks/exhaustive-deps -- `attempt` is new on every render
    }, [refresh]);

    async function remove(deck: OnlineDeckInfo) {
        const isOwner = deck.role === "owner";
        const confirmed = await confirm(
            isOwner
                ? {
                      title: `«${deck.name}» online löschen?`,
                      text: "Die Präsentation wird für alle gelöscht, mit denen du sie geteilt hast. Das lässt sich nicht rückgängig machen.",
                      action: "Löschen",
                  }
                : {
                      title: `«${deck.name}» aus deiner Liste entfernen?`,
                      text: "Für die anderen bleibt die Präsentation bestehen. Mit dem Link kommst du wieder dazu.",
                      action: "Entfernen",
                  },
        );
        if (!confirmed) return;
        if (useDeck.getState().id === onlineID(deck.id)) {
            await closeOnline();
            closeDeck();
        }
        await (isOwner ? removeDeck(deck.id) : leaveDeck(deck.id));
        await removeDraft(deck.id).catch(() => {});
        await refresh();
    }

    if (!decks) return <p className="text-muted">Präsentationen werden geladen …</p>;
    if (decks.length === 0) return <p className="text-muted">Du hast noch keine Präsentation online.</p>;
    return (
        <DeckGrid title={title}>
            {decks.map((deck) => (
                <DeckTile
                    key={deck.id}
                    href={`/online/${deck.id}`}
                    name={deck.name}
                    slideCount={deck.slideCount}
                    updatedAt={deck.updatedAt}
                    notes={[roleNotes[deck.role], unsaved.includes(deck.id) && "Änderungen noch nicht online"]}
                    coverKey={JSON.stringify(deck.cover)}
                    loadCover={async () =>
                        deck.cover && {
                            bytes: deck.cover.hash ? await loadCover(deck.id, deck.cover.hash) : undefined,
                            background: deck.cover.background,
                            blocks: deck.cover.blocks,
                            animations: deck.cover.animations,
                            media: await loadBlockMedia(deck.id, deck.cover.blocks),
                        }
                    }
                    onRemove={() => attempt(() => remove(deck))}
                />
            ))}
        </DeckGrid>
    );
}
