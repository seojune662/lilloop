// The page as the character's desktop. In the app the stage is the Mac
// screen and the things on it are windows, buttons and lines of writing;
// here the stage is the browser window and the things are this page's own.
// What the character does with them is the app's logic, in the files beside
// this one. Nothing read here is stored or sent anywhere.

import { Landmarks, Playground, Rect, ScreenElement, Terrain } from "./field.js";
import { PlaySimulation } from "./simulation.js";
import { Quadruped } from "./rig.js";
import { Body } from "./render.js";

const ACTOR = "tabby";
const PRESSABLE = 'a[href], button, summary, input, select, textarea, [role="button"]';
const OFFSTAGE = '[data-stage="off"], script, style, noscript, canvas, template, [hidden]';
const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));

/// Reads where the page's lines of writing, controls, boxes and rules are.
/// Positions are kept from the top left of the document, so a scroll moves
/// all of them at once, as dragging a window does on the desktop.
export class Survey {
    constructor() {
        this.ink = document.createElement("canvas").getContext("2d");
        this.version = 0;
        this.read();
    }

    read() {
        const sx = window.scrollX, sy = window.scrollY;
        const styles = new Map();
        const styleOf = (el) => {
            let s = styles.get(el);
            if (!s) styles.set(el, (s = getComputedStyle(el)));
            return s;
        };
        const shown = (el) => !el.closest(OFFSTAGE) && styleOf(el).visibility === "visible";
        const place = (r, top = 0, bottom = 0) => ({
            x: r.left + sx, y: r.top + sy + top, w: r.width, h: r.height - top - bottom,
        });
        // Glyphs do not fill the box a browser reports for a run of text.
        // The top of the tallest glyph is what a paw stands on.
        const trim = (el, text) => {
            const s = styleOf(el), size = parseFloat(s.fontSize) || 16;
            const sample = text.trim().slice(0, 240);
            let top = 0.12 * size, bottom = 0.08 * size;
            if (this.ink && sample) {
                this.ink.font = `${s.fontStyle} ${s.fontWeight} ${s.fontSize} ${s.fontFamily}`;
                const m = this.ink.measureText(sample);
                const a = m.fontBoundingBoxAscent - m.actualBoundingBoxAscent;
                const d = m.fontBoundingBoxDescent - m.actualBoundingBoxDescent;
                if (Number.isFinite(a)) top = a;
                if (Number.isFinite(d)) bottom = d;
            }
            return [clamp(top, 0, 0.42 * size), clamp(bottom, 0, 0.3 * size)];
        };
        const blockOf = (el) => {
            let at = el;
            while (at.parentElement && styleOf(at).display.startsWith("inline")) at = at.parentElement;
            return at;
        };

        // Lines of writing: the pieces of one line in one block, joined.
        const pieces = new Map();
        const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
        const range = document.createRange();
        for (let node = walker.nextNode(); node; node = walker.nextNode()) {
            const parent = node.parentElement;
            if (!parent || !/\S/.test(node.data) || !shown(parent)) continue;
            range.selectNodeContents(node);
            const rects = range.getClientRects();
            if (!rects.length) continue;
            const [top, bottom] = trim(parent, node.data);
            const block = blockOf(parent);
            let list = pieces.get(block);
            if (!list) pieces.set(block, (list = []));
            for (const r of rects) {
                if (r.width >= 1 && r.height - top - bottom >= 4) list.push(place(r, top, bottom));
            }
        }
        const texts = [];
        for (const list of pieces.values()) {
            list.sort((a, b) => a.y - b.y || a.x - b.x);
            const lines = [];
            for (const p of list) {
                const line = lines.find((l) =>
                    Math.abs(l.y + l.h / 2 - p.y - p.h / 2) < 0.5 * Math.min(l.h, p.h) &&
                    p.x - (l.x + l.w) < 0.8 * Math.max(l.h, p.h) && l.x - (p.x + p.w) < 0.8 * Math.max(l.h, p.h));
                if (!line) {
                    lines.push({ ...p });
                    continue;
                }
                const right = Math.max(line.x + line.w, p.x + p.w), low = Math.max(line.y + line.h, p.y + p.h);
                line.x = Math.min(line.x, p.x);
                line.y = Math.min(line.y, p.y);
                line.w = right - line.x;
                line.h = low - line.y;
            }
            texts.push(...lines);
        }

        // Links and buttons. The body never comes to rest over one.
        const buttons = [], pressable = new Set();
        for (const el of document.querySelectorAll(PRESSABLE)) {
            if (!shown(el)) continue;
            pressable.add(el);
            if (styleOf(el).display === "inline") {
                const [top, bottom] = trim(el, el.textContent ?? "");
                for (const r of el.getClientRects()) {
                    if (r.width >= 1 && r.height - top - bottom >= 4) buttons.push(place(r, top, bottom));
                }
            } else {
                const r = el.getBoundingClientRect();
                if (r.width >= 1 && r.height >= 1) buttons.push(place(r));
            }
        }

        // Boxes with an edge of their own: a card, a picture, a film.
        const boxes = [], boxed = new Set();
        for (const el of document.querySelectorAll('[data-stage="box"]')) {
            if (!shown(el)) continue;
            boxed.add(el);
            const r = el.getBoundingClientRect();
            if (r.width >= 1 && r.height >= 1) boxes.push(place(r));
        }

        // Ruled lines: a rule, or the visible border above or below a row.
        const strokes = [];
        const drawn = (width, style, color) => {
            if (!(parseFloat(width) >= 0.5) || style === "none" || style === "hidden") return false;
            const alpha = /rgba?\([^)]*[,/]\s*([\d.]+%?)\s*\)/.exec(color);
            if (color === "transparent") return false;
            if (!alpha || !/rgba|\//.test(color)) return true;
            return (alpha[1].endsWith("%") ? parseFloat(alpha[1]) / 100 : parseFloat(alpha[1])) >= 0.05;
        };
        for (const el of document.body.querySelectorAll("*")) {
            if (boxed.has(el) || pressable.has(el) || !shown(el)) continue;
            const s = styleOf(el);
            if (s.display === "none" || s.display === "contents") continue;
            const above = drawn(s.borderTopWidth, s.borderTopStyle, s.borderTopColor);
            const below = drawn(s.borderBottomWidth, s.borderBottomStyle, s.borderBottomColor);
            if (!above && !below) continue;
            const r = el.getBoundingClientRect();
            if (r.width < 1) continue;
            if (above) {
                const w = parseFloat(s.borderTopWidth);
                strokes.push({ x: r.left + sx, y: r.top + sy, w: r.width, h: w });
            }
            if (below && r.height > 0) {
                const w = parseFloat(s.borderBottomWidth);
                strokes.push({ x: r.left + sx, y: r.bottom + sy - w, w: r.width, h: w });
            }
        }
        strokes.sort((a, b) => a.y - b.y || a.x - b.x);
        const rules = [];
        for (const s of strokes) {
            const last = rules[rules.length - 1];
            if (last && Math.abs(last.y - s.y) < 0.5 && Math.abs(last.h - s.h) < 0.5 && s.x - (last.x + last.w) <= 1) {
                last.w = Math.max(last.x + last.w, s.x + s.w) - last.x;
            } else {
                rules.push({ ...s });
            }
        }

        const root = document.documentElement;
        this.texts = texts;
        this.buttons = buttons;
        this.boxes = boxes;
        this.rules = rules;
        this.width = Math.max(root.scrollWidth, root.clientWidth);
        this.height = Math.max(root.scrollHeight, root.clientHeight);
        this.version += 1;
    }
}

