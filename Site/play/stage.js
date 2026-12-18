// The page as the character's desktop. In the app the stage is the Mac
// screen and the things on it are windows, buttons and lines of writing;
// here the stage is the browser window and the things are this page's own.
// What the character does with them is the app's logic, in the files beside
// this one. Nothing read here is stored or sent anywhere.

import { Landmarks, Playground, Rect, ScreenElement, Terrain } from "./field.js";
import { PlaySimulation } from "./simulation.js";
import { MotionGuide, facesRight } from "./motor.js";
import { canRide } from "./ballplay.js";
import { Fall, Flick, Toss, below, grip } from "./hand.js";
import { Quadruped } from "./rig.js";
import { BONES, Performer } from "./skeleton.js";
import { Body } from "./render.js";

/// The characters that can be called on to the page, in the app's order.
export const ACTORS = ["tabby", "corgi", "panda", "raccoon"];
/// The app's own range of sizes, in points of body height.
export const SIZES = { least: 48, most: 240, step: 4 };

const PRESSABLE = 'a[href], button, summary, input, select, textarea, [role="button"]';
// A press on any of these is theirs. The body is taken hold of only through
// the writing and the bare page.
const TAKEN = `${PRESSABLE}, label, [data-stage-cover]`;
const OFFSTAGE = '[data-stage="off"], script, style, noscript, canvas, template, [hidden]';
// The canvas, in body heights. The widest any of them reaches is 1.61 by
// 1.35, with the cat's ball of wool out to one side.
const WIDE = 2.2, TALL = 1.7;
const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));
const apart = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);

/// The points of a body's surface that its triangles use, bone by bone: x,
/// y and z in turn, in the bone's own axes.
function surface(mesh) {
    const start = mesh.bytes.byteOffset;
    const at = new Int16Array(mesh.bytes.buffer, start + mesh.layout.point, mesh.n * 3);
    const on = new Uint8Array(mesh.bytes.buffer, start + mesh.layout.bone, mesh.n);
    const points = Array.from({ length: BONES }, () => []);
    for (const i of new Set(mesh.indices)) {
        points[on[i]].push(at[3 * i] * mesh.unit, at[3 * i + 1] * mesh.unit, at[3 * i + 2] * mesh.unit);
    }
    return points;
}

/// A character's files, fetched once: the surface and photographs, the rig
/// and what this one adds to it.
const company = new Map();
function member(actor) {
    let found = company.get(actor);
    if (!found) {
        found = Promise.all([Body.load(import.meta.url, actor), import(`./cast/${actor}.js`)]).then(
            ([parts, cast]) => {
                // One of them looks at its own surface, to keep a folded
                // paw from going through the floor.
                if (cast.default.record) cast.default.record(surface(parts.mesh));
                return { actor, parts, rig: new Performer(new Quadruped(actor), cast.default) };
            });
        found.catch(() => company.delete(actor));
        company.set(actor, found);
    }
    return found;
}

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
        // Upright ones: the visible border down either side of a box, less
        // its rounded corners. They can be held and climbed, never stood on.
        const uprights = [];
        for (const el of document.body.querySelectorAll("*")) {
            if (pressable.has(el) || !shown(el)) continue;
            const s = styleOf(el);
            if (s.display === "none" || s.display === "contents" || s.display.startsWith("inline")) continue;
            const left = drawn(s.borderLeftWidth, s.borderLeftStyle, s.borderLeftColor);
            const right = drawn(s.borderRightWidth, s.borderRightStyle, s.borderRightColor);
            if (!left && !right) continue;
            const r = el.getBoundingClientRect();
            const side = (near, far, width, x) => {
                const top = Math.min(parseFloat(near) || 0, r.height / 2);
                const bottom = Math.min(parseFloat(far) || 0, r.height / 2);
                const w = parseFloat(width);
                if (r.height - top - bottom >= 28) {
                    uprights.push({ x: x + sx, y: r.top + sy + top, w, h: r.height - top - bottom });
                }
            };
            if (left) side(s.borderTopLeftRadius, s.borderBottomLeftRadius, s.borderLeftWidth, r.left);
            if (right) {
                side(s.borderTopRightRadius, s.borderBottomRightRadius, s.borderRightWidth,
                    r.right - parseFloat(s.borderRightWidth));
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
        this.uprights = uprights;
        this.width = Math.max(root.scrollWidth, root.clientWidth);
        this.height = Math.max(root.scrollHeight, root.clientHeight);
        this.version += 1;
    }
}

