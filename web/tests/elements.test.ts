import assert from "node:assert/strict";
import { test } from "vitest";
import { imagePlacement } from "@/blocks/image/image-placement";
import { lineGeometry } from "@/blocks/line/line-geometry";
import { blockDefinitions, blockPresets, makeBlock, propertiesOf, referencesOf } from "@/blocks/registry";
import { emptyProject, flatBlock, readProject, type Block } from "@/lib/project";
import { parseRichText, plainText, splitLines, type RichRun } from "@/blocks/text/rich-text";

const run = (text: string, style: Partial<RichRun> = {}): RichRun => ({
    isBold: false,
    isItalic: false,
    ...style,
    text,
});
const runs = (markup: string) => parseRichText(markup)[0].runs;

test("text markup gives bold, italic and colored parts", () => {
    assert.deepEqual(runs("a **b** c"), [run("a "), run("b", { isBold: true }), run(" c")]);
    assert.deepEqual(runs("***x***"), [run("x", { isBold: true, isItalic: true })]);
    assert.deepEqual(runs("**a*b***"), [run("a", { isBold: true }), run("b", { isBold: true, isItalic: true })]);
    assert.deepEqual(runs("[rot]{#FF0000}!"), [run("rot", { color: "#FF0000" }), run("!")]);
});

test("text without valid markup stays as it is", () => {
    assert.deepEqual(runs("3 * 4 * 5 **"), [run("3 * 4 * 5 **")]);
    assert.deepEqual(runs("[a](b) \\*x\\*"), [run("[a](b) *x*")]);
    assert.deepEqual(runs("[a]{#12345}"), [run("[a]{#12345}")]);
    assert.equal(plainText("- Eins\r\n\\- Zwei"), "Eins\n- Zwei");
});

test("lines follow the stored breaks across paragraphs and styles", () => {
    const lines = splitLines(parseRichText("- ab **cd** ef\ngh ij"), [3, 12]);
    assert.deepEqual(lines, [
        [[run("ab ")], [run("cd", { isBold: true }), run(" ef")]],
        [[run("gh ")], [run("ij")]],
    ]);
    assert.deepEqual(splitLines(parseRichText("\n"), []), [[[]], [[]]]);
});

const block = (fields: Partial<Block>): Block => ({
    id: "b",
    type: "image",
    x: 0,
    y: 0,
    w: 50,
    h: 50,
    properties: {},
    ...fields,
});

test("pictures fill or fit their frame, also cropped", () => {
    const size = { width: 1000, height: 1000 };
    assert.deepEqual(imagePlacement(block({}), {}, size), {
        picture: { x: 0, y: -210, width: 960, height: 960 },
        visible: { x: 0, y: 0, width: 960, height: 540 },
    });
    const crop = { x: 50, y: 0, w: 50, h: 50 };
    assert.deepEqual(imagePlacement(block({}), { fill: "fit", crop }, size), {
        picture: { x: -330, y: 0, width: 1080, height: 1080 },
        visible: { x: 210, y: 0, width: 540, height: 540 },
    });
});

test("lines end inside their arrow heads", () => {
    const line = lineGeometry(block({ h: 0 }), {
        endCap: "arrow",
        stroke: { width: 10 },
    });
    assert.deepEqual(line.start, { x: 0, y: 0 });
    assert.deepEqual(line.end, { x: 932, y: 0 });
    assert.deepEqual(line.heads, [
        [
            { x: 960, y: 0 },
            { x: 925, y: -15.75 },
            { x: 925, y: 15.75 },
        ],
    ]);
    assert.deepEqual(lineGeometry(block({ w: 0, h: 0 }), { endCap: "arrow" }).heads, []);
});

const json = (value: unknown) => JSON.parse(JSON.stringify(value));
const read = (...blocks: object[]) => readProject({ slides: [{ id: "s", blocks }] }).slides[0].blocks;

test("the older flat form is read and written back without loss", () => {
    const shared = { id: "b", type: "text", x: 1, y: 2, w: 3, h: 4 };
    const flat = {
        ...shared,
        opacity: 0.5,
        text: "**a**",
        wrap: { width: 50, breaks: [1] },
        style: { glow: 1 },
        future: 1,
    };
    const [text] = read(flat);
    const { opacity, ...properties } = flat;
    for (const name of Object.keys(shared)) delete (properties as Record<string, unknown>)[name];
    assert.deepEqual(json(text), { ...shared, opacity, properties });
    assert.deepEqual(read(json(text)), [text]);
    assert.deepEqual(json(flatBlock(text)), flat);
});

test("unknown types and fields survive, and stay nested where flat would be ambiguous", () => {
    const chart = {
        ...block({ type: "chart" }),
        locked: true,
        properties: { x: "axis", data: [1, 2] },
    };
    const [unknown] = read(chart);
    assert.deepEqual(json(unknown), chart);
    assert.deepEqual(json(flatBlock(unknown)), chart);
    assert.deepEqual(propertiesOf(unknown), {});
});

test("views never get unreadable values, but those stay in the file", () => {
    const properties = {
        shape: 5,
        color: "#FF0000",
        stroke: { width: "x", color: "#00FF00" },
        radius: null,
    };
    const [shape] = read(block({ type: "shape", properties }));
    assert.deepEqual(propertiesOf(shape), {
        color: "#FF0000",
        stroke: { color: "#00FF00" },
    });
    assert.deepEqual(shape.properties, properties);
});

test("every preset makes a block that its definition understands", () => {
    assert.equal(new Set(blockDefinitions.map(({ type }) => type)).size, blockDefinitions.length);
    for (const { id } of blockPresets) {
        const made = makeBlock(emptyProject(), id);
        assert.deepEqual(json(propertiesOf(made)), json(made.properties));
    }
    const image = block({ properties: { media: "media/a.png" } });
    assert.deepEqual(referencesOf(image, "media"), ["media/a.png"]);
});
