"use client";

import type { ReactNode } from "react";
import { SceneStage } from "@/components/stage/scene-stage";
import { NotesText } from "./notes-text";
import { Button } from "@/components/ui/button";
import { displayKey, type GlobalAction, type PresentationAction } from "@/lib/keys";
import type { Scene, Stage } from "@/lib/slide-scene";
import { formatTime, type Phase, type TimerStore } from "@/lib/timers";
import { useTicking } from "@/lib/use-ticking";
import { useDeck } from "@/state/deck-store";
import { useKeyBindings } from "@/state/key-bindings-store";

interface PresenterViewProps {
    stage: Stage;
    /** What the next press brings: the same slide one step further, or the next slide. */
    nextScene: Scene | null;
    /** Seconds until the presentation goes on by itself, or null. */
    advancesIn: () => number | null;
    /** "12 / 33" */
    position: string;
    digits: string;
    notice: string;
    timers: TimerStore;
    startedAt: number;
    hasSecondWindow: boolean;
    isBlack: boolean;
    onAction: (action: PresentationAction) => void;
    onOpenSecondWindow: () => void;
    /** An open question, shown in the window of the presenter view. */
    children: ReactNode;
}

const Heading = ({ children }: { children: ReactNode }) => (
    <h2 className="mb-1.5 font-semibold text-muted">{children}</h2>
);

export function PresenterView(props: PresenterViewProps) {
    const { stage, nextScene, timers, advancesIn, hasSecondWindow, isBlack, onAction } = props;
    const { slide, timeline, position } = stage.scene;
    const advance = useTicking(() => {
        const left = advancesIn();
        return left === null ? "" : `Weiter automatisch in ${Math.ceil(left)} s`;
    });
    const bindings = useKeyBindings((state) => state.bindings);
    const definitions = useDeck((state) => state.project.timers);
    const timerIDs = Object.keys(definitions).sort();
    /** " (B)" with the action's first key. */
    const hint = (action: GlobalAction) => (bindings[action][0] ? ` (${displayKey(bindings[action][0])})` : "");
    const toggleTitle = hasSecondWindow ? (isBlack ? "Beamer wieder zeigen" : "Beamer schwarz") : "Folie gross zeigen";

    return (
        <div
            className="absolute inset-0 flex flex-col gap-3 bg-background p-5 text-text select-none"
            data-testid="presenter"
        >
            <div className="flex min-h-0 flex-1 gap-5">
                <section className="flex min-w-0 flex-1 flex-col">
                    <div className="flex justify-between">
                        <Heading>Aktuelle Folie</Heading>
                        {advance && (
                            <p className="text-muted tabular-nums" data-testid="advance">
                                {advance}
                            </p>
                        )}
                        {timeline.clicks > 0 && (
                            <p className="text-muted tabular-nums" data-testid="step">
                                Schritt {position.step} von {timeline.clicks}
                            </p>
                        )}
                    </div>
                    <div className="stage-fit min-h-0 flex-1">
                        <div>
                            <SceneStage {...stage} />
                        </div>
                    </div>
                </section>
                <section className="w-[clamp(200px,26vw,340px)] flex-none overflow-y-auto">
                    <Heading>{nextScene?.slide.id === slide.id ? "Nächster Schritt" : "Nächste Folie"}</Heading>
                    <div className="relative">
                        <SceneStage scene={nextScene} maxWidth={680} />
                        {!nextScene && (
                            <p className="absolute inset-0 grid place-items-center text-muted">Ende der Präsentation</p>
                        )}
                    </div>
                    <p className="mt-3 text-4xl font-semibold tabular-nums" data-testid="position">
                        {props.position}
                    </p>
                    <p className="min-h-7 text-lg text-accent" data-testid="digits">
                        {props.digits && `Gehe zu Folie ${props.digits} ↩`}
                    </p>
                    <dl className="grid grid-cols-[auto_1fr] gap-x-3 gap-y-1 text-lg tabular-nums">
                        {timerIDs.map((id) => (
                            <TimerRow key={id} id={id} label={definitions[id].label || id} timers={timers} />
                        ))}
                        <Clock startedAt={props.startedAt} />
                    </dl>
                </section>
            </div>
            <section>
                <Heading>Notizen</Heading>
                {/* A new element per slide, so long notes start at the top. */}
                <div
                    key={slide.id}
                    data-testid="notes"
                    className={`h-[24vh] overflow-y-auto rounded-lg bg-white/7 p-3 text-xl leading-normal whitespace-pre-wrap
                        ${slide.notes ? "" : "text-muted"}`}
                >
                    {slide.notes ? <NotesText text={slide.notes} /> : "Keine Notizen zu dieser Folie."}
                </div>
            </section>
            {props.notice && <p className="text-danger">{props.notice}</p>}
            <div className="flex flex-wrap items-center gap-2">
                {hasSecondWindow ? (
                    <Button onClick={() => onAction({ type: "swapScreens" })}>
                        Bildschirme tauschen{hint("swapScreens")}
                    </Button>
                ) : (
                    <Button onClick={props.onOpenSecondWindow}>Beamer-Fenster öffnen</Button>
                )}
                <Button onClick={() => onAction({ type: "toggleProjector" })}>
                    {toggleTitle}
                    {hint("toggleProjector")}
                </Button>
                {timerIDs.length > 0 && (
                    <Button onClick={() => onAction({ type: "resetResults", id: "" })}>
                        Ergebnisse zurücksetzen …
                    </Button>
                )}
                <span className="ml-auto text-muted">← → blättern · Nummer + ↩ springen</span>
                <Button onClick={() => onAction({ type: "end" })}>Beenden{hint("end")}</Button>
            </div>
            {props.children}
        </div>
    );
}

const phaseStyles: Record<Phase, string> = { idle: "text-muted", running: "text-[#6fe08a]", stopped: "font-bold" };

function TimerRow({ id, label, timers }: { id: string; label: string; timers: TimerStore }) {
    const last = useDeck((state) => state.results[id] ?? null);
    const phase = useTicking(() => timers.phase(id)) as Phase;
    const time = useTicking(() => formatTime(timers.elapsed(id)));
    return (
        <>
            <dt className="text-muted">{label}</dt>
            <dd className={`text-right ${phaseStyles[phase]}`} data-testid="timer" data-phase={phase}>
                {time}
                {phase === "idle" && last !== null && ` (zuletzt ${formatTime(last)})`}
            </dd>
        </>
    );
}

function elapsedText(startedAt: number): string {
    const total = Math.floor((Date.now() - startedAt) / 1000);
    const pad = (value: number) => String(value).padStart(2, "0");
    const hours = Math.floor(total / 3600);
    const rest = `${pad(Math.floor(total / 60) % 60)}:${pad(total % 60)}`;
    return hours > 0 ? `${hours}:${rest}` : rest;
}

function Clock({ startedAt }: { startedAt: number }) {
    const time = useTicking(() => new Date().toLocaleTimeString("de-CH"));
    const elapsed = useTicking(() => elapsedText(startedAt));
    return (
        <>
            <dt className="mt-2.5 text-muted">Uhrzeit</dt>
            <dd className="mt-2.5 text-right">{time}</dd>
            <dt className="text-muted">Verstrichen</dt>
            <dd className="text-right">{elapsed}</dd>
        </>
    );
}
