"use client";

import { PropertySections } from "@/blocks/property-fields";
import { blockSummary, blockTitle, definitionOf, propertiesOf } from "@/blocks/registry";
import { Button } from "@/components/ui/button";
import { Field, Note, NumberInput, Section } from "@/components/ui/fields";
import { isMac, shortcut } from "@/lib/browser";
import { slideHeight, slideWidth, type Block } from "@/lib/project";
import { useDeck } from "@/state/deck-store";
import {
    deleteSelection,
    duplicateSelection,
    select,
    updateBlock,
    useCurrentSlide,
    useEditor,
} from "@/state/editor-store";

/** The selected block's properties, or the list of blocks without a selection. */
export function BlockTab() {
    const slide = useCurrentSlide();
    const selection = useEditor((state) => state.selection);
    const block = slide?.blocks.find(({ id }) => id === selection);
    if (!block) return <BlockList blocks={slide?.blocks ?? []} />;
    return (
        <>
            {/* A new form per block, so a half-typed value cannot land on the next one. */}
            <BlockForm key={block.id} block={block} />
            <div className="flex gap-2">
                <Button title={shortcut("D")} onClick={duplicateSelection}>
                    Duplizieren
                </Button>
                <Button variant="danger" onClick={deleteSelection}>
                    Löschen
                </Button>
            </div>
        </>
    );
}

function BlockForm({ block }: { block: Block }) {
    const definition = definitionOf(block);
    const properties = propertiesOf(block);
    return (
        <>
            <Section title={blockTitle(block)}>
                <Geometry block={block} minimumSize={definition?.minimumSize ?? 1} />
            </Section>
            {!definition && <Note>Unbekannter Bausteintyp «{block.type}».</Note>}
            {definition?.presets.length === 0 && (
                <Note>
                    Gestalten lässt sich dieses Element in der Mac-App. Hier kannst du es verschieben und löschen.
                </Note>
            )}
            {definition && definition.presets.length > 0 && (
                <PropertySections
                    title={blockTitle(block)}
                    block={block}
                    descriptions={definition.properties}
                    values={properties}
                >
                    {definition.Extra && <definition.Extra block={block} properties={properties} />}
                </PropertySections>
            )}
        </>
    );
}

function BlockList({ blocks }: { blocks: Block[] }) {
    const project = useDeck((state) => state.project);
    return (
        <Section title="Bausteine auf dieser Folie">
            {blocks.length === 0 && (
                <Note>Diese Folie hat keine Bausteine. Einen aus der Leiste über der Folie hinzufügen.</Note>
            )}
            {blocks.map((block) => (
                <Button key={block.id} className="justify-start" onClick={() => select(block.id)}>
                    {blockSummary(block, project)}
                </Button>
            ))}
            <Note>
                Auf der Folie: klicken wählt, ziehen verschiebt, Griffe ändern die Grösse, {isMac() ? "⌥" : "Alt"} beim
                Ziehen schaltet das Einrasten aus. Pfeiltasten verschieben um 1 px (⇧ 10 px), {shortcut("D")}{" "}
                dupliziert, {isMac() ? "⌫" : "Entf"} löscht.
            </Note>
        </Section>
    );
}

/** Shown in slide pixels like in Figma, stored in percent. */
function Geometry({ block, minimumSize }: { block: Block; minimumSize: number }) {
    const fields = [
        { title: "X", name: "x", total: slideWidth, minimum: -10_000 },
        { title: "Y", name: "y", total: slideHeight, minimum: -10_000 },
        { title: "B", name: "w", total: slideWidth, minimum: minimumSize },
        { title: "H", name: "h", total: slideHeight, minimum: minimumSize },
    ] as const;
    return (
        <div className="grid grid-cols-2 gap-x-3 gap-y-2">
            {fields.map(({ title, name, total, minimum }) => (
                <Field key={name} title={title}>
                    <NumberInput
                        value={(block[name] * total) / 100}
                        unit="px"
                        onCommit={(value) => {
                            if (value !== undefined)
                                updateBlock(block.id, (target) => {
                                    target[name] = (Math.max(value, minimum) / total) * 100;
                                });
                        }}
                    />
                </Field>
            ))}
        </div>
    );
}
