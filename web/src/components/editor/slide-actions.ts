import { resetQuestion } from "@/components/presentation/presentation";
import { confirm } from "@/components/ui/confirm-dialog";
import { pickFiles } from "@/lib/browser";
import { importBlocks } from "@/lib/project";
import { attempt, clearResults, edit, importSlides, replaceSlide, report } from "@/state/deck-store";
import { goTo } from "@/state/editor-store";

export async function addSlideFiles(files: File[]) {
    if (files.length === 0) return;
    const first = await importSlides(files);
    if (first === null) throw new Error("Keine SVG- oder PNG-Dateien gefunden.");
    goTo(first);
    report("");
}

export const pickSlides = (folder: boolean) =>
    attempt(async () => addSlideFiles(await pickFiles({ accept: ".svg,.png", multiple: true, folder })));

export const pickReplacement = (index: number) =>
    attempt(async () => {
        const [file] = await pickFiles({ accept: ".svg,.png" });
        if (!file) return;
        await replaceSlide(index, file);
        goTo(index);
    });

export const pickBlocks = () =>
    attempt(async () => {
        const [file] = await pickFiles({ accept: ".json" });
        if (!file) return;
        const raw: unknown = JSON.parse(await file.text());
        const count = edit((project) => importBlocks(project, raw));
        report(`${count} Bausteine aus «${file.name}» übernommen.`);
    });

export async function askResetResults() {
    if (await confirm(resetQuestion)) clearResults();
}
