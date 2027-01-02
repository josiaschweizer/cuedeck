import { expect, test } from "vitest";
import { readDeck, writeDeck } from "@/lib/deck-file";
import { isMediaPath } from "@/lib/media";
import { damagedSlideNumbers, readProject } from "@/lib/project";
import { safeSlideIDs } from "@/lib/slide-ids";
import { readZip, writeZip, type Entries } from "@/lib/zip";

const bytes = (text: string) => new TextEncoder().encode(text);
const json = (entry: Uint8Array | undefined) => JSON.parse(new TextDecoder().decode(entry));
const png = Uint8Array.of(0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, ...Array<number>(500).fill(7));
const svg = bytes('<svg viewBox="0 0 1920 1080"/>');
const archive = async (entries: Entries) => new Blob([await writeZip(entries)]);
const entriesOf = async (blob: Blob) => (await readZip(new Uint8Array(await blob.arrayBuffer()))).entries;

const oldProject = {
    version: 1,
    projectId: "old",
    future: { a: [1, null] },
    settings: { fadeMs: 250, futureSetting: 1 },
    timers: { t: { label: "T", group: "g", mode: "stopwatch", fut: 1 }, bad: 7 },
    timerGroups: { g: { label: "G", startKey: ["a", "b"] } },
    results: { t: 12.5, u: null },
    resultsRevision: 3,
    slides: [
        {
            id: "a/b ü",
            file: "slides/1.png",
            notes: "**Notiz**",
            hidden: true,
            figmaId: "1:2",
            blocks: [
                { id: "b1", type: "timer", x: 1, y: 2, w: 3, h: 4, timer: "t", style: { color: "#fff", glow: 9 } },
                { id: "b2", type: "hologram", x: "wrong", y: 2, w: 3, h: 4, data: { k: [1] } },
                "no block",
            ],
        },
        { id: "two", file: "slides/2.svg" },
        { id: "Two", file: "slides/1.png" },
    ],
};
const oldFile = () =>
    archive({
        "project.json": bytes(JSON.stringify(oldProject)),
        "slides/1.png": png,
        "slides/2.svg": svg,
        "extra.txt": bytes("hi"),
    });
const converted = async () => {
    const { project, assets } = await readDeck(await oldFile());
    return writeDeck(project, assets);
};

test("an old file is saved in the new format without losing anything", async () => {
    const entries = await entriesOf(await converted());
    const media = Object.keys(entries).filter(isMediaPath);
    expect(media).toHaveLength(2);
    expect(Object.keys(entries).filter((name) => !isMediaPath(name)).sort()).toEqual([
        "extra.txt",
        "presentation.json",
        "results.json",
        "slides/Two-2.json",
        "slides/a-b--.json",
        "slides/two.json",
    ]);
    expect(json(entries["presentation.json"])).toMatchObject({
        version: 2,
        projectId: "old",
        future: { a: [1, null] },
        settings: { fadeMs: 250, futureSetting: 1 },
        slides: ["a-b--", "two", "Two-2"],
        timers: { t: { fut: 1 } },
        unreadable: { timers: { bad: 7 } },
    });
    expect(json(entries["results.json"])).toEqual({ results: { t: 12.5, u: null }, revision: 3 });
    const slide = json(entries["slides/a-b--.json"]);
    expect(slide).toMatchObject({ notes: "**Notiz**", hidden: true, figmaId: "1:2" });
    expect(slide.blocks).toEqual([
        {
            id: "b1",
            type: "timer",
            x: 1,
            y: 2,
            w: 3,
            h: 4,
            properties: { timer: "t", style: { color: "#fff", glow: 9 } },
        },
        { id: "b2", type: "hologram", x: "wrong", y: 2, w: 3, h: 4, properties: { data: { k: [1] } } },
    ]);
    expect(slide.unreadable).toEqual({ blocks: ["no block"] });
    expect(slide.file).toBeUndefined();
    expect(entries[slide.picture]).toEqual(png);
});

test("reading and writing again changes nothing", async () => {
    const first = await converted();
    const { project, assets } = await readDeck(first);
    expect(await entriesOf(await writeDeck(project, assets))).toEqual(await entriesOf(first));
    // The form that is kept in the browser.
    expect(readProject(structuredClone(project))).toEqual(project);
});

test("a changed value replaces an unreadable one", async () => {
    const { project, assets } = await readDeck(await oldFile());
    project.slides[0].blocks[1].x = 5;
    const entries = await entriesOf(await writeDeck(project, assets));
    expect(json(entries["slides/a-b--.json"]).blocks[1].x).toBe(5);
});

test("a damaged slide does not affect the others and is kept", async () => {
    const entries = await entriesOf(await converted());
    entries["slides/two.json"] = bytes("{ broken");
    delete entries["slides/Two-2.json"];
    const { project, assets } = await readDeck(await archive(entries));
    expect(damagedSlideNumbers(project)).toEqual([2, 3]);
    expect(project.slides[0].notes).toBe("**Notiz**");
    expect(await entriesOf(await writeDeck(project, assets))).toEqual(entries);
    expect(readProject(structuredClone(project))).toEqual(project);

    project.slides[1].notes = "new";
    const edited = await entriesOf(await writeDeck(project, assets));
    expect(edited["damaged/two.json"]).toEqual(bytes("{ broken"));
    expect(json(edited["slides/two.json"]).notes).toBe("new");
});

test("a slide without a picture, new elements and animations survive", async () => {
    const slide = {
        id: "s",
        background: { color: "#336699" },
        notes: "",
        hidden: false,
        blocks: [
            { id: "e", type: "shape", x: 1, y: 2, w: 3, h: 4, properties: { shape: "ellipse", stroke: { width: 4 } } },
        ],
        animations: [{ id: "n", element: "e", effect: "fade", trigger: "click", durationMs: 400 }],
        transition: { effect: "push", direction: "left" },
    };
    const entries = await entriesOf(await writeDeck(readProject({ slides: [slide] }), { "extra.txt": svg }));
    expect(json(entries["slides/s.json"])).toMatchObject(slide);
    expect(json(entries["slides/s.json"]).picture).toBeUndefined();
});

test("unused media are left out, pictures are not compressed", async () => {
    const { project, assets } = await readDeck(await converted());
    project.slides = project.slides.slice(1, 2);
    const blob = await writeDeck(project, assets);
    expect(Object.keys(await entriesOf(blob)).filter(isMediaPath)).toHaveLength(1);
    const packed = new Uint8Array(await (await archive({ "media/x.png": png })).arrayBuffer());
    expect(packed[8]).toBe(0);
});

test("slide ids become safe and unique file names", () => {
    expect(safeSlideIDs(["a/b ü", "two", "Two", "", "", "a-b--"])).toEqual([
        "a-b---2",
        "two",
        "Two-2",
        "slide",
        "slide-2",
        "a-b--",
    ]);
});

test("keeps transitions and automatic advance, also fields it does not know", async () => {
    const slide = { id: "a", transition: { effect: "magic", durationMs: 800, future: 1 }, advanceAfterMs: 2500 };
    const { project, assets } = await readDeck(
        await archive({
            "presentation.json": bytes(JSON.stringify({ version: 2, projectId: "t", slides: ["a"] })),
            "slides/a.json": bytes(JSON.stringify(slide)),
        }),
    );
    expect(json((await entriesOf(await writeDeck(project, assets)))["slides/a.json"])).toMatchObject(slide);
});
