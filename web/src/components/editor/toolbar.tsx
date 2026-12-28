"use client";

import { ChevronDown, House, PanelRight, Play, Save, Upload, Users } from "lucide-react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { useState } from "react";
import { AccountDialog } from "@/components/account/account-dialog";
import { Button, buttonStyle } from "@/components/ui/button";
import { Menu, type MenuRequest } from "@/components/ui/menu";
import { TextInput } from "@/components/ui/fields";
import { shortcut } from "@/lib/browser";
import { useAccount } from "@/online/account-store";
import { createDeck } from "@/online/online-decks";
import {
    attempt,
    closeDeck,
    exportFile,
    rename,
    report,
    saveFile,
    useDeck,
    type OnlineState,
} from "@/state/deck-store";
import { toggleHidden, toggleInspector, useCurrentSlide, useEditor, useSlideIndex } from "@/state/editor-store";
import { ShareDialog } from "./share-dialog";
import { askResetResults, pickBlocks, pickReplacement, pickSlides } from "./slide-actions";

const syncTitles: Record<OnlineState["state"], string> = {
    saved: "Online gesichert",
    saving: "Wird gesichert …",
    failed: "Noch nicht online",
};

interface ToolbarProps {
    onPresent: (isRehearsal: boolean) => void;
    onShowSettings: () => void;
}

export function Toolbar({ onPresent, onShowSettings }: ToolbarProps) {
    const name = useDeck((state) => state.name);
    const isDirty = useDeck((state) => state.isDirty);
    const online = useDeck((state) => state.online);
    const canEdit = online?.role !== "view";
    const email = useAccount((state) => state.email);
    const router = useRouter();
    const slide = useCurrentSlide();
    const index = useSlideIndex();
    const showsInspector = useEditor((state) => state.showsInspector);
    const [menu, setMenu] = useState<MenuRequest | null>(null);
    const [showsSharing, setShowsSharing] = useState(false);
    const [showsAccount, setShowsAccount] = useState(false);
    const [isUploading, setIsUploading] = useState(false);

    /** Puts a copy of the local deck into the account and continues there. */
    async function upload() {
        const { project, assets } = useDeck.getState();
        setIsUploading(true);
        report("Wird hochgeladen …");
        await attempt(async () => router.push(`/online/${await createDeck(name, project, assets)}`));
        setIsUploading(false);
    }

    const editItems = [
        { title: "Folien importieren …", run: () => pickSlides(false) },
        { title: "Ordner importieren …", run: () => pickSlides(true) },
        { title: "Folie ersetzen …", disabled: !slide, run: () => pickReplacement(index) },
        {
            title: slide?.hidden ? "Folie einblenden" : "Folie ausblenden",
            disabled: !slide,
            run: () => toggleHidden(index),
        },
        { title: "Bausteine aus JSON laden …", disabled: !slide, run: pickBlocks },
    ];
    const items = [
        ...(canEdit ? editItems : []),
        { title: "Ergebnisse zurücksetzen …", run: askResetResults },
        { title: "Als .cuedeck-Datei exportieren", run: () => attempt(exportFile) },
        { title: "Tasten …", run: onShowSettings },
    ];
    return (
        <header className="flex flex-wrap items-center gap-2 border-b border-line bg-panel px-4 py-3">
            <Link href="/" title="Zur Übersicht" aria-label="Zur Übersicht" className={buttonStyle("plain", true)}>
                <House size={16} />
            </Link>
            {online && canEdit ? (
                <span className="w-56">
                    <TextInput label="Name der Präsentation" value={name} onCommit={rename} />
                </span>
            ) : (
                <strong className="max-w-64 truncate" title={isDirty ? "Nicht in der Datei gesichert" : undefined}>
                    {name}
                    {isDirty && " •"}
                </strong>
            )}
            {online && (
                <span className={`mx-1 text-xs ${online.state === "failed" ? "text-danger" : "text-muted"}`}>
                    {canEdit ? syncTitles[online.state] : "Nur ansehen"}
                </span>
            )}
            <div className="ml-auto flex flex-wrap items-center gap-2">
                {!online && (
                    <Button title={shortcut("S")} onClick={() => attempt(saveFile)}>
                        <Save size={16} />
                        Sichern
                    </Button>
                )}
                {!online && email && (
                    <Button title="Eine Kopie im Konto speichern, zum Teilen" disabled={isUploading} onClick={upload}>
                        <Upload size={16} />
                        Online stellen
                    </Button>
                )}
                {online && email === null && <Button onClick={() => setShowsAccount(true)}>Anmelden</Button>}
                <Button
                    onClick={(event) => {
                        const { left, bottom } = event.currentTarget.getBoundingClientRect();
                        setMenu({ x: left, y: bottom + 4, items });
                    }}
                >
                    Mehr
                    <ChevronDown size={16} />
                </Button>
                {canEdit && (
                    <Button
                        variant={showsInspector ? "default" : "plain"}
                        isIcon
                        title="Inspektor"
                        aria-label="Inspektor"
                        aria-pressed={showsInspector}
                        onClick={toggleInspector}
                    >
                        <PanelRight size={16} />
                    </Button>
                )}
                <span className="mx-1 h-5 w-px bg-line" />
                {online?.role === "owner" && (
                    <Button onClick={() => setShowsSharing(true)}>
                        <Users size={16} />
                        Teilen
                    </Button>
                )}
                <Button
                    title="Mit Notizen und Uhr auf diesem Bildschirm"
                    disabled={!slide}
                    onClick={() => onPresent(true)}
                >
                    Üben
                </Button>
                <Button
                    variant="primary"
                    title={`Ab der aktuellen Folie (${shortcut("↩")})`}
                    disabled={!slide}
                    onClick={() => onPresent(false)}
                >
                    <Play size={16} />
                    Präsentieren
                </Button>
            </div>
            {showsSharing && online && <ShareDialog deckID={online.deckID} onClose={() => setShowsSharing(false)} />}
            {/* Closing the deck loads it again, now with the account's rights. */}
            {showsAccount && <AccountDialog onClose={() => setShowsAccount(false)} onSignedIn={closeDeck} />}
            {menu && <Menu {...menu} onClose={() => setMenu(null)} />}
        </header>
    );
}
