import type { ComponentProps } from "react";

const variants = {
    default: "bg-control enabled:hover:bg-control-hover",
    primary: "bg-accent font-semibold text-on-accent enabled:hover:opacity-85",
    danger: "bg-control text-danger enabled:hover:bg-control-hover",
    plain: "enabled:hover:bg-control",
};

type Variant = keyof typeof variants;

/** Also for links that look like buttons. */
export const buttonStyle = (variant: Variant = "default", isIcon = false) =>
    `inline-flex h-8 flex-none items-center justify-center gap-1.5 rounded-lg whitespace-nowrap transition
    disabled:opacity-40 [a]:hover:bg-control-hover ${isIcon ? "w-8" : "px-3"} ${variants[variant]}`;

interface ButtonProps extends ComponentProps<"button"> {
    variant?: Variant;
    /** Square, for a button with only an icon. */
    isIcon?: boolean;
}

export function Button({ variant, isIcon, className = "", ...props }: ButtonProps) {
    return <button type="button" className={`${buttonStyle(variant, isIcon)} ${className}`} {...props} />;
}
