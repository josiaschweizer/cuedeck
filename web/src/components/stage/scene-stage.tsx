"use client";

import { memo, use, useEffect, useLayoutEffect, useRef, useState } from "react";
import { BlockContext } from "@/blocks/block-context";
import { blendBlocks, definitionOf, propertiesOf } from "@/blocks/registry";
import { frameStyle } from "@/blocks/shared/css";
import { backgroundOf, pictureOf, type Block } from "@/lib/project";
import { slideBitmap } from "@/lib/slide-bitmaps";
import { blendFrames, blendLooks, stackingOrder, wholePane, type Pane } from "@/lib/slide-change";
import { seconds } from "@/lib/slide-motion";
import { changeProgress, keyOf, type Scene, type SceneChange } from "@/lib/slide-scene";
import { layerKey, type Look, type Looks } from "@/lib/slide-timeline";
import { lookStyle, shadeStyle } from "./block-overlay";

type PictureBytes = Uint8Array<ArrayBuffer>;

interface SceneStageProps {
    /** null is black. */
    scene: Scene | null;
    change?: SceneChange | null;
    /** Small previews get a small bitmap; letting CSS shrink a 4K one leaves jagged text. */
    maxWidth?: number;
}

/**
 * The stage of a presentation: a slide with its blocks, and during a change both slides. All pictures and blocks lie in
 * one flat list instead of one element per slide, so that a block can move over to the next slide and keep its element.
 */
export function SceneStage({ scene, change = null, maxWidth = Infinity }: SceneStageProps) {
    const element = useRef<HTMLDivElement>(null);
    const [now, setNow] = useState(0);

    useEffect(() => {
        if (!scene) return;
        // The projector can be in another window, and only the window that is visible gets frames.
        const view = element.current?.ownerDocument.defaultView;
        let frame = 0;
        const draw = () => {
            const time = seconds();
            setNow(time);
            const isRunning = typeof change?.startedAt === "number" || scene.timeline.isRunning(scene.position, time);
            if (isRunning) frame = view?.requestAnimationFrame(draw) ?? 0;
        };
        frame = view?.requestAnimationFrame(draw) ?? 0;
        return () => view?.cancelAnimationFrame(frame);
    }, [scene, change]);

    return (
        <div ref={element} className="stage relative aspect-video overflow-hidden bg-black" data-testid="stage">
            {scene &&
                itemsOnStage(scene, change, now).map((item) => (
                    <div
                        key={item.key}
                        className="absolute inset-0"
                        style={paneStyle(item.pane, item.block ? 1 : item.pane.opacity)}
                    >
                        {item.block ? (
                            <div
                                className="absolute"
                                data-block={item.block.id}
                                style={{
                                    ...frameStyle(item.block),
                                    rotate: item.block.rotation ? `${item.block.rotation}deg` : undefined,
                                    ...lookStyle(item.block, item.look, item.pane.blockOpacity),
                                }}
                            >
                                <BlockContent block={item.block} part={item.part} />
                            </div>
                        ) : (
                            <Surface scene={item.scene} looks={item.looks} maxWidth={maxWidth} />
                        )}
                    </div>
                ))}
        </div>
    );
}

function paneStyle({ dx, dy, visible: [x, y, w, h] }: Pane, opacity: number) {
    const isWhole = w === 100 && h === 100;
    return {
        opacity,
        transform: dx || dy ? `translate(${dx}%, ${dy}%)` : undefined,
        clipPath: isWhole ? undefined : `inset(${y}% ${100 - x - w}% ${100 - y - h}% ${x}%)`,
    };
}

/** Drawn again only when the block changes, not while it moves. */
const BlockContent = memo(function BlockContent({ block, part }: { block: Block; part?: number }) {
    const View = definitionOf(block)?.View;
    return View && <View block={block} properties={propertiesOf(block)} part={part} />;
});

function Surface({ scene: { slide }, looks, maxWidth }: { scene: Scene; looks: Looks; maxWidth: number }) {
    const { media } = use(BlockContext);
    const bytes = pictureOf(slide, media);
    return (
        <div className="absolute inset-0 bg-black" style={bytes ? undefined : { background: backgroundOf(slide) }}>
            {bytes && <Picture bytes={bytes} maxWidth={maxWidth} />}
            {bytes && <div className="absolute inset-0 bg-black" style={shadeStyle(looks)} />}
        </div>
    );
}

