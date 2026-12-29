import { Fragment, type ReactNode } from "react";

/** Bold, italic, or a character escaped with a backslash. */
const markup = /\*\*(?=\S)([\s\S]*?\S)\*\*(?!\*)|\*(?=[^\s*])([\s\S]*?[^\s*])\*(?!\*)|\\([\\*_[\]()#+.!`~>-])/;

/** Notes from Figma mark bold and italic text as Markdown; everything else stays as written. */
export function NotesText({ text }: { text: string }): ReactNode {
    const parts: ReactNode[] = [];
    let rest = text;
    for (let match = markup.exec(rest); match; match = markup.exec(rest)) {
        const [whole, bold, italic, escaped] = match;
        parts.push(rest.slice(0, match.index));
        if (bold) {
            parts.push(
                <strong>
                    <NotesText text={bold} />
                </strong>,
            );
        } else if (italic) {
            parts.push(
                <em>
                    <NotesText text={italic} />
                </em>,
            );
        } else {
            parts.push(escaped);
        }
        rest = rest.slice(match.index + whole.length);
    }
    parts.push(rest);
    return parts.map((part, index) => <Fragment key={index}>{part}</Fragment>);
}
