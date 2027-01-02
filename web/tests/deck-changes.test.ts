import { expect, test } from "vitest";
import { emptyProject } from "@/lib/project";
import { changesBetween, draftOf, hasChanges, mergeRemote, type DeckContent } from "@/online/deck-changes";

/** A media path that is the same for the same text. */
const pathOf = (text: string) => `media/${Buffer.from(text).toString("hex").padStart(64, "0")}.svg`;
const picture = () => new Uint8Array([1]);

function deck(...ids: string[]): DeckContent {
    const slides = ids.map((id) => ({ id, picture: pathOf(id), notes: "", hidden: false, blocks: [] }));
    const assets = Object.fromEntries(slides.map((slide) => [slide.picture, picture()]));
    return { name: "Deck", project: { ...emptyProject(), projectId: "p", slides }, assets };
}

function withNotes(content: DeckContent, id: string, notes: string): DeckContent {
    const slides = content.project.slides.map((slide) => (slide.id === id ? { ...slide, notes } : slide));
    return { ...content, project: { ...content.project, slides } };
}

const notesOf = ({ project }: DeckContent) => project.slides.map(({ id, notes }) => `${id}:${notes}`).join(" ");

test("only changed parts are saved, never results", () => {
    const base = deck("a", "b", "c");
    const mine = withNotes(base, "b", "new");
    mine.project = { ...mine.project, results: { t: 3 }, resultsRevision: 9, slides: mine.project.slides.slice(0, 2) };
    const changes = changesBetween(base, mine);
    expect(changes.slides.map(({ slide }) => slide.id)).toEqual(["b"]);
    expect(changes).toMatchObject({ name: undefined, project: {}, removedSlides: ["c"] });
    expect(hasChanges(changesBetween(base, structuredClone(base)))).toBe(false);
});

test("a replaced picture counts as a change", () => {
    const base = deck("a", "b");
    const slides = base.project.slides.map((slide) => (slide.id === "a" ? { ...slide, picture: pathOf("new") } : slide));
    const mine = { ...base, project: { ...base.project, slides }, assets: { ...base.assets, [pathOf("new")]: picture() } };
    const changes = changesBetween(base, mine);
    expect(changes.slides.map(({ slide }) => slide.id)).toEqual(["a"]);
    expect(changes.newMedia).toEqual([pathOf("new")]);
});

test("edits of different slides are combined, on the same slide mine stays", () => {
    const base = deck("a", "b", "c");
    const mine = withNotes(withNotes(base, "a", "mine"), "c", "mine");
    const remote = withNotes(withNotes(base, "b", "theirs"), "c", "theirs");
    const merged = mergeRemote(mine, base, remote);
    expect(notesOf(merged)).toBe("a:mine b:theirs c:mine");
    expect(changesBetween(remote, merged).slides.map(({ slide }) => slide.id)).toEqual(["a", "c"]);
});

test("added and removed slides on both sides", () => {
    const base = deck("a", "b", "c");
    const only = (content: DeckContent, ...ids: string[]) => ({
        ...content,
        project: { ...content.project, slides: content.project.slides.filter(({ id }) => ids.includes(id)) },
    });
    const added = deck("a", "b", "c", "x");
    const mine = only({ ...added, assets: { ...added.assets, ...base.assets } }, "a", "c", "x");
    const remote = only(base, "a", "b");
    expect(notesOf(mergeRemote(mine, base, remote))).toBe("a: x:");
});

test("a slide can lose its picture and media in blocks are uploaded", () => {
    const base = deck("a");
    const block = { id: "i", type: "image", x: 0, y: 0, w: 10, h: 10, properties: { media: pathOf("photo") } };
    const slides = [{ id: "a", background: { color: "#336699" }, notes: "", hidden: false, blocks: [block] }];
    const mine = { ...base, project: { ...base.project, slides } };
    expect(changesBetween(base, mine)).toMatchObject({ slides: [{ position: 0 }], newMedia: [pathOf("photo")] });
});

test("a removed top-level field is removed for others too", () => {
    const base = deck("a");
    const withTheme = { ...base, project: { ...base.project, theme: { colors: { accent: "#FF0000" } } } };
    expect(changesBetween(withTheme, base).project).toEqual({ theme: null });
    expect(mergeRemote(withTheme, withTheme, base).project.theme).toBeUndefined();
});

test("an undo step keeps my old text but takes over what others changed", () => {
    const old = deck("a", "b");
    const base = withNotes(old, "a", "mine");
    const remote = withNotes(base, "b", "theirs");
    expect(notesOf(mergeRemote(old, base, remote, false))).toBe("a: b:theirs");
});

test("different top-level fields are combined", () => {
    const base = deck("a");
    const mine = { ...base, project: { ...base.project, timerGroups: { g: {} } } };
    const remote = { ...base, name: "New", project: { ...base.project, sources: { s: { label: "x", sources: [] } } } };
    const merged = mergeRemote(mine, base, remote);
    expect(merged.name).toBe("New");
    expect(Object.keys(merged.project.timerGroups)).toEqual(["g"]);
    expect(Object.keys(merged.project.sources)).toEqual(["s"]);
});

test("a draft keeps only changed pictures and is merged into a newer online state", () => {
    const base = deck("a", "b", "c");
    const edited = withNotes(base, "a", "mine");
    const added = deck("d");
    const mine = {
        ...edited,
        project: { ...edited.project, slides: [...edited.project.slides.slice(0, 2), ...added.project.slides] },
        assets: { ...edited.assets, ...added.assets },
    };
    const draft = structuredClone(draftOf(base, mine));
    expect(Object.keys(draft?.mine.assets ?? {})).toEqual([pathOf("a"), pathOf("d")]);
    const remote = withNotes(structuredClone(base), "b", "theirs");
    const merged = draft && mergeRemote(draft.mine, draft.base, remote);
    expect(merged && notesOf(merged)).toBe("a:mine b:theirs d:");
    expect(merged && Object.keys(merged.assets).sort()).toEqual(["a", "b", "c", "d"].map(pathOf));
    expect(draftOf(base, base)).toBeNull();
});
