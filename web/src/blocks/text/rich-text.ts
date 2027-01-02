// The text of a text block: paragraphs with bold, italic and colored parts. The markup is described in
// docs/FILE-FORMAT.md; same rules as RichText.swift in the Mac app.

export interface RichRun {
    text: string;
    isBold: boolean;
    isItalic: boolean;
    /** "#RRGGBB" or "#RRGGBBAA"; undefined is the color of the block. */
    color?: string;
}

export interface RichParagraph {
    isBullet: boolean;
    runs: RichRun[];
}

type Style = Omit<RichRun, "text">;

const escapable = new Set("\\*_[](){}#+.!`~>-");
const isSpace = (character: string) => character === " " || character === "\t";

export function parseRichText(markup: string): RichParagraph[] {
    return markup
        .replaceAll("\r\n", "\n")
        .split("\n")
        .map((line) => {
            const isBullet = line.startsWith("- ");
            const characters = Array.from(isBullet ? line.slice(2) : line);
            return {
                isBullet,
                runs: merged(parse(characters, { isBold: false, isItalic: false })),
            };
        });
}

export const plainText = (markup: string) =>
    parseRichText(markup)
        .map(({ runs }) => runs.map(({ text }) => text).join(""))
        .join("\n");

function parse(text: string[], style: Style): RichRun[] {
    const runs: RichRun[] = [];
    let plain = "";
    const flush = () => {
        if (plain) runs.push({ ...style, text: plain });
        plain = "";
    };
    let position = 0;
    while (position < text.length) {
        const character = text[position];
        const colored = character === "[" ? coloredPart(text, position) : null;
        const marked = character === "*" || character === "_" ? emphasis(character, text, position) : null;
        if (character === "\\" && escapable.has(text[position + 1])) {
            plain += text[position + 1];
            position += 2;
        } else if (colored) {
            flush();
            runs.push(
                ...parse(text.slice(position + 1, colored.end), {
                    ...style,
                    color: colored.color,
                }),
            );
            position = colored.after;
        } else if (marked) {
            flush();
            const inner = marked.length === 2 ? { ...style, isBold: true } : { ...style, isItalic: true };
            runs.push(...parse(text.slice(position + marked.length, marked.end), inner));
            position = marked.end + marked.length;
        } else {
            plain += character;
            position += 1;
        }
    }
    flush();
    return runs;
}

/** The end of "**bold**", "*italic*" or "_italic_" starting at `start`, or null if it is plain text. */
function emphasis(marker: string, text: string[], start: number): { length: number; end: number } | null {
    const isDouble = marker === "*" && text[start + 1] === marker;
    const length = isDouble ? 2 : 1;
    const first = start + length;
    if (first >= text.length || isSpace(text[first])) return null;
    let position = first;
    while (position < text.length) {
        if (text[position] === "\\") {
            position += 2;
            continue;
        }
        if (text[position] !== marker) {
            position += 1;
            continue;
        }
        const closes = position > first && !isSpace(text[position - 1]);
        if (marker !== "*") {
            if (closes) return { length, end: position };
            position += 1;
            continue;
        }
        let count = 1;
        while (text[position + count] === marker) count += 1;
        // Of three asterisks the inner one belongs to italic text inside bold text.
        if (closes && isDouble && count >= 2) return { length, end: position + count - 2 };
        if (closes && !isDouble && count !== 2) return { length, end: position + count - 1 };
        position += count;
    }
    return null;
}

/** "[text]{#RRGGBB}" starting at `start`: the closing bracket, the color and the position after it. */
function coloredPart(text: string[], start: number): { end: number; color: string; after: number } | null {
    let depth = 0;
    let end = start;
    for (; end < text.length; end += 1) {
        if (text[end] === "\\") end += 1;
        else if (text[end] === "[") depth += 1;
        else if (text[end] === "]") depth -= 1;
        if (depth === 0) break;
    }
    if (end >= text.length || end <= start + 1) return null;
    const code = /^\{(#(?:[0-9a-f]{6}|[0-9a-f]{8}))\}/i.exec(text.slice(end + 1, end + 12).join(""));
    return code && { end, color: code[1], after: end + 1 + code[0].length };
}

function merged(runs: RichRun[]): RichRun[] {
    const result: RichRun[] = [];
    for (const run of runs) {
        const last = result.at(-1);
        if (last && last.isBold === run.isBold && last.isItalic === run.isItalic && last.color === run.color) {
            last.text += run.text;
        } else result.push({ ...run });
    }
    return result;
}

/**
 * Splits paragraphs into the lines that the Mac app stored. `breaks` are positions in the plain text, with one
 * character between two paragraphs.
 */
export function splitLines(paragraphs: RichParagraph[], breaks: number[]): RichRun[][][] {
    let offset = 0;
    return paragraphs.map(({ runs }) => {
        const length = runs.reduce((total, { text }) => total + text.length, 0);
        const inside = breaks.map((position) => position - offset).filter((at) => at > 0 && at < length);
        const lines = [0, ...inside].map((from, i) => slice(runs, from, inside[i] ?? length));
        offset += length + 1;
        return lines;
    });
}

function slice(runs: RichRun[], from: number, to: number): RichRun[] {
    let start = 0;
    return runs.flatMap((run) => {
        const text = run.text.slice(Math.max(from - start, 0), Math.max(to - start, 0));
        start += run.text.length;
        return text ? [{ ...run, text }] : [];
    });
}
