import type { SupabaseClient } from "@supabase/supabase-js";
import { emptyProject, readProject, type Project, type Slide } from "@/lib/project";
import { pictureMimeType } from "@/lib/deck-file";
import type { Entries } from "@/lib/zip";
import { changesBetween, freePath, type DeckChanges, type DeckContent } from "./deck-changes";
import { requireSupabase } from "./supabase";

type PictureBytes = Uint8Array<ArrayBuffer>;
export type Role = "owner" | "edit" | "view";
export type LinkRole = Exclude<Role, "owner">;

export interface OnlineDeckInfo {
    id: string;
    name: string;
    updatedAt: string;
    slideCount: number;
    /** Hash of the first slide's picture. */
    cover: string | undefined;
    role: Role;
}

export interface OnlineDeck {
    content: DeckContent;
    revision: number;
}

export interface Member {
    user_id: string;
    email: string;
    role: LinkRole;
}

const bucket = "slides";
/** Always .svg, also for a PNG: rows and access rules only know the hash. */
const pathOf = (deckID: string, hash: string) => `${deckID}/${hash}.svg`;

async function currentUserID(client: SupabaseClient): Promise<string | undefined> {
    const { data } = await client.auth.getSession();
    return data.session?.user.id;
}

// MARK: - Pictures

const hashes = new WeakMap<PictureBytes, Promise<string>>();

/** SHA-256 as hex; pictures are stored by content, so an unchanged one is never uploaded again. */
function hashOf(bytes: PictureBytes): Promise<string> {
    let hash = hashes.get(bytes);
    if (!hash) {
        hash = crypto.subtle
            .digest("SHA-256", bytes)
            .then((digest) =>
                new Uint8Array(digest).reduce((hex, byte) => hex + byte.toString(16).padStart(2, "0"), ""),
            );
        hashes.set(bytes, hash);
    }
    return hash;
}

/** Runs a few transfers at once; a deck has dozens of pictures. */
async function inParallel<T>(items: T[], work: (item: T) => Promise<void>) {
    const queue = [...items];
    const worker = async () => {
        for (let item = queue.shift(); item !== undefined; item = queue.shift()) await work(item);
    };
    await Promise.all(Array.from({ length: 6 }, worker));
}

async function upload(client: SupabaseClient, deckID: string, bytes: PictureBytes): Promise<string> {
    const hash = await hashOf(bytes);
    // For a blob, Supabase takes the type from the blob itself and ignores the `contentType` option.
    const picture = new Blob([bytes], { type: pictureMimeType(bytes) });
    const { error } = await client.storage
        .from(bucket)
        .upload(pathOf(deckID, hash), picture, { cacheControl: "31536000" });
    // The same content is already there.
    const exists = error && "statusCode" in error && String(error.statusCode) === "409";
    if (error && !exists) throw error;
    return hash;
}

const pictureCache = "cuedeck-slides";

/** Downloads a picture once per browser; the name contains the hash, so a cached copy is never outdated. */
async function downloadPicture(client: SupabaseClient, deckID: string, hash: string): Promise<PictureBytes> {
    const cache = await caches.open(pictureCache).catch(() => null);
    const address = `/slides/${pathOf(deckID, hash)}`;
    const cached = await cache?.match(address);
    if (cached) return new Uint8Array(await cached.arrayBuffer());
    const { data, error } = await client.storage.from(bucket).download(pathOf(deckID, hash));
    if (error) throw error;
    await cache?.put(address, new Response(data)).catch(() => {});
    return new Uint8Array(await data.arrayBuffer());
}

export const loadCover = (deckID: string, hash: string) => downloadPicture(requireSupabase(), deckID, hash);

/** Removes the pictures of all online decks from this browser. */
export const forgetPictures = () => caches.delete(pictureCache).catch(() => false);

// MARK: - Decks

