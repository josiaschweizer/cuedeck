import type { ReactNode } from "react";
import { slideHeight, slideWidth } from "@/lib/project";
import { px } from "./css";

/** A drawing in slide pixels that starts at the top left corner of the block and may reach beyond it. */
export function Drawing({ children }: { children: ReactNode }) {
    return (
        <svg
            viewBox={`0 0 ${slideWidth} ${slideHeight}`}
            className="pointer-events-none absolute top-0 left-0 max-w-none overflow-visible"
            style={{ width: px(slideWidth), height: px(slideHeight) }}
        >
            {children}
        </svg>
    );
}
