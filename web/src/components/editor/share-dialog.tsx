"use client";

import { Copy, X } from "lucide-react";
import { useEffect, useState } from "react";
import { Button } from "@/components/ui/button";
import { Dialog } from "@/components/ui/dialog";
import { Note, Section } from "@/components/ui/fields";
import { errorMessage } from "@/lib/browser";
import { createLink, loadSharing, removeLink, removeMember, type LinkRole } from "@/online/online-decks";

const linkTypes: { role: LinkRole; title: string; note: string }[] = [
    { role: "view", title: "Ansehen", note: "Wer den Link hat, kann ansehen, üben und präsentieren, auch ohne Konto." },
    { role: "edit", title: "Bearbeiten", note: "Wer den Link hat und angemeldet ist, kann die Folien bearbeiten." },
];

const addressOf = (token: string) => `${location.origin}/shared#${token}`;

type Sharing = Awaited<ReturnType<typeof loadSharing>>;

/** Links and people of an online presentation; only the owner sees it. */
export function ShareDialog({ deckID, onClose }: { deckID: string; onClose: () => void }) {
    const [sharing, setSharing] = useState<Sharing | null>(null);
    const [copied, setCopied] = useState<LinkRole | null>(null);
    const [error, setError] = useState("");

    useEffect(() => {
        loadSharing(deckID).then(setSharing, (reason) => setError(errorMessage(reason)));
    }, [deckID]);

    async function change(action: () => Promise<unknown>) {
        setError("");
        try {
            await action();
            setSharing(await loadSharing(deckID));
        } catch (reason) {
            setError(errorMessage(reason));
        }
    }

    async function copy(role: LinkRole, token: string) {
        try {
            await navigator.clipboard.writeText(addressOf(token));
            setCopied(role);
        } catch (reason) {
            setError(errorMessage(reason));
        }
    }

    return (
        <Dialog title="Teilen" className="w-[min(520px,92vw)]" onClose={onClose}>
            {sharing &&
                linkTypes.map(({ role, title, note }) => {
                    const token = sharing.links[role];
                    return (
                        <Section key={role} title={title}>
                            <Note>{note}</Note>
                            {token ? (
                                <div className="flex gap-2">
                                    <input
                                        readOnly
                                        aria-label={`Link zum ${title}`}
                                        value={addressOf(token)}
                                        className="min-w-0 flex-1 h-8 rounded-lg bg-control px-2.5"
                                        onFocus={(event) => event.target.select()}
                                    />
                                    <Button onClick={() => copy(role, token)}>
                                        <Copy size={14} />
                                        {copied === role ? "Kopiert" : "Kopieren"}
                                    </Button>
                                    <Button variant="danger" onClick={() => change(() => removeLink(deckID, role))}>
                                        Ausschalten
                                    </Button>
                                </div>
                            ) : (
                                <Button className="self-start" onClick={() => change(() => createLink(deckID, role))}>
                                    Link erstellen
                                </Button>
                            )}
                        </Section>
                    );
                })}
            {sharing && sharing.members.length > 0 && (
                <Section title="Personen">
                    {sharing.members.map(({ user_id, email, role }) => (
                        <div key={user_id} className="flex items-center gap-2">
                            <span className="min-w-0 flex-1 truncate">{email}</span>
                            <span className="text-muted">{role === "edit" ? "Bearbeiten" : "Ansehen"}</span>
                            <Button
                                variant="danger"
                                isIcon
                                aria-label={`${email} entfernen`}
                                onClick={() => change(() => removeMember(deckID, user_id))}
                            >
                                <X size={14} />
                            </Button>
                        </div>
                    ))}
                    <Note>
                        Wer schon in der Liste steht, behält den Zugriff, auch wenn du den Link ausschaltest. Entferne
                        dafür die Person.
                    </Note>
                </Section>
            )}
            {!sharing && !error && <p className="text-muted">Wird geladen …</p>}
            {error && <p className="text-danger">{error}</p>}
            <Button variant="primary" className="self-end" onClick={onClose}>
                Fertig
            </Button>
        </Dialog>
    );
}
