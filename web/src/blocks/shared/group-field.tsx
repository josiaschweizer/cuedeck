"use client";

import { Field, Select } from "@/components/ui/fields";
import { groupTitle } from "@/lib/project";
import { edit, useDeck } from "@/state/deck-store";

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
