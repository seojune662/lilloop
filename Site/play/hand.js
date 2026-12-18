// A body moved by hand: carried, let go of, thrown. A port of the app's
// Swift (LoopCore: Playground.grip, Terrain.below, Gravity, and Toss and
// Flick in Physique). Points are the stage's own, from the bottom left with
// y going up. Nothing here is stored.

const STEP = 1 / 240;
const gravity = (height) => Math.min(4600, Math.max(2550, height * 24));

/// A held body hangs below the fingers.
export function grip(yard, pointer) {
    const v = yard.visible, h = yard.height;
    const low = v.minY + Math.min(h * 0.42, v.h * 0.34) + 3, high = v.maxY - h - 4;
    return { x: yard.clamp(pointer).x, y: Math.max(low, Math.min(high, pointer.y - h * 0.52)) };
}

/// The highest edge under a point that soles coming down would meet. An
/// edge above the point, or beyond the body's footprint, does not count.
export function below(terrain, point, bottom = null) {
    if (!(Number.isFinite(point.x) && Number.isFinite(point.y))) return null;
    const field = terrain.field, floor = terrain.floor;
    const low = Math.max(floor + 1, bottom ?? floor);
    let highest = null;
    for (const map of terrain.maps) {
        for (const item of map.elements) {
            const r = item.rect;
            if (!(r.maxY >= low && r.maxY <= point.y + 0.001 && r.maxY > (highest ? highest.foot.y : floor) &&
                point.x >= r.minX + 1 && point.x <= r.maxX - 1) || item.isCaption(map)) {
                continue;
            }
            const seat = field.perch(r, map, point.x, item.kind);
            if (seat && Math.abs(seat.foot.x - point.x) <= field.height * 0.16) highest = seat;
        }
        for (const r of [...map.boxes, map.window]) {
            if (!(r.maxY >= low && r.maxY <= point.y + 0.001 && r.maxY > (highest ? highest.foot.y : floor) &&
                point.x >= r.minX + 3 && point.x <= r.maxX - 3)) {
                continue;
            }
            const seat = field.perch(r, map, point.x);
            if (seat && Math.abs(seat.foot.x - point.x) <= field.height * 0.18) highest = seat;
        }
    }
    return highest;
}

/// Recent places of the pointer while the body is carried. The speed it is
/// let go with is a least-squares fit over the last tenth of a second, so
/// one late or repeated event cannot fake a throw.
export class Flick {
    constructor() {
        this.samples = [];
    }
    clear() {
        this.samples.length = 0;
    }
    add(point, time) {
        const last = this.samples[this.samples.length - 1];
        if (last && time <= last.time) return;
        this.samples.push({ time, x: point.x, y: point.y });
        if (this.samples.length > 24) this.samples.splice(0, this.samples.length - 24);
    }
    velocity(time) {
        const recent = this.samples.filter((s) => time - s.time <= 0.11);
        const first = recent[0], last = recent[recent.length - 1];
        // A hand that stopped before letting go did not throw.
        if (!(recent.length >= 3 && last.time - first.time >= 0.024 && time - last.time <= 0.06)) return { x: 0, y: 0 };
        const n = recent.length;
        let mean = 0, cx = 0, cy = 0;
        for (const s of recent) {
            mean += s.time;
            cx += s.x;
            cy += s.y;
        }
        mean /= n;
        cx /= n;
        cy /= n;
        let spread = 0, sx = 0, sy = 0;
        for (const s of recent) {
            const t = s.time - mean;
            spread += t * t;
            sx += t * (s.x - cx);
            sy += t * (s.y - cy);
        }
        if (!(spread > 1e-7)) return { x: 0, y: 0 };
        return { x: sx / spread, y: sy / spread };
    }
}

/// Let go of: straight down, on to the first edge the soles cross or on
/// to the floor.
export class Fall {
    constructor(from, start, height) {
        this.origin = { ...from };
        this.start = start;
        this.last = 0;
        this.acceleration = gravity(height);
    }
    get velocity() {
        return { x: 0, y: -this.acceleration * this.last };
    }
    altitude(elapsed) {
        return this.origin.y - 0.5 * this.acceleration * elapsed * elapsed;
    }
    /// `{ point }` in the air, `{ seat }` on an edge, `{ floor }` down.
    advance(time, terrain) {
        const t = Math.max(this.last, time - this.start);
        const top = { x: this.origin.x, y: this.altitude(this.last) };
        const next = { x: this.origin.x, y: this.altitude(t) };
        this.last = t;
        const seat = below(terrain, top, next.y);
        if (seat) return { seat };
        if (next.y <= terrain.floor) return { floor: { x: next.x, y: terrain.floor } };
        return { point: next };
    }
}

