// The ground the character plays on: rectangles, the things that can be
// stood on, and the connected stretches of their top edges.
//
// A line-for-line port of the app's Swift (LoopCore: Placement, PlaySpace,
// Terrain, Playfield, ScreenElement, PlayPole). Coordinates are points with
// y up, as in AppKit. Nothing here knows about the page: see stage.js for
// that.

export const point = (x, y) => ({ x, y });
export const distance = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
export const lerp = (a, b, f) => ({ x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f });
/// Halves away from zero, like Swift's `rounded()`.
export const roundAway = (v) => (v < 0 ? -Math.round(-v) : Math.round(v));

export class Rect {
    constructor(x, y, w, h) {
        this.x = x;
        this.y = y;
        this.w = w;
        this.h = h;
    }
    static get null() {
        return new Rect(Infinity, Infinity, 0, 0);
    }
    get isNull() {
        return this.x === Infinity || this.y === Infinity;
    }
    get minX() {
        return this.x;
    }
    get minY() {
        return this.y;
    }
    get maxX() {
        return this.x + this.w;
    }
    get maxY() {
        return this.y + this.h;
    }
    get midX() {
        return this.x + this.w / 2;
    }
    get midY() {
        return this.y + this.h / 2;
    }
    get origin() {
        return { x: this.x, y: this.y };
    }
    eq(r) {
        return this.x === r.x && this.y === r.y && this.w === r.w && this.h === r.h;
    }
    insetBy(dx, dy) {
        const w = this.w - 2 * dx, h = this.h - 2 * dy;
        if (this.isNull || w < 0 || h < 0) return Rect.null;
        return new Rect(this.x + dx, this.y + dy, w, h);
    }
    offsetBy(dx, dy) {
        return new Rect(this.x + dx, this.y + dy, this.w, this.h);
    }
    /// Low edges are inside, high edges are not.
    contains(p) {
        return !this.isNull && p.x >= this.minX && p.x < this.maxX && p.y >= this.minY && p.y < this.maxY;
    }
    containsRect(r) {
        if (this.isNull || r.isNull) return false;
        return r.minX >= this.minX && r.maxX <= this.maxX && r.minY >= this.minY && r.maxY <= this.maxY;
    }
    /// Two rectangles that only share an edge do not intersect.
    intersects(r) {
        if (this.isNull || r.isNull) return false;
        return this.minX < r.maxX && r.minX < this.maxX && this.minY < r.maxY && r.minY < this.maxY;
    }
    /// The part in both. Sharing only an edge leaves a rectangle of no
    /// width or height, not the null one.
    intersection(r) {
        if (this.isNull || r.isNull) return Rect.null;
        const x = Math.max(this.minX, r.minX), y = Math.max(this.minY, r.minY);
        const w = Math.min(this.maxX, r.maxX) - x, h = Math.min(this.maxY, r.maxY) - y;
        return w < 0 || h < 0 ? Rect.null : new Rect(x, y, w, h);
    }
    union(r) {
        if (this.isNull) return r;
        if (r.isNull) return this;
        const x = Math.min(this.minX, r.minX), y = Math.min(this.minY, r.minY);
        return new Rect(x, y, Math.max(this.maxX, r.maxX) - x, Math.max(this.maxY, r.maxY) - y);
    }
}

/// A shape with a kind and no content: there is no title, value or text.
export class ScreenElement {
    constructor(kind, rect) {
        this.kind = kind;
        this.rect = rect;
    }
    get usable() {
        const r = this.rect;
        if (!(r.w > 0 && r.h > 0 && isFinite(r.minX) && isFinite(r.maxX) && isFinite(r.minY) && isFinite(r.maxY))) {
            return false;
        }
        switch (this.kind) {
            case "text": return r.w >= 11 && r.h >= 6 && r.h <= 100;
            case "separator": return r.w >= 64 && r.h >= 0.5 && r.h <= 7;
            case "icon": return r.w >= 11 && r.h >= 10 && r.h <= 85;
            case "field": return r.w >= 30 && r.h >= 12 && r.h <= 180;
            case "button":
            case "slider": return r.w >= 10 && r.h >= 8 && r.h <= 125;
            default: return r.w >= 45 && r.h >= 18;
        }
    }
    /// The word painted on a button must not catch a fall from inside it.
    isCaption(map) {
        if (this.kind !== "text") return false;
        return map.elements.some(
            (e) => (e.kind === "button" || (e.kind === "field" && e.rect.h < 62)) &&
                e.rect.insetBy(-3, -2).containsRect(this.rect));
    }
}