/// The toy a character throws and goes after, as the app paints it.
class Toy {
    constructor() {
        const el = document.createElement("div");
        el.className = "cat-toy";
        el.setAttribute("aria-hidden", "true");
        el.hidden = true;
        this.el = el;
        this.kind = "";
        this.state = "";
    }
    show(ball, vh) {
        const el = this.el;
        if (!(ball && ball.radius > 0 && Number.isFinite(ball.center.x + ball.center.y + ball.angle + ball.opacity))) {
            if (!el.hidden) el.hidden = true;
            return;
        }
        if (ball.toy !== this.kind) {
            this.kind = ball.toy;
            el.style.backgroundImage = `url("${new URL(`./toys/${ball.toy}.webp`, import.meta.url).href}")`;
        }
        // The tennis ball turns under a light that stays where it is: one
        // picture for each sixty-fourth of a turn. The others are turned
        // whole.
        const turning = ball.toy === "tennis";
        const side = Math.round((turning ? 2.11 : 2.18) * ball.radius * 2) / 2;
        const left = ball.center.x - side / 2, top = vh - ball.center.y - side / 2;
        let state;
        if (turning) {
            const turn = (ball.angle % (2 * Math.PI)) / (2 * Math.PI);
            const frame = ((Math.round(turn * 64) % 64) + 64) % 64;
            state = `${side}|${frame}`;
            if (state !== this.state) {
                el.style.backgroundSize = `${64 * side}px ${side}px`;
                el.style.backgroundPosition = `${-frame * side}px 0`;
            }
            el.style.transform = `translate3d(${left.toFixed(2)}px, ${top.toFixed(2)}px, 0)`;
        } else {
            state = `${side}`;
            if (state !== this.state) {
                el.style.backgroundSize = "100% 100%";
                el.style.backgroundPosition = "0 0";
            }
            el.style.transform =
                `translate3d(${left.toFixed(2)}px, ${top.toFixed(2)}px, 0) rotate(${(-ball.angle).toFixed(4)}rad)`;
        }
        if (state !== this.state) {
            this.state = state;
            el.style.width = el.style.height = `${side}px`;
        }
        el.style.opacity = clamp(ball.opacity, 0, 1).toFixed(3);
        if (el.hidden) el.hidden = false;
    }
}

export class Stage {
    /// Fetches the body and the modules it needs, then waits to be started.
    static async open({ actor = ACTORS[0], size = null } = {}) {
        return new Stage(await member(ACTORS.includes(actor) ? actor : ACTORS[0]), size);
    }

    /// The size that suits a window this wide, when none has been chosen.
    static fit(width = document.documentElement.clientWidth) {
        return clamp(Math.round(width * 0.08 / SIZES.step) * SIZES.step, 68, 112);
    }

