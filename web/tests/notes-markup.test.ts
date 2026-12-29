import { expect, test } from "vitest";
import { sourceOffset, toggleMarker } from "@/lib/notes-markup";

const toggle = (notes: string, start: number, end: number, marker: string) => {
    const { from, to, text, selection } = toggleMarker(notes, start, end, marker);
    const result = notes.slice(0, from) + text + notes.slice(to);
    return [result, result.slice(...selection)];
};

test("sets and removes bold and italic", () => {
    expect(toggle("Hallo Welt", 6, 10, "**")).toEqual(["Hallo **Welt**", "Welt"]);
    expect(toggle("Hallo **Welt**", 8, 12, "**")).toEqual(["Hallo Welt", "Welt"]);
    expect(toggle("Hallo **Welt**", 8, 12, "*")).toEqual(["Hallo ***Welt***", "Welt"]);
    expect(toggle("***Welt***", 3, 7, "*")).toEqual(["**Welt**", "Welt"]);
    expect(toggle("***Welt***", 3, 7, "**")).toEqual(["*Welt*", "Welt"]);
});

test("leaves spaces at the edges outside", () => {
    expect(toggle("eins zwei drei", 4, 10, "**")).toEqual(["eins **zwei** drei", "zwei"]);
});

test("finds the clicked place behind Markdown characters", () => {
    expect(sourceOffset("**Janik**\n\n*[Rennen]* Los", "Janik\n\n[Ren")).toBe("**Janik**\n\n*[Ren".length);
    expect(sourceOffset("Text", "")).toBe(0);
});
