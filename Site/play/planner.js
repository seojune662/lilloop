// Where to go next. A port of the app's Swift (LoopCore: PlayPlanner and
// Pursuit). An intention is an edge and a take-off point: there is no
// timeline, no animation clip and no list of positions worked out ahead.

import { distance } from "./field.js";

const cats = new Set(["tabby", "tuxedo", "siamese"]);
const birds = new Set(["penguin", "chick", "mallard", "owl", "parrot", "puffin"]);
const gear = new Set(["football", "soccer", "silk", "jet", "astronaut", "robot", "knight", "ninja", "firefighter"]);
export const isCat = (actor) => cats.has(actor);
export const isBird = (actor) => birds.has(actor);
export const wearsGear = (actor) => gear.has(actor);
export const playsBall = (actor) => actor === "football" || actor === "soccer";

/// What a body can do, in body lengths.
export class Ability {
    constructor(actor, stage = "adult") {
        this.actor = actor;
        this.wings = ["mallard", "puffin", "parrot", "owl", "jet"].includes(actor);
        this.gravity = 13.4;
        let v;
        switch (actor) {
            case "tabby": case "tuxedo": case "siamese": v = [2.76, 1.85, 0.86, 1.47, 1.26]; break;
            case "corgi": case "fox": case "raccoon": v = [2.54, 1.24, 0.74, 1.19, 1.13]; break;
            case "rabbit": v = [2.26, 1.66, 0.72, 1.22, 0.94]; break;
            case "panda": v = [1.48, 0.76, 0.87, 0.82, 0.79]; break;
            case "football": v = [2.83, 1.19, 0.95, 1.04, 1.17]; break;
            case "soccer": v = [3.09, 1.31, 0.93, 1.09, 1.21]; break;
            case "silk": v = [2.69, 1.69, 1.01, 1.73, 1.14]; break;
            case "jet": v = [2.53, 1.34, 0.92, 1.21, 1.04]; break;
            case "ninja": v = [2.95, 1.62, 1.02, 1.55, 1.15]; break;
            case "astronaut": v = [1.68, 1.2, 0.89, 0.94, 0.87]; break;
            case "robot": case "knight": case "firefighter": v = [1.84, 1.0, 0.9, 0.97, 0.91]; break;
            case "original":
                v = stage === "baby" ? [1.22, 0.76, 0.71, 0.83, 0.76]
                    : stage === "senior" || stage === "toddler" ? [1.52, 0.82, 0.86, 0.92, 0.84]
                    : [2.18, 1.16, 0.96, 1.11, 1.02];
                break;
            case "penguin": case "chick": v = [1.54, 0.93, 0.65, 0.88, 0.55]; break;
            default: v = [2.91, 1.23, 0.82, 1.73, 0.63];
        }
        [this.run, this.jump, this.reach, this.climb, this.stride] = v;
    }
}

export function makeAim({ edge = null, end, launchX, lip = null, side, lift, pace, intent, obstacle = null }) {
    return { edge, end, launchX, lip, side, lift, pace, intent, obstacle };
}
export const runningJump = (a) => a.intent === "jump" || a.intent === "vault";
export const inOpenAir = (a) => a.edge == null && a.intent === "fly";
export const grips = (a) => a.intent === "climb";
export const catchX = (a, h) => (a.lip ?? a.end.x) - a.side * 0.27 * h;

const MASK = (1n << 64n) - 1n;
/// The same generator as the app, so the same seed makes the same choices.
export function draw(state) {
    const s = (state + 0x9e3779b97f4a7c15n) & MASK;
    let z = s;
    z = ((z ^ (z >> 30n)) * 0xbf58476d1ce4e5b9n) & MASK;
    z = ((z ^ (z >> 27n)) * 0x94d049bb133111ebn) & MASK;
    z = z ^ (z >> 31n);
    return [s, Number(z >> 11n) / 9007199254740992];
}

