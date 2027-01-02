"use client";

import { useEffect, useEffectEvent, useMemo, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { BlockContext, type BlockContextValue } from "@/blocks/block-context";
import { controlledTimers, referencesOf } from "@/blocks/registry";
import { ConfirmDialog } from "@/components/ui/confirm-dialog";
import { resolveKey, type PresentationAction, type ProjectAction } from "@/lib/keys";
import { pictureOf, type Slide } from "@/lib/project";
import { enterFullscreen, leaveFullscreen, openProjectorWindow } from "@/lib/projector-window";
import { undecodedImages } from "@/components/stage/undecoded-images";
import { prefetchBitmaps, slideBitmap } from "@/lib/slide-bitmaps";
import { SlideChange } from "@/lib/slide-change";
import { seconds, timelineOf } from "@/lib/slide-motion";
import { changeTo, finishChange, makeScene, startChange, type Scene, type Stage } from "@/lib/slide-scene";
import { TimerStore, formatTime } from "@/lib/timers";
import { setResults, useDeck } from "@/state/deck-store";
import { useKeyBindings } from "@/state/key-bindings-store";
import { useAdvance } from "./use-advance";
import { PresenterView } from "./presenter-view";
import { ProjectorView } from "./projector-view";

export interface PresentationStart {
    index: number;
    /** Rehearsing starts with the presenter view in front. */
    isRehearsal: boolean;
    secondWindow: Window | null;
    notice: string;
}

export const resetQuestion = {
    title: "Ergebnisse zurücksetzen?",
    text: "Die gestoppten Zeiten aller Timer werden gelöscht. Ergebnis-Bausteine zeigen danach wieder «?:??».",
    action: "Zurücksetzen",
};

function visibleSlide(slides: Slide[], from: number, step: number): number | null {
    for (let i = from; slides[i]; i += step) if (!slides[i].hidden) return i;
    return null;
}

/**
 * A running presentation: projector and presenter view on one screen (the projector covers the presenter view, B
 * hides it) or in two windows.
 */
export function Presentation({ start, onEnd }: { start: PresentationStart; onEnd: (index: number) => void }) {
    const { project, assets, results } = useDeck();
    const {
        slides,
        settings: { fadeMs },
    } = project;
    const bindings = useKeyBindings((state) => state.bindings);

    // A hidden start slide falls through to the next visible one.
    const [stored, setStage] = useState<Stage>(() => {
        const first = visibleSlide(slides, start.index, 1) ?? visibleSlide(slides, start.index, -1) ?? start.index;
        const scene = makeScene(0, first, slides[first]);
        return { scene: { ...scene, position: scene.timeline.start(seconds() + fadeMs / 1000) }, change: null };
    });
    /** Who goes back wants to stay there. */
    const [isReturning, setIsReturning] = useState(false);
    const [timers] = useState(() => new TimerStore(project.timers, results, setResults));
    const [startedAt] = useState(() => Date.now());
    const [digits, setDigits] = useState("");
    const [secondWindow, setSecondWindow] = useState(start.secondWindow);
    const [isSwapped, setIsSwapped] = useState(false);
    const [isBlack, setIsBlack] = useState(false);
    const [showsProjector, setShowsProjector] = useState(!start.isRehearsal);
    const [notice, setNotice] = useState(start.notice);
    const [asksReset, setAsksReset] = useState(false);

    const { index, position } = stored.scene;
    const slide = slides[index];
    // The slide can change while it is shown.
    const stage = useMemo<Stage>(
        () =>
            stored.scene.slide === slide
                ? stored
                : { ...stored, scene: { ...stored.scene, slide, timeline: timelineOf(slide) } },
        [stored, slide],
    );
    const { change } = stage;
    const { timeline } = stage.scene;
    const nextIndex = visibleSlide(slides, index + 1, 1);
    const previousIndex = visibleSlide(slides, index - 1, -1);

    const blockContext = useMemo<BlockContextValue>(
        () => ({
            timerText: (id) => formatTime(id ? timers.elapsed(id) : 0),
            result: (id) => (id ? (results[id] ?? null) : null),
            sourceTitle: (id) => (id && project.sources[id]?.label) || id || "Bildschirm",
            media: assets,
        }),
        [timers, results, project.sources, assets],
    );

    // MARK: Actions

    function end() {
        secondWindow?.close();
        leaveFullscreen();
        onEnd(index);
    }

    function show(target: number, plan: SlideChange) {
        setStage(changeTo(stage, target, slides[target], plan));
    }

    /** A direct jump, with a short fade. */
    function goTo(target: number | null) {
        setDigits("");
        setIsReturning(false);
        if (target !== null && slides[target]) show(target, new SlideChange(undefined, fadeMs));
    }

    /** One step on, or the next slide after the last one. */
    function goOn() {
        setIsReturning(false);
        if (change) return setStage(finishChange(stage, seconds()));
        const next = timeline.next(position, seconds());
        if (next) setStage({ ...stage, scene: { ...stage.scene, position: next } });
        else if (nextIndex !== null) show(nextIndex, new SlideChange(slides[nextIndex].transition, fadeMs));
    }

    /** One step back, or the slide before in its final state. */
    function goBack() {
        setDigits("");
        setIsReturning(true);
        if (change) return setStage(finishChange(stage, seconds()));
        const previous = timeline.previous(position);
        if (previous) setStage({ ...stage, scene: { ...stage.scene, position: previous } });
        // This slide leaves the way it came.
        else if (previousIndex !== null) show(previousIndex, new SlideChange(slide.transition, fadeMs, true));
    }

    function openSecondWindow() {
        const opened = openProjectorWindow();
        if (!opened) {
            setNotice(blockedNotice);
            return;
        }
        setNotice("");
        setIsBlack(false);
        setSecondWindow(opened);
        if (document.fullscreenElement) leaveFullscreen();
    }

    function perform(action: PresentationAction) {
        switch (action.type) {
            case "next":
                goOn();
                break;
            case "previous":
                goBack();
                break;
            case "digit":
                setDigits((typed) => (typed.length < 4 ? typed + action.digit : typed));
                break;
            // Hidden slides are allowed here because they were chosen explicitly.
            case "jump":
                goTo(digits ? Number(digits) - 1 : null);
                break;
            case "end":
                if (digits) setDigits("");
                else end();
                break;
            case "toggleProjector":
                if (secondWindow) setIsBlack(!isBlack);
                else {
                    if (!showsProjector && !document.fullscreenElement) enterFullscreen();
                    setShowsProjector(!showsProjector);
                }
                break;
            case "swapScreens":
                if (secondWindow) setIsSwapped(!isSwapped);
                break;
            case "startGroup":
                timers.start(action.id);
                break;
            case "toggleTimer":
                timers.toggle(action.id);
                break;
            case "resetGroup":
                timers.reset(action.id);
                break;
            case "resetResults":
                setAsksReset(true);
                break;
            case "switchSource":
                break;
        }
    }

    /** Whether a project key's action makes sense now; otherwise the key keeps its app-wide meaning. */
    function isApplicable({ type, id }: ProjectAction): boolean {
        switch (type) {
            case "startGroup":
                return timers.isIdle(id);
            case "resetGroup":
                return timers.isActive(id);
            case "toggleTimer": {
                // Resuming only works on the slide with the timer; elsewhere the key stays a digit for "32" + ↩.
                const phase = timers.phase(id);
                return (
                    phase === "running" ||
                    (phase === "stopped" && slide.blocks.some((block) => controlledTimers(block).includes(id)))
                );
            }
            // There is no live picture in the browser.
            case "switchSource":
                return false;
            case "resetResults":
                return true;
        }
    }

    // MARK: Events

    const keydown = useEffectEvent((event: KeyboardEvent) => {
        // An open question gets its own keys: Esc cancels it instead of ending the presentation.
        if (asksReset) return;
        const action = resolveKey(event, bindings, project, isApplicable);
        if (!action) return;
        event.preventDefault();
        event.stopPropagation();
        // A held key may flip through slides, but must not stop and resume a timer.
        if (event.repeat && action.type !== "next" && action.type !== "previous") return;
        perform(action);
    });

    /** Without keyboard lock (Safari, Firefox) Esc only leaves full screen, so that has to end the presentation. */
    const fullscreenChanged = useEffectEvent(() => {
        if (!document.fullscreenElement && !secondWindow && showsProjector) end();
    });

    useEffect(() => {
        const onKeydown = (event: KeyboardEvent) => keydown(event);
        const targets = [window, ...(secondWindow ? [secondWindow] : [])];
        targets.forEach((target) => target.addEventListener("keydown", onKeydown, true));
        return () => targets.forEach((target) => target.removeEventListener("keydown", onKeydown, true));
    }, [secondWindow]);

    useEffect(() => {
        const onChange = () => fullscreenChanged();
        document.addEventListener("fullscreenchange", onChange);
        return () => document.removeEventListener("fullscreenchange", onChange);
    }, []);

    const isMounted = useRef(false);
    useEffect(() => {
        if (!secondWindow) return;
        isMounted.current = true;
        const close = () => secondWindow.close();
        addEventListener("pagehide", close);
        // A closed window reports no reliable event, so it is checked.
        const check = setInterval(() => {
            if (!secondWindow.closed) return;
            setSecondWindow(null);
            setIsSwapped(false);
            setIsBlack(false);
            setShowsProjector(false);
        }, 300);
        return () => {
            isMounted.current = false;
            removeEventListener("pagehide", close);
            clearInterval(check);
            // React's Strict Mode mounts twice in development; only a real unmount may close the window.
            setTimeout(() => {
                if (!isMounted.current) close();
            });
        };
    }, [secondWindow]);

    useEffect(() => {
        if (!digits) return;
        const timeout = setTimeout(() => setDigits(""), 2000);
        return () => clearTimeout(timeout);
    }, [digits]);

    useEffect(() => {
        // Without permission (low battery) the screen may turn off, which must not stop the presentation.
        const lock = navigator.wakeLock?.request("screen").catch(() => null);
        return () => {
            lock?.then((sentinel) => sentinel?.release());
        };
    }, []);

    const isWaiting = change?.startedAt === null;
    useEffect(() => {
        if (!isWaiting) return;
        let isCurrent = true;
        const bytes = pictureOf(slide, assets);
        Promise.all([bytes && slideBitmap(bytes), undecodedImages(slide.blocks, assets)]).then(() => {
            if (isCurrent) setStage((stage) => startChange(stage, seconds()));
        });
        return () => {
            isCurrent = false;
        };
    }, [isWaiting, slide, assets]);

    useEffect(() => {
        if (typeof change?.startedAt !== "number") return;
        const left = change.startedAt + change.plan.duration - seconds();
        const timeout = setTimeout(
            () => setStage((stage) => (stage.change === change ? { ...stage, change: null } : stage)),
            left * 1000,
        );
        return () => clearTimeout(timeout);
    }, [change]);

    /** Counts as soon as everything on the slide has been shown. */
    const canAdvance = !change && !isReturning && position.step >= timeline.clicks && nextIndex !== null;
    const restsAt = position.startedAt === null ? 0 : position.startedAt + timeline.duration(position.step);
    const advancesIn = useAdvance(
        canAdvance ? slide.advanceAfterMs : undefined,
        restsAt,
        isBlack,
        `${stage.scene.id}/${position.step}`,
        goOn,
    );

    useEffect(() => {
        // Drawing a slide blocks the page for a moment, so it waits until the transition is over.
        if (change) return;
        const afterNext = nextIndex === null ? null : visibleSlide(slides, nextIndex + 1, 1);
        const upcoming = [nextIndex, afterNext, previousIndex].flatMap((i) => (i === null ? [] : [slides[i]]));
        const pictures = upcoming.map((slide) => pictureOf(slide, assets));
        const images = upcoming
            .flatMap(({ blocks }) => blocks.flatMap((block) => referencesOf(block, "media")))
            .map((path) => assets[path]);
        const timeout = setTimeout(() => prefetchBitmaps(pictures, images), 100);
        return () => clearTimeout(timeout);
    }, [slides, assets, nextIndex, previousIndex, change]);

    // MARK: Views

    const projector = (
        <ProjectorView
            key="projector"
            stage={stage}
            fadeMs={fadeMs}
            isBlack={isBlack}
            isWindow={secondWindow !== null}
            isHidden={!secondWindow && !showsProjector}
            onAction={perform}
        />
    );
    const hasNextStep = position.step < timeline.clicks;
    const nextSlide = hasNextStep ? slide : nextIndex === null ? undefined : slides[nextIndex];
    const nextScene = useMemo<Scene | null>(() => {
        if (!nextSlide) return null;
        const at = slides.indexOf(nextSlide);
        return makeScene(-1 - at, at, nextSlide, { step: hasNextStep ? position.step + 1 : 0, startedAt: null });
    }, [slides, nextSlide, hasNextStep, position.step]);
    const presenter = (
        <PresenterView
            key="presenter"
            stage={stage}
            position={`${index + 1} / ${slides.length}`}
            nextScene={nextScene}
            advancesIn={advancesIn}
            digits={digits}
            notice={notice}
            timers={timers}
            startedAt={startedAt}
            hasSecondWindow={secondWindow !== null}
            isBlack={isBlack}
            onAction={perform}
            onOpenSecondWindow={openSecondWindow}
        >
            {asksReset && (
                <ConfirmDialog
                    question={resetQuestion}
                    onAnswer={(confirmed) => {
                        setAsksReset(false);
                        if (confirmed) timers.resetResults();
                    }}
                />
            )}
        </PresenterView>
    );
    return (
        <BlockContext value={blockContext}>
            <div className="always-dark fixed inset-0 z-30 bg-black" data-testid="presentation">
                {secondWindow ? (isSwapped ? projector : presenter) : [presenter, projector]}
            </div>
            {secondWindow &&
                createPortal(
                    <div className="always-dark fixed inset-0 bg-black">{isSwapped ? presenter : projector}</div>,
                    secondWindow.document.body,
                )}
        </BlockContext>
    );
}

export const blockedNotice =
    "Der Browser hat das Beamer-Fenster blockiert. Erlaube Pop-ups für diese Seite und versuche es nochmals.";