/// Thrown: a parabola with air drag, walls that return part of the speed,
/// and surfaces that either bounce the body or bring it to a sliding stop.
/// Edges are one-way and only catch a body coming down.
export class Toss {
    /// Slower than this, letting go is a drop and not a throw.
    static isThrow(velocity, height) {
        return Math.hypot(velocity.x, velocity.y) > Math.max(260, height * 2.4);
    }

    constructor(from, velocity, time, height) {
        this.point = { ...from };
        this.height = Math.max(1, height);
        this.gravity = gravity(height);
        // A flick of the wrist can report an absurd speed for one frame.
        const top = Math.max(900, height * 17), speed = Math.hypot(velocity.x, velocity.y);
        const k = speed > top ? top / speed : 1;
        this.velocity = { x: velocity.x * k, y: velocity.y * k };
        this.bounces = 0;
        this.grounded = false;
        this.clock = time;
        this.struck = null;
    }

    /// `{ point, impact }` in the air or after a bounce, `{ point,
    /// sliding }` along the floor, `{ seat }` or `{ floor }` at rest.
    advance(time, terrain) {
        let steps = Math.floor((time - this.clock) / STEP);
        if (steps > 240) {
            this.clock = time - 240 * STEP;
            steps = 240;
        }
        this.struck = null;
        while (steps > 0) {
            steps -= 1;
            this.clock += STEP;
            const done = this.tick(STEP, terrain);
            if (done) return done;
        }
        if (this.struck != null) return { point: { ...this.point }, impact: this.struck };
        return this.grounded ? { point: { ...this.point }, sliding: true } : { point: { ...this.point }, impact: 0 };
    }

    hit(force) {
        this.struck = Math.max(this.struck ?? 0, force);
    }

    tick(dt, terrain) {
        const box = terrain.field.limits, left = box.minX, right = box.maxX;
        const point = this.point, velocity = this.velocity;
        if (this.grounded) {
            // Friction on the seat of the pants.
            const slow = 0.62 * this.gravity * dt;
            if (Math.abs(velocity.x) <= Math.max(slow, 14)) return { floor: { x: point.x, y: terrain.floor } };
            velocity.x -= velocity.x > 0 ? slow : -slow;
            point.x += velocity.x * dt;
            if (point.x < left || point.x > right) {
                point.x = Math.min(right, Math.max(left, point.x));
                this.hit(Math.abs(velocity.x));
                velocity.x *= -0.4;
            }
            return null;
        }
        const drag = 1 - 0.22 * dt;
        velocity.x *= drag;
        velocity.y = velocity.y * drag - this.gravity * dt;
        const before = point.y;
        point.x += velocity.x * dt;
        point.y += velocity.y * dt;
        if (point.x < left || point.x > right) {
            point.x = Math.min(right, Math.max(left, point.x));
            this.hit(Math.abs(velocity.x));
            velocity.x *= -0.46;
        }
        const ceiling = Math.max(box.maxY, terrain.floor);
        if (point.y > ceiling) {
            point.y = ceiling;
            if (velocity.y > 0) {
                this.hit(velocity.y);
                velocity.y *= -0.3;
            }
        }
        if (!(velocity.y < 0)) return null;
        const impact = -velocity.y;
        // Soft bodies lose most of their energy, and less each time.
        const lively = impact > Math.max(520, this.height * 5.2) && this.bounces < 3;
        const seat = below(terrain, { x: point.x, y: before }, point.y);
        if (seat) {
            if (!lively) return { seat };
            point.y = seat.foot.y;
            this.rebound(impact);
            return null;
        }
        if (point.y <= terrain.floor) {
            point.y = terrain.floor;
            if (lively) {
                this.rebound(impact);
            } else if (Math.abs(velocity.x) > Math.max(150, this.height * 1.3)) {
                velocity.y = 0;
                this.grounded = true;
                this.hit(impact);
            } else {
                return { floor: { ...point } };
            }
        }
        return null;
    }

    rebound(impact) {
        this.velocity.y = impact * (this.bounces === 0 ? 0.40 : 0.32);
        this.velocity.x *= 0.74;
        this.bounces += 1;
        this.hit(impact);
    }
}