export class Curiosity {
    constructor(ability, seed) {
        this.ability = ability;
        this.visits = [];
        this.discoveries = new Map();
        this.focus = null;
        this.excursion = null;
        this.contacts = [];
        this.circuit = null;
        this.state = BigInt.asUintN(64, BigInt(seed));
    }
    next() {
        const [s, v] = draw(this.state);
        this.state = s;
        return v;
    }
    remember(place, edge, time, failed = false) {
        if (failed) this.excursion = null;
        this.visits = this.visits.filter((v) => !(time - v.at > 52));
        if (this.visits.length >= 42) this.visits.shift();
        this.visits.push({ key: edge ? edge.id.key : null, place, at: time, failed });
    }
    /// Two jumps may keep going to the same spots. Those contacts are
    /// learned separately from exploration.
    landed(p, edge, time, h) {
        this.remember(p, edge, time);
        const c = this.contacts;
        if (c.length === 3) {
            const last = c[2][0];
            if (time - c[0][1] < 22 && distance(p, c[1][0]) < 0.46 * h && distance(last, c[0][0]) < 0.46 * h) {
                this.circuit = { a: last, b: p, at: time };
                this.excursion = null;
            }
            c.shift();
        }
        c.push([p, time]);
    }
    repeated(p, h, time) {
        const c = this.circuit;
        if (!c || !(time - c.at < 10)) return 0;
        const d = Math.min(distance(c.a, p), distance(c.b, p)) / h;
        return 9 * Math.min(1, Math.max(0, (0.84 - d) * 2.55)) * (1 - (time - c.at) / 10);
    }
    /// New edges attract the eyes first.
    notice(world, old, p, current, time) {
        const known = new Map();
        for (const edge of old.rails) if (!edge.isFloor) known.set(edge.id.key, edge.perch.frame.origin);
        for (const [key, at] of this.discoveries) if (!(time - at < 4)) this.discoveries.delete(key);
        let best = null, survives = false;
        for (const edge of world.rails) {
            if (edge.isFloor) continue;
            const seat = edge.perch;
            if (!seat) continue;
            if (this.focus && this.focus.id === edge.id.key) survives = true;
            const was = known.get(edge.id.key);
            const change = was ? distance(seat.frame.origin, was) / world.scale : null;
            const fresh = change == null;
            if (fresh && this.discoveries.size < 300) this.discoveries.set(edge.id.key, time);
            const movement = change ?? 1;
            if (!(movement > 0.046 && edge.id.key !== (current ? current.id.key : undefined))) continue;
            const spot = edge.point(p.x);
            const away = distance(spot, p) / world.scale;
            if (!(away < 7)) continue;
            const relevance = (fresh ? 1.5 : 1.07) + Math.min(0.81, movement * 1.3) - away * 0.253;
            if (relevance > (best ? best.score : 0)) best = { score: relevance, id: edge.id.key, point: spot };
        }
        if (!survives) this.focus = null;
        if (!best) return null;
        this.focus = { id: best.id, point: best.point, until: time + 3.35 };
        return best.point;
    }
    familiarity(edge, p, time, scale) {
        let cost = 0;
        for (const v of this.visits) {
            const age = time - v.at;
            if (!(age < 52)) continue;
            const same = v.key === (edge ? edge.id.key : null) && edge != null && edge.isFloor === false;
            const near = Math.max(0, 1 - distance(v.place, p) / (scale * 1.65));
            if (!(same || near > 0)) continue;
            if (v.failed) {
                cost += (same ? 6.2 : 2.9 * near) * Math.max(0, 1 - age / 11);
            } else {
                cost += ((same ? 2.72 : 0) + 1.86 * near) * (1 - age / 52) / (1 + 0.24 * age);
            }
        }
        return cost + this.repeated(p, scale, time);
    }

