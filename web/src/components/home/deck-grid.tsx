"use client";

import { Trash2 } from "lucide-react";
import Link from "next/link";
import { useEffect, useState, type ReactNode } from "react";
import { BlockContext, type BlockContextValue } from "@/blocks/block-context";
import { SlideThumbnail } from "@/components/stage/slide-thumbnail";
import { Button } from "@/components/ui/button";
import type { MediaBytes } from "@/lib/media";
import type { Block, SlideAnimation } from "@/lib/project";

export function DeckGrid({ title, children }: { title?: string; children: ReactNode }) {
    return (
        <section className="flex flex-col gap-4">
            {title && <h2 className="font-semibold text-muted">{title}</h2>}
            <ul className="grid grid-cols-[repeat(auto-fill,minmax(240px,1fr))] gap-x-6 gap-y-8">{children}</ul>
        </section>
    );
}

/** The first slide. */
export interface Cover {
    bytes?: Uint8Array<ArrayBuffer>;
    /** Without a picture. */
    background?: string;
    blocks: Block[];
    animations?: SlideAnimation[];
    /** Files of the presentation by path, at least those of `blocks`. */
    media: Record<string, MediaBytes>;
}

const coverContext = ({ media }: Cover): BlockContextValue => ({
    timerText: () => "0:00",
    result: () => null,
    sourceTitle: () => "Bildschirm",
    media,
});

interface DeckTileProps {
    href: string;
    name: string;
    slideCount: number;
    updatedAt: string | number;
    /** Follows the date, e.g. "nur ansehen". */
    notes: (string | false | undefined)[];
    /** Changes with the picture; `loadCover` runs again only then. */
    coverKey: string;
    loadCover: () => Promise<Cover | undefined>;
    onRemove: () => void;
}

/** A presentation with a preview of its first slide. */
export function DeckTile({
    href,
    name,
    slideCount,
    updatedAt,
    notes,
    coverKey,
    loadCover,
    onRemove,
}: DeckTileProps) {
    const [cover, setCover] = useState<{ key: string; slide: Cover | undefined } | null>(null);
    const isLoaded = cover?.key === coverKey;
    useEffect(() => {
        if (isLoaded) return;
        let isCurrent = true;
        const show = (slide: Cover | undefined) => {
            if (isCurrent) setCover({ key: coverKey, slide });
        };
        // Without a preview the tile still works, so a failure is not worth a message.
        loadCover().then(show, () => show(undefined));
        return () => {
            isCurrent = false;
        };
        // eslint-disable-next-line react-hooks/exhaustive-deps -- `loadCover` is new on every render
    }, [coverKey, isLoaded]);

    const date = new Date(updatedAt).toLocaleDateString("de-CH", { dateStyle: "medium" });
    const count = slideCount === 1 ? "1 Folie" : `${slideCount} Folien`;
    return (
        <li className="group relative">
            <Link href={href} className="flex flex-col gap-3">
                <span
                    className="overflow-hidden rounded-xl border border-line bg-panel transition
                        group-hover:border-accent"
                >
                    {cover?.slide ? (
                        <BlockContext value={coverContext(cover.slide)}>
                            <SlideThumbnail
                                bytes={cover.slide.bytes}
                                background={cover.slide.background}
                                blocks={cover.slide.blocks}
                                animations={cover.slide.animations}
                                width={640}
                            />
                        </BlockContext>
                    ) : (
                        <span className="flex aspect-video items-center justify-center text-muted">
                            {slideCount === 0 && "Noch keine Folien"}
                        </span>
                    )}
                </span>
                <span className="flex flex-col gap-0.5">
                    <span className="truncate font-semibold">{name}</span>
                    <span className="text-xs text-muted">{[count, date, ...notes].filter(Boolean).join(" · ")}</span>
                </span>
            </Link>
            <Button
                isIcon
                className="absolute top-2 right-2 opacity-0 group-hover:opacity-100 focus-visible:opacity-100
                    pointer-coarse:opacity-100"
                title="Entfernen"
                aria-label={`${name} entfernen`}
                onClick={onRemove}
            >
                <Trash2 size={16} />
            </Button>
        </li>
    );
}
