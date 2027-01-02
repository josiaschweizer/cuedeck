import { create } from "zustand";
import { makeBlock } from "@/blocks/registry";
import { newID } from "@/lib/id";
import { slideHeight, slideWidth, type Block, type Project } from "@/lib/project";
import { withoutAnimations } from "@/lib/slide-timeline";
import { edit, useDeck } from "./deck-store";

export type InspectorTab = "block" | "timers" | "devices";

interface EditorState {
    index: number;
    /** Id of the selected block. */
    selection: string | null;
    tab: InspectorTab;
    showsInspector: boolean;
}

export const useEditor = create<EditorState>()(() => ({
    index: 0,
    selection: null,
    tab: "block",
    showsInspector: true,
}));
const { getState: get, setState: set } = useEditor;

/** The current slide's index, kept valid when undo removes slides. */
export function useSlideIndex(): number {
    const index = useEditor((state) => state.index);
    const count = useDeck((state) => state.project.slides.length);
    return Math.max(0, Math.min(index, count - 1));
}

export const useCurrentSlide = () => {
    const index = useSlideIndex();
    return useDeck((state) => state.project.slides[index]);
};

function currentIndex(): number {
    return Math.max(0, Math.min(get().index, useDeck.getState().project.slides.length - 1));
}

const selectedBlock = () =>
    useDeck.getState().project.slides[currentIndex()]?.blocks.find((block) => block.id === get().selection);

export const goTo = (index: number) =>
    set({ index: Math.max(0, Math.min(index, useDeck.getState().project.slides.length - 1)), selection: null });
export const step = (delta: number) => goTo(currentIndex() + delta);
export const select = (id: string | null) => set(id ? { selection: id, tab: "block" } : { selection: null });
export const showTab = (tab: InspectorTab) => set({ tab });
export const toggleInspector = () => set({ showsInspector: !get().showsInspector });

export function toggleHidden(index: number) {
    edit(({ slides }) => {
        slides[index].hidden = !slides[index].hidden;
    });
}

// MARK: - Blocks of the current slide

export function updateBlock(id: string, change: (block: Block, project: Project) => void) {
    const index = currentIndex();
    edit((project) => {
        const block = project.slides[index]?.blocks.find((candidate) => candidate.id === id);
        if (block) change(block, project);
    });
}

export function addBlock(preset: string, centerX?: number, centerY?: number) {
    const index = currentIndex();
    if (!useDeck.getState().project.slides[index]) return;
    select(
        edit((project) => {
            const block = makeBlock(project, preset, centerX, centerY);
            project.slides[index].blocks.push(block);
            return block.id;
        }),
    );
}

/** Moves the selected block by slide pixels. */
export function nudgeSelection(dx: number, dy: number) {
    const block = selectedBlock();
    if (!block) return;
    updateBlock(block.id, (target) => {
        target.x += (dx / slideWidth) * 100;
        target.y += (dy / slideHeight) * 100;
    });
}

/** Places the copy 20 slide pixels down and to the right, so it is visibly a second block. */
export function duplicateSelection() {
    const block = selectedBlock();
    if (!block) return;
    const index = currentIndex();
    const copy = {
        ...structuredClone(block),
        id: newID(),
        x: block.x + (20 / slideWidth) * 100,
        y: block.y + (20 / slideHeight) * 100,
    };
    edit(({ slides }) => {
        const { blocks, animations = [] } = slides[index];
        blocks.splice(blocks.findIndex((candidate) => candidate.id === block.id) + 1, 0, copy);
        const steps = animations.filter(({ element }) => element === block.id);
        if (steps.length > 0) {
            slides[index].animations = [
                ...animations,
                ...steps.map((step) => ({ ...structuredClone(step), id: newID(), element: copy.id })),
            ];
        }
    });
    select(copy.id);
}

export function deleteSelection() {
    const block = selectedBlock();
    if (!block) return;
    const index = currentIndex();
    edit(({ slides }) => {
        slides[index].blocks = slides[index].blocks.filter(({ id }) => id !== block.id);
        const animations = withoutAnimations(slides[index].animations, ({ element }) => element === block.id);
        if (animations) slides[index].animations = animations;
        else delete slides[index].animations;
    });
    select(null);
}
