import { isCompressed } from "./media";

// Minimal ZIP reader and writer, the counterpart of the Mac app's ZipArchive.swift.

const crcTable = Uint32Array.from({ length: 256 }, (_, i) => {
    let c = i;
    for (let bit = 0; bit < 8; bit++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    return c >>> 0;
});

type Bytes = Uint8Array<ArrayBuffer>;
export type Entries = Record<string, Bytes>;

interface Packed {
    /** 0 is Stored, 8 is Deflate. */
    method: number;
    crc: number;
    payload: Bytes;
}

/** Media as they lie in an archive, so saving copies them instead of compressing them again. Bytes never change. */
const packedMedia = new WeakMap<Bytes, Packed>();

function crc32(bytes: Uint8Array): number {
    let crc = 0xffffffff;
    for (const byte of bytes) crc = crcTable[(crc ^ byte) & 0xff] ^ (crc >>> 8);
    return (crc ^ 0xffffffff) >>> 0;
}

async function pipe(bytes: Uint8Array<ArrayBuffer>, transform: CompressionStream | DecompressionStream) {
    return new Uint8Array(await new Response(new Blob([bytes]).stream().pipeThrough(transform)).arrayBuffer());
}

/** Fails only if the archive itself is broken; entries that cannot be unpacked end up in `damaged` as they are. */
export async function readZip(bytes: Bytes): Promise<{ entries: Entries; damaged: Entries }> {
    const corrupt = (reason: string) => new Error(`Projektdatei ist beschädigt: ${reason}`);
    if (bytes.length < 22) throw corrupt("zu kurz");
    const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    // The archive comment after the end record is at most 64 KiB.
    let end = bytes.length - 22;
    const lowest = Math.max(0, end - 65_535);
    while (end >= lowest && view.getUint32(end, true) !== 0x06054b50) end--;
    if (end < lowest) throw corrupt("Verzeichnis fehlt");

    const entries: Entries = {};
    const damaged: Entries = {};
    let cursor = view.getUint32(end + 16, true);
    for (let left = view.getUint16(end + 10, true); left > 0; left--) {
        if (cursor + 46 > bytes.length || view.getUint32(cursor, true) !== 0x02014b50) throw corrupt("Eintrag");
        const flags = view.getUint16(cursor + 8, true);
        const method = view.getUint16(cursor + 10, true);
        const crc = view.getUint32(cursor + 16, true);
        const packedSize = view.getUint32(cursor + 20, true);
        const size = view.getUint32(cursor + 24, true);
        const nameLength = view.getUint16(cursor + 28, true);
        const local = view.getUint32(cursor + 42, true);
        const name = new TextDecoder().decode(bytes.subarray(cursor + 46, cursor + 46 + nameLength));
        cursor += 46 + nameLength + view.getUint16(cursor + 30, true) + view.getUint16(cursor + 32, true);

        if (name.endsWith("/") || name.startsWith("__MACOSX/")) continue;
        if (flags & 1) throw new Error("Projektdatei nicht unterstützt: verschlüsselt");
        if (local + 30 > bytes.length || view.getUint32(local, true) !== 0x04034b50) throw corrupt("Dateikopf");
        const start = local + 30 + view.getUint16(local + 26, true) + view.getUint16(local + 28, true);
        if (start + packedSize > bytes.length) throw corrupt("Daten");
        const packed = bytes.slice(start, start + packedSize);
        if (method === 0) entries[name] = packed;
        else if (method === 8) {
            const raw = await pipe(packed, new DecompressionStream("deflate-raw")).catch(() => null);
            if (raw?.length !== size || crc32(raw) !== crc) {
                damaged[name] = packed;
                continue;
            }
            entries[name] = raw;
        } else throw new Error(`Projektdatei nicht unterstützt: Methode ${method}`);
        if (!name.endsWith(".json")) packedMedia.set(entries[name], { method, crc, payload: packed });
    }
    return { entries, damaged };
}

async function pack(raw: Bytes, name: string): Promise<Packed> {
    const known = packedMedia.get(raw);
    if (known) return known;
    const deflated = isCompressed(name) ? raw : await pipe(raw, new CompressionStream("deflate-raw"));
    const isSmaller = deflated.length < raw.length;
    const packed = { method: isSmaller ? 8 : 0, crc: crc32(raw), payload: isSmaller ? deflated : raw };
    if (!name.endsWith(".json")) packedMedia.set(raw, packed);
    return packed;
}

export async function writeZip(entries: Entries): Promise<Uint8Array<ArrayBuffer>> {
    const parts: Uint8Array<ArrayBuffer>[] = [];
    const central: Uint8Array<ArrayBuffer>[] = [];
    let offset = 0;
    const names = Object.keys(entries).sort();
    for (const name of names) {
        const raw = entries[name];
        const { method, crc, payload } = await pack(raw, name);
        const nameBytes = new TextEncoder().encode(name);

        // Fields shared by the local and the central header: version, UTF-8 flag, method, time, date 1980-01-01, …
        const shared = new DataView(new ArrayBuffer(26));
        shared.setUint16(0, 20, true);
        shared.setUint16(2, 0x0800, true);
        shared.setUint16(4, method, true);
        shared.setUint16(8, 0x0021, true);
        shared.setUint32(10, crc, true);
        shared.setUint32(14, payload.length, true);
        shared.setUint32(18, raw.length, true);
        shared.setUint16(22, nameBytes.length, true);
        const sharedBytes = new Uint8Array(shared.buffer);

        parts.push(Uint8Array.of(0x50, 0x4b, 3, 4), sharedBytes, nameBytes, payload);

        const tail = new DataView(new ArrayBuffer(14));
        tail.setUint32(6, 0o100644 * 0x10000, true);
        tail.setUint32(10, offset, true);
        central.push(Uint8Array.of(0x50, 0x4b, 1, 2, 0x1e, 3), sharedBytes, new Uint8Array(tail.buffer), nameBytes);
        offset += 30 + nameBytes.length + payload.length;
    }
    const centralSize = central.reduce((sum, part) => sum + part.length, 0);
    const end = new DataView(new ArrayBuffer(22));
    end.setUint32(0, 0x06054b50, true);
    end.setUint16(8, names.length, true);
    end.setUint16(10, names.length, true);
    end.setUint32(12, centralSize, true);
    end.setUint32(16, offset, true);
    return new Uint8Array(await new Blob([...parts, ...central, end.buffer]).arrayBuffer());
}
