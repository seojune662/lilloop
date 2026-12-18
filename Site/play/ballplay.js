// A toy that is thrown and gone after. A port of the app's Swift (LoopCore:
// BallPlay). The throw is worked out in stage coordinates, so the toy can
// leave the figure, hit a divider and come back into reach. All of it is
// forgotten with the play session.

import { lerp } from "./field.js";
import { isCat, wearsGear } from "./planner.js";

const toys = {
    football: "football", soccer: "soccer", tabby: "yarn", siamese: "yarn", corgi: "tennis", raccoon: "acorn",
    rabbit: "acorn", tuxedo: "feather", owl: "feather", parrot: "bell", knight: "bell", penguin: "snow",
    puffin: "snow", robot: "gear", jet: "gear", ninja: "star", astronaut: "star", mallard: "seed", chick: "seed",
    panda: "seed", fox: "berry",
};
/// What each character throws.
export const toyOf = (actor) => toys[actor] ?? "bead";

/// As a part of the body's height.
const radii = { soccer: 0.071, football: 0.058, tennis: 0.054, seed: 0.054, berry: 0.054, feather: 0.084, star: 0.084 };
const rebounds = { football: 0.5, soccer: 0.66, tennis: 0.66, snow: 0.14, feather: 0.14 };
const wallRestitution = 0.81;

/// The poles are left to bodies that can hold themselves up with hands or
/// front paws.
export function canRide(actor, stage = "adult") {
    return wearsGear(actor) || isCat(actor) || actor === "raccoon" || actor === "panda" ||
        (actor === "original" && stage !== "baby" && stage !== "toddler");
}

export class LooseBall {
    constructor(toy, radius, center, speed, spin) {
        this.toy = toy;
        this.radius = radius;
        this.center = center;
        this.angle = 0;
        this.opacity = 1;
        /// How far it has turned about its own length. Only a ball thrown
        /// in a spiral turns that way.
        this.roll = 0;
        this.speed = speed;
        this.spin = spin;
        this.age = 0;
        this.hits = 0;
        this.resting = false;
    }
    copy() {
        const out = new LooseBall(this.toy, this.radius, { ...this.center }, { ...this.speed }, this.spin);
        out.angle = this.angle;
        out.opacity = this.opacity;
        out.roll = this.roll;
        out.age = this.age;
        out.hits = this.hits;
        out.resting = this.resting;
        return out;
    }
    interpolating(end, amount) {
        const out = end.copy();
        out.center = lerp(this.center, end.center, amount);
        out.angle = this.angle + amount * (end.angle - this.angle);
        out.opacity = this.opacity + amount * (end.opacity - this.opacity);
        out.roll = this.roll + amount * (end.roll - this.roll);
        return out;
    }

    /// Goes to the earliest surface its radius crosses, hairlines
    /// included, and spends what is left of the step after the bounce.
    /// Tops are one-way, as they are for the runner's soles.
    move(dt, world) {
        const center = this.center, speed = this.speed, radius = this.radius, toy = this.toy;
        this.age += dt;
        const h = world.scale;
        const slow = toy === "feather";
        const acceleration = h * (slow ? 3.4 : 9.8);
        const floor = world.ground.y + radius;
        const ceiling = Math.max(floor, world.top - radius);
        const left = world.frame.minX + radius, right = world.frame.maxX - radius;
        center.x = Math.max(left, Math.min(right, center.x));
        center.y = Math.max(floor, Math.min(ceiling, center.y));
        if (slow) {
            speed.x *= Math.exp(-dt * 1.54);
            speed.x += Math.sin(this.age * 9) * h * dt * 2;
        }
        let remaining = dt;
        speed.y -= acceleration * dt;
        this.resting = false;
        for (let pass = 0; pass < 3; pass++) {
            if (!(remaining > 1e-7)) continue;
            const dx = speed.x * remaining, dy = speed.y * remaining;
            let hit = 1, face = null;
            if (dx > 0 && center.x + dx >= right) {
                hit = (right - center.x) / dx;
                face = "side";
            }
            if (dx < 0 && center.x + dx <= left) {
                hit = (left - center.x) / dx;
                face = "side";
            }
            if (Math.abs(dx) > 0.000001) {
                for (const pole of world.poles) {
                    const plane = dx > 0 ? pole.rect.minX - radius : pole.rect.maxX + radius;
                    const t = (plane - center.x) / dx;
                    if (!(t >= 0 && t <= hit)) continue;
                    const y = center.y + dy * t;
                    if (y >= pole.rect.minY - 0.4 * radius && y <= pole.rect.maxY + 0.4 * radius) {
                        hit = t;
                        face = "divider";
                    }
                }
            }
            if (dy > 0 && center.y + dy >= ceiling) {
                const t = (ceiling - center.y) / dy;
                if (t <= hit) {
                    hit = t;
                    face = "ceiling";
                }
            } else if (dy < 0) {
                const bottom = center.y - radius;
                for (const rail of world.rails) {
                    if (!(rail.y <= bottom + 0.0001 && rail.y >= bottom + dy)) continue;
                    const t = Math.max(0, (rail.y - bottom) / dy);
                    if (t <= hit && (rail.isFloor || rail.contains(center.x + dx * t))) {
                        hit = t;
                        face = "floor";
                    }
                }
            }
            center.x += dx * hit;
            center.y += dy * hit;
            remaining *= 1 - hit;
            if (face === "side" || face === "divider") {
                if (face === "divider") this.hits += 1;
                speed.x *= -wallRestitution;
                this.spin = -this.spin * 0.72;
            } else if (face === "ceiling") {
                speed.y *= -0.62;
            } else if (face === "floor") {
                if (Math.abs(speed.y) > 0.48 * h) {
                    speed.y *= -(rebounds[toy] ?? 0.38);
                    speed.x *= toy === "football" ? 0.66 : 0.77;
                    if (toy === "football") speed.x += 0.22 * h * Math.sin(this.angle * 2);
                    this.spin = -speed.x / radius * 0.41;
                } else {
                    speed.y = 0;
                    const drag = dt * h * (toy === "soccer" ? 1.55 : 2.6);
                    speed.x -= Math.min(drag, Math.max(-drag, speed.x));
                    this.spin = -speed.x / radius;
                    this.resting = Math.abs(speed.x) < 0.02 * h;
                }
            }
        }
        this.angle += this.spin * dt;
    }
}

