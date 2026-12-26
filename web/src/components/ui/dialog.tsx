"use client";

import { useEffect, useRef, type ReactNode } from "react";

interface DialogProps {
    title: string;
    className?: string;
    onClose: () => void;
    children: ReactNode;
}

/** Modal dialog, open as long as it is mounted. Esc calls `onClose`. */
export function Dialog({ title, className = "", onClose, children }: DialogProps) {
    const ref = useRef<HTMLDialogElement>(null);
    useEffect(() => {
        const dialog = ref.current;
        dialog?.showModal();
        return () => dialog?.close();
    }, []);
    return (
        <dialog
            ref={ref}
            aria-label={title}
            onCancel={(event) => {
                event.preventDefault();
                onClose();
            }}
            className={`m-auto max-h-[86vh] overflow-y-auto rounded-xl border border-line bg-panel p-5 text-text
                backdrop:bg-black/50 ${className}`}
        >
            <div className="flex flex-col gap-4">
                <h2 className="text-base font-semibold">{title}</h2>
                {children}
            </div>
        </dialog>
    );
}
