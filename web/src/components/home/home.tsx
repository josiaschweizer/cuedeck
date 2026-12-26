"use client";

import { Trash2 } from "lucide-react";
import Link from "next/link";
import { useEffect, useState, type DragEvent } from "react";
import { Button } from "@/components/ui/button";
import { confirm } from "@/components/ui/confirm-dialog";
import { errorMessage } from "@/lib/browser";
import { useDeckOpener } from "@/lib/use-deck-opener";
import { forgetDeck, storeNow } from "@/state/deck-store";
import { deckRepository, type DeckInfo } from "@/storage/deck-repository";

async function storedDecks(): Promise<DeckInfo[]> {
    // Coming back from the editor, the last change may not be stored yet.
    await storeNow();
    return deckRepository.list();
}

export function Home() {
    const { pickDeck, openDropped, newDeck } = useDeckOpener();
    const [decks, setDecks] = useState<DeckInfo[]>([]);
    const [error, setError] = useState("");

    async function attempt(action: () => Promise<unknown>) {
        setError("");
        try {
            await action();
        } catch (reason) {
            setError(errorMessage(reason));
        }
    }

    useEffect(() => {
        storedDecks().then(setDecks, (reason) => setError(errorMessage(reason)));
    }, []);

    async function remove(deck: DeckInfo) {
        const confirmed = await confirm({
            title: `«${deck.name}» aus diesem Browser entfernen?`,
            text: deck.isDirty
                ? "Dieses Projekt hat Änderungen, die in keiner Datei gesichert sind. Sie gehen verloren."
                : "Deine .cuedeck-Datei bleibt erhalten.",
            action: "Entfernen",
        });
        if (!confirmed) return;
        await forgetDeck(deck.id);
        setDecks(await storedDecks());
    }

    function drop(event: DragEvent) {
        event.preventDefault();
        const data = event.dataTransfer;
        attempt(async () => {
            if (!(await openDropped(data))) throw new Error("Das ist keine .cuedeck-Datei.");
        });
    }

    return (
        <main
            className="flex min-h-full flex-col items-center justify-center gap-5 p-6 text-center"
            onDragOver={(event) => event.preventDefault()}
            onDrop={drop}
        >
            <h1 className="text-4xl font-semibold tracking-tight">Cuedeck</h1>
            <p>Öffne eine Cuedeck-Datei, um die Präsentation zu üben, zu halten oder zu bearbeiten.</p>
            <div className="flex gap-2">
                <Button variant="primary" onClick={() => attempt(pickDeck)}>
                    Datei öffnen …
                </Button>
                <Button onClick={() => attempt(newDeck)}>Neues Projekt</Button>
            </div>
            {decks.length > 0 && (
                <ul className="w-full max-w-md divide-y divide-line rounded-lg border border-line bg-panel text-left">
                    {decks.map((deck) => (
                        <li key={deck.id} className="flex items-center gap-2 pr-2">
                            <Link href={`/decks/${encodeURIComponent(deck.id)}`} className="flex-1 px-4 py-2.5">
                                <span className="font-semibold">{deck.name}</span>
                                <span className="block text-xs text-muted">
                                    {deck.slideCount} Folien ·{" "}
                                    {new Date(deck.updatedAt).toLocaleString("de-CH", {
                                        dateStyle: "medium",
                                        timeStyle: "short",
                                    })}
                                    {deck.isDirty && " · nicht in der Datei gesichert"}
                                </span>
                            </Link>
                            <Button
                                variant="plain"
                                aria-label={`${deck.name} entfernen`}
                                onClick={() => attempt(() => remove(deck))}
                            >
                                <Trash2 size={16} />
                            </Button>
                        </li>
                    ))}
                </ul>
            )}
            {error && <p className="text-danger">{error}</p>}
            <p className="text-muted">
                Du kannst die Datei auch hierher ziehen. Projekte bleiben in diesem Browser und werden nicht
                hochgeladen.
            </p>
        </main>
    );
}
