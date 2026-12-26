import { Suspense } from "react";
import { DeckPage } from "@/components/editor/deck-page";

export default function Page({ params }: PageProps<"/decks/[id]">) {
    return (
        <Suspense>
            <DeckPage params={params} />
        </Suspense>
    );
}
