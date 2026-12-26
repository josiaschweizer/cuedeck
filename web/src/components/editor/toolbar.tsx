"use client";

import { ChevronDown, ChevronLeft, ChevronRight, House, Keyboard, PanelRight, Play, Save } from "lucide-react";
import Link from "next/link";
import { useState } from "react";
import { Button } from "@/components/ui/button";
import { Menu, type MenuRequest } from "@/components/ui/menu";
import { shortcut } from "@/lib/browser";
import { attempt, saveFile, useDeck } from "@/state/deck-store";
import { step, toggleHidden, toggleInspector, useCurrentSlide, useSlideIndex } from "@/state/editor-store";
import { askResetResults, pickBlocks, pickReplacement, pickSlides } from "./slide-actions";

interface ToolbarProps {
    onPresent: (isRehearsal: boolean) => void;
    onShowSettings: () => void;
}

export function Toolbar({ onPresent, onShowSettings }: ToolbarProps) {
    const name = useDeck((state) => state.name);
    const isDirty = useDeck((state) => state.isDirty);
    const count = useDeck((state) => state.project.slides.length);
    const slide = useCurrentSlide();
    const index = useSlideIndex();
    const [menu, setMenu] = useState<MenuRequest | null>(null);

    const items = [
        { title: "Folien importieren …", run: () => pickSlides(false) },
        { title: "Ordner importieren …", run: () => pickSlides(true) },
        { title: "Folie ersetzen …", disabled: !slide, run: () => pickReplacement(index) },
        {
            title: slide?.hidden ? "Folie einblenden" : "Folie ausblenden",
            disabled: !slide,
            run: () => toggleHidden(index),
        },
        { title: "Bausteine aus JSON laden …", disabled: !slide, run: pickBlocks },
        { title: "Ergebnisse zurücksetzen …", run: askResetResults },
    ];
    return (
        <header className="flex flex-wrap items-center gap-2 border-b border-line bg-panel px-3 py-2">
            <Link href="/" title="Zur Übersicht" className="rounded-md bg-control p-2">
                <House size={14} />
            </Link>
            <strong className="mr-2 max-w-64 truncate" title={isDirty ? "Nicht in der Datei gesichert" : undefined}>
                {name}
                {isDirty && " •"}
            </strong>
            <Button title={shortcut("S")} onClick={() => attempt(saveFile)}>
                <Save size={14} />
                Sichern
            </Button>
            <Button title="Vorherige Folie" disabled={index <= 0} onClick={() => step(-1)}>
                <ChevronLeft size={16} />
            </Button>
            <Button title="Nächste Folie" disabled={index >= count - 1} onClick={() => step(1)}>
                <ChevronRight size={16} />
            </Button>
            <Button
                className="ml-auto"
                onClick={(event) => {
                    const { left, bottom } = event.currentTarget.getBoundingClientRect();
                    setMenu({ x: left, y: bottom + 4, items });
                }}
            >
                Mehr
                <ChevronDown size={14} />
            </Button>
            <Button onClick={onShowSettings}>
                <Keyboard size={14} />
                Tasten
            </Button>
            <Button onClick={toggleInspector}>
                <PanelRight size={14} />
                Inspektor
            </Button>
            <Button title="Mit Notizen und Uhr auf diesem Bildschirm" disabled={!slide} onClick={() => onPresent(true)}>
                Üben
            </Button>
            <Button
                variant="primary"
                title={`Ab der aktuellen Folie (${shortcut("↩")})`}
                disabled={!slide}
                onClick={() => onPresent(false)}
            >
                <Play size={14} />
                Präsentieren
            </Button>
            {menu && <Menu {...menu} onClose={() => setMenu(null)} />}
        </header>
    );
}
