"use client";

import Link from "next/link";
import { use, useEffect, useState } from "react";
import { errorMessage } from "@/lib/browser";
import { openStored, useDeck } from "@/state/deck-store";
import { Editor } from "./editor";

/** Loads the deck of the address from the repository and shows the editor. */
export function DeckPage({ params }: { params: Promise<{ id: string }> }) {
    const id = decodeURIComponent(use(params).id);
    const isOpen = useDeck((state) => state.id === id);
    const [problem, setProblem] = useState("");

    useEffect(() => {
        openStored(id).then(
            (exists) => {
                if (!exists) setProblem("Dieses Projekt gibt es in diesem Browser nicht.");
            },
            (error) => setProblem(errorMessage(error)),
        );
    }, [id]);

    if (isOpen) return <Editor />;
    return (
        <main className="flex h-full flex-col items-center justify-center gap-4 p-6">
            {problem ? (
                <>
                    <p>{problem}</p>
                    <Link href="/" className="rounded-md bg-control px-3 py-1.5">
                        Zur Übersicht
                    </Link>
                </>
            ) : (
                <p className="text-muted">Projekt wird geladen …</p>
            )}
        </main>
    );
}
