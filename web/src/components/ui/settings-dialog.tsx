"use client";

import { useState } from "react";
import { download, errorMessage, pickFiles } from "@/lib/browser";
import { actionRef, globalActionNames, globalActions, projectActions } from "@/lib/keys";
import { useDeck } from "@/state/deck-store";
import {
    exportSettings,
    importSettings,
    resetGlobalKeys,
    setGlobalKeys,
    useKeyBindings,
} from "@/state/key-bindings-store";
import { Button } from "./button";
import { Dialog } from "./dialog";
import { KeyEditor, ProjectKeyField } from "./key-editor";

export function SettingsDialog({ onClose }: { onClose: () => void }) {
    const bindings = useKeyBindings((state) => state.bindings);
    const project = useDeck((state) => state.project);
    const [error, setError] = useState("");

    async function pickSettings() {
        const [file] = await pickFiles({ accept: ".json" });
        if (!file) return;
        try {
            importSettings(await file.text());
            setError("");
        } catch (reason) {
            setError(`Die Einstellungsdatei lässt sich nicht lesen: ${errorMessage(reason)}`);
        }
    }

    return (
        <Dialog title="Tasten" className="w-[min(640px,92vw)]" onClose={onClose}>
            <p className="text-muted">Gelten für alle Projekte in diesem Browser.</p>
            {globalActionNames.map((action) => (
                <div key={action} className="flex items-center justify-between gap-2.5">
                    <span>{globalActions[action].title}</span>
                    <KeyEditor
                        keys={bindings[action]}
                        self={actionRef(action)}
                        onEdit={(keys) => setGlobalKeys(action, keys)}
                    />
                </div>
            ))}
            <div className="flex flex-wrap gap-2">
                <Button onClick={resetGlobalKeys}>Standard wiederherstellen</Button>
                <Button onClick={pickSettings}>Importieren …</Button>
                <Button
                    onClick={() =>
                        download(new Blob([exportSettings()], { type: "application/json" }), "settings.json")
                    }
                >
                    Exportieren …
                </Button>
            </div>
            {error && <p className="text-danger">{error}</p>}
            <h2 className="text-base font-semibold">Tasten dieses Projekts</h2>
            <p className="text-muted">Werden in der Projektdatei gespeichert.</p>
            {/* Without a live picture there is no source to switch. */}
            {projectActions(project)
                .filter(({ type }) => type !== "switchSource")
                .map(({ type, id, title }) => (
                    <ProjectKeyField key={actionRef(type, id)} title={title} type={type} id={id} />
                ))}
            <Button variant="primary" className="self-end" onClick={onClose}>
                Fertig
            </Button>
        </Dialog>
    );
}
