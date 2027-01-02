import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { test } from "vitest";
import { makeBlock } from "@/blocks/registry";
import { keyNames, readBindings, resolveKey, setProjectKeys } from "@/lib/keys";
import { emptyProject, encodeJson, importBlocks, readProject, type Results } from "@/lib/project";
import { resizeFrame, snapFrame } from "@/lib/snapping";
import { TimerStore, formatTime } from "@/lib/timers";
import { readZip, writeZip } from "@/lib/zip";

const bindings = readBindings(null);
const example = JSON.parse(await readFile(new URL("../../docs/blocks-example.json", import.meta.url), "utf8"));
const press = (key: string, code = "", modifiers = {}) => ({
    key,
    code,
    metaKey: false,
    ctrlKey: false,
    altKey: false,
    ...modifiers,
});

function projectWithRace() {
    const slides = Array.from({ length: 33 }, (_, i) => ({ id: `s${i + 1}`, file: `slides/${i + 1}.svg` }));
    const project = readProject({ slides });
    assert.equal(importBlocks(project, example), 6);
    return project;
}

test("ZIP archives survive writing and reading", async () => {
    const entries = {
        "project.json": new TextEncoder().encode("{}".repeat(500)),
        "slides/präsi 1.svg": crypto.getRandomValues(new Uint8Array(3000)),
        "slides/empty.svg": new Uint8Array(0),
    };
    assert.deepEqual(await readZip(await writeZip(entries)), { entries, damaged: {} });
    await assert.rejects(readZip(new Uint8Array(100)), /beschädigt/);
});

test("unknown fields are kept, malformed blocks are set aside", () => {
    const project = readProject({
        future: 1,
        slides: [{ id: "a", file: "x.svg", extra: true, blocks: [{ type: "timer", glow: 2 }, 5, {}] }],
    });
    const saved = JSON.parse(encodeJson(project));
    assert.equal(saved.future, 1);
    assert.equal(saved.slides[0].extra, true);
    assert.equal(saved.slides[0].blocks.length, 1);
    assert.equal(saved.slides[0].blocks[0].properties.glow, 2);
    assert.deepEqual(saved.slides[0].unreadable, { blocks: [5, {}] });
});

test("importing blocks for a missing slide fails", () => {
    assert.throws(() => importBlocks(emptyProject(), example), /Folie 2 gibt es nicht/);
});

test("a new timer block brings its timer and group", () => {
    const project = emptyProject();
    const block = makeBlock(project, "timer", 0, 0);
    assert.equal(project.timers[String(block.properties.timer)].group, "group1");
    assert.equal(block.x, 0);
});

test("timers start together, stop, resume and keep results on reset", () => {
    let now = 100;
    const saved: Results[] = [];
    const timers = new TimerStore(
        projectWithRace().timers,
        {},
        (results) => saved.push(results),
        () => now,
    );
    timers.start("race");
    now += 5.9;
    timers.toggle("googleMaps");
    now += 2;
    assert.equal(formatTime(timers.elapsed("googleMaps")), "0:05");
    timers.toggle("googleMaps");
    assert.equal(timers.results.googleMaps, null);
    now += 1;
    timers.toggle("googleMaps");
    assert.equal(formatTime(timers.results.googleMaps ?? 0), "0:06");
    timers.reset("race");
    assert.equal(timers.phase("findMySpot"), "idle");
    assert.equal(formatTime(saved.at(-1)?.googleMaps ?? 0), "0:06");
    assert.equal(formatTime(4503), "75:03");
});

test("project keys apply only while their action makes sense", () => {
    const project = projectWithRace();
    assert.deepEqual(
        resolveKey(press("1"), bindings, project, () => true),
        { type: "toggleTimer", id: "googleMaps" },
    );
    assert.deepEqual(
        resolveKey(press("1"), bindings, project, () => false),
        { type: "digit", digit: "1" },
    );
    assert.deepEqual(
        resolveKey(press("PageDown"), bindings, project, () => false),
        { type: "next" },
    );
    assert.equal(
        resolveKey(press("s", "KeyS", { metaKey: true }), bindings, project, () => true),
        null,
    );
    assert.deepEqual(keyNames(press("1", "Numpad1")), ["num1", "1"]);
    assert.deepEqual(keyNames(press("Enter", "NumpadEnter")), ["enter"]);
});

test("frames snap to the slide center and keep a minimum size", () => {
    const { frame, guides } = snapFrame({ x: 40.2, y: 10, w: 20, h: 10 }, [], 0.5, 0.5);
    assert.equal(frame.x + frame.w / 2, 50);
    assert.deepEqual(guides, [{ axis: "x", position: 50 }]);
    const small = resizeFrame({ x: 10, y: 10, w: 20, h: 10 }, { left: true }, 50, 0);
    assert(small.w > 0.5 && Math.abs(small.x + small.w - 30) < 1e-9);
});

test("clearing keys removes the field", () => {
    const project = projectWithRace();
    setProjectKeys(project, "startGroup", "race", []);
    assert.equal("startKey" in JSON.parse(encodeJson(project)).timerGroups.race, false);
    setProjectKeys(project, "startGroup", "race", ["g", "f5"]);
    assert.deepEqual(project.timerGroups.race.startKey, ["g", "f5"]);
});