export class Landmarks {
    constructor({
        window, buttons = [], boxes = [], blocked = [], source = 0, number = null, covers = [], elements = [],
        uprights = [],
    }) {
        this.window = window;
        this.buttons = buttons;
        this.boxes = boxes;
        this.blocked = blocked;
        this.source = source;
        this.number = number;
        this.covers = covers;
        this.elements = elements;
        /// Drawn vertical dividers. They can be gripped or hit, never
        /// landed on.
        this.uprights = uprights.filter(
            (r) => isFinite(r.minX) && isFinite(r.minY) && isFinite(r.maxY) && r.w >= 0.4 && r.w <= 12 && r.h >= 28 &&
                r.h >= 6 * r.w && window.intersects(r)).slice(0, 96);
    }
    eq(o) {
        const same = (a, b) => a.length === b.length && a.every((r, i) => r.eq(b[i]));
        return this.window.eq(o.window) && this.source === o.source && this.number === o.number &&
            same(this.buttons, o.buttons) && same(this.boxes, o.boxes) && same(this.blocked, o.blocked) &&
            same(this.covers, o.covers) && same(this.uprights, o.uprights) &&
            this.elements.length === o.elements.length &&
            this.elements.every((e, i) => e.kind === o.elements[i].kind && e.rect.eq(o.elements[i].rect));
    }
    /// The dividers as far as they can be seen. Gaps are kept: two strokes
    /// in a line with something between them cannot be climbed as one
    /// pole, or bounce a ball in the gap.
    visibleUprights(screen) {
        if (!this.uprights.length) return [];
        const view = this.window.intersection(screen);
        if (view.isNull) return [];
        const obstructions = [...this.covers, ...this.blocked, ...this.buttons];
        for (const item of this.elements) {
            if (item.kind === "field" || item.kind === "slider" || item.kind === "button") obstructions.push(item.rect);
        }
        const parts = [];
        for (const line of this.uprights) {
            if (!(isFinite(line.minX) && isFinite(line.maxX) && isFinite(line.minY) && isFinite(line.maxY) &&
                line.h >= 4 * line.w && line.w <= 24)) {
                continue;
            }
            const inside = line.intersection(view);
            if (inside.isNull || !(inside.h >= 24 && inside.w >= 0.35)) continue;
            let spans = [inside];
            for (const cover of obstructions) {
                if (!cover.intersects(inside)) continue;
                spans = spans.flatMap((area) => {
                    if (!cover.intersects(area)) return [area];
                    const kept = [];
                    if (cover.minY - area.minY >= 24) {
                        kept.push(new Rect(area.minX, area.minY, area.w, cover.minY - area.minY));
                    }
                    if (area.maxY - cover.maxY >= 24) {
                        kept.push(new Rect(area.minX, cover.maxY, area.w, area.maxY - cover.maxY));
                    }
                    return kept;
                });
                if (!spans.length) break;
            }
            for (const span of spans) {
                // The same divider may be described twice. Keep a single
                // face for that pair.
                const i = parts.findIndex(
                    (part) => Math.abs(part.midX - span.midX) <= 3 &&
                        Math.min(part.maxY, span.maxY) > Math.max(part.minY, span.minY));
                if (i >= 0) parts[i] = parts[i].union(span);
                else parts.push(span);
            }
        }
        return parts;
    }
}

