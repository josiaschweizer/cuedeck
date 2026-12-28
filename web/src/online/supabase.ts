import { createClient, type SupabaseClient } from "@supabase/supabase-js";

const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
const key = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;

/** Without configuration the app works with files only. */
export const isOnlineConfigured = Boolean(url && key);

/** Exists only in the browser, where the session is kept. */
export const supabase: SupabaseClient | null =
    url && key && typeof window !== "undefined" ? createClient(url, key) : null;

export function requireSupabase(): SupabaseClient {
    if (!supabase) throw new Error("Online-Präsentationen sind hier nicht eingerichtet.");
    return supabase;
}

/** A client for people without an account: the link's token goes along with every request. */
export function linkClient(token: string): SupabaseClient {
    if (!url || !key) return requireSupabase();
    return createClient(url, key, {
        auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false, storageKey: "cuedeck.link" },
        global: { headers: { "x-share-token": token } },
    });
}
