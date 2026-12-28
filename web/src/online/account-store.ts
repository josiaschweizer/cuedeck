import { isAuthError } from "@supabase/supabase-js";
import { create } from "zustand";
import { closeDeck, useDeck } from "@/state/deck-store";
import { forgetPictures } from "./online-decks";
import { forgetDrafts } from "./online-drafts";
import { closeOnline } from "./online-sync";
import { requireSupabase, supabase } from "./supabase";

interface AccountState {
    /** Undefined until the stored session has been read, null when signed out. */
    email: string | null | undefined;
}

export const useAccount = create<AccountState>()(() => ({ email: undefined }));

supabase?.auth.onAuthStateChange((_, session) => useAccount.setState({ email: session?.user.email ?? null }));

export const minimumPasswordLength = 8;

const messages: Record<string, string> = {
    invalid_credentials: "E-Mail oder Passwort stimmt nicht.",
    email_not_confirmed: "Bestätige zuerst den Link in der E-Mail.",
    user_already_exists: "Zu dieser E-Mail gibt es schon ein Konto. Melde dich an.",
    email_exists: "Zu dieser E-Mail gibt es schon ein Konto. Melde dich an.",
    weak_password: "Das Passwort ist zu einfach.",
    email_address_invalid: "Diese E-Mail-Adresse ist ungültig.",
    email_address_not_authorized: "Supabase darf an diese Adresse keine E-Mails senden.",
    signup_disabled: "Neue Konten sind zurzeit nicht möglich.",
    over_request_rate_limit: "Zu viele Versuche. Warte kurz und versuche es nochmals.",
    over_email_send_rate_limit: "Zu viele E-Mails verschickt. Versuche es später nochmals.",
};

function translate(error: unknown): Error {
    const text = isAuthError(error) && error.code ? messages[error.code] : undefined;
    return text ? new Error(text) : error instanceof Error ? error : new Error(String(error));
}

export async function signIn(email: string, password: string) {
    const { error } = await requireSupabase().auth.signInWithPassword({ email, password });
    if (error) throw translate(error);
}

/** Creates an account; returns false when the address has to be confirmed by e-mail first. */
export async function signUp(email: string, password: string): Promise<boolean> {
    const { data, error } = await requireSupabase().auth.signUp({
        email,
        password,
        options: { emailRedirectTo: location.origin },
    });
    if (error) throw translate(error);
    return data.session !== null;
}

/** Also removes what this browser kept of the online presentations. */
export async function signOut() {
    await closeOnline();
    if (useDeck.getState().online) closeDeck();
    const { error } = await requireSupabase().auth.signOut({ scope: "local" });
    if (error) throw translate(error);
    await Promise.all([forgetPictures(), forgetDrafts().catch(() => {})]);
}