/// One visible stretch of a divider, and the window it is drawn in.
export class PlayPole {
    constructor(rect, map) {
        this.rect = rect;
        this.source = map.source;
        this.number = map.number;
        this.window = map.window;
    }
    get x() {
        return this.rect.midX;
    }
    /// The same stretch after the stage was read again: moved with its
    /// window, close to where it was and still under the grip.
    match(world, grip) {
        const h = world.scale;
        return world.poles.find((line) => {
            if (!(this.source === line.source && this.number === line.number)) return false;
            const dy = line.window.maxY - this.window.maxY;
            if (!(Math.abs(line.x - this.x) < 0.23 * h && Math.abs(dy) < 0.23 * h &&
                Math.abs((line.x - line.window.minX) - (this.x - this.window.minX)) < Math.max(5, 0.07 * h) &&
                Math.min(this.rect.maxY + dy, line.rect.maxY) - Math.max(this.rect.minY + dy, line.rect.minY) > 0.2 * h)) {
                return false;
            }
            if (!grip) return true;
            return grip.y + dy >= line.rect.minY && grip.y + dy <= line.rect.maxY;
        }) ?? null;
    }
}

/// A place on the top edge of something. It exists only in memory.
export class Perch {
    constructor(frame, map, x, detail = null) {
        this.frame = frame;
        this.window = map.window;
        this.source = map.source;
        this.number = map.number;
        this.isWindow = frame.eq(map.window);
        this.detail = detail;
        this.fraction = Math.min(1, Math.max(0, (x - frame.minX) / Math.max(1, frame.w)));
    }
    get foot() {
        return { x: this.frame.minX + this.frame.w * this.fraction, y: this.frame.maxY };
    }
    /// Matched by geometry relative to its window, never by a label.
    following(map, field) {
        if (!(map.source === this.source && map.number === this.number && field.view === "wall")) return null;
        let next = map.window;
        if (!this.isWindow) {
            const expected = this.frame.offsetBy(map.window.minX - this.window.minX, map.window.maxY - this.window.maxY);
            const loss = (r) => Math.abs(r.minX - expected.minX) + Math.abs(r.maxY - expected.maxY) +
                0.33 * Math.abs(expected.w - r.w) + 0.22 * Math.abs(expected.h - r.h);
            const candidates = this.detail
                ? map.elements.filter((e) => e.kind === this.detail).map((e) => e.rect)
                : map.boxes;
            let nearest = null, least = Infinity;
            for (const r of candidates) {
                const cost = loss(r);
                if (cost < least) {
                    least = cost;
                    nearest = r;
                }
            }
            if (!nearest || !(least < Math.min(27, Math.max(8, 0.18 * this.frame.h)))) return null;
            next = nearest;
        }
        return field.perch(next, map, next.minX + next.w * this.fraction, this.detail);
    }
}