/** Own decks and those shared with the signed-in user. */
export async function listDecks(): Promise<OnlineDeckInfo[]> {
    const client = requireSupabase();
    const userID = await currentUserID(client);
    if (!userID) return [];
    const { data, error } = await client
        .from("decks")
        .select("id, name, updated_at, owner_id, deck_slides(count), cover:deck_slides(svg_hash), deck_members(user_id, role)")
        .order("updated_at", { ascending: false })
        .order("position", { referencedTable: "cover" })
        .limit(1, { referencedTable: "cover" })
        .overrideTypes<
            {
                id: string;
                name: string;
                updated_at: string;
                owner_id: string;
                deck_slides: { count: number }[];
                cover: { svg_hash: string }[];
                deck_members: { user_id: string; role: LinkRole }[];
            }[],
            { merge: false }
        >();
    if (error) throw error;
    return data.map((deck) => ({
        id: deck.id,
        name: deck.name,
        updatedAt: deck.updated_at,
        slideCount: deck.deck_slides[0]?.count ?? 0,
        cover: deck.cover[0]?.svg_hash,
        role:
            deck.owner_id === userID
                ? "owner"
                : (deck.deck_members.find((member) => member.user_id === userID)?.role ?? "view"),
    }));
}

/** What the signed-in user may do with a deck. */
export async function roleIn(client: SupabaseClient, deckID: string): Promise<Role> {
    const userID = await currentUserID(client);
    if (!userID) return "view";
    const { data: deck } = await client.from("decks").select("owner_id").eq("id", deckID).maybeSingle();
    if (deck?.owner_id === userID) return "owner";
    const { data: member } = await client
        .from("deck_members")
        .select("role")
        .eq("deck_id", deckID)
        .eq("user_id", userID)
        .maybeSingle();
    return member?.role === "edit" ? "edit" : "view";
}

/** Loads a deck, or null when it is gone or not shared. Pictures already in `known` are not loaded again. */
export async function loadDeck(
    client: SupabaseClient,
    deckID: string,
    known: Entries = {},
): Promise<OnlineDeck | null> {
    // One request, so deck and slides are from the same moment.
    const { data: deck, error } = await client
        .from("decks")
        .select("name, project, revision, deck_slides(id, position, data, svg_hash)")
        .eq("id", deckID)
        .maybeSingle();
    if (error) throw error;
    if (!deck) return null;

    const rows = [...deck.deck_slides].sort((a, b) => a.position - b.position || (a.id < b.id ? -1 : 1));
    const pictures = new Map<string, PictureBytes>();
    for (const bytes of Object.values(known)) pictures.set(await hashOf(bytes), bytes);
    const missing = [...new Set(rows.map(({ svg_hash }) => svg_hash as string))].filter((hash) => !pictures.has(hash));
    await inParallel(missing, async (hash) => {
        const bytes = await downloadPicture(client, deckID, hash);
        hashes.set(bytes, Promise.resolve(hash));
        pictures.set(hash, bytes);
    });

    const project = readProject({ ...deck.project, projectId: deckID, slides: rows.map(({ data }) => data) });
    const assets: Entries = {};
    project.slides.forEach((slide, position) => {
        slide.id = rows[position].id;
        slide.file = freePath(slide.file || `slides/${position + 1}.svg`, assets);
        const bytes = pictures.get(rows[position].svg_hash);
        if (bytes) assets[slide.file] = bytes;
    });
    return { content: { name: deck.name, project, assets }, revision: deck.revision };
}

/** Saves changed parts and returns the new revision. */
export async function saveChanges(client: SupabaseClient, deckID: string, changes: DeckChanges): Promise<number> {
    const rows: { id: string; position: number; data: Slide; svg_hash: string }[] = [];
    await inParallel(changes.slides, async ({ slide, position, bytes }) => {
        if (!bytes) throw new Error(`Das Bild von Folie ${position + 1} fehlt.`);
        rows.push({ id: slide.id, position, data: slide, svg_hash: await upload(client, deckID, bytes) });
    });
    const { data, error } = await client.rpc("save_deck", {
        deck: deckID,
        new_name: changes.name ?? null,
        new_project: changes.project,
        changed_slides: rows,
        removed_slides: changes.removedSlides,
    });
    if (error) throw error;
    return data;
}