/// One round of the game: the wind-up, the toy in the air, and where the
/// thrower stood. `wall` asks for a throw at the nearest divider, `target`
/// for one at a place; otherwise `direction`, `power` and `arc` decide.
export function launch({ actor, foot, height, world, wall, target, direction, power, arc, time }) {
    const h = world.scale, toy = toyOf(actor), radius = height * (radii[toy] ?? 0.068);
    const x = height * (actor === "football" ? 0.32 : actor === "soccer" ? 0.36 : wearsGear(actor) ? 0.28 : 0.39);
    const y = actor === "football" ? 0.83 : actor === "soccer" ? 0.155 : wearsGear(actor) ? 0.62 : 0.29;
    const fromY = Math.min(world.top - radius, foot.y + height * y);
    let divider = null;
    if (wall) {
        for (const pole of world.poles) {
            const away = Math.abs(pole.x - foot.x);
            if (!(away > x + radius + pole.rect.w && away < 7 * h && pole.rect.maxY > foot.y + radius &&
                pole.rect.minY < fromY + 1.6 * h)) {
                continue;
            }
            if (!divider || away < Math.abs(divider.x - foot.x)) divider = pole;
        }
    }
    let side = direction;
    const toward = divider ? divider.x : target ? target.x : null;
    if (toward != null) side = toward > foot.x ? 1 : -1;
    if ((side > 0 ? world.frame.maxX - foot.x : foot.x - world.frame.minX) < x + 2 * radius) side = -side;
    const start = { x: foot.x + side * x, y: fromY };
    const windup = actor === "soccer" ? 0.42 : 0.48;
    const v = { x: side * h * (3.05 + 2.38 * power), y: h * (1.6 + 2.27 * arc) };
    if (toy === "feather") v.y *= 0.65;
    let catchTime = null;
    if (divider) {
        const line = divider.rect;
        const goal = Math.max(line.minY + radius, Math.min(line.maxY - radius, start.y + h * 0.29));
        const dx = Math.abs(start.x - line.midX) - radius - line.w / 2;
        const duration = Math.max(0.10, Math.min(0.78, dx / (h * 4.9)));
        v.x = side * dx / duration;
        v.y = (goal - start.y) / duration + 4.9 * h * duration;
        // A close football pass comes back between the two palms: the
        // speed lost at the wall is allowed for.
        if (actor === "football" && dx >= 0.6 * h && dx <= 4.15 * h) {
            const out = Math.max(0.17, Math.min(0.43, dx / (5.45 * h)));
            const total = out + out / wallRestitution;
            const speed = (foot.y + 0.65 * height - start.y) / total + 4.9 * h * (total + 1.0 / 120);
            const impact = start.y + speed * out - 4.9 * h * out * out;
            if (line.minY + radius <= impact && impact <= line.maxY - radius &&
                start.y + speed * speed / (19.6 * h) < world.top - radius) {
                catchTime = total;
                v.x = side * dx / out;
                v.y = speed;
            }
        }
    } else if (target) {
        const dx = target.x - start.x;
        const t = Math.max(0.24, Math.min(1.1, Math.abs(dx) / (h * 4.6)));
        v.x = Math.max(-7 * h, Math.min(7 * h, dx / t));
        v.y = Math.max(-3 * h, Math.min(6.35 * h, (target.y - start.y) / t + 4.9 * h * t));
    } else if (wall) {
        // Without a divider, the nearest edge of the stage.
        const dx = (side > 0 ? world.frame.maxX - start.x : start.x - world.frame.minX) - radius;
        v.x = side * Math.max(3 * h, Math.min(11 * h, dx / 0.72));
        v.y = 3.6 * h;
    }
    return {
        side, windup, start: time, ball: new LooseBall(toy, radius, start, v, -side * (target == null ? 8 + power * 8 : 12)),
        // When and where it was picked up again, where the thrower stood,
        // the flight time of a throw that can be caught off the wall, and
        // when a fetched toy began to be put down.
        pickup: null, pickedAt: null, home: { ...foot }, catchTime, caught: false, delivering: null,
    };
}