export class Playground {
    constructor(visible, height, view = "wall") {
        this.visible = visible;
        this.height = Math.max(1, Math.min(height, visible.h * 0.8, visible.w * 0.6));
        this.view = view;
    }
    get limits() {
        const v = this.visible, inset = Math.min(v.w * 0.48, this.height * 0.59 + 6);
        return new Rect(v.minX + inset, v.minY + 6, Math.max(1, v.w - 2 * inset), Math.max(1, v.h - this.height - 12));
    }
    clamp(p) {
        const l = this.limits;
        return { x: Math.max(l.minX, Math.min(l.maxX, p.x)), y: Math.max(l.minY, Math.min(p.y, l.maxY)) };
    }
    home(left) {
        const l = this.limits;
        return { x: left ? l.minX + l.w * 0.05 : l.maxX - l.w * 0.05, y: l.minY };
    }
    supportHeight(r, detail) {
        if (detail == null) return this.height;
        // Small targets stay usable without moving the contact off them.
        const limit = detail === "text" ? 0.7 : detail === "icon" ? 0.56 : 0.91;
        return Math.min(this.height, Math.max(38, Math.min(this.height * limit, r.w * 1.7)));
    }
    perch(r, map, x, detail = null) {
        const h = this.supportHeight(r, detail), v = this.visible;
        const usable = detail != null
            ? new ScreenElement(detail, r).usable
            : r.w >= Math.max(45, this.height * 0.48) && r.h >= 18;
        if (!(this.view === "wall" && usable && isFinite(x) && r.maxY <= v.maxY - h * 0.5 - 5 &&
            r.maxY > v.minY + (detail == null ? this.height * 0.345 : 4) + 4 &&
            isFinite(r.minX) && isFinite(r.minY) && isFinite(r.maxY) && isFinite(r.maxX))) {
            return null;
        }
        const margin = Math.min(r.w * 0.26, h * 0.24);
        const edge = detail == null ? this.limits : v.insetBy(h * 0.49 + 3, 0);
        const lo = Math.max(edge.minX, r.minX + margin), hi = Math.min(edge.maxX, r.maxX - margin);
        if (!(lo <= hi)) return null;
        const anchor = Math.max(lo, Math.min(hi, x));
        // Legs hang only over the outer window. Inside a card the whole
        // figure stays above the card's own text and controls.
        const outer = r.eq(map.window);
        const occupied = new Rect(anchor - 0.44 * h, r.maxY - (outer ? 0.35 * h : 0), h * 0.88, (outer ? 1.15 : 1.0) * h);
        const contact = new Rect(anchor - margin * 0.84, r.maxY - 4, margin * 1.68, 5);
        if (map.covers.some((c) => c.intersects(contact) || c.intersects(occupied))) return null;
        if (detail == null && map.blocked.some((b) => b.intersects(occupied))) return null;
        if (map.buttons.some((b) => !b.eq(r) && b.intersects(occupied) && !b.containsRect(r))) return null;
        return new Perch(r, map, anchor, detail);
    }
}

/// One snapshot of the visible platforms.
export class Terrain {
    constructor(yard, maps) {
        this.field = new Playground(yard.visible, yard.height, "wall");
        this.floor = yard.limits.minY;
        this.maps = maps;
    }
    follow(old) {
        for (const map of this.maps) {
            if (map.number !== old.number || map.source !== old.source) continue;
            const next = old.following(map, this.field);
            if (next && next.foot.y > this.floor + 1) return next;
        }
        return null;
    }
    sameMaps(o) {
        return this.maps.length === o.maps.length && this.maps.every((m, i) => m.eq(o.maps[i]));
    }
}

/// Local coordinates survive a window move. There is no content in an id.
function makeID(owner, window, kind, left, top, width, depth) {
    return { owner, window, kind, left, top, width, depth, key: `${owner}|${window}|${kind}|${left}|${top}|${width}|${depth}` };
}
export const groundID = makeID(-1, null, "window", 0, 0, -1, 0);
export function footholdID(seat) {
    // Dragging can turn 87.5 into 87.49999999999. Remove that noise before
    // rounding to the five-point identity grid.
    const bin = (x) => roundAway(roundAway(x * 1024) / (5 * 1024));
    const w = seat.isWindow;
    return makeID(
        seat.source, seat.number, seat.detail ?? (w ? "window" : "card"),
        w ? 0 : bin(seat.frame.minX - seat.window.minX), w ? 0 : bin(seat.frame.maxY - seat.window.maxY),
        w ? 0 : bin(seat.frame.w), w ? 0 : bin(seat.frame.h));
}

