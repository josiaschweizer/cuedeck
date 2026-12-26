/** Lets Esc reach the page first (Chromium), so it can discard a typed number before it ends the presentation. */
export function enterFullscreen(target: Document = document) {
    target.documentElement
        .requestFullscreen?.({ navigationUI: "hide" })
        .then(() => {
            if (target === document) return navigator.keyboard?.lock?.(["Escape"]);
        })
        .catch(() => {});
}

export function leaveFullscreen() {
    navigator.keyboard?.unlock?.();
    if (document.fullscreenElement) document.exitFullscreen().catch(() => {});
}

/**
 * Opens an empty window for the second screen and, where the browser allows it, moves it there. Has to be called
 * from a click or key press; returns null when the browser blocks it.
 */
export function openProjectorWindow(): Window | null {
    // Asked before opening the window, because opening uses up the click that permits the question.
    const details = screen.isExtended ? window.getScreenDetails?.() : undefined;
    const second = window.open("", "", "popup,width=960,height=540");
    if (second) {
        second.document.title = "Cuedeck – Beamer";
        // The class carries the font variables of next/font.
        second.document.documentElement.className = document.documentElement.className;
        for (const style of document.querySelectorAll("style, link[rel=stylesheet]")) {
            const copy = second.document.importNode(style, true);
            // The new window has no address of its own to resolve relative links.
            if (style instanceof HTMLLinkElement) copy.setAttribute("href", style.href);
            second.document.head.append(copy);
        }
    }
    details
        ?.then(({ screens, currentScreen }) => {
            const other = screens.find((candidate) => candidate !== currentScreen);
            if (!other || !second || second.closed) return;
            second.moveTo(other.availLeft, other.availTop);
            second.resizeTo(other.availWidth, other.availHeight);
        })
        .catch(() => {});
    return second;
}
