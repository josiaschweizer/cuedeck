"use client";

import { useRouter } from "next/navigation";
import { useEffect, useState } from "react";
import { DeckNotice } from "@/components/editor/deck-page";
import { errorMessage } from "@/lib/browser";
import { findLink } from "@/online/online-decks";
import { rememberLink } from "@/online/online-sync";
import { linkClient } from "@/online/supabase";

/** Target of a shared link. The token is in the fragment, so it never reaches a server's log. */
export function SharedLink() {
    const router = useRouter();
    const [problem, setProblem] = useState("");

    useEffect(() => {
        async function follow() {
            const token = location.hash.slice(1);
            const link = token ? await findLink(linkClient(token), token) : null;
            if (!link) throw new Error("Dieser Link ist nicht mehr gültig.");
            rememberLink(link.deckID, token);
            router.replace(`/online/${link.deckID}`);
        }
        follow().catch((error) => setProblem(errorMessage(error)));
    }, [router]);

    return <DeckNotice problem={problem} />;
}
