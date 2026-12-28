"use client";

import Link from "next/link";
import { use, useEffect, useState } from "react";
import { buttonStyle } from "@/components/ui/button";
import { errorMessage } from "@/lib/browser";
import { onlineID, openOnline } from "@/online/online-sync";
import { openStored, useDeck } from "@/state/deck-store";
import { Editor } from "./editor";

/** Shown while a deck loads, or with the reason why it cannot be opened. */
export function DeckNotice({ problem }: { problem: string }) {
    return (
        <main className="flex h-full flex-col items-center justify-center gap-4 p-6">
            {problem ? (
                <>
                    <p>{problem}</p>
                    <Link href="/" className={buttonStyle()}>
                        Zur Übersicht
                    </Link>
                </>
            ) : (
                <p className="text-muted">Projekt wird geladen …</p>
            )}
        </main>
    );
}

interface DeckPageProps {
    params: Promise<{ id: string }>;
    /** Loads the deck from the account instead of this browser. */
    isOnline?: boolean;
}

/** Loads the deck of the address and shows the editor. */
export function DeckPage({ params, isOnline = false }: DeckPageProps) {
    const id = decodeURIComponent(use(params).id);
    const isOpen = useDeck((state) => state.id === (isOnline ? onlineID(id) : id));
    const [problem, setProblem] = useState("");

    useEffect(() => {
        if (isOpen) return;
        (isOnline ? openOnline(id) : openStored(id)).then(
            (exists) => {
                if (exists) setProblem("");
                else if (isOnline) setProblem("Diese Präsentation gibt es nicht, oder sie ist nicht mit dir geteilt.");
                else setProblem("Dieses Projekt gibt es in diesem Browser nicht.");
            },
            (error) => setProblem(errorMessage(error)),
        );
    }, [id, isOnline, isOpen]);

    return isOpen ? <Editor /> : <DeckNotice problem={problem} />;
}
