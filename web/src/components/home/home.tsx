"use client";

import { FolderOpen, Plus } from "lucide-react";
import { useEffect, useState, type DragEvent } from "react";
import { Button } from "@/components/ui/button";
import { confirm } from "@/components/ui/confirm-dialog";
import { errorMessage } from "@/lib/browser";
import { backgroundOf, pictureOf } from "@/lib/project";
import { useDeckOpener } from "@/lib/use-deck-opener";
import { useAccount } from "@/online/account-store";
import { isOnlineConfigured } from "@/online/supabase";
import { forgetDeck, storeNow } from "@/state/deck-store";
import { deckRepository, type DeckInfo } from "@/storage/deck-repository";
import { AccountMenu } from "./account-menu";
import { DeckGrid, DeckTile, type Cover } from "./deck-grid";
import { OnlineDecksSection } from "./online-decks-section";

async function storedDecks(): Promise<DeckInfo[]> {
    // Coming back from the editor, the last change may not be stored yet.
    await storeNow();
    return deckRepository.list();
}

async function storedCover(id: string): Promise<Cover | undefined> {
    const deck = await deckRepository.load(id);
    const slide = deck?.project.slides[0];
    if (!deck || !slide) return undefined;
    return {
        bytes: pictureOf(slide, deck.assets),
        background: backgroundOf(slide),
        blocks: slide.blocks,
        animations: slide.animations,
        media: deck.assets,
    };
}

export function Home() {
    const [decks, setDecks] = useState<DeckInfo[]>([]);
    const [error, setError] = useState("");
    const [progress, setProgress] = useState("");
    const isSignedIn = useAccount((state) => Boolean(state.email));
    const { pickDeck, openDropped, newDeck } = useDeckOpener(setProgress);
    const isBusy = progress !== "";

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
        if (isBusy) return;
        attempt(async () => {
            if (!(await openDropped(data))) throw new Error("Das ist keine .cuedeck-Datei.");
        });
    }

    return (
        <div className="flex min-h-full flex-col" onDragOver={(event) => event.preventDefault()} onDrop={drop}>
            <header className="border-b border-line bg-panel">
                <div className="mx-auto flex h-14 max-w-6xl items-center justify-between gap-4 px-6">
                    <span className="flex items-center gap-2.5 text-base font-semibold">
                        <Logo />
                        Cuedeck
                    </span>
                    {isOnlineConfigured && <AccountMenu attempt={attempt} />}
                </div>
            </header>
            <main className="mx-auto flex w-full max-w-6xl flex-1 flex-col gap-8 px-6 py-10">
                <div className="flex flex-wrap items-center justify-between gap-3">
                    <h1 className="text-2xl font-semibold tracking-tight">Präsentationen</h1>
                    <div className="flex gap-2">
                        <Button disabled={isBusy} onClick={() => attempt(pickDeck)}>
                            <FolderOpen size={16} />
                            Datei öffnen …
                        </Button>
                        <Button variant="primary" disabled={isBusy} onClick={() => attempt(newDeck)}>
                            <Plus size={16} />
                            Neu
                        </Button>
                    </div>
                </div>
                {progress && <p role="status">{progress}</p>}
                {error && (
                    <p role="alert" className="text-danger">
                        {error}
                    </p>
                )}
                {isSignedIn && <OnlineDecksSection title={decks.length > 0 ? "Online" : undefined} attempt={attempt} />}
                {decks.length > 0 && (
                    <DeckGrid title={isSignedIn ? "Nur in diesem Browser" : undefined}>
                        {decks.map((deck) => (
                            <DeckTile
                                key={deck.id}
                                href={`/decks/${encodeURIComponent(deck.id)}`}
                                name={deck.name}
                                slideCount={deck.slideCount}
                                updatedAt={deck.updatedAt}
                                notes={[deck.isDirty && "nicht in der Datei gesichert"]}
                                coverKey={String(deck.updatedAt)}
                                loadCover={() => storedCover(deck.id)}
                                onRemove={() => attempt(() => remove(deck))}
                            />
                        ))}
                    </DeckGrid>
                )}
                <p
                    className="mt-auto rounded-xl border border-dashed border-line px-6 py-8 text-center text-balance
                        text-muted"
                >
                    Zieh eine .cuedeck-Datei hierher, um sie zu öffnen.{" "}
                    {isSignedIn
                        ? "Sie wird als Kopie in dein Konto hochgeladen."
                        : `Sie bleibt in diesem Browser${isOnlineConfigured ? ". Mit einem Konto kannst du sie online speichern und teilen" : ""}.`}
                </p>
            </main>
        </div>
    );
}

const Logo = () => (
    <svg viewBox="0 0 32 32" className="size-7" aria-hidden>
        <rect width="32" height="32" rx="7" fill="#03201C" />
        <rect x="6" y="9" width="20" height="13" rx="2" fill="#C7ED16" />
    </svg>
);
