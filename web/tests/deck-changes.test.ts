import { expect, test } from "vitest";
import { emptyProject } from "@/lib/project";
import { changesBetween, draftOf, hasChanges, mergeRemote, type DeckContent } from "@/online/deck-changes";

const picture = () => new Uint8Array([1]);

function deck(...ids: string[]): DeckContent {
    const slides = ids.map((id) => ({ id, file: `slides/${id}.svg`, notes: "", hidden: false, blocks: [] }));
    const assets = Object.fromEntries(slides.map(({ file }) => [file, picture()]));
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
    expect(hasChanges(changesBetween(base, structuredClone(base)))).toBe(true);
    expect(hasChanges(changesBetween(base, { ...base, project: structuredClone(base.project) }))).toBe(false);
});

test("a replaced picture counts as a change", () => {
    const base = deck("a", "b");
    const mine = { ...base, assets: { ...base.assets, "slides/a.svg": picture() } };
    expect(changesBetween(base, mine).slides.map(({ slide }) => slide.id)).toEqual(["a"]);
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

test("two new slides with the same file name keep their own pictures", () => {
    const base = deck("a");
    const add = (id: string): DeckContent => {
        const slide = { id, file: "slides/new.svg", notes: "", hidden: false, blocks: [] };
        return {
            ...base,
            project: { ...base.project, slides: [...base.project.slides, slide] },
            assets: { ...base.assets, [slide.file]: picture() },
        };
    };
    const [mine, remote] = [add("m"), add("r")];
    const { project, assets } = mergeRemote(mine, base, remote);
    const pictureOf = (id: string) => assets[project.slides.find((slide) => slide.id === id)?.file ?? ""];
    expect(pictureOf("m")).toBe(mine.assets["slides/new.svg"]);
    expect(pictureOf("r")).toBe(remote.assets["slides/new.svg"]);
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
    expect(Object.keys(draft?.mine.assets ?? {})).toEqual(["slides/a.svg", "slides/d.svg"]);
    const remote = withNotes(structuredClone(base), "b", "theirs");
    const merged = draft && mergeRemote(draft.mine, draft.base, remote);
    expect(merged && notesOf(merged)).toBe("a:mine b:theirs d:");
    expect(merged && Object.keys(merged.assets).sort()).toEqual(["slides/a.svg", "slides/b.svg", "slides/d.svg"]);
    expect(draftOf(base, base)).toBeNull();
});
