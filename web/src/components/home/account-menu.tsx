"use client";

import { LogOut } from "lucide-react";
import { useState } from "react";
import { AccountDialog } from "@/components/account/account-dialog";
import { Button } from "@/components/ui/button";
import { confirm } from "@/components/ui/confirm-dialog";
import { signOut, useAccount } from "@/online/account-store";
import { draftIDs } from "@/online/online-drafts";
import { storeNow } from "@/state/deck-store";

async function askSignOut() {
    await storeNow();
    const unsaved = await draftIDs().catch(() => []);
    const isConfirmed =
        unsaved.length === 0 ||
        (await confirm({
            title: "Trotzdem abmelden?",
            text: "Einige Änderungen sind noch nicht online gesichert. Beim Abmelden gehen sie verloren.",
            action: "Abmelden",
        }));
    if (isConfirmed) await signOut();
}

/** Shows who is signed in, or the way to sign in. */
export function AccountMenu({ attempt }: { attempt: (action: () => Promise<unknown>) => Promise<void> }) {
    const email = useAccount((state) => state.email);
    const [showsDialog, setShowsDialog] = useState(false);
    if (email === undefined) return null;
    if (email === null) {
        return (
            <>
                <Button onClick={() => setShowsDialog(true)}>Anmelden</Button>
                {showsDialog && <AccountDialog onClose={() => setShowsDialog(false)} />}
            </>
        );
    }
    return (
        <div className="flex min-w-0 items-center gap-2">
            <span className="truncate text-muted">{email}</span>
            <Button variant="plain" isIcon title="Abmelden" aria-label="Abmelden" onClick={() => attempt(askSignOut)}>
                <LogOut size={16} />
            </Button>
        </div>
    );
}