/** Puts a copy into the signed-in user's account and returns its id. */
export async function createDeck(name: string, project: Project, assets: Entries): Promise<string> {
    const client = requireSupabase();
    const id = crypto.randomUUID();
    const { error } = await client.from("decks").insert({ id, name });
    if (error) throw error;
    try {
        const nothing: DeckContent = { name, project: { ...emptyProject(), slides: [] }, assets: {} };
        const changes = changesBetween(nothing, { name, project, assets });
        await saveChanges(client, id, changes);
    } catch (reason) {
        await removeDeck(id).catch(() => {});
        throw reason;
    }
    return id;
}

/** Deletes a deck for everyone. The pictures go first: without the deck nobody has the right to delete them. */
export async function removeDeck(deckID: string) {
    const client = requireSupabase();
    const files = client.storage.from(bucket);
    for (;;) {
        const { data, error } = await files.list(deckID, { limit: 1000 });
        if (error) throw error;
        if (data.length === 0) break;
        const { data: removed, error: failure } = await files.remove(data.map(({ name }) => `${deckID}/${name}`));
        if (failure) throw failure;
        if (removed.length === 0) break;
    }
    const { error } = await client.from("decks").delete().eq("id", deckID);
    if (error) throw error;
}

/** Calls `onChange` when somebody saved, and after a lost connection is back. Returns a function that stops it. */
export function watchDeck(client: SupabaseClient, deckID: string, onChange: (revision: number | null) => void) {
    const channel = client
        .channel(`deck:${deckID}`)
        .on("broadcast", { event: "changed" }, ({ payload }) => onChange(payload?.revision ?? null))
        .subscribe((status) => {
            if (status === "SUBSCRIBED") onChange(null);
        });
    return () => {
        client.removeChannel(channel);
    };
}

// MARK: - Sharing

export async function findLink(
    client: SupabaseClient,
    token: string,
): Promise<{ deckID: string; role: LinkRole } | null> {
    const { data, error } = await client.rpc("find_link", { link_token: token }).maybeSingle();
    if (error) throw error;
    const link = data as { deck_id: string; role: LinkRole } | null;
    return link && { deckID: link.deck_id, role: link.role };
}

/** Adds the deck of a link to the signed-in user's list. */
export async function joinDeck(token: string) {
    const { error } = await requireSupabase().rpc("join_deck", { link_token: token });
    if (error) throw error;
}

export async function leaveDeck(deckID: string) {
    const client = requireSupabase();
    const userID = await currentUserID(client);
    if (userID) await removeMember(deckID, userID);
}

export async function loadSharing(
    deckID: string,
): Promise<{ links: Partial<Record<LinkRole, string>>; members: Member[] }> {
    const client = requireSupabase();
    const [links, members] = await Promise.all([
        client.from("deck_links").select("role, token").eq("deck_id", deckID),
        client.from("deck_members").select("user_id, email, role").eq("deck_id", deckID).order("email"),
    ]);
    if (links.error) throw links.error;
    if (members.error) throw members.error;
    return { links: Object.fromEntries(links.data.map(({ role, token }) => [role, token])), members: members.data };
}

export async function createLink(deckID: string, role: LinkRole) {
    const { error } = await requireSupabase().from("deck_links").insert({ deck_id: deckID, role });
    if (error) throw error;
}

export async function removeLink(deckID: string, role: LinkRole) {
    const { error } = await requireSupabase().from("deck_links").delete().eq("deck_id", deckID).eq("role", role);
    if (error) throw error;
}

export async function removeMember(deckID: string, userID: string) {
    const { error } = await requireSupabase().from("deck_members").delete().eq("deck_id", deckID).eq("user_id", userID);
    if (error) throw error;
}