    constructor(first, size) {
        this.header = document.querySelector("[data-stage-top]");
        this.root = document.documentElement;
        this.running = false;
        this.frame = 0;
        this.wanted = null;
        this.choice = first.actor;
        this.resize(size);
        this.dress(first);

        // The part of the body that is over the bar along the top is drawn
        // again inside the bar: over its glass, under what can be pressed.
        const over = document.createElement("canvas");
        over.className = "cat-over";
        over.setAttribute("aria-hidden", "true");
        over.hidden = true;
        this.over = over;
        this.overInk = over.getContext("2d");
        this.toy = new Toy();

        this.flick = new Flick();
        this.clear();
        this.tick = this.tick.bind(this);

        const markStale = () => (this.stale = true);
        const loud = { passive: false, capture: true }, quiet = { passive: true, capture: true };
        this.listeners = [
            [window, "resize", markStale, { passive: true }],
            [window, "load", markStale, { passive: true }],
            [document, "toggle", markStale, quiet],
            [document, "visibilitychange", () => this.wake(), { passive: true }],
            [window, "pointerdown", (e) => this.pressed(e), loud],
            [window, "pointermove", (e) => this.moved(e), quiet],
            [window, "pointerup", (e) => this.ended(e, false), quiet],
            [window, "pointercancel", (e) => this.ended(e, true), quiet],
            // A finger that has hold of the body does not scroll the page
            // or start a selection.
            [window, "touchstart", (e) => this.grasp && e.cancelable && e.preventDefault(), loud],
            [window, "touchmove", (e) => this.grasp && e.cancelable && e.preventDefault(), loud],
            [window, "selectstart", (e) => this.grasp && e.preventDefault(), loud],
            [window, "dragstart", (e) => this.grasp && e.preventDefault(), loud],
            [this.root, "pointerleave", () => (this.pointer = null), { passive: true }],
            [window, "blur", () => this.away(), { passive: true }],
            [document, "focusin", (e) => this.focused(e), { passive: true }],
            [document, "focusout", () => (this.focus = null), { passive: true }],
        ];
        this.watcher = typeof ResizeObserver === "function" ? new ResizeObserver(markStale) : null;
    }

    /// Everything about one outing. None of it outlives it.
    clear() {
        this.sim = null;
        this.guide = null;
        this.grasp = null;
        this.flight = null;
        this.resume = 0;
        this.foot = null;
        this.seat = null;
        this.right = false;
        this.pose = null;
        this.shown = null;
        this.drawn = null;
        this.survey = null;
        this.stale = true;
        this.key = "";
        this.world = null;
        this.pointer = null;
        this.pointerUntil = Infinity;
        this.focus = null;
        this.glance = 0;
        this.bounds = null;
        this.near = false;
        this.clicked = null;
        this.flick.clear();
    }

    /// The size asked for, or null for the one that suits the window.
    resize(size) {
        this.wanted = size == null || !Number.isFinite(+size) ? null
            : clamp(Math.round(+size / SIZES.step) * SIZES.step, SIZES.least, SIZES.most);
        this.key = "";
    }
    get size() {
        return this.wanted ?? Stage.fit();
    }
    get actor() {
        return this.cast.actor;
    }

    /// Changes who is on the page. The files of the new one are fetched
    /// first; until they are here the old one goes on playing.
    async choose(actor) {
        if (!ACTORS.includes(actor)) return this.actor;
        this.choice = actor;
        if (actor !== this.actor) {
            const next = await member(actor);
            if (this.choice === actor && this.actor !== actor) this.dress(next);
        }
        return this.actor;
    }

    dress(next) {
        const canvas = document.createElement("canvas");
        canvas.className = "cat";
        canvas.setAttribute("aria-hidden", "true");
        canvas.hidden = true;
        const body = new Body(canvas, next.parts);
        const old = this.canvas, before = this.body;
        this.canvas = canvas;
        this.body = body;
        this.cast = next;
        this.rig = next.rig;
        this.scale = 0;
        this.shade = "";
        this.clip = "";
        this.drawn = null;
        if (!old) return;
        if (this.running) {
            old.replaceWith(canvas);
            // The newcomer is where the other one was: on the same edge,
            // in the same hand, or part of the way down.
            this.pose = null;
            this.guide = null;
            if (this.sim) {
                const seat = this.sim.support ? this.sim.support.perch : null;
                this.begin(this.terrain(), seat);
            }
        }
        before.dispose();
    }

