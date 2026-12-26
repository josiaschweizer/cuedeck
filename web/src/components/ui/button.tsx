import type { ComponentProps } from "react";

const variants = {
    default: "bg-control",
    primary: "bg-accent text-on-accent font-semibold",
    danger: "bg-control text-danger",
    plain: "",
};

interface ButtonProps extends ComponentProps<"button"> {
    variant?: keyof typeof variants;
}

export function Button({ variant = "default", className = "", ...props }: ButtonProps) {
    return (
        <button
            type="button"
            className={`inline-flex items-center justify-center gap-1.5 rounded-md border border-transparent px-2.5 py-1
                whitespace-nowrap enabled:hover:border-muted disabled:opacity-40 ${variants[variant]} ${className}`}
            {...props}
        />
    );
}