    /// Launch speed and range, not straight-line nearness.
    route(edge, x, origin, start, world, energy, luck) {
        const a = this.ability, h = world.scale, end = edge.point(x);
        const dir = end.x >= origin.x ? 1 : -1;
        const rise = (end.y - origin.y) / h;
        const dx = Math.abs(end.x - origin.x) / h;
        const ceiling = (world.top - origin.y) / h - Math.max(0.56, Math.min(0.99, edge.headroom / h - 0.04));
        const run = a.run * (0.89 + 0.11 * energy);
        // No headroom still allows a step off the lip under gravity.
        const jump = Math.max(0, Math.min(a.jump * (0.84 + energy * 0.16), ceiling));
        const launch = start.nearest(end.x - dir * h * Math.min(dx, 0.89 + luck * 0.75));
        const result = makeAim({
            edge, end, launchX: launch, side: dir, lift: 0, pace: run * (0.69 + luck * 0.31), intent: "trot",
        });
        if (start.eq(edge)) {
            if (!(dx > 0.64)) return null;
            result.launchX = end.x;
            if (dx > 1.06 && luck > 0.62 && jump > 0.24) {
                result.intent = "jump";
                result.launchX = launch;
                result.lift = h * Math.min(jump, 0.47 + 0.48 * luck);
            } else {
                // A few steps are walked. Only a longer stretch is run.
                const u = Math.min(1, Math.max(0, (dx - 1.4) / 3.2));
                result.pace = run * (0.4 + (0.29 + 0.31 * luck) * u * u * (3 - 2 * u));
            }
            return result;
        }
        const nearest = start.nearest(end.x);
        const minGap = Math.abs(end.x - nearest) / h;
        const flightRange =
            (Math.sqrt(Math.max(0, 2 * jump / a.gravity)) + Math.sqrt(Math.max(0, 2 * (jump - rise) / a.gravity))) *
            run * 1.18;
        if (a.wings && (rise > jump - 0.26 || minGap > flightRange * 0.84 || luck > 0.53)) {
            result.intent = "fly";
            result.launchX = start.nearest(origin.x + dir * Math.min(h * 0.52, Math.abs(end.x - origin.x) * 0.25));
            return result;
        }
        const face = edge.side(dir);
        const gapToFace = ((face ?? origin.x) - origin.x) * dir / h;
        // It does not scale walls. Only a lip within a jump and an arm's
        // length is gripped and pulled up onto.
        const canGrab =
            !a.wings && rise > 0.56 && face != null && gapToFace > 0.21 && rise < jump + a.reach - 0.04 &&
            gapToFace - Math.abs(start.nearest(face ?? origin.x) - origin.x) / h < Math.max(0.54, run * 0.51);
        if (canGrab && face != null && (rise >= jump - 0.18 || (luck < 0.43 && rise > 0.86))) {
            result.lip = face;
            result.end = { x: edge.nearest(face + dir * 0.34 * h), y: result.end.y };
            result.launchX = start.nearest(face - dir * h * Math.min(gapToFace, 0.87 + 0.41 * luck));
            result.lift = Math.max(0.04, Math.min(jump, Math.max(0.31, rise - 0.64))) * h;
            result.intent = "climb";
            return result;
        }
        if (!((jump >= rise + 0.012 || rise < 0) && minGap < flightRange + 0.05)) return null;
        if (rise < -0.14 && (jump < 0.12 || luck < 0.39)) {
            result.intent = "descend";
            result.launchX = start.nearest(end.x - dir * h * Math.min(0.26, dx));
        } else {
            result.intent = "jump";
            const chosen = Math.max(0.16, rise + 0.15 + luck * 0.31, Math.min(0.81, dx * 0.38));
            result.lift = h * Math.max(0, Math.min(jump, chosen));
        }
        const up = result.lift / h;
        const t = Math.sqrt(2 * up / a.gravity) + Math.sqrt(Math.max(0, 2 * (up - rise) / a.gravity));
        if (minGap > t * run * 1.24) {
            result.intent = "jump";
            result.lift = h * Math.max(0, jump);
        }
        const span = Math.max(
            0.1,
            (Math.sqrt(2 * result.lift / h / a.gravity) +
                Math.sqrt(Math.max(0, 2 * (result.lift / h - rise) / a.gravity))) * run * 1.03);
        if (Math.abs(result.launchX - end.x) > span * h) result.launchX = start.nearest(end.x - dir * span * h);
        return result;
    }

    /// Over a low, exposed thing, to a landing beyond its far edge.
    vault(edge, p, base, world, energy, luck) {
        const a = this.ability, r = edge.perch?.frame;
        if (!(edge.id.key !== base.id.key && r && !a.wings)) return null;
        const h = world.scale;
        const side = r.midX > p.x ? 1 : -1;
        const near = side > 0 ? r.minX : r.maxX;
        const far = side > 0 ? r.maxX : r.minX;
        const rise = (edge.y - base.y) / h;
        const clear = Math.min(a.jump * (0.84 + energy * 0.16), (world.top - base.y) / h - 1.058);
        if (!(rise > 0.12 && rise < clear - 0.129 && r.minY < base.y + 0.53 * h &&
            (near - p.x) * side > 0.46 * h && (near - p.x) * side < 4.95 * h &&
            edge.side(side) != null && edge.side(-side) != null)) {
            return null;
        }
        const cat = isCat(a.actor);
        const pad = cat ? 0.38 : 0.235;
        const reach = 0.73 + 0.11 * luck + (cat ? 0.15 : 0);
        const launch = base.nearest(near - side * h * reach);
        const land = base.nearest(far + side * h * reach);
        const span = side * (land - launch) / h;
        if (!(span > 0.8 && (launch - p.x) * side > -0.084 * h)) return null;
        const u = ((near - launch) * side / h - pad) / span;
        const v = ((land - far) * side / h - pad) / span;
        const ratio = Math.min(4 * u * (1 - u), 4 * v * (1 - v));
        if (!(ratio > 0.15)) return null;
        const pace = a.run * (0.94 + 0.06 * energy);
        const power = a.gravity * span * span / (8 * pace * pace * 1.38);
        const extra = cat ? 0.175 : 0.128;
        const lift = Math.max((rise + extra) / ratio, power);
        if (!(lift < clear)) return null;
        return makeAim({
            edge: base, end: base.point(land), launchX: launch, side,
            lift: Math.min(clear, lift + 0.065 + 0.083 * luck) * h, pace, intent: "vault", obstacle: edge,
        });
    }

