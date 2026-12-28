"use client";

import { useState, type ReactNode } from "react";

export const inputStyle = "h-8 rounded-lg bg-control px-2.5 transition-colors hover:bg-control-hover";

export function Field({ title, children }: { title: string; children: ReactNode }) {
    return (
        <label className="flex items-center justify-between gap-2.5">
            <span>{title}</span>
            <span className="flex items-center gap-1">{children}</span>
        </label>
    );
}

export function Section({ title, children }: { title: string; children: ReactNode }) {
    return (
        <section className="flex flex-col gap-2">
            <h3 className="font-semibold">{title}</h3>
            {children}
        </section>
    );
}

export const Note = ({ children }: { children: ReactNode }) => <p className="text-xs text-muted">{children}</p>;

/** What is typed stays local until ↩ or leaving the field, so one entry is one undo step. */
function useDraft(value: string, onCommit: (text: string) => void) {
    const [draft, setDraft] = useState<string | null>(null);
    return {
        value: draft ?? value,
        onChange: (event: { target: { value: string } }) => setDraft(event.target.value),
        onBlur: () => {
            if (draft !== null && draft !== value) onCommit(draft);
            setDraft(null);
        },
        onKeyDown: (event: { key: string; currentTarget: HTMLElement }) => {
            if (event.key === "Enter") event.currentTarget.blur();
        },
    };
}

interface TextInputProps {
    value: string;
    placeholder?: string;
    label?: string;
    onCommit: (text: string) => void;
}

export function TextInput({ value, placeholder, label, onCommit }: TextInputProps) {
    return (
        <input
            type="text"
            placeholder={placeholder}
            aria-label={label}
            className={`w-full min-w-0 ${inputStyle}`}
            {...useDraft(value, onCommit)}
        />
    );
}

interface NumberInputProps {
    value: number | undefined;
    unit: string;
    placeholder?: string;
    /** An empty field commits undefined. */
    onCommit: (value: number | undefined) => void;
}

export function NumberInput({ value, unit, placeholder, onCommit }: NumberInputProps) {
    const shown = value === undefined ? "" : String(Math.round(value * 10) / 10);
    const draft = useDraft(shown, (text) => onCommit(text === "" ? undefined : Number(text)));
    return (
        <>
            <input
                type="number"
                step="any"
                placeholder={placeholder}
                className={`w-19 text-right ${inputStyle}`}
                {...draft}
            />
            <span className="text-muted">{unit}</span>
        </>
    );
}

interface SelectProps {
    value: string;
    options: [value: string, title: string][];
    onPick: (value: string) => void;
}

export function Select({ value, options, onPick }: SelectProps) {
    const isMissing = !options.some(([key]) => key === value);
    return (
        <select value={value} className={`max-w-38 ${inputStyle}`} onChange={(event) => onPick(event.target.value)}>
            {options.map(([key, title]) => (
                <option key={key} value={key}>
                    {title}
                </option>
            ))}
            {isMissing && <option value={value}>{value ? `«${value}» fehlt` : "Keine Auswahl"}</option>}
        </select>
    );
}

interface ColorInputProps {
    value: string | undefined;
    fallback: string;
    onCommit: (hex: string) => void;
}

/** Commits when the picker loses focus, not for every color passed while dragging in it. */
export function ColorInput({ value, fallback, onCommit }: ColorInputProps) {
    const hex = /^#[0-9a-f]{6}/i.test(value ?? "") ? (value ?? "").slice(0, 7).toLowerCase() : fallback;
    return (
        <input
            type="color"
            className="h-8 w-12 cursor-pointer rounded-lg bg-control"
            {...useDraft(hex, (text) => onCommit(text.toUpperCase()))}
        />
    );
}