export class Stage {
    /// Fetches the body and the modules it needs, then waits to be started.
    static async open() {
        return new Stage(await Body.load(import.meta.url, ACTOR));
    }

    constructor(parts) {
        const canvas = document.createElement("canvas");
        canvas.className = "cat";
        canvas.setAttribute("aria-hidden", "true");
        canvas.hidden = true;
        this.canvas = canvas;
        this.body = new Body(canvas, parts);
        this.rig = new Quadruped(ACTOR);
        this.header = document.querySelector("[data-stage-top]");
        this.footer = document.querySelector("[data-stage-bottom]");
        this.panel = document.querySelector("[data-stage-cover]");
        this.running = false;
        this.frame = 0;
        this.sim = null;
        this.survey = null;
        this.stale = true;
        this.key = "";
        this.world = null;
        this.pointer = null;
        this.pointerUntil = Infinity;
        this.focus = null;
        this.glance = 0;
        this.bounds = null;
        this.scale = 0;
        this.shade = "";
        this.tick = this.tick.bind(this);

        const markStale = () => (this.stale = true);
        this.listeners = [
            [window, "resize", markStale],
            [window, "load", markStale],
            [document, "toggle", markStale, true],
            [document, "visibilitychange", () => this.wake()],
            [window, "pointermove", (e) => this.moved(e)],
            [window, "pointerdown", (e) => this.pressed(e)],
            [document.documentElement, "pointerleave", () => (this.pointer = null)],
            [window, "blur", () => (this.pointer = null)],
            [document, "focusin", (e) => this.focused(e)],
            [document, "focusout", () => (this.focus = null)],
        ];
        this.watcher = typeof ResizeObserver === "function" ? new ResizeObserver(markStale) : null;
    }