    /// A fresh destination beyond a loop of the same two places.
    explore(p, base, world, energy, time, lure) {
        const h = world.scale;
        if (this.focus) {
            this.excursion = null;
            return null;
        }
        if (this.excursion) {
            const goal = this.excursion;
            const found = time < goal.until ? world.match(goal.rail, goal.x) : null;
            const step = found && distance(p, found[0].point(found[1])) > h * 0.41
                ? this.pursue(found[0].point(found[1]), p, base, energy, world, time)
                : null;
            if (!step) {
                this.excursion = null;
                return null;
            }
            return step;
        }
        const recent = this.visits.slice(-10).filter((v) => !v.failed && v.key != null && time - v.at < 18);
        if (!(recent.length >= 4)) return null;
        const past = recent.slice(0, -2);
        if (!((this.circuit != null && time - this.circuit.at < 1.5) ||
            recent.slice(-2).every((here) => past.some((v) => distance(v.place, here.place) < 0.43 * h)))) {
            return null;
        }
        let selected = null;
        const lately = recent.slice(-5);
        for (const edge of world.rails) {
            const samples = Math.min(7, 1 + Math.trunc(edge.width / (1.9 * h)));
            for (let i = 0; i < samples; i++) {
                const x = edge.low + (i + 0.17 + 0.66 * this.next()) * edge.width / samples;
                const spot = edge.point(x), away = distance(p, spot) / h;
                if (!(away > 0.97)) continue;
                let space = Infinity;
                for (const v of lately) space = Math.min(space, distance(v.place, spot) / h);
                if (!lately.length) space = 0;
                if (!(space > 0.68)) continue;
                const detour = lure ? Math.max(0, distance(spot, lure) / h - 2.15) : 0;
                const cost = this.familiarity(edge, spot, time, h);
                const score = Math.min(3, space) + this.next() - 0.103 * away - cost - 1.51 * detour;
                if (score > (selected ? selected.score : -Infinity)) selected = { edge, x, score };
            }
        }
        if (!selected) return null;
        const direct = this.route(selected.edge, selected.x, p, base, world, energy, this.next());
        if (direct && this.repeated(direct.end, h, time) < 1) return direct;
        const goal = selected.edge.point(selected.x);
        const step = this.pursue(goal, p, base, energy, world, time);
        if (!(step && this.repeated(step.end, h, time) < 1 &&
            recent.slice(-4).every((v) => distance(v.place, step.end) > 0.38 * h))) {
            return null;
        }
        this.excursion = {
            rail: selected.edge, x: selected.x, until: time + Math.min(7, 2.2 + distance(p, goal) / (h * this.ability.run)),
        };
        return step;
    }