    start() {
        if (this.running) return;
        this.running = true;
        this.clear();
        document.body.append(this.canvas, this.toy.el);
        this.header?.prepend(this.over);
        for (const [target, type, handler, options] of this.listeners) target.addEventListener(type, handler, options);
        this.watcher?.observe(document.body);
        this.survey = new Survey();
        this.stale = false;
        const terrain = this.terrain();
        const yard = terrain.field, limits = yard.limits;
        // It drops in from the top of the stage, as when let go of there.
        this.foot = { x: limits.minX + limits.w * 0.8, y: yard.visible.maxY };
        this.begin(terrain, null);
        this.last = this.observed = performance.now() / 1000;
        this.wake();
    }

    stop() {
        if (!this.running) return;
        this.running = false;
        cancelAnimationFrame(this.frame);
        this.frame = 0;
        for (const [target, type, handler, options] of this.listeners) target.removeEventListener(type, handler, options);
        this.watcher?.disconnect();
        this.held(false);
        this.hover(false);
        for (const el of [this.canvas, this.over, this.toy.el]) {
            el.hidden = true;
            el.remove();
        }
        this.clear();
    }

    wake() {
        cancelAnimationFrame(this.frame);
        this.frame = 0;
        if (!this.running) return;
        if (document.hidden) {
            this.away();
            return;
        }
        this.last = performance.now() / 1000;
        this.frame = requestAnimationFrame(this.tick);
    }

    /// The window is no longer being looked at. A body in the hand is put
    /// down, since the end of the drag may never be heard.
    away() {
        this.pointer = null;
        if (this.grasp) this.release(this.grasp.pointer, performance.now() / 1000, true);
    }

    // MARK: The pointer

    /// The pointer is where the character is drawn to. A finger has no
    /// resting place, so a touch counts for a few seconds.
    moved(event) {
        const hand = this.grasp;
        if (hand && event.pointerId === hand.id) {
            const p = this.place(event), t = event.timeStamp / 1000;
            this.flick.add(p, t);
            this.carry(p, t);
            return;
        }
        if (event.pointerType !== "mouse") return;
        this.pointer = { x: event.clientX, y: event.clientY };
        this.pointerUntil = Infinity;
        this.focus = null;
    }

    /// In the stage's own points: from the bottom left, y going up.
    place(event) {
        return { x: event.clientX, y: this.vh - event.clientY };
    }

    pressed(event) {
        const mouse = event.pointerType === "mouse";
        if (!event.isPrimary || (mouse && event.button !== 0)) return;
        const at = { x: event.clientX, y: event.clientY };
        if (!mouse) {
            this.pointer = at;
            this.pointerUntil = performance.now() / 1000 + 6;
            this.focus = null;
        }
        const target = event.target instanceof Element ? event.target : null;
        if (this.grasp || !this.world || target?.closest(TAKEN)) return;
        if (!this.holds(at, !mouse)) return;
        if (event.cancelable) event.preventDefault();
        try {
            this.root.setPointerCapture(event.pointerId);
        } catch {
            // The drag still works while the pointer stays over the page.
        }
        const p = this.place(event), t = event.timeStamp / 1000;
        this.grasp = { id: event.pointerId, down: p, pointer: p, since: t, moved: t, pull: { x: 0, y: 0 }, lifted: false };
        this.flick.clear();
        this.flick.add(p, t);
        this.held(true);
    }

    ended(event, cancelled) {
        const hand = this.grasp;
        if (!hand || event.pointerId !== hand.id) return;
        this.release(this.place(event), event.timeStamp / 1000, cancelled);
    }

