"use client";

import { create } from "zustand";
import { Button } from "./button";
import { Dialog } from "./dialog";

export interface Question {
    title: string;
    text: string;
    /** Title of the confirming button. */
    action: string;
}

export function ConfirmDialog({ question, onAnswer }: { question: Question; onAnswer: (confirmed: boolean) => void }) {
    return (
        <Dialog title={question.title} className="max-w-md" onClose={() => onAnswer(false)}>
            <p>{question.text}</p>
            <div className="flex justify-end gap-2">
                <Button autoFocus onClick={() => onAnswer(false)}>
                    Abbrechen
                </Button>
                <Button variant="danger" onClick={() => onAnswer(true)}>
                    {question.action}
                </Button>
            </div>
        </Dialog>
    );
}

interface Pending {
    question: Question;
    resolve: (confirmed: boolean) => void;
}

const usePending = create<{ pending: Pending | null }>()(() => ({ pending: null }));

/** Asks in a modal dialog; resolves to true when confirmed. */
export const confirm = (question: Question) =>
    new Promise<boolean>((resolve) => usePending.setState({ pending: { question, resolve } }));

/** Shows the questions of `confirm`; mounted once in the layout. */
export function ConfirmHost() {
    const pending = usePending((state) => state.pending);
    if (!pending) return null;
    return (
        <ConfirmDialog
            question={pending.question}
            onAnswer={(confirmed) => {
                usePending.setState({ pending: null });
                pending.resolve(confirmed);
            }}
        />
    );
}