    /// Promising first moves are weighed against what could be done after
    /// the landing. Only the first move is committed to.
    choose(p, base, facing, energy, world, time, lure = null) {
        const a = this.ability, h = world.scale;
        if (this.focus && (time > this.focus.until || this.focus.id === base.id.key)) this.focus = null;
        const wander = this.explore(p, base, world, energy, time, lure);
        if (wander) return wander;
        const plans = [];
        const opportunities = [];
        const adventurous = isCat(a.actor) || a.actor === "ninja";
        for (const edge of world.rails) {
            const isHere = base.eq(edge);
            const luck = this.next();
            const range = edge.width;
            const near = edge.nearest(p.x);
            const toRight = edge.low + range / 2 > p.x;
            let x = edge.nearest(near + (toRight ? 1 : -1) * Math.min(h * (0.14 + luck * 0.66), range * 0.55));
            if (isHere || edge.isFloor) {
                // Low-traffic places within reach, rather than walking to
                // the ends of a window and turning round on a timer.
                const radius = h * (isHere ? 4.5 : 2.3);
                const padding = edge.isFloor ? Math.min(0.38 * h, range * 0.25) : 0;
                let lo = Math.max(edge.low + padding, near - radius), hi = Math.min(edge.high - padding, near + radius);
                if (edge.isFloor && !isHere && !a.wings) {
                    // Include a walk to either end of the current platform.
                    const up = Math.max(0, Math.min(a.jump * (0.84 + energy * 0.16), (world.top - p.y) / h - 0.96));
                    const drop = Math.max(0, (p.y - edge.y) / h);
                    const airtime = Math.sqrt(2 * up / a.gravity) + Math.sqrt(2 * (up + drop) / a.gravity);
                    const reach = airtime * h * a.run * (0.89 + 0.11 * energy) * 0.97;
                    lo = Math.max(lo, base.low - reach);
                    hi = Math.min(hi, base.high + reach);
                    if (lo > hi) {
                        lo = edge.nearest(p.x);
                        hi = lo;
                    }
                }
                let best = -Infinity;
                for (let i = 0; i < 6; i++) {
                    const xx = lo + this.next() * (hi - lo);
                    const cost = this.familiarity(edge, edge.point(xx), time, h);
                    const gain = Math.min(1.4, Math.abs(xx - p.x) / h) + 0.5 * this.next() - cost;
                    if (gain > best) {
                        x = xx;
                        best = gain;
                    }
                }
            } else if (edge.contains(p.x) && range > h) {
                x = edge.nearest(p.x + (luck - 0.5) * Math.min(range, h * 2.9));
            }
            const end = edge.point(x);
            const away = distance(p, end) / h;
            if (!(away > (isHere ? 0.61 : 0.2))) continue;
            const rise = (edge.y - p.y) / h;
            const past = this.familiarity(edge, end, time, h);
            const found = this.discoveries.get(edge.id.key);
            const fresh = found != null ? Math.max(0, 1 - (time - found) / 4) : 0;
            let value = (isHere ? 0.38 : edge.isFloor ? 1.23 : 2.27) + 2 * fresh - past;
            // Play stays in the neighbourhood of a pointer that has stopped.
            if (lure) value -= 1.5 * Math.max(0, distance(end, lure) / h - 2.6);
            if (this.focus) {
                const f = this.focus;
                const fade = Math.max(0, (f.until - time) / 3.35);
                const approach = (distance(p, f.point) - distance(end, f.point)) / h;
                value += fade * (edge.id.key === f.id ? 1.48 : Math.min(0.9, Math.max(-0.37, approach * 0.33)));
            }
            if (!isHere && !edge.isFloor) {
                value += 0.42 * Math.min(1.6, Math.max(-0.6, rise));
                if (adventurous) {
                    value += 0.75 * (edge.y - world.ground.y) / world.frame.h + (range < h ? 0.23 : 0);
                }
                if (base.kind !== edge.kind) value += 0.34;
                if (edge.kind === "icon" || edge.kind === "button") value += 0.15;
                opportunities.push([edge, value]);
            }
            const leap = this.vault(edge, p, base, world, energy, luck);
            if (leap) {
                const beyond = this.familiarity(base, leap.end, time, h);
                const momentum = leap.side === facing ? 0.42 : -0.16;
                const affinity =
                    playsBall(a.actor) || a.actor === "ninja" || a.actor === "silk" ? 0.62 : adventurous ? 0.36 : 0.09;
                const bonus = momentum + affinity + 1.89 * luck - 0.45 - 0.62 * (1 - energy);
                const leverage = value + bonus - 0.53 * beyond - 0.162 * away;
                plans.push([leverage, leap]);
            }
            const plan = this.route(edge, x, p, base, world, energy, luck);
            if (!plan) continue;
            const cost =
                0.16 * away + 0.18 * Math.abs(plan.launchX - p.x) / h +
                (1 - energy) * (plan.lip != null ? 0.72 : 0.22) * Math.max(0, rise);
            let score = value + this.next() * 1.13 - cost;
            if (facing * plan.side > 0) score += 0.24;
            if (away < 0.59) score -= 0.53;
            if (playsBall(a.actor) && plan.intent === "jump") score += Math.min(0.52, away * 0.25);
            if (plan.intent === "climb") score += adventurous ? 0.62 : 0.32;
            plans.push([score, plan]);
        }
        plans.sort((m, n) => n[0] - m[0]);
        let winner = null;
        for (const [score, plan] of plans.slice(0, 9)) {
            const edge = plan.edge;
            if (!edge) continue;
            let future = 0;
            for (const [other, reward] of opportunities) {
                if (!(other.id.key !== edge.id.key && other.id.key !== (plan.obstacle ? plan.obstacle.id.key : undefined) &&
                    reward > 0)) {
                    continue;
                }
                const rise = (other.y - edge.y) / h;
                const gap = Math.abs(other.nearest(plan.end.x) - plan.end.x) / h;
                if (!(rise < a.jump + 0.3 && rise > -2.45 && (gap < a.run * 0.91 || edge.contains(other.low)))) continue;
                future = Math.max(future, reward - gap * 0.33 + 0.25 * rise);
            }
            const utility = score + future * 0.39;
            if (utility > (winner ? winner[0] : -Infinity)) winner = [utility, plan];
        }
        // A bird may also explore the air above the supports.
        const maxY = world.top - 1.09 * h;
        if (a.wings && maxY - p.y > 0.72 * h) {
            const margin = Math.min(0.6 * h, world.frame.w * 0.19);
            const ceiling = Math.min(maxY, p.y + h * 5.7);
            for (let i = 0; i < 7; i++) {
                const x = world.frame.minX + margin + this.next() * (world.frame.w - 2 * margin);
                const y = p.y + 0.56 * h + this.next() * (ceiling - p.y - 0.56 * h);
                const end = { x, y };
                const side = x > p.x ? 1 : -1;
                const span = Math.abs(x - p.x) / h;
                const interest = Math.min(0.45, span * 0.22) - Math.max(0, span - 5.6) * 0.27;
                const old = this.familiarity(null, end, time, h);
                const away = lure ? Math.max(0, distance(end, lure) / h - 2.6) : 0;
                const score = 0.64 + interest + this.next() * 1.42 - old - (1 - energy) * 0.55 - away;
                if (score > (winner ? winner[0] : -Infinity)) {
                    winner = [score, makeAim({
                        edge: null, end, launchX: base.nearest(p.x + side * h * Math.min(span * 0.28, 0.72)),
                        lip: null, side, lift: Math.min(0.66 * h, (end.y - p.y) * 0.7), pace: a.run * 0.82, intent: "fly",
                    })];
                }
            }
        }
        if (winner) return winner[1];
        if (base.isFloor) {
            // On a narrow, empty stage every sampled point can be too close
            // for a full stride. Look for a shorter step or a hop.
            const left = p.x - base.low, right = base.high - p.x;
            const room = Math.max(left, right);
            if (!(room > 0.29 * h)) return null;
            const side = right > left ? 1 : -1;
            const span = Math.min(room * 0.8, h * (0.48 + this.next() * 0.81));
            const end = base.point(p.x + side * span);
            const clearance = (world.top - base.y) / h - 1.08;
            const hop = energy > 0.38 && clearance > 0.23 && this.next() < 0.57;
            const up = hop ? Math.min(a.jump * 0.73, clearance, 0.23 + this.next() * 0.47) : 0;
            const pace = a.run * (0.53 + 0.41 * this.next());
            const reach = 2 * pace * Math.sqrt(2 * up / a.gravity) * h;
            const launch = hop ? end.x - side * Math.min(span, reach) : end.x;
            return makeAim({
                edge: base, end, launchX: launch, side, lift: up * h, pace, intent: hop ? "jump" : "trot",
            });
        }
        // Even a tiny high island with no run-up has a way down.
        const end = world.ground.point(p.x + facing * 0.14 * h);
        return makeAim({
            edge: world.ground, end, launchX: p.x, side: facing, lift: 0, pace: a.run, intent: "descend",
        });
    }

