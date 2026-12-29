import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { expect, test } from "vitest";
import { NotesText } from "@/components/presentation/notes-text";

const html = (text: string) => renderToStaticMarkup(createElement(NotesText, { text }));

test("shows bold and italic text", () => {
    expect(html("**Janik**\n\n*[Rennen]* Los!")).toBe("<strong>Janik</strong>\n\n<em>[Rennen]</em> Los!");
    expect(html("**a *b* c**")).toBe("<strong>a <em>b</em> c</strong>");
});

test("leaves everything else as written", () => {
    expect(html("1. 3 * 4 * 5 <b>\n* Punkt")).toBe("1. 3 * 4 * 5 &lt;b&gt;\n* Punkt");
    expect(html("\\*kein\\* Kursiv")).toBe("*kein* Kursiv");
});