const Picture = memo(function Picture({ bytes, maxWidth }: { bytes: PictureBytes; maxWidth: number }) {
    const canvas = useRef<HTMLCanvasElement>(null);
    useLayoutEffect(() => {
        let isCurrent = true;
        const show = (source: HTMLCanvasElement) => {
            const target = canvas.current;
            if (!isCurrent || !target) return;
            target.width = Math.min(source.width, maxWidth);
            target.height = Math.round((target.width * 9) / 16);
            const context = target.getContext("2d");
            if (context) context.imageSmoothingQuality = "high";
            context?.drawImage(source, 0, 0, target.width, target.height);
        };
        const source = slideBitmap(bytes);
        if (source instanceof Promise) source.then(show);
        else show(source);
        return () => {
            isCurrent = false;
        };
    }, [bytes, maxWidth]);
    return <canvas ref={canvas} className="absolute inset-0 size-full" />;
});

// MARK: - What is on stage

interface SurfaceItem {
    key: string;
    pane: Pane;
    block?: undefined;
    scene: Scene;
    looks: Looks;
}

interface BlockItem {
    key: string;
    pane: Pane;
    block: Block;
    part?: number;
    look: Look | undefined;
}

interface Side {
    scene: Scene;
    looks: Looks;
    pane: Pane;
}

function itemsOnStage(scene: Scene, change: SceneChange | null, now: number): (SurfaceItem | BlockItem)[] {
    const sideOf = (scene: Scene, pane: Pane): Side => ({
        scene,
        looks: scene.timeline.looksAt(scene.position, now),
        pane,
    });
    if (!change) {
        const side = sideOf(scene, wholePane);
        return [surfaceItem(side), ...scene.slide.blocks.flatMap((block) => blockItems(block, side))];
    }
    const { plan, from, pairs } = change;
    const progress = changeProgress(change, now);
    const panes = plan.panesAt(progress);
    const earlier = sideOf(plan.isBack ? scene : from, panes.earlier);
    const later = sideOf(plan.isBack ? from : scene, panes.later);
    if (!plan.isMagic) {
        return [earlier, later].flatMap((side) => [
            surfaceItem(side),
            ...side.scene.slide.blocks.flatMap((block) => blockItems(block, side)),
        ]);
    }
    const idsOf = ({ scene }: Side) => scene.slide.blocks.map(({ id }) => id);
    const blockOf = ({ scene }: Side, id: string | undefined) => scene.slide.blocks.find((block) => block.id === id);
    return [
        surfaceItem(earlier),
        surfaceItem(later),
        ...stackingOrder(idsOf(earlier), idsOf(later), pairs).flatMap((entry) => {
            const [start, end] = [blockOf(earlier, entry.earlier), blockOf(later, entry.later)];
            if (start && end) return movingItems(start, earlier, end, later, progress);
            return [...(start ? blockItems(start, earlier) : []), ...(end ? blockItems(end, later) : [])];
        }),
    ];
}

const surfaceItem = ({ scene, looks, pane }: Side): SurfaceItem => ({ key: `${scene.id}`, pane, scene, looks });

function blockItems(block: Block, { scene, looks, pane }: Side): BlockItem[] {
    return scene.timeline.layersOf(block).map((layer) => ({
        key: keyOf(scene, block.id) + (layer.part === undefined ? "" : `#${layer.part}`),
        pane,
        block,
        part: layer.part,
        look: looks.layers.get(layerKey(layer)),
    }));
}

/** A block that both slides have: one element on its way, or two that fade into each other on the same way. */
function movingItems(start: Block, earlier: Side, end: Block, later: Side, progress: number): BlockItem[] {
    const [before, after] = [blockItems(start, earlier)[0], blockItems(end, later)[0]];
    if (!before.look || !after.look) return [];
    const look = blendLooks(before.look, after.look, progress);
    const [oldKey, newKey] = [keyOf(earlier.scene, start.id), keyOf(later.scene, end.id)];
    const moving = oldKey === newKey ? blendBlocks(start, end, progress) : null;
    if (moving) return [{ key: oldKey, pane: wholePane, block: moving, look }];
    const way = blendFrames(start, end, progress);
    return [
        { block: start, key: oldKey, pane: earlier.pane },
        { block: end, key: newKey, pane: later.pane },
    ].map(({ block, key, pane }) => ({
        key,
        pane,
        block,
        // Its own size scaled to about the size on the way, so that a text does not wrap anew.
        look: {
            ...look,
            dx: look.dx + way.x + way.w / 2 - block.x - block.w / 2,
            dy: look.dy + way.y + way.h / 2 - block.y - block.h / 2,
            opacity: (look.opacity * (way.opacity ?? 1)) / Math.max(block.opacity ?? 1, 0.001),
            scale:
                look.scale *
                Math.sqrt((Math.max(way.w, 1) * Math.max(way.h, 1)) / (Math.max(block.w, 1) * Math.max(block.h, 1))),
        },
    }));
}
