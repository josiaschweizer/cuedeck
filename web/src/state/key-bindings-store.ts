import { create } from "zustand";
import { persist } from "zustand/middleware";
import { readBindings, type GlobalAction, type KeyBindings } from "@/lib/keys";

/** App-wide keys, kept in this browser and exchanged with the Mac app as settings.json. */
export const useKeyBindings = create<{ bindings: KeyBindings }>()(
    persist(() => ({ bindings: readBindings(null) }), {
        name: "cuedeck.keyBindings",
        merge: (stored) => ({ bindings: readBindings((stored as { bindings?: unknown } | undefined)?.bindings) }),
    }),
);

const { getState: get, setState: set } = useKeyBindings;

export const setGlobalKeys = (action: GlobalAction, keys: string[]) =>
    set({ bindings: { ...get().bindings, [action]: keys } });
export const resetGlobalKeys = () => set({ bindings: readBindings(null) });
export const exportSettings = () => JSON.stringify({ version: 1, keyBindings: get().bindings }, null, 2);

export function importSettings(text: string) {
    const bindings = JSON.parse(text)?.keyBindings;
    if (!bindings) throw new Error("Die Datei enthält keine Tastenbelegung.");
    set({ bindings: readBindings(bindings) });
}