/// A connected stretch of a visible edge.
export class Foothold {
    constructor(id, low, high, y, headroom, perch, climbLeft, climbRight) {
        this.id = id;
        this.low = low;
        this.high = high;
        this.y = y;
        this.headroom = headroom;
        this.perch = perch;
        this.climbLeft = climbLeft;
        this.climbRight = climbRight;
    }
    get isFloor() {
        return this.perch == null;
    }
    get width() {
        return this.high - this.low;
    }
    get kind() {
        return this.isFloor ? null : this.id.kind;
    }
    nearest(x) {
        return Math.min(this.high, Math.max(this.low, x));
    }
    contains(x, pad = 0) {
        return x >= this.low - pad && x <= this.high + pad;
    }
    point(x) {
        return { x: this.nearest(x), y: this.y };
    }
    seat(x) {
        const p = this.perch;
        if (!p) return null;
        return new Perch(p.frame, { window: p.window, source: p.source, number: p.number }, this.nearest(x), p.detail);
    }
    /// A side can be gripped only if there is an exposed face below it.
    side(direction) {
        const p = this.perch;
        if (!p || (direction > 0 ? this.climbLeft == null : this.climbRight == null)) return null;
        return direction > 0 ? p.frame.minX : p.frame.maxX;
    }
    eq(o) {
        if (this === o) return true;
        if (!o) return false;
        const a = this.perch, b = o.perch;
        const samePerch = a === b || (a != null && b != null && a.frame.eq(b.frame) && a.window.eq(b.window) &&
            a.isWindow === b.isWindow && a.detail === b.detail && a.source === b.source && a.number === b.number &&
            a.fraction === b.fraction);
        return this.id.key === o.id.key && this.low === o.low && this.high === o.high && this.y === o.y &&
            this.headroom === o.headroom && samePerch && this.climbLeft === o.climbLeft &&
            this.climbRight === o.climbRight;
    }
}