    start() {
        if (this.running) return;
        this.running = true;
        document.body.append(this.canvas);
        for (const [target, type, handler, capture] of this.listeners) {
            target.addEventListener(type, handler, { passive: true, capture: !!capture });
        }
        this.watcher?.observe(document.body);
        this.survey = new Survey();
        this.stale = false;
        this.key = "";
        const terrain = this.terrain();
        const yard = terrain.field, limits = yard.limits;
        const seed = crypto.getRandomValues(new BigUint64Array(1))[0];
        // It drops in from the top of the stage, as when let go of there.
        this.sim = new PlaySimulation(
            terrain, { x: limits.minX + limits.w * 0.8, y: yard.visible.maxY },
            { actor: ACTOR, right: false, seed });
        this.sim.isCurious = true;
        this.world = terrain;
        this.last = this.observed = performance.now() / 1000;
        this.glance = 0;
        this.wake();
    }

    stop() {
        if (!this.running) return;
        this.running = false;
        cancelAnimationFrame(this.frame);
        this.frame = 0;
        for (const [target, type, handler, capture] of this.listeners) {
            target.removeEventListener(type, handler, { capture: !!capture });
        }
        this.watcher?.disconnect();
        this.canvas.hidden = true;
        this.canvas.remove();
        this.sim = null;
        this.survey = null;
        this.pointer = this.focus = this.bounds = null;
    }

    wake() {
        cancelAnimationFrame(this.frame);
        this.frame = 0;
        if (!this.running || document.hidden) return;
        this.last = performance.now() / 1000;
        this.frame = requestAnimationFrame(this.tick);
    }

    /// The pointer is where the character is drawn to. A finger has no
    /// resting place, so a touch counts for a few seconds.
    moved(event) {
        if (event.pointerType !== "mouse") return;
        this.pointer = { x: event.clientX, y: event.clientY };
        this.pointerUntil = Infinity;
        this.focus = null;
    }
    pressed(event) {
        const p = { x: event.clientX, y: event.clientY };
        if (event.pointerType !== "mouse") {
            this.pointer = p;
            this.pointerUntil = performance.now() / 1000 + 6;
            this.focus = null;
        }
        const b = this.bounds;
        if (this.sim && b && p.x >= b.left && p.x < b.right && p.y >= b.top && p.y < b.bottom) {
            this.sim.acknowledge(this.glance, true);
        }
    }
    /// With the keyboard, the place being worked at is the focused control.
    focused(event) {
        const target = event.target;
        this.focus = target instanceof Element && target.matches(":focus-visible") && !target.closest(OFFSTAGE)
            ? target : null;
    }

    /// One snapshot of the stage, in the app's coordinates: points from the
    /// bottom left of the window, with y going up.
    terrain() {
        const root = document.documentElement;
        const vw = root.clientWidth, vh = window.innerHeight;
        const top = this.header ? clamp(this.header.getBoundingClientRect().bottom, 0, vh * 0.5) : 0;
        // The bar along the bottom is the floor while it is in view, as the
        // Dock is on the desktop. Scrolled away, the floor is the window's edge.
        const base = this.footer ? clamp(vh - this.footer.getBoundingClientRect().top, 0, vh * 0.4) : 0;
        const sx = window.scrollX, sy = window.scrollY;
        const cover = this.panel && this.panel.getClientRects().length ? this.panel.getBoundingClientRect() : null;
        const key = [vw, vh, top, base, sx, sy, this.survey.version, cover ? `${cover.left},${cover.top},${cover.width},${cover.height}` : ""].join("|");
        if (key === this.key) return this.world;
        this.key = key;
        this.vh = vh;
        const size = clamp(Math.round(vw * 0.08), 68, 112);
        const yard = new Playground(new Rect(0, base, vw, Math.max(160, vh - top - base)), size);
        const s = this.survey;
        const near = (r) => r.maxY > -0.5 * vh && r.minY < 1.5 * vh && r.maxX > 0 && r.minX < vw;
        const turn = (list) => {
            const out = [];
            for (const d of list) {
                const r = new Rect(d.x - sx, vh - (d.y - sy) - d.h, d.w, d.h);
                if (near(r)) out.push(r);
            }
            return out;
        };
        const buttons = turn(s.buttons);
        const elements = [
            ...buttons.map((r) => new ScreenElement("button", r)),
            ...turn(s.texts).map((r) => new ScreenElement("text", r)),
            ...turn(s.rules).map((r) => new ScreenElement("separator", r)),
        ];
        const map = new Landmarks({
            window: new Rect(-sx, vh - (s.height - sy), s.width, s.height), source: 1, number: 1,
            buttons, boxes: turn(s.boxes), elements,
            covers: cover ? [new Rect(cover.left, vh - cover.bottom, cover.width, cover.height)] : [],
        });
        return (this.world = new Terrain(yard, [map]));
    }