    /// After a catch or a missed landing: an unvisited platform inside the
    /// current trajectory, with no new push upward.
    refuge(p, velocity, world, time) {
        const a = this.ability, h = world.scale, g = h * a.gravity;
        const apex = p.y + Math.pow(Math.max(0, velocity.y), 2) / (2 * g);
        let best = null;
        for (const edge of world.rails) {
            if (!(edge.y < apex - 1)) continue;
            const t = velocity.y / g + Math.sqrt(2 * (apex - edge.y) / g);
            if (!(t > 0.09)) continue;
            const x = edge.nearest(p.x + velocity.x * t);
            const required = (x - p.x) / t;
            if (!((Math.abs(required - velocity.x) < h * (0.31 + 2.2 * t) && Math.abs(required) < a.run * h * 1.5) ||
                edge.isFloor)) {
                continue;
            }
            const end = edge.point(x);
            const gain =
                (edge.isFloor ? 0.1 : 2.5) - 0.53 * t - 0.26 * Math.abs(required - velocity.x) / h -
                this.familiarity(edge, end, time, h) + 0.42 * this.next();
            if (gain > (best ? best[0] : -Infinity)) {
                best = [gain, makeAim({
                    edge, end, launchX: p.x, side: x > p.x ? 1 : -1, lift: 0, pace: a.run, intent: "descend",
                })];
            }
        }
        return best ? best[1] : null;
    }

