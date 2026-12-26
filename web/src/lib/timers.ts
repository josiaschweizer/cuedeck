import type { Results, Timer } from "./project";

export type Phase = "idle" | "running" | "stopped";

/** m:ss without an upper limit, e.g. 0:07, 75:03. */
export function formatTime(seconds: number): string {
    const total = Math.floor(Math.max(seconds, 0));
    return `${Math.floor(total / 60)}:${String(total % 60).padStart(2, "0")}`;
}

/** State of all timers during a presentation, with the same rules as the Mac app's TimerStore. */
export class TimerStore {
    private readonly startedAt = new Map<string, number>();
    private readonly stoppedAt = new Map<string, number>();

    constructor(
        public timers: Record<string, Timer>,
        public results: Results,
        private readonly onResultsChanged: (results: Results) => void,
        private readonly now = () => performance.now() / 1000,
    ) {}

    phase(id: string): Phase {
        if (this.startedAt.has(id)) return "running";
        return this.stoppedAt.has(id) ? "stopped" : "idle";
    }

    elapsed(id: string): number {
        const startedAt = this.startedAt.get(id);
        if (startedAt !== undefined) return Math.max(this.now() - startedAt, 0);
        return this.stoppedAt.get(id) ?? 0;
    }

    isIdle(group: string): boolean {
        const ids = this.members(group);
        return ids.length > 0 && ids.every((id) => this.phase(id) === "idle");
    }

    isActive(group: string): boolean {
        return this.members(group).some((id) => this.phase(id) !== "idle");
    }

    /** Only timers at 0:00 start, so a stray key press after the race cannot wipe the displayed times. */
    start(group: string) {
        const now = this.now();
        for (const id of this.members(group)) if (this.phase(id) === "idle") this.startedAt.set(id, now);
    }

    /** Stops a running timer; resumes a stopped one, which has no result until it is stopped again. */
    toggle(id: string) {
        const phase = this.phase(id);
        if (phase === "idle") return;
        const seconds = this.elapsed(id);
        if (phase === "running") {
            this.startedAt.delete(id);
            this.stoppedAt.set(id, seconds);
        } else {
            this.stoppedAt.delete(id);
            this.startedAt.set(id, this.now() - seconds);
        }
        this.setResults({ ...this.results, [id]: phase === "running" ? seconds : null });
    }

    /** Back to 0:00; saved results stay. */
    reset(group: string) {
        for (const id of this.members(group)) {
            this.startedAt.delete(id);
            this.stoppedAt.delete(id);
        }
    }

    resetResults() {
        this.setResults(Object.fromEntries(Object.keys(this.timers).map((id) => [id, null])));
    }

    private members(group: string): string[] {
        return Object.keys(this.timers).filter((id) => this.timers[id].group === group);
    }

    private setResults(results: Results) {
        this.results = results;
        this.onResultsChanged(results);
    }
}
