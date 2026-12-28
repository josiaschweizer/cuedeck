"use client";

import { useState, type FormEvent } from "react";
import { Button } from "@/components/ui/button";
import { Dialog } from "@/components/ui/dialog";
import { inputStyle } from "@/components/ui/fields";
import { errorMessage } from "@/lib/browser";
import { minimumPasswordLength, signIn, signUp } from "@/online/account-store";

interface AccountDialogProps {
    onClose: () => void;
    onSignedIn?: () => void;
}

/** Signs in or creates an account with e-mail and password. */
export function AccountDialog({ onClose, onSignedIn }: AccountDialogProps) {
    const [isNew, setIsNew] = useState(false);
    const [isBusy, setIsBusy] = useState(false);
    const [message, setMessage] = useState<{ text: string; isError: boolean } | null>(null);
    const title = isNew ? "Konto erstellen" : "Anmelden";

    async function submit(event: FormEvent<HTMLFormElement>) {
        event.preventDefault();
        const fields = new FormData(event.currentTarget);
        const email = String(fields.get("email")).trim();
        const password = String(fields.get("password"));
        setIsBusy(true);
        setMessage(null);
        try {
            const isSignedIn = isNew ? await signUp(email, password) : await signIn(email, password).then(() => true);
            if (isSignedIn) {
                onClose();
                onSignedIn?.();
                return;
            }
            setMessage({ text: "Fast fertig: Öffne den Link in der E-Mail und melde dich dann an.", isError: false });
            setIsNew(false);
        } catch (error) {
            setMessage({ text: errorMessage(error), isError: true });
        }
        setIsBusy(false);
    }

    return (
        <Dialog title={title} className="w-[min(380px,92vw)]" onClose={onClose}>
            <form className="flex flex-col gap-3" onSubmit={submit}>
                <label className="flex flex-col gap-1">
                    E-Mail
                    <input name="email" type="email" required autoComplete="email" autoFocus className={inputStyle} />
                </label>
                <label className="flex flex-col gap-1">
                    Passwort
                    <input
                        name="password"
                        type="password"
                        required
                        minLength={isNew ? minimumPasswordLength : undefined}
                        autoComplete={isNew ? "new-password" : "current-password"}
                        className={inputStyle}
                    />
                    {isNew && <span className="text-xs text-muted">Mindestens {minimumPasswordLength} Zeichen</span>}
                </label>
                {message && <p className={message.isError ? "text-danger" : "text-accent"}>{message.text}</p>}
                <Button type="submit" variant="primary" disabled={isBusy}>
                    {title}
                </Button>
            </form>
            <div className="flex justify-between">
                <Button
                    variant="plain"
                    onClick={() => {
                        setIsNew(!isNew);
                        setMessage(null);
                    }}
                >
                    {isNew ? "Ich habe schon ein Konto" : "Neues Konto erstellen"}
                </Button>
                <Button onClick={onClose}>Abbrechen</Button>
            </div>
        </Dialog>
    );
}