    /// Whether a pointer here is on the body itself and not only in the
    /// box around it. A finger is given more room than an arrow.
    holds(at, wide) {
        const b = this.bounds, d = this.drawn, pad = wide ? 10 : 3;
        if (!(b && d && at.x >= b.left - pad && at.x < b.right + pad && at.y >= b.top - pad && at.y < b.bottom + pad)) {
            return false;
        }
        if (!this.body.draw(d.joints, d.centre, d.unit)) return false;
        return this.body.solid((at.x - d.left) * d.ratio, (at.y - d.top) * d.ratio, pad * d.ratio) > 42;
    }

    held(on) {
        this.root.classList.toggle("cat-held", on);
    }
    hover(on) {
        if (on === this.near) return;
        this.near = on;
        this.root.classList.toggle("cat-near", on);
    }

    /// With the keyboard, the place being worked at is the focused control.
    focused(event) {
        const target = event.target;
        this.focus = target instanceof Element && target.matches(":focus-visible") && !target.closest(OFFSTAGE)
            ? target : null;
    }

    // MARK: In the hand

    /// The body follows the hand once it has moved a little, or has been
    /// held where it is for a moment.
    carry(p, t, force = false) {
        const hand = this.grasp, yard = this.world.field, h = yard.height;
        if (!(hand.lifted || force || apart(p, hand.down) >= 3.5)) return;
        if (!hand.lifted) {
            hand.lifted = true;
            hand.since = t;
            this.sim = null;
            this.guide = null;
            this.flight = null;
            this.seat = null;
            this.resume = 0;
        }
        const dt = Math.max(0.008, t - hand.moved);
        const vx = (p.x - hand.pointer.x) / dt, vy = (p.y - hand.pointer.y) / dt;
        hand.pull = { x: hand.pull.x + (vx / h - hand.pull.x) * 0.36, y: hand.pull.y + (vy / h - hand.pull.y) * 0.36 };
        hand.moved = t;
        hand.pointer = p;
        this.foot = grip(yard, p);
    }

    release(p, t, cancelled) {
        const hand = this.grasp;
        if (!hand) return;
        if (!cancelled && apart(p, hand.down) >= 3.5) this.carry(p, t);
        this.grasp = null;
        this.held(false);
        try {
            this.root.releasePointerCapture(hand.id);
        } catch {
            // It was never captured, or is already let go of.
        }
        if (!hand.lifted) {
            // Pressed and let go of where it stands: a pat. Twice, a jump.
            const again = this.clicked && t - this.clicked.time < 0.45 && apart(p, this.clicked.at) < 12;
            this.clicked = again ? null : { time: t, at: p };
            if (cancelled || !this.sim) return;
            if (!(again && this.sim.jump())) this.sim.acknowledge(this.glance, true);
            return;
        }
        const speed = cancelled ? { x: 0, y: 0 } : this.flick.velocity(t);
        this.flick.clear();
        this.key = "";
        const world = this.terrain(), h = world.field.height;
        if (this.catchLine(hand.pointer, world)) return;
        // Let go of while the hand was still moving, it is thrown. If not
        // it falls from where it is.
        if (Toss.isThrow(speed, h)) {
            this.flight = { toss: new Toss(this.foot, speed, t, h) };
            this.right = speed.x >= 0;
        } else {
            this.flight = { fall: new Fall(this.foot, t, h) };
        }
    }

    /// Let go of on an upright line, a body that can climb takes hold.
    catchLine(p, world) {
        if (!(canRide(this.actor) &&
            world.maps.some((map) => map.uprights.some((r) => r.insetBy(-12, -2).contains(p))))) {
            return false;
        }
        const from = { x: p.x, y: Math.max(world.floor, p.y - 0.79 * world.field.height) };
        const sim = this.player(world, from, null);
        if (!sim.grabPole(p)) return false;
        this.sim = sim;
        this.foot = { ...sim.foot };
        this.guide = null;
        this.flight = null;
        this.seat = null;
        return true;
    }

