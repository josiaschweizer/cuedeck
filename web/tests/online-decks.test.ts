import type { SupabaseClient } from "@supabase/supabase-js";
import { expect, test, vi } from "vitest";
import { hashOf, pathFor } from "@/lib/media";
import { emptyProject, readProject } from "@/lib/project";
import { changesBetween, type DeckContent } from "@/online/deck-changes";
import { loadDeck, saveChanges } from "@/online/online-decks";

vi.stubGlobal("caches", { open: async () => Promise.reject(new Error("no cache")) });

const svg = new TextEncoder().encode('<svg viewBox="0 0 1920 1080"/>');
const jpeg = Uint8Array.of(0xff, 0xd8, 0xff, 1, 2, 3);
const deckID = "11111111-2222-3333-4444-555555555555";

interface Row {
    id: string;
    position: number;
    data: Record<string, unknown>;
    svg_hash: string | null;
}

/** As much of Supabase as loading and saving use, with rows and files in memory. */
function fakeSupabase(deck: { project: Record<string, unknown>; rows: Row[] }, files = new Map<string, Uint8Array>()) {
    const uploads: string[] = [];
    const row = () => ({ name: "Deck", project: deck.project, revision: 1, deck_slides: deck.rows });
    const query = { select: () => query, eq: () => query, maybeSingle: async () => ({ data: row(), error: null }) };
    const client = {
        from: () => query,
        rpc: async (_: string, values: { new_project: object; changed_slides: Row[]; removed_slides: string[] }) => {
            // As it arrives in the database.
            const sent = JSON.parse(JSON.stringify(values)) as typeof values;
            deck.project = { ...deck.project, ...sent.new_project };
            const replaced = new Set([...sent.changed_slides.map(({ id }) => id), ...sent.removed_slides]);
            deck.rows = [...deck.rows.filter(({ id }) => !replaced.has(id)), ...sent.changed_slides];
            return { data: 2, error: null };
        },
        storage: {
            from: () => ({
                upload: async (path: string, blob: Blob) => {
                    uploads.push(blob.type);
                    files.set(path, new Uint8Array(await blob.arrayBuffer()));
                    return { error: null };
                },
                download: async (path: string) => {
                    const bytes = files.get(path);
                    return bytes ? { data: new Blob([new Uint8Array(bytes)]), error: null } : { error: new Error(path) };
                },
            }),
        },
    };
    return { client: client as unknown as SupabaseClient, deck, files, uploads };
}

test("slides without a picture and media in blocks survive saving and loading", async () => {
    const [picture, photo] = [await pathFor(svg), await pathFor(jpeg, "photo.jpg")];
    const block = { id: "i", type: "image", x: 0, y: 0, w: 10, h: 10, media: photo };
    const project = readProject({
        projectId: deckID,
        future: 1,
        slides: [
            { id: "a", picture, blocks: [{ id: "b", type: "timer", x: "wrong" }] },
            { id: "b", background: { color: "#336699" }, blocks: [block], futureSlide: 2 },
        ],
    });
    const mine: DeckContent = { name: "Deck", project, assets: { [picture]: svg, [photo]: jpeg } };
    const { client, deck, uploads } = fakeSupabase({ project: {}, rows: [] });
    const nothing: DeckContent = { name: "Deck", project: emptyProject(), assets: {} };
    await saveChanges(client, deckID, changesBetween(nothing, mine), mine.assets);

    expect(uploads.sort()).toEqual(["image/jpeg", "image/svg+xml"]);
    expect(deck.rows.map(({ svg_hash }) => svg_hash)).toEqual([await hashOf(svg), null]);
    // Older app versions look for "file".
    expect(deck.rows[0].data).toMatchObject({ file: picture, blocks: [{ x: "wrong" }] });
    expect(JSON.stringify(deck.rows)).not.toContain("~");

    const loaded = await loadDeck(client, deckID);
    expect(loaded?.content.assets).toEqual(mine.assets);
    expect(changesBetween(loaded?.content ?? nothing, mine)).toMatchObject({ project: {}, slides: [], newMedia: [] });
});

test("rows saved by older versions load, and removed fields stay away", async () => {
    const hash = await hashOf(svg);
    const data = { id: "a", file: "slides/01.svg", notes: "n", hidden: false, blocks: [] };
    const { client } = fakeSupabase(
        { project: { version: 1, theme: null }, rows: [{ id: "a", position: 0, data, svg_hash: hash }] },
        new Map([[`${deckID}/${hash}.svg`, svg]]),
    );
    const loaded = await loadDeck(client, deckID);
    expect(loaded?.content.project.slides[0]).toMatchObject({ picture: `media/${hash}.svg`, notes: "n" });
    expect(loaded?.content.project).not.toHaveProperty("theme", null);
    expect(loaded?.content.assets).toEqual({ [`media/${hash}.svg`]: svg });
});