/// Rebuilt only when the things on the stage change, never in the solver.
export class Playfield {
    constructor(world) {
        const yard = world.field, screen = yard.visible, h = yard.height;
        // The same margins on the floor and in the air, so landing at the
        // edge of the stage never moves the body sideways.
        const rails = [
            new Foothold(groundID, screen.minX + 0.26 * h, screen.maxX - 0.26 * h, world.floor, h, null, null, null),
        ];
        const indices = new Map([[groundID.key, [0]]]);
        for (const map of world.maps) {
            if (!map.window.intersects(screen)) continue;
            const add = (r, detail) => {
                const y = r.maxY, outer = r.eq(map.window);
                const size = yard.supportHeight(r, detail);
                if (!(y > world.floor + 2 && y < screen.maxY - 0.5 * size - 4 && r.maxX > screen.minX &&
                    r.minX < screen.maxX && (outer || map.window.insetBy(-2, -2).containsRect(r)))) {
                    return;
                }
                // Blocked intervals are subtracted exactly.
                const margin = Math.min(r.w * 0.26, size * 0.24);
                const inset = detail == null ? yard.limits.minX - screen.minX : size * 0.49 + 3;
                const low = Math.max(screen.minX + inset, r.minX + margin);
                const high = Math.min(screen.maxX - inset, r.maxX - margin);
                if (!(low <= high)) return;
                const spans = [[low, high]];
                const headroom = Math.min(h, (screen.maxY - 5 - y) / 1.08);
                const body = Math.max(size, headroom) * 0.44;
                const cut = (box, lo, hi, pad) => {
                    if (!(box.maxY > lo && box.minY < hi)) return;
                    const a = box.minX - pad - 0.01, b = box.maxX + pad + 0.01;
                    if (!(a < high && b > low)) return;
                    for (let i = spans.length - 1; i >= 0; i--) {
                        const [l, r2] = spans[i];
                        if (!(r2 > a && l < b)) continue;
                        spans.splice(i, 1);
                        if (l < a) spans.push([l, a]);
                        if (b < r2) spans.push([b, r2]);
                    }
                };
                const bottom = y - (outer ? 0.35 * size : 0);
                const crown = y + Math.max(size, headroom);
                for (const box of map.covers) {
                    cut(box, bottom, crown, body);
                    cut(box, y - 4, y + 1, margin * 0.84);
                }
                if (detail == null) for (const box of map.blocked) cut(box, bottom, crown, body);
                for (const box of map.buttons) {
                    if (!box.eq(r) && !box.containsRect(r)) cut(box, bottom, crown, body);
                }
                if (!spans.length) return;
                const climbBase = (x) => {
                    if (!(r.h >= 0.24 * h && x > screen.minX + 0.36 * h && x < screen.maxX - 0.36 * h)) return null;
                    let base = r.minY;
                    for (const box of [...map.covers, ...map.blocked]) {
                        if (box.minX < x + 4 && box.maxX > x - 4 && box.minY < y + 3) base = Math.max(base, box.maxY + 2);
                    }
                    return y - base >= 0.21 * h ? base : null;
                };
                spans.sort((p, q) => p[0] - q[0]);
                for (const [a, b] of spans) {
                    const mid = (a + b) / 2;
                    const seat = yard.perch(r, map, mid, detail);
                    if (!seat || !(Math.abs(seat.foot.x - mid) < 0.001)) continue;
                    const key = footholdID(seat);
                    let list = indices.get(key.key);
                    if (list && list.some((i) => Math.abs(rails[i].low - a) < 1 && Math.abs(rails[i].high - b) < 1)) {
                        continue;
                    }
                    const edge = new Foothold(
                        key, a, b, y, headroom, seat,
                        a - r.minX < h * 0.32 ? climbBase(r.minX) : null,
                        r.maxX - b < h * 0.32 ? climbBase(r.maxX) : null);
                    if (!list) indices.set(key.key, (list = []));
                    list.push(rails.length);
                    rails.push(edge);
                }
            };
            const captions = [];
            for (const item of map.elements) {
                if (item.kind === "button" || (item.kind === "field" && item.rect.h < 62)) {
                    captions.push(item.rect.insetBy(-3, -2));
                }
            }
            for (const value of map.elements) {
                if (!value.usable) continue;
                if (value.kind === "text" && captions.some((c) => c.containsRect(value.rect))) continue;
                add(value.rect, value.kind);
            }
            for (const r of map.boxes) add(r, null);
            add(map.window, null);
        }
        this.terrain = world;
        this.rails = rails;
        this.byID = indices;
        this.poles = world.maps.flatMap((map) => map.visibleUprights(screen).map((r) => new PlayPole(r, map)));
    }
    get ground() {
        return this.rails[0];
    }
    get top() {
        return this.terrain.field.visible.maxY - 4;
    }
    get frame() {
        return this.terrain.field.visible;
    }
    get scale() {
        return this.terrain.field.height;
    }
    match(old, x) {
        const seat = old.seat(x);
        if (!seat) return [this.ground, this.ground.nearest(x)];
        const list = this.byID.get(old.id.key);
        if (list) {
            for (const i of list) {
                const edge = this.rails[i], rect = edge.perch?.frame;
                if (!rect) continue;
                const nx = rect.minX + rect.w * seat.fraction;
                if (edge.contains(nx, 0.5)) return [edge, edge.nearest(nx)];
            }
            return null;
        }
        // A measured rectangle can jitter across a rounding boundary.
        const next = this.terrain.follow(seat);
        const support = next && this.rail(next);
        if (!support) return null;
        return [support, next.foot.x];
    }
    rail(seat) {
        const entries = this.byID.get(footholdID(seat).key);
        if (!entries) return null;
        for (const i of entries) {
            const r = this.rails[i];
            if (r.contains(seat.foot.x, 1) && Math.abs(r.y - seat.foot.y) < 1) return r;
        }
        return null;
    }
    /// The x at the instant of crossing. Edges are one-way on the way up.
    impact(a, b, skip = null) {
        if (!(b.y <= a.y)) return null;
        let hit = null;
        for (const edge of this.rails) {
            if (!(edge.y <= a.y + 0.0001 && edge.y >= b.y && edge.y > (hit ? hit[0].y : -Infinity))) continue;
            if (!(edge.isFloor || !skip || edge.id.key !== skip.key)) continue;
            const t = (a.y - edge.y) / Math.max(0.0001, a.y - b.y);
            const x = a.x + t * (b.x - a.x);
            if (edge.isFloor || edge.contains(x)) hit = [edge, edge.nearest(x)];
        }
        return hit;
    }
}