    /// The pose of a body that something other than its own play is
    /// moving: the same springs, with the hand, the fall or the throw
    /// supplying the path.
    follow(now, how) {
        this.guide ??= new MotionGuide({ actor: this.actor, facingRight: this.right, time: now, from: this.pose });
        return this.guide.follow({ time: now, facingRight: this.right, velocity: { x: 0, y: 0 }, airborne: false, ...how });
    }

    carried(now) {
        const hand = this.grasp, dt = Math.max(0, now - hand.since);
        const k = Math.exp(-8.6 * Math.max(0, now - hand.moved));
        const motion = this.follow(now, {
            velocity: { x: k * hand.pull.x, y: k * hand.pull.y }, airborne: true,
            gaze: 0.25 + 0.24 * Math.sin(2.79 * dt), held: true,
        });
        return { foot: this.foot, height: this.world.field.height, motion, lifted: true };
    }

    flying(now) {
        const world = this.world, h = world.field.height, flight = this.flight;
        const frame = (p, v, sliding, impact) => {
            const shadow = below(world, p)?.foot.y ?? world.floor;
            const speed = { x: v.x / h, y: v.y / h };
            const motion = this.follow(now, {
                velocity: speed, airborne: !sliding, gap: Math.max(0, p.y - shadow) / h,
                gaze: clamp(0.17 * speed.y, -0.87, 0.7), pressure: sliding ? 0.45 : 0, reaction: impact / h,
            });
            return { foot: p, height: h, motion, lifted: !sliding };
        };
        if (flight.toss) {
            const toss = flight.toss, at = toss.advance(now, world);
            if (at.seat) return this.land(at.seat.foot, at.seat, now);
            if (at.floor) return this.land(at.floor, null, now);
            this.foot = at.point;
            const v = toss.velocity;
            if (at.sliding) return frame(at.point, { x: v.x, y: 0 }, true, 0);
            if (Math.abs(v.x) > 0.21 * h) this.right = v.x > 0;
            return frame(at.point, v, false, at.impact);
        }
        const at = flight.fall.advance(now, world);
        if (at.seat) return this.land(at.seat.foot, at.seat, now);
        if (at.floor) return this.land(at.floor, null, now);
        this.foot = at.point;
        return frame(at.point, flight.fall.velocity, false, 0);
    }

    /// Down. It takes the knock, stands a moment and goes back to play.
    land(point, seat, now) {
        this.flight = null;
        this.foot = { ...point };
        this.seat = seat;
        this.resume = now + 1.55;
        const motion = this.follow(now, { gaze: 0.28, reaction: 3.6 });
        return { foot: this.foot, height: this.standing(), motion, shadow: point.y };
    }

    standing() {
        const yard = this.world.field;
        return this.seat ? Math.min(yard.height, (yard.visible.maxY - 5 - this.seat.foot.y) / 1.08) : yard.height;
    }

    recovering(now) {
        const motion = this.follow(now, { gaze: this.glance === 0 ? 0.31 * Math.sin(now * 1.74) : 0.42 });
        return { foot: this.foot, height: this.standing(), motion, shadow: this.foot.y };
    }

    // MARK: Play

    player(world, from, seat) {
        const seed = crypto.getRandomValues(new BigUint64Array(1))[0];
        const sim = new PlaySimulation(world, from, { seat, actor: this.actor, right: this.right, seed, continuing: this.pose });
        sim.isCurious = true;
        sim.isPlayful = true;
        return sim;
    }

    /// Play of its own, from where it is.
    begin(world, seat) {
        this.sim = this.player(world, this.foot, seat);
        if (this.glance !== 0) this.sim.acknowledge(this.glance);
        this.guide = null;
        this.flight = null;
        this.resume = 0;
    }

