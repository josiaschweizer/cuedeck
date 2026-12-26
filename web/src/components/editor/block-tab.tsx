"use client";

import { Plus } from "lucide-react";
import { fontWeights } from "@/components/stage/block-view";
import { Button } from "@/components/ui/button";
import { ColorInput, Field, Note, NumberInput, Section, Select, TextInput } from "@/components/ui/fields";
import { blockTitle, blockTypes } from "@/lib/block-types";
import { isMac, shortcut } from "@/lib/browser";
import { displayKey } from "@/lib/keys";
import {
    addSlot,
    addTimer,
    groupTitle,
    keyList,
    slideHeight,
    slideWidth,
    slotTitle,
    sortedSlots,
    sortedTimers,
    timerTitle,
    type Block,
    type Project,
    type TextStyle,
} from "@/lib/project";
import { edit, useDeck } from "@/state/deck-store";
import {
    deleteSelection,
    duplicateSelection,
    select,
    updateBlock,
    useCurrentSlide,
    useEditor,
} from "@/state/editor-store";

const weightTitles: Record<string, string> = {
    thin: "Thin",
    extralight: "ExtraLight",
    light: "Light",
    regular: "Regular",
    medium: "Medium",
    semibold: "SemiBold",
    bold: "Bold",
    extrabold: "ExtraBold",
    black: "Black",
};

/** Undefined fields disappear from project.json. */
const setFields = (id: string, fields: Partial<Block>) => updateBlock(id, (block) => Object.assign(block, fields));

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
    return (
        <>
            <Section title={blockTitle(block.type)}>
                <Geometry block={block} />
            </Section>
            {block.type === "timer" && <TimerSection block={block} />}
            {block.type === "timerResult" && (
                <Section title="Ergebnis">
                    <TimerField block={block} />
                    <Field title="Platzhalter">
                        <TextInput
                            value={block.placeholder ?? ""}
                            placeholder="?:??"
                            onCommit={(text) => setFields(block.id, { placeholder: text || undefined })}
                        />
                    </Field>
                </Section>
            )}
            {(block.type === "timer" || block.type === "timerResult") && <TextSection block={block} />}
            {block.type === "screen" && <ScreenSection block={block} />}
            {!Object.hasOwn(blockTypes, block.type) && <Note>Unbekannter Bausteintyp «{block.type}».</Note>}
        </>
    );
}

function describe(block: Block, project: Project): string {
    const type = blockTitle(block.type);
    if (block.type === "screen") return `${type} · ${block.source ? slotTitle(project, block.source) : "keine Quelle"}`;
    if (!Object.hasOwn(blockTypes, block.type)) return type;
    return `${type} · ${block.timer ? timerTitle(project, block.timer) : "kein Timer"}`;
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
                    {describe(block, project)}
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
function Geometry({ block }: { block: Block }) {
    const fields = [
        { title: "X", name: "x", total: slideWidth, minimum: -10_000 },
        { title: "Y", name: "y", total: slideHeight, minimum: -10_000 },
        { title: "B", name: "w", total: slideWidth, minimum: 1 },
        { title: "H", name: "h", total: slideHeight, minimum: 1 },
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
                                setFields(block.id, { [name]: (Math.max(value, minimum) / total) * 100 });
                        }}
                    />
                </Field>
            ))}
        </div>
    );
}

function TimerField({ block }: { block: Block }) {
    const project = useDeck((state) => state.project);
    const options = sortedTimers(project).map((id): [string, string] => [
        id,
        `${groupTitle(project, project.timers[id].group)} · ${timerTitle(project, id)}`,
    ]);
    return (
        <Field title="Timer">
            <Select
                value={block.timer ?? ""}
                options={[["", "Kein Timer"], ...options]}
                onPick={(id) => setFields(block.id, { timer: id || undefined })}
            />
            <Button
                title="Neuen Timer anlegen und hier verwenden"
                aria-label="Neuer Timer"
                onClick={() =>
                    updateBlock(block.id, (target, copy) => {
                        target.timer = addTimer(copy, copy.timers[target.timer ?? ""]?.group);
                    })
                }
            >
                <Plus size={14} />
            </Button>
        </Field>
    );
}

export function GroupField({ timer }: { timer: string }) {
    const project = useDeck((state) => state.project);
    return (
        <Field title="Gruppe">
            <Select
                value={project.timers[timer].group}
                options={Object.keys(project.timerGroups)
                    .sort()
                    .map((id) => [id, groupTitle(project, id)])}
                onPick={(group) =>
                    edit((copy) => {
                        copy.timers[timer].group = group;
                    })
                }
            />
        </Field>
    );
}

