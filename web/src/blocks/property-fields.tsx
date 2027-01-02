"use client";

import { Plus } from "lucide-react";
import type { ReactNode } from "react";
import { Button } from "@/components/ui/button";
import { ColorInput, Field, NumberInput, Section, Select, TextInput } from "@/components/ui/fields";
import {
    addSlot,
    addTimer,
    groupTitle,
    slotTitle,
    sortedSlots,
    sortedTimers,
    timerTitle,
    type Block,
    type Project,
} from "@/lib/project";
import { useDeck } from "@/state/deck-store";
import { updateBlock } from "@/state/editor-store";
import type { PropertyDescription } from "./definition";

type Values = Record<string, unknown>;

/** Changes the values of a block, or those of one of its groups. Undefined values disappear from the file. */
function change(block: Block, group: string | undefined, apply: (values: Values, project: Project) => void) {
    updateBlock(block.id, (target, project) => {
        if (group === undefined) return apply(target.properties, project);
        const nested = { ...(target.properties[group] as Values | undefined) };
        apply(nested, project);
        target.properties[group] = nested;
    });
}

interface PropertySectionsProps {
    title: string;
    block: Block;
    descriptions: PropertyDescription[];
    /** Only readable values. */
    values: Values;
    /** At the end of the first section. */
    children?: ReactNode;
}

/** Inspector sections built from the description of a type's properties. */
export function PropertySections({ title, block, descriptions, values, children }: PropertySectionsProps) {
    const isGroup = ({ kind }: PropertyDescription) => kind === "group";
    return (
        <>
            <Section title={title}>
                {descriptions
                    .filter((property) => !isGroup(property))
                    .map((property) => (
                        <PropertyField key={property.name} block={block} property={property} values={values} />
                    ))}
                {children}
            </Section>
            {descriptions.filter(isGroup).map(({ name, title: groupTitle, properties = [] }) => (
                <Section key={name} title={groupTitle ?? name}>
                    {properties.map((property) => (
                        <PropertyField
                            key={property.name}
                            block={block}
                            group={name}
                            property={property}
                            values={(values[name] ?? {}) as Values}
                        />
                    ))}
                </Section>
            ))}
        </>
    );
}

interface PropertyFieldProps {
    block: Block;
    group?: string;
    property: PropertyDescription;
    values: Values;
}

function PropertyField({ block, group, property, values }: PropertyFieldProps) {
    const { name, title, kind, standard, unit = "", minimum = -Infinity, choices = [] } = property;
    if (!title) return null;
    const set = (value: unknown) =>
        change(block, group, (target) => {
            target[name] = value;
        });
    const text = typeof values[name] === "string" ? values[name] : undefined;
    switch (kind) {
        case "text":
            return (
                <Field title={title}>
                    <TextInput
                        value={text ?? ""}
                        placeholder={String(standard ?? "")}
                        onCommit={(value) => set(value || undefined)}
                    />
                </Field>
            );
        case "number":
            return (
                <Field title={title}>
                    <NumberInput
                        value={typeof values[name] === "number" ? values[name] : undefined}
                        unit={unit}
                        placeholder={String(standard ?? "auto")}
                        onCommit={(value) => set(value === undefined ? undefined : Math.max(value, minimum))}
                    />
                </Field>
            );
        case "toggle":
            return (
                <Field title={title}>
                    <input
                        type="checkbox"
                        checked={values[name] === undefined ? standard === true : values[name] === true}
                        onChange={({ target }) =>
                            set(target.checked === (standard === true) ? undefined : target.checked)
                        }
                    />
                </Field>
            );
        case "color":
            return (
                <Field title={title}>
                    <ColorInput value={text} fallback={String(standard ?? "#ffffff")} onCommit={set} />
                </Field>
            );
        case "choice":
            return (
                <Field title={title}>
                    <Select value={text ?? String(standard ?? "")} options={choices} onPick={set} />
                </Field>
            );
        case "font": {
            const families: [string, string][] = [
                ["Geist Mono", "Geist Mono"],
                ["Geist", "Geist"],
                ["", "System"],
            ];
            if (text && !families.some(([family]) => family === text)) families.push([text, text]);
            return (
                <Field title={title}>
                    <Select value={text ?? ""} options={families} onPick={(family) => set(family || undefined)} />
                </Field>
            );
        }
        case "timer":
            return <TimerField {...{ block, group, property, values }} />;
        case "source":
            return <SourceField {...{ block, group, property, values }} />;
        default:
            return null;
    }
}

function TimerField({ block, group, property: { name, title = "" }, values }: PropertyFieldProps) {
    const project = useDeck((state) => state.project);
    const options = sortedTimers(project).map((id): [string, string] => [
        id,
        `${groupTitle(project, project.timers[id].group)} · ${timerTitle(project, id)}`,
    ]);
    const current = String(values[name] ?? "");
    return (
        <Field title={title}>
            <Select
                value={current}
                options={[["", "Kein Timer"], ...options]}
                onPick={(id) =>
                    change(block, group, (target) => {
                        target[name] = id || undefined;
                    })
                }
            />
            <Button
                title="Neuen Timer anlegen und hier verwenden"
                aria-label="Neuer Timer"
                onClick={() =>
                    change(block, group, (target, copy) => {
                        target[name] = addTimer(copy, copy.timers[current]?.group);
                    })
                }
            >
                <Plus size={14} />
            </Button>
        </Field>
    );
}

function SourceField({ block, group, property: { name, title = "" }, values }: PropertyFieldProps) {
    const project = useDeck((state) => state.project);
    const options = sortedSlots(project).map((id): [string, string] => [id, slotTitle(project, id)]);
    return (
        <Field title={title}>
            <Select
                value={String(values[name] ?? "")}
                options={[["", "Keine Quelle"], ...options]}
                onPick={(id) =>
                    change(block, group, (target) => {
                        target[name] = id || undefined;
                    })
                }
            />
            <Button
                title="Nächste Gerätenummer anlegen und hier verwenden"
                aria-label="Neues Gerät"
                onClick={() =>
                    change(block, group, (target, copy) => {
                        target[name] = addSlot(copy);
                    })
                }
            >
                <Plus size={14} />
            </Button>
        </Field>
    );
}
