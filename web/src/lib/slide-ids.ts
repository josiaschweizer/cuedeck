// Slide ids are file names (slides/<id>.json), so they may only contain letters, digits, "-" and "_".

const isSafe = (id: string) => /^[A-Za-z0-9_-]{1,64}$/.test(id);

/**
 * Replaces unsafe and repeated ids. The same ids always give the same result. File systems may ignore case, so "A" and
 * "a" count as repeated. Same rules as `SlideID.safe` in the Mac app.
 */
export function safeSlideIDs(ids: string[]): string[] {
    // Ids that are fine keep their name, even if an unsafe one before them would become the same.
    const used = new Set(ids.filter(isSafe).map((id) => id.toLowerCase()));
    const seen = new Set<string>();
    return ids.map((id) => {
        const key = id.toLowerCase();
        if (isSafe(id) && !seen.has(key)) {
            seen.add(key);
            return id;
        }
        const base = [...id].slice(0, 56).join("").replace(/[^A-Za-z0-9_-]/gu, "-") || "slide";
        let candidate = base;
        for (let suffix = 2; used.has(candidate.toLowerCase()); suffix++) candidate = `${base}-${suffix}`;
        used.add(candidate.toLowerCase());
        return candidate;
    });
}