    // Going to where the pointer is, the way it gets anywhere else: by
    // walking, jumping and pulling up onto a lip it can reach.

    /// Where to stand on an edge to be near a point. Null when every place
    /// on the edge would put the body over the point.
    place(edge, lure, x, h) {
        const over = lure.y > edge.y - 0.06 * h && lure.y < edge.y + edge.headroom + 0.06 * h;
        if (!over) {
            const nx = edge.nearest(lure.x);
            const dy = lure.y < edge.y ? edge.y - lure.y : lure.y - edge.y - edge.headroom;
            return { x: nx, gap: Math.hypot(nx - lure.x, dy) };
        }
        const first = x <= lure.x ? -1 : 1;
        for (const side of [first, -first]) {
            const beside = edge.nearest(lure.x + side * 0.47 * h);
            if (Math.abs(beside - lure.x) >= 0.36 * h) return { x: beside, gap: Math.abs(beside - lure.x) };
        }
        return null;
    }
    landings(to, from, x, h) {
        const margin = Math.min(0.35 * h, to.width * 0.5);
        const inside = (v) => Math.min(to.high - margin, Math.max(to.low + margin, v));
        const near = inside(from.nearest(x));
        const beyond = inside(
            x > from.high ? from.high + Math.min(x - from.high, 0.7 * h)
                : x < from.low ? from.low - Math.min(from.low - x, 0.7 * h) : x);
        return Math.abs(beyond - near) > 1 ? [beyond, near] : [near, null];
    }
    seconds(hop, p, h) {
        const a = this.ability, g = a.gravity, up = hop.lift / h, rise = (hop.end.y - p.y) / h;
        switch (hop.intent) {
            case "fly": return 0.6 + distance(hop.end, p) / (a.run * h);
            case "climb": return 0.95 + Math.sqrt(2 * up / g) + Math.max(0, rise - up) / Math.max(0.3, a.climb);
            default: return 0.45 + Math.sqrt(2 * up / g) + Math.sqrt(Math.max(0, 2 * (up - rise) / g));
        }
    }
    /// A jump that has just failed is not repeated at once.
    gaveUp(edge, time) {
        let count = 0, latest = Infinity;
        for (const visit of this.visits) {
            if (!(visit.failed && visit.key === edge.id.key)) continue;
            const age = time - visit.at;
            if (age < 40) count += 1;
            latest = Math.min(latest, age);
        }
        return latest < 6 || count >= 2;
    }
    approachByAir(lure, p, base, energy, world, time) {
        const a = this.ability, h = world.scale;
        let best = null;
        for (const edge of world.rails) {
            const stays = edge.eq(base);
            if (!stays && !edge.isFloor && this.gaveUp(edge, time)) continue;
            const spot = this.place(edge, lure, p.x, h);
            if (!spot) continue;
            const away = distance(p, edge.point(spot.x));
            const cost = spot.gap + 0.045 * away / a.run + (stays ? -0.1 : 0.027) * h;
            if (cost < (best ? best.cost : Infinity)) best = { cost, edge, x: spot.x };
        }
        if (!best) return null;
        if (best.edge.eq(base)) {
            const dx = best.x - p.x;
            if (!(Math.abs(dx) > 0.3 * h)) return null;
            return makeAim({
                edge: base, end: base.point(best.x), launchX: best.x, side: dx > 0 ? 1 : -1, lift: 0,
                pace: a.run * (0.89 + 0.11 * energy) * Math.min(1, 0.46 + 0.2 * Math.abs(dx) / h), intent: "trot",
            });
        }
        return this.route(best.edge, best.x, p, base, world, energy, this.next());
    }
    /// The first move of the quickest chain of ordinary moves that ends at
    /// the reachable place nearest the lure.
    pursue(lure, p, base, energy, world, time) {
        const a = this.ability;
        if (a.wings) return this.approachByAir(lure, p, base, energy, world, time);
        const h = world.scale, rails = world.rails, n = rails.length;
        let home = rails.findIndex((r) => r.eq(base));
        if (home < 0) home = rails.findIndex((r) => r.id.key === base.id.key && r.contains(p.x, 1));
        if (home < 0) return null;
        const g = a.gravity;
        const pace = a.run * (0.89 + 0.11 * energy);
        const jump = a.jump * (0.84 + 0.16 * energy);
        const cost = new Array(n).fill(Infinity);
        const entry = new Array(n).fill(p.x);
        const first = new Array(n).fill(-1);
        const firstX = new Array(n).fill(0);
        const firstFrom = new Array(n).fill(p.x);
        const settled = new Array(n).fill(false);
        const closed = new Array(n).fill(false);
        for (let i = 0; i < n; i++) if (!rails[i].isFloor) closed[i] = this.gaveUp(rails[i], time);
        const meter = 0.045 * h;
        let incumbent = Infinity;
        const ascent = Math.sqrt(2 * jump / g);
        cost[home] = 0;
        for (;;) {
            let u = -1, least = Infinity;
            for (let i = 0; i < n; i++) {
                if (!settled[i] && cost[i] < least) {
                    u = i;
                    least = cost[i];
                }
            }
            if (u < 0) break;
            settled[u] = true;
            const from = rails[u], at = from.point(entry[u]);
            // Half a minute away is not a place to set out for.
            if (!(cost[u] < 30)) break;
            const spot = this.place(from, lure, entry[u], h);
            if (spot) {
                const price = spot.gap + meter * (cost[u] + Math.abs(spot.x - entry[u]) / (pace * h)) -
                    (u === home ? 0.1 * h : 0);
                incumbent = Math.min(incumbent, price);
            }
            const minimum = cost[u] + 0.45;
            if (!(minimum * meter <= incumbent)) break;
            for (let v = 0; v < n; v++) {
                if (!(cost[v] > minimum && !closed[v])) continue;
                const to = rails[v];
                const rise = (to.y - from.y) / h;
                if (!(rise < jump + a.reach)) continue;
                const apart = Math.max(0, to.low - from.high, from.low - to.high) / h;
                const range = (ascent + Math.sqrt(Math.max(0, 2 * (jump - rise) / g))) * pace * 1.18;
                if (!(apart < Math.max(range, 0.6) + 0.06)) continue;
                const drop = Math.min(0.5, Math.sqrt(2 * Math.abs(rise) / g));
                if (minimum + drop > cost[v] + 0.000001) continue;
                const [landing, other] = this.landings(to, from, lure.x, h);
                const attempt = (origin) => {
                    const start = from.point(origin);
                    let x = landing;
                    let found = this.route(to, x, start, from, world, energy, 0.5);
                    if (!found && other != null) {
                        x = other;
                        found = this.route(to, x, start, from, world, energy, 0.5);
                    }
                    if (!found) return;
                    const total = cost[u] + Math.abs(found.launchX - at.x) / (pace * h) + this.seconds(found, start, h);
                    if (!(total < cost[v])) return;
                    cost[v] = total;
                    entry[v] = found.end.x;
                    first[v] = u === home ? v : first[u];
                    if (u === home) {
                        firstX[v] = x;
                        firstFrom[v] = origin;
                    }
                };
                attempt(at.x);
                // A lip is gripped from beside it, so a body in front of a
                // box first steps out to its corner.
                if (!(rise > 0.56)) continue;
                for (const side of [1, -1]) {
                    const face = to.side(side);
                    if (face == null) continue;
                    const beside = face - side * 0.9 * h;
                    if (from.contains(beside) && Math.abs(beside - at.x) > 0.3 * h) attempt(beside);
                }
            }
        }
        let goal = -1, least = Infinity, stand = p.x;
        for (let v = 0; v < n; v++) {
            if (!(cost[v] < Infinity)) continue;
            const spot = this.place(rails[v], lure, entry[v], h);
            if (!spot) continue;
            // A place a little nearer is not worth a long way round.
            const score = spot.gap + 0.045 * h * (cost[v] + Math.abs(spot.x - entry[v]) / (pace * h)) -
                (v === home ? 0.1 * h : 0);
            if (score < least) {
                least = score;
                goal = v;
                stand = spot.x;
            }
        }
        if (goal < 0) return null;
        if (goal === home) {
            const dx = stand - p.x;
            if (!(Math.abs(dx) > 0.3 * h)) return null;
            // Run when it is far, and slow to a walk for the last steps.
            return makeAim({
                edge: base, end: base.point(stand), launchX: stand, side: dx > 0 ? 1 : -1, lift: 0,
                pace: pace * Math.min(1, 0.46 + 0.2 * Math.abs(dx) / h), intent: "trot",
            });
        }
        const step = first[goal];
        if (step < 0) return null;
        return this.route(rails[step], firstX[step], base.point(firstFrom[step]), base, world, energy, this.next());
    }
}