    attention(now) {
        const yard = this.world.field.visible, vh = this.vh;
        let p = null;
        if (this.focus && this.focus.isConnected) {
            const r = this.focus.getBoundingClientRect();
            p = { x: r.left + r.width / 2, y: r.top + r.height / 2 };
        } else if (this.pointer && now < this.pointerUntil) {
            p = this.pointer;
        }
        if (!p) return null;
        return { x: clamp(p.x, yard.minX, yard.maxX), y: clamp(vh - p.y, yard.minY, yard.maxY) };
    }

    tick(stamp) {
        this.frame = 0;
        if (!this.running) return;
        const now = stamp / 1000, sim = this.sim;
        if (this.stale) {
            this.stale = false;
            this.survey.read();
        }
        if (now - this.observed >= 0.038) {
            const before = this.world;
            const terrain = this.terrain();
            if (terrain !== before) sim.observe(terrain);
            this.observed = now;
        }
        sim.lure = this.attention(now);
        if (now > this.last) {
            sim.advance(Math.min(0.083, now - this.last));
            this.last = now;
        }
        this.show(sim.sample);
        this.frame = requestAnimationFrame(this.tick);
    }

    show(sample) {
        const canvas = this.canvas, yard = this.world.field, vh = this.vh;
        const ratio = Math.min(window.devicePixelRatio || 1, 3);
        const wide = Math.round(Math.ceil(2.0 * yard.height) * ratio);
        const tall = Math.round(Math.ceil(1.6 * yard.height) * ratio);
        if (canvas.width !== wide || canvas.height !== tall || this.scale !== ratio) {
            canvas.width = wide;
            canvas.height = tall;
            canvas.style.width = `${wide / ratio}px`;
            canvas.style.height = `${tall / ratio}px`;
            this.scale = ratio;
        }
        const h = sample.height, foot = sample.foot;
        const joints = this.rig.pose(sample.motion).joints;
        const b = this.body.bounds(joints);
        if (!Number.isFinite(b.minX + b.maxX + b.minY + b.maxY)) return;
        // The canvas sits on whole device pixels and the camera takes up
        // the rest, so a slow walk does not shimmer.
        const w = wide / ratio, t = tall / ratio;
        const left = Math.round((foot.x + (b.minX + b.maxX) / 2 * h - w / 2) * ratio) / ratio;
        const top = Math.round((vh - foot.y - (b.minY + b.maxY) / 2 * h - t / 2) * ratio) / ratio;
        const centre = { x: (left + w / 2 - foot.x) / h, y: (vh - top - t / 2 - foot.y) / h };
        if (!this.body.draw(joints, centre, h * ratio)) return;
        canvas.style.transform = `translate3d(${left}px, ${top}px, 0)`;
        // The outline, a little lower, on the surface just behind: the
        // shadow the app gives a figure on an upright page.
        const shade = `drop-shadow(0 ${(0.034 * h).toFixed(2)}px ${(0.086 * h).toFixed(2)}px rgba(0, 0, 0, 0.3))`;
        if (shade !== this.shade) canvas.style.filter = this.shade = shade;
        if (canvas.hidden) canvas.hidden = false;

        // A pointer nearby is noticed, from the side it is on.
        const box = {
            left: foot.x + b.minX * h, right: foot.x + b.maxX * h, top: vh - foot.y - b.maxY * h,
            bottom: vh - foot.y - b.minY * h,
        };
        this.bounds = box;
        const p = this.pointer;
        const close = p && p.x >= box.left - 25 && p.x < box.right + 25 && p.y >= box.top - 24 && p.y < box.bottom + 24;
        const glance = !close ? 0 : p.x < (box.left + box.right) / 2 ? -2 : 2;
        if (glance !== this.glance) {
            this.glance = glance;
            this.sim.acknowledge(glance);
        }
    }
}
