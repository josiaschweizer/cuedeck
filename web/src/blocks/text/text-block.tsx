import type { Block } from "@/lib/project";
import { readableProperties, type BlockDefinition } from "../definition";
import { blendProperties } from "../property-blending";
import { fontFamily, fontWeights, hexColor, px } from "../shared/css";
import { richStyleProperty, type TextStyle } from "../shared/text-style";
import { parseRichText, plainText, splitLines, type RichRun } from "./rich-text";

interface TextProperties {
    /** With markup, see rich-text.ts. */
    text?: string;
    style?: TextStyle;
    /** Where the Mac app wrapped the text. */
    wrap?: {
        /** The block's `w` it was made for; with another width the breaks no longer count. */
        width: number;
        /** Positions in the plain text, in UTF-16 units, where a wrapped line starts. */
        breaks: number[];
        /** Keeps the breaks at any width. Only while a text moves to another slide, never in the file. */
        isFixed?: boolean;
    } | null;
}

/** Bold words need to stand out in texts that are heavy already. */
const boldWeight = (base: number) => (base >= 600 ? 900 : 700);

const textJustify: Record<string, string> = {
    middle: "center",
    bottom: "flex-end",
};

/** Null where the browser wraps the text itself. */
const breaksOf = (block: Block, wrap: TextProperties["wrap"]) =>
    wrap && (wrap.isFixed || wrap.width === block.w) && Array.isArray(wrap.breaks) ? wrap.breaks : null;

/** A text that is wrapped differently on the two slides would jump between lines on its way. */
function blendTexts(earlier: Block, later: Block, progress: number) {
    const values = blendProperties(textBlock.properties, earlier.properties, later.properties, progress);
    const [before, after] = [earlier, later].map((block) =>
        breaksOf(block, readableProperties(textBlock.properties, block.properties).wrap as TextProperties["wrap"]),
    );
    if (!values || before?.join() !== after?.join()) return null;
    return after ? { ...values, wrap: { width: later.w, breaks: after, isFixed: true } } : values;
}

/** A text with the line breaks of the Mac app, so that both wrap the same even if the fonts differ slightly. */
function TextView({
    block,
    properties: { text = "", style = {}, wrap },
    part,
}: {
    block: Block;
    properties: TextProperties;
    /** Counts the paragraphs with text. */
    part?: number;
}) {
    const weight = fontWeights[style.weight?.toLowerCase() ?? ""] ?? 400;
    const paragraphs = parseRichText(text);
    const parts = partsOf(paragraphs);
    const breaks = breaksOf(block, wrap);
    const lines = breaks && splitLines(paragraphs, breaks);
    const lineHeight = `${(style.lineHeight ?? 120) / 100}em`;
    const spans = (runs: RichRun[]) =>
        runs.map(({ text, isBold, isItalic, color }, i) => (
            <span
                key={i}
                style={{
                    fontWeight: isBold ? boldWeight(weight) : undefined,
                    fontStyle: isItalic ? "italic" : undefined,
                    color: color && hexColor(color, "inherit"),
                }}
            >
                {text}
            </span>
        ));
    const bullet = <span className="absolute right-full w-[0.9em] text-left">•</span>;
    return (
        <div
            className="flex size-full flex-col"
            data-testid="block-rich-text"
            style={{
                justifyContent: textJustify[style.verticalAlign ?? ""],
                textAlign: style.align === "center" || style.align === "right" ? style.align : "left",
                fontFamily: fontFamily(style.font),
                fontWeight: weight,
                fontSize: px(Math.max(style.size ?? 48, 1)),
                letterSpacing: `${(style.letterSpacing ?? 0) / 100}em`,
                lineHeight,
                color: hexColor(style.color, "#fff"),
            }}
        >
            {paragraphs.map(({ isBullet, runs }, i) => (
                <div
                    key={i}
                    className="flex-none"
                    style={{
                        paddingLeft: isBullet ? "0.9em" : undefined,
                        visibility: part === undefined || parts[i] === part ? undefined : "hidden",
                    }}
                >
                    {lines ? (
                        lines[i].map((line, row) => (
                            <div key={row} className="whitespace-pre" style={{ height: lineHeight }}>
                                <span className="relative">
                                    {isBullet && row === 0 && bullet}
                                    {spans(withoutTrailingSpaces(line))}
                                </span>
                            </div>
                        ))
                    ) : (
                        <div className="wrap-break-word whitespace-pre-wrap" style={{ minHeight: lineHeight }}>
                            <span className="relative">
                                {isBullet && bullet}
                                {spans(runs)}
                            </span>
                        </div>
                    )}
                </div>
            ))}
        </div>
    );
}

/** The part each paragraph belongs to; empty ones belong to the paragraph before. */
function partsOf(paragraphs: { runs: RichRun[] }[]): number[] {
    let part = -1;
    return paragraphs.map(({ runs }) => (runs.some(({ text }) => text) ? (part += 1) : part));
}

/** They would push centered and right-aligned lines to the left. */
function withoutTrailingSpaces(line: RichRun[]): RichRun[] {
    const last = line.at(-1);
    if (!last) return line;
    const text = last.text.trimEnd();
    const rest = line.slice(0, -1);
    return text ? [...rest, { ...last, text }] : withoutTrailingSpaces(rest);
}

export const textBlock: BlockDefinition<TextProperties> = {
    type: "text",
    presets: [],
    properties: [{ name: "text", kind: "text" }, richStyleProperty, { name: "wrap", kind: "automatic" }],
    View: TextView,
    partCount: ({ text = "" }) => Math.max((partsOf(parseRichText(text)).at(-1) ?? 0) + 1, 1),
    blend: blendTexts,
    title: () => "Text",
    summary: ({ text = "" }) => plainText(text).replaceAll("\n", " ").slice(0, 40) || "Text",
};