    /// One snapshot of the stage, in the app's coordinates: points from the
    /// bottom left of the window, with y going up. The whole window is the
    /// stage and its bottom edge the floor.
    terrain() {
        const root = this.root;
        const vw = root.clientWidth, vh = window.innerHeight;
        const head = this.header?.getBoundingClientRect();
        const bar = head ? clamp(head.bottom, 0, vh * 0.5) : 0;
        const sx = window.scrollX, sy = window.scrollY;
        // What lies over the page: the bar along the top, and the panel
        // let down from it. Nothing behind them is a place to stop.
        const covers = [];
        if (head && bar > 0) covers.push(new Rect(head.left, vh - bar, head.width, bar - Math.max(0, head.top)));
        for (const el of document.querySelectorAll("[data-stage-cover]")) {
            if (!el.getClientRects().length) continue;
            const r = el.getBoundingClientRect();
            covers.push(new Rect(r.left, vh - r.bottom, r.width, r.height));
        }
        const size = this.size;
        const key = [vw, vh, sx, sy, size, this.survey.version, covers.map((c) => `${c.minX},${c.minY},${c.w},${c.h}`).join(";")].join("|");
        if (key === this.key) return this.world;
        this.key = key;
        this.vh = vh;
        this.bar = bar;
        const yard = new Playground(new Rect(0, 0, vw, Math.max(160, vh)), size);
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
            buttons, boxes: turn(s.boxes), elements, covers, uprights: turn(s.uprights),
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
        const now = stamp / 1000;
        if (this.stale) {
            this.stale = false;
            this.survey.read();
        }
        if (now - this.observed >= 0.038 || !this.world) {
            const before = this.world;
            const terrain = this.terrain();
            if (terrain !== before && this.sim) this.sim.observe(terrain);
            this.observed = now;
        }
        const hand = this.grasp;
        let frame = null;
        if (hand && !hand.lifted && now - hand.since >= 0.25) this.carry(hand.pointer, now, true);
        if (hand && hand.lifted) {
            frame = this.carried(now);
        } else if (hand) {
            // Pressed, and not yet a drag: it keeps still to be taken.
            frame = this.shown;
        } else if (this.flight) {
            frame = this.flying(now);
        } else if (!this.sim) {
            if (now >= this.resume) this.begin(this.world, this.seat);
            else frame = this.recovering(now);
        }
        const sim = this.sim;
        if (sim && !frame) {
            sim.lure = this.attention(now);
            if (now > this.last) sim.advance(Math.min(0.083, now - this.last));
            frame = sim.sample;
            this.foot = { ...sim.foot };
            this.seat = sim.support ? sim.support.perch : null;
            this.right = facesRight(frame.motion);
        }
        this.last = now;
        if (frame) this.show(frame);
        this.frame = requestAnimationFrame(this.tick);
    }

