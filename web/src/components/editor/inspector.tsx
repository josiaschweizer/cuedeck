"use client";

import { GroupField } from "@/blocks/shared/group-field";
import { X } from "lucide-react";
import type { ReactNode } from "react";
import { Button } from "@/components/ui/button";
import { Note, Section, TextInput } from "@/components/ui/fields";
import { ProjectKeyField } from "@/components/ui/key-editor";
import { addGroup, addSlot, addTimer, slotTitle, sortedSlots, sortedTimers, type Project } from "@/lib/project";
import { formatTime } from "@/lib/timers";
import { edit, useDeck } from "@/state/deck-store";
import { showTab, useEditor, type InspectorTab } from "@/state/editor-store";
import { BlockTab } from "./block-tab";

const tabs: [InspectorTab, string][] = [
    ["block", "Baustein"],
    ["timers", "Timer"],
    ["devices", "Geräte"],
];

export function Inspector() {
    const tab = useEditor((state) => state.tab);
    return (
        <aside aria-label="Inspektor" className="flex w-75 flex-none flex-col border-l border-line bg-panel">
            <div className="flex gap-1 border-b border-line p-2">
                {tabs.map(([id, title]) => (
                    <button
                        key={id}
                        type="button"
                        aria-pressed={id === tab}
                        onClick={() => showTab(id)}
                        className="h-8 flex-1 rounded-lg transition-colors hover:bg-control aria-pressed:bg-control aria-pressed:font-semibold"
                    >
                        {title}
                    </button>
                ))}
            </div>
            <div className="flex flex-1 flex-col gap-5 overflow-y-auto p-3">
                {tab === "block" && <BlockTab />}
                {tab === "timers" && <TimersTab />}
                {tab === "devices" && <DevicesTab />}
            </div>
        </aside>
    );
}

interface NamedCardProps {
    name: string;
    placeholder: string;
    removeTitle: string;
    isRemovable?: boolean;
    onRename: (name: string) => void;
    onRemove: (project: Project) => void;
    children: ReactNode;
}

function NamedCard({
    name,
    placeholder,
    removeTitle,
    isRemovable = true,
    onRename,
    onRemove,
    children,
}: NamedCardProps) {
    return (
        <div className="flex flex-col gap-2 rounded-lg border border-line p-2.5">
            <div className="flex gap-2">
                <TextInput label="Name" value={name} placeholder={placeholder} onCommit={onRename} />
                <Button
                    variant="danger"
                    isIcon
                    title={removeTitle}
                    aria-label={removeTitle}
                    disabled={!isRemovable}
                    onClick={() => edit(onRemove)}
                >
                    <X size={14} />
                </Button>
            </div>
            {children}
        </div>
    );
}

function TimersTab() {
    const project = useDeck((state) => state.project);
    const results = useDeck((state) => state.results);
    return (
        <>
            <Section title="Gruppen">
                {Object.keys(project.timerGroups)
                    .sort()
                    .map((id) => {
                        const isUsed = Object.values(project.timers).some(({ group }) => group === id);
                        return (
                            <NamedCard
                                key={id}
                                name={project.timerGroups[id].label ?? ""}
                                placeholder={id}
                                isRemovable={!isUsed}
                                removeTitle={isUsed ? "Die Gruppe enthält noch Timer." : "Gruppe löschen"}
                                onRename={(label) =>
                                    edit((copy) => {
                                        copy.timerGroups[id].label = label || undefined;
                                    })
                                }
                                onRemove={(copy) => {
                                    delete copy.timerGroups[id];
                                }}
                            >
                                <ProjectKeyField title="Start" type="startGroup" id={id} />
                                <ProjectKeyField title="Zurücksetzen" type="resetGroup" id={id} />
                            </NamedCard>
                        );
                    })}
                <Button
                    onClick={() =>
                        edit((copy) => {
                            addGroup(copy);
                        })
                    }
                >
                    Gruppe hinzufügen
                </Button>
                <Note>Die Start-Taste startet alle Timer der Gruppe, sobald alle auf 0:00 stehen.</Note>
            </Section>
            <Section title="Timer">
                {sortedTimers(project).map((id) => {
                    const result = results[id] ?? null;
                    return (
                        <NamedCard
                            key={id}
                            name={project.timers[id].label}
                            placeholder={id}
                            removeTitle="Timer löschen"
                            onRename={(label) =>
                                edit((copy) => {
                                    copy.timers[id].label = label;
                                })
                            }
                            onRemove={(copy) => {
                                delete copy.timers[id];
                            }}
                        >
                            <GroupField timer={id} />
                            <ProjectKeyField title="Stopp / weiter" type="toggleTimer" id={id} />
                            <Note>{result === null ? "Kein Ergebnis" : `Ergebnis ${formatTime(result)}`}</Note>
                        </NamedCard>
                    );
                })}
                <Button
                    onClick={() =>
                        edit((copy) => {
                            addTimer(copy);
                        })
                    }
                >
                    Timer hinzufügen
                </Button>
                <Note>
                    Die Stopp-Taste stoppt den laufenden Timer; nochmals gedrückt läuft er auf seiner Folie weiter.
                </Note>
            </Section>
            <Section title="Ergebnisse">
                <ProjectKeyField title="Zurücksetzen" type="resetResults" />
            </Section>
        </>
    );
}

function DevicesTab() {
    const project = useDeck((state) => state.project);
    const slots = sortedSlots(project);
    const last = slots.at(-1);
    return (
        <Section title="Geräte">
            {slots.map((id) => (
                <p key={id} className="flex justify-between">
                    {slotTitle(project, id)}
                    <span className="text-muted">{project.sources[id].label}</span>
                </p>
            ))}
            <div className="flex flex-wrap gap-2">
                <Button
                    onClick={() =>
                        edit((copy) => {
                            addSlot(copy);
                        })
                    }
                >
                    Gerät hinzufügen
                </Button>
                {last && (
                    <Button
                        variant="danger"
                        onClick={() =>
                            edit((copy) => {
                                delete copy.sources[last];
                            })
                        }
                    >
                        Letztes entfernen
                    </Button>
                )}
            </div>
            <Note>Bildschirm-Bausteine zeigen «Gerät 1», «Gerät 2», … Das Live-Bild gibt es nur in der Mac-App.</Note>
        </Section>
    );
}