function TimerSection({ block }: { block: Block }) {
    const timer = useDeck((state) => state.project.timers[block.timer ?? ""]);
    const keys = keyList(timer?.stopKey);
    return (
        <Section title="Timer">
            <TimerField block={block} />
            {timer && block.timer && <GroupField timer={block.timer} />}
            {timer && (
                <Field title="Stopp / weiter">
                    <span className="text-muted">
                        {keys.length > 0 ? keys.map(displayKey).join(", ") : "keine Taste (Reiter «Timer»)"}
                    </span>
                </Field>
            )}
        </Section>
    );
}

function TextSection({ block }: { block: Block }) {
    const style = block.style ?? {};
    const set = (fields: Partial<TextStyle>) =>
        updateBlock(block.id, (target) => {
            target.style = { ...target.style, ...fields };
        });
    const families: [string, string][] = [
        ["Geist Mono", "Geist Mono"],
        ["Geist", "Geist"],
        ["", "System"],
    ];
    if (style.font && !families.some(([name]) => name === style.font)) families.push([style.font, style.font]);
    return (
        <Section title="Text">
            <Field title="Schrift">
                <Select
                    value={style.font ?? ""}
                    options={families}
                    onPick={(font) => set({ font: font || undefined })}
                />
            </Field>
            <Field title="Schnitt">
                <Select
                    value={style.weight ?? "regular"}
                    options={Object.keys(fontWeights).map((name) => [name, weightTitles[name]])}
                    onPick={(weight) => set({ weight })}
                />
            </Field>
            <Field title="Grösse">
                <NumberInput
                    value={style.size}
                    unit="px"
                    placeholder="auto"
                    onCommit={(size) => set({ size: size === undefined ? undefined : Math.max(size, 1) })}
                />
            </Field>
            <Field title="Farbe">
                <ColorInput value={style.color} fallback="#ffffff" onCommit={(color) => set({ color })} />
            </Field>
            <Field title="Laufweite">
                <NumberInput
                    value={style.letterSpacing}
                    unit="%"
                    placeholder="0"
                    onCommit={(letterSpacing) => set({ letterSpacing })}
                />
            </Field>
            <Field title="Ausrichtung">
                <Select
                    value={style.align ?? "center"}
                    options={[
                        ["left", "Links"],
                        ["center", "Mitte"],
                        ["right", "Rechts"],
                    ]}
                    onPick={(align) => set({ align })}
                />
            </Field>
        </Section>
    );
}

function ScreenSection({ block }: { block: Block }) {
    const project = useDeck((state) => state.project);
    const options = sortedSlots(project).map((id): [string, string] => [id, slotTitle(project, id)]);
    return (
        <Section title="Bildschirm">
            <Field title="Quelle">
                <Select
                    value={block.source ?? ""}
                    options={[["", "Keine Quelle"], ...options]}
                    onPick={(id) => setFields(block.id, { source: id || undefined })}
                />
                <Button
                    title="Nächste Gerätenummer anlegen und hier verwenden"
                    aria-label="Neues Gerät"
                    onClick={() =>
                        updateBlock(block.id, (target, copy) => {
                            target.source = addSlot(copy);
                        })
                    }
                >
                    <Plus size={14} />
                </Button>
            </Field>
            <Field title="Darstellung">
                <Select
                    value={block.fill ?? "fill"}
                    options={[
                        ["fill", "Füllen"],
                        ["fit", "Einpassen"],
                    ]}
                    onPick={(fill) => setFields(block.id, { fill })}
                />
            </Field>
            <Field title="Eckenradius">
                <NumberInput
                    value={block.radius}
                    unit="px"
                    placeholder="0"
                    onCommit={(radius) =>
                        setFields(block.id, { radius: radius === undefined ? undefined : Math.max(radius, 0) })
                    }
                />
            </Field>
            <Field title="Dynamic Island">
                <input
                    type="checkbox"
                    checked={block.island ?? false}
                    onChange={(event) => setFields(block.id, { island: event.target.checked || undefined })}
                />
            </Field>
            <Field title="Hintergrund">
                <ColorInput
                    value={block.background}
                    fallback="#000000"
                    onCommit={(background) => setFields(block.id, { background })}
                />
            </Field>
            <Note>Das Live-Bild des iPhones gibt es nur in der Mac-App. Hier steht ein Platzhalter.</Note>
        </Section>
    );
}