    show(frame) {
        const canvas = this.canvas, yard = this.world.field, vh = this.vh;
        // As in the app, a body is never drawn more than 568 pixels tall.
        const ratio = Math.max(1, Math.min(window.devicePixelRatio || 1, 3, 568 / yard.height));
        const wide = Math.round(Math.ceil(WIDE * yard.height) * ratio);
        const tall = Math.round(Math.ceil(TALL * yard.height) * ratio);
        if (canvas.width !== wide || canvas.height !== tall || this.scale !== ratio) {
            canvas.width = wide;
            canvas.height = tall;
            canvas.style.width = `${wide / ratio}px`;
            canvas.style.height = `${tall / ratio}px`;
            this.scale = ratio;
        }
        const h = frame.height, foot = frame.foot;
        const joints = this.rig.pose(frame.motion).joints;
        const b = this.body.bounds(joints);
        if (!Number.isFinite(b.minX + b.maxX + b.minY + b.maxY + foot.x + foot.y + h)) return;
        // The canvas sits on whole device pixels and the camera takes up
        // the rest, so a slow walk does not shimmer.
        const w = wide / ratio, t = tall / ratio;
        const left = Math.round((foot.x + (b.minX + b.maxX) / 2 * h - w / 2) * ratio) / ratio;
        const top = Math.round((vh - foot.y - (b.minY + b.maxY) / 2 * h - t / 2) * ratio) / ratio;
        const centre = { x: (left + w / 2 - foot.x) / h, y: (vh - top - t / 2 - foot.y) / h };
        if (!this.body.draw(joints, centre, h * ratio)) return;
        this.shown = frame;
        // What is on show is what the next thing to move it starts from.
        this.pose = frame.motion;
        this.drawn = { joints, centre, unit: h * ratio, left, top, ratio };
        canvas.style.transform = `translate3d(${left}px, ${top}px, 0)`;
        // The outline, a little lower, on the surface just behind: the
        // shadow the app gives a figure on an upright page. Picked up, it
        // is further from the page and the shadow falls further and softer.
        const lifted = !!frame.lifted;
        const shade = lifted
            ? `drop-shadow(0 ${(0.09 * h).toFixed(2)}px ${(0.16 * h).toFixed(2)}px rgba(0, 0, 0, 0.22))`
            : `drop-shadow(0 ${(0.034 * h).toFixed(2)}px ${(0.086 * h).toFixed(2)}px rgba(0, 0, 0, 0.3))`;
        if (shade !== this.shade) canvas.style.filter = this.shade = shade;
        canvas.classList.toggle("cat-up", lifted);
        if (canvas.hidden) canvas.hidden = false;

        const box = {
            left: foot.x + b.minX * h, right: foot.x + b.maxX * h, top: vh - foot.y - b.maxY * h,
            bottom: vh - foot.y - b.minY * h,
        };
        this.bounds = box;
        const p = this.pointer;
        // Under the arrow, it can be taken hold of.
        const inside = !!p && !this.grasp && p.x >= box.left && p.x < box.right && p.y >= box.top && p.y < box.bottom;
        this.hover(inside && this.body.solid((p.x - left) * ratio, (p.y - top) * ratio, 3 * ratio) > 42);
        this.cover(lifted, left, top, w, t, box);
        this.toy.show(frame.ball, vh);

        // A pointer nearby is noticed, from the side it is on.
        const close = p && p.x >= box.left - 25 && p.x < box.right + 25 && p.y >= box.top - 24 && p.y < box.bottom + 24;
        const glance = !close ? 0 : p.x < (box.left + box.right) / 2 ? -2 : 2;
        if (glance !== this.glance) {
            this.glance = glance;
            this.sim?.acknowledge(glance);
        }
    }

    /// Where the body passes the bar along the top, that part is shown in
    /// the bar's own layer and cut from the canvas under it. In the hand
    /// it is above everything and needs neither.
    cover(lifted, left, top, w, t, box) {
        const canvas = this.canvas, over = this.over, bar = this.bar;
        const reach = 0.2 * this.world.field.height;
        if (lifted || !this.header || !(bar > 0) || box.top - reach >= bar) {
            if (!over.hidden) over.hidden = true;
            if (this.clip) canvas.style.clipPath = this.clip = "";
            return;
        }
        if (over.width !== canvas.width || over.height !== canvas.height) {
            over.width = canvas.width;
            over.height = canvas.height;
            over.style.width = canvas.style.width;
            over.style.height = canvas.style.height;
        } else {
            this.overInk.clearRect(0, 0, over.width, over.height);
        }
        this.overInk.drawImage(canvas, 0, 0);
        const head = this.header.getBoundingClientRect();
        over.style.transform = `translate3d(${left - head.left}px, ${top - head.top}px, 0)`;
        over.style.filter = this.shade;
        over.style.clipPath = `inset(-400px -400px ${(top + t - bar).toFixed(2)}px -400px)`;
        const clip = `inset(${(bar - top).toFixed(2)}px -400px -400px -400px)`;
        if (clip !== this.clip) canvas.style.clipPath = this.clip = clip;
        if (over.hidden) over.hidden = false;
    }
}
