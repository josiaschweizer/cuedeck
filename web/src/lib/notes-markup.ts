interface MarkerChange {
    /** The part to replace. */
    from: number;
    to: number;
    text: string;
    selection: [number, number];
}

/** Puts `marker` (`**` or `*`) around the selection, or removes it if it is already there. */
export function toggleMarker(notes: string, start: number, end: number, marker: string): MarkerChange {
    // Markdown does not allow spaces right inside the markers.
    while (start < end && /\s/.test(notes[start])) start++;
    while (end > start && /\s/.test(notes[end - 1])) end--;
    const text = notes.slice(start, end);
    const size = marker.length;
    const starsBefore = /\**$/.exec(notes.slice(0, start))?.[0].length ?? 0;
    const starsAfter = /^\**/.exec(notes.slice(end))?.[0].length ?? 0;
    const stars = Math.min(starsBefore, starsAfter);
    // One star is italic, two are bold, three are both.
    if (size === 2 ? stars >= 2 : stars % 2 === 1) {
        return { from: start - size, to: end + size, text, selection: [start - size, end - size] };
    }
    return { from: start, to: end, text: marker + text + marker, selection: [start + size, end + size] };
}

/** Where `shown`, the beginning of the formatted text, ends in the notes with their Markdown characters. */
export function sourceOffset(notes: string, shown: string): number {
    let offset = 0;
    for (const character of shown) {
        const found = notes.indexOf(character, offset);
        if (found < 0) break;
        offset = found + character.length;
    }
    return offset;
}
