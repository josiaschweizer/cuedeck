import { create } from "zustand";
import { persist } from "zustand/middleware";

export const defaultNotesHeight = 160;
export const minNotesHeight = 80;
/** Room that always stays for the slide and the block palette. */
export const minSlideHeight = 220;

/** Sizes the user has set in the editor, kept in this browser. */
export const useLayout = create(
    persist(() => ({ notesHeight: defaultNotesHeight }), {
        name: "cuedeck.layout",
    }),
);

export const setNotesHeight = (notesHeight: number) => useLayout.setState({ notesHeight: Math.round(notesHeight) });
