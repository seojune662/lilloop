// What a character does with a thing besides standing on it: stare at it,
// pat it, swat at it, sit down on it, or take it as a hurdle. A port of the
// app's Swift (LoopCore: Interest). It adds nothing to how a body moves. It
// asks the same simulation to walk a few steps or to stand still a while,
// and tells the motor what the paw, the seat and the eyes are doing.

import { Rect, distance, groundID } from "./field.js";
import { Curiosity, draw, isBird, isCat, makeAim, wearsGear } from "./planner.js";

/// How much each kind of character cares about what is on the screen.
export class Temper {
    constructor(actor, stage = "adult") {
        let v = [0.3, 0.15, 0.3, 0.2, 0.15, 5.0];
        let r = [0.17, 0.36, 0.05, 1.0, 0.62, 0.86];
        this.swats = false;
        this.dangles = false;
        this.likesSmall = false;
        if (isBird(actor)) {
            v = [0.4, 0.3, 0, 0, 0.2, 5];
            r = [0.2, 0.36, 0, 0.5, 0.12, 0.62];
        } else if (actor === "original" && stage === "baby") {
            v = [0.75, 0.7, 0, 0, 0.12, 4.5];
            r = [0.3, 0.52, 0, 0.5, 0.2, 0.42];
        } else if (actor === "original" || wearsGear(actor)) {
            this.dangles = true;
            switch (actor) {
                case "football": v = [0.2, 0.06, 0.5, 0.65, 0.2, 6]; break;
                case "ninja": v = [0.2, 0.08, 0.35, 0.7, 0.2, 6]; break;
                case "robot": v = [0.4, 0.4, 0.3, 0.15, 0.15, 5]; break;
                case "astronaut": case "knight": case "firefighter": v = [0.3, 0.2, 0.4, 0.25, 0.15, 5.5]; break;
                default:
                    v = stage === "toddler" || stage === "child" ? [0.55, 0.5, 0.2, 0.15, 0.2, 5]
                        : stage === "senior" ? [0.35, 0.12, 0.6, 0.03, 0.1, 6]
                        : [0.3, 0.15, 0.5, 0.35, 0.18, 5.5];
            }
        } else {
            // Four legs.
            this.likesSmall = isCat(actor);
            this.swats = isCat(actor) || actor === "raccoon";
            r = [0.34, 0.6, 0, 0.52, 0.16, 0.5];
            switch (actor) {
                case "tabby": case "tuxedo": case "siamese": v = [0.6, 0.55, 0.5, 0.25, 0.4, 5.5]; break;
                case "rabbit": v = [0.4, 0.12, 0.3, 0.45, 0.15, 5]; break;
                case "panda": v = [0.4, 0.3, 0.6, 0.03, 0.1, 5.5]; break;
                default: v = [0.45, 0.3, 0.35, 0.2, 0.2, 5.5];
            }
        }
        [this.watches, this.touches, this.sits, this.hurdles, this.mounts, this.lull] = v;
        [this.near, this.far, this.low, this.high, this.rest, this.eye] = r;
    }
    cares(kind) {
        switch (kind) {
            case "button": return 1;
            case "icon": return this.likesSmall ? 1.05 : 0.9;
            case "slider": return this.likesSmall ? 1 : 0.8;
            case "field": return 0.6;
            case "text": return 0.55;
            default: return 0;
        }
    }
}

const glance = 1.2;
const ease = (x) => {
    const u = Math.max(0, Math.min(1, x));
    return u * u * (3 - 2 * u);
};
const fmod = (a, b) => a % b;

/// Every element that can be seen, whether or not anybody can stand on it.
function things(world) {
    const all = [];
    const screen = world.frame;
    for (const map of world.terrain.maps) {
        for (const element of map.elements) {
            if (!(element.usable && screen.containsRect(element.rect))) continue;
            const r = element.rect.insetBy(-2, -2);
            if (map.covers.some((c) => c.intersects(r))) continue;
            // The word on a button is the button.
            if (element.isCaption(map)) continue;
            all.push([element.kind, element.rect]);
        }
    }
    return all;
}
function find(subject, world) {
    return things(world).find(
        ([, r]) => Math.abs(r.minX - subject.minX) < 3 && Math.abs(r.maxY - subject.maxY) < 3 &&
            Math.abs(r.w - subject.w) < 6) ?? null;
}
/// A reading of the same edge may differ by a point from the last.
function same(now, base) {
    if (base.id.key === now.rail.key) return true;
    const frame = base.perch?.frame;
    if (!frame || now.rail.key === groundID.key) return false;
    return base.id.kind === now.rail.kind && distance(frame.origin, now.anchor) < 3;
}
/// Whether the side of a box stands between two places on an edge, low
/// enough to be walked into rather than passed in front of.
function walled(a, b, base, world, skip, body) {
    const sign = b > a ? 1 : -1, h = world.scale;
    return world.rails.some((other) => {
        if (!(other.id.key !== base.id.key && other.id.key !== skip.key && !other.isFloor &&
            other.y > base.y + 0.08 * h && other.y - base.y <= (body.jump + body.reach - 0.06) * h)) {
            return false;
        }
        const face = other.side(sign);
        if (face == null) return false;
        const bottom = sign > 0 ? other.climbLeft : other.climbRight;
        if (bottom == null || !(base.y + 0.64 * h > bottom)) return false;
        return (face - a) * sign > -0.3 * h && (b - face) * sign > -0.27 * h;
    });
}

export class Interest {
    constructor(actor, stage, seed) {
        /// Off until asked for, so a bare simulation plays as it always did.
        this.enabled = false;
        this.current = null;
        this.tally = new Map();
        this.hurdles = 0;
        this.temper = new Temper(actor, stage);
        this.state = BigInt.asUintN(64, BigInt(seed)) ^ 0x6c62272e07bb0142n;
        this.rested = 0;
        this.sprung = 0;
        this.seated = 0;
        this.pending = null;
        this.seen = [];
        this.ended = null;
        this.place = null;
        this.bound = null;
        this.runUp = null;
        this.headed = null;
        this.sought = 0;
    }
    next() {
        const [s, v] = draw(this.state);
        this.state = s;
        return v;
    }
    familiar(rect, time) {
        let most = 0;
        for (const memory of this.seen) {
            if (!(Math.abs(memory.rect.midX - rect.midX) < 6 && Math.abs(memory.rect.maxY - rect.maxY) < 6)) continue;
            most = Math.max(most, Math.max(0, 1 - (time - memory.at) / 28));
        }
        return most;
    }
    remember(rect, time) {
        this.seen = this.seen.filter(
            (m) => !(time - m.at > 28 || (Math.abs(m.rect.midX - rect.midX) < 6 && Math.abs(m.rect.maxY - rect.maxY) < 6)));
        if (this.seen.length >= 24) this.seen.shift();
        this.seen.push({ rect, at: time });
    }
    finish(time, whole) {
        const now = this.current;
        if (!now) return;
        this.current = null;
        this.ended = { what: now, at: time, whole };
        this.rested = Math.max(this.rested, time + this.temper.lull * (0.6 + 0.9 * this.next()));
    }
    begin(act, kind, subject, spot, p, base, face, time, seconds) {
        this.current = {
            act, kind, subject, point: spot, face, began: time, ends: time + seconds, rail: base.id, spot: p,
            anchor: base.perch ? base.perch.frame.origin : { x: 0, y: 0 },
        };
        this.tally.set(act, (this.tally.get(act) ?? 0) + 1);
        this.ended = null;
        this.remember(subject, time);
        return { stay: Math.min(seconds, glance), face };
    }

    /// Called where the planner would be asked for the next move. Returns
    /// `{stay, face}`, `{go}` or null.
    decide(p, base, facing, height, energy, world, time, body) {
        if (!this.enabled) return null;
        const h = world.scale, t = this.temper;
        const arrived = this.place !== base.id.key;
        this.place = base.id.key;
        const now = this.current;
        if (now) {
            // Asked again in the middle of it. Carry on if the thing is
            // still there.
            if (time < now.ends - 0.05 && same(now, base) && Math.abs(p.x - now.spot.x) < 0.2 * h &&
                (now.act === "sit" || find(now.subject, world) != null)) {
                return { stay: Math.min(now.ends - time, glance), face: now.face };
            }
            this.finish(time, time >= now.ends - 0.05);
        }
        const last = this.ended;
        if (last) {
            this.ended = null;
            if (last.whole && time - last.at < 0.9 && energy > 0.25) {
                const more = this.follow(last.what, p, base, facing, height, world, time, body);
                if (more) return more;
            }
        }
        const want = this.pending;
        if (want) {
            this.pending = null;
            if (want.rail === base.id.key && Math.abs(p.x - want.spot) < 0.2 * h && time < want.until) {
                const found = find(want.subject, world);
                const reach = found && this.contact(found[1], base, height, facing, p.x);
                if (reach) {
                    return this.begin(
                        want.act, found[0], found[1], reach.point, p, base, reach.face, time, this.seconds(want.act));
                }
            }
        }
        if (!(energy > 0.3)) return null;
        if (t.hurdles > 0 && time >= this.sprung) {
            // Having backed off for a run-up, it goes. Otherwise it is a
            // matter of fancy.
            let lined = this.runUp && time < this.runUp.until ? { rect: this.runUp.rect, draw: this.runUp.draw } : null;
            this.runUp = null;
            const goal = this.headed;
            if (goal && (time >= goal.until || base.id.key === goal.lane)) {
                if (lined == null && time < goal.until) lined = { rect: goal.rect, draw: goal.draw };
                this.headed = null;
            }
            if (lined != null || this.next() < t.hurdles * (0.45 + 0.55 * energy)) {
                const leap = this.hurdle(p, base, facing, energy, world, time, body, lined);
                if (leap) {
                    if (leap.after) {
                        this.runUp = { rect: leap.after.rect, until: time + 5, draw: leap.after.draw };
                        this.sprung = time + 0.3;
                    } else {
                        this.hurdles += 1;
                        this.sprung = time + 0.8;
                        // One may follow another in the same run. Going
                        // looking for the next can wait.
                        this.sought = Math.max(this.sought, time + 12);
                    }
                    return { go: leap.aim };
                }
            }
        }
        // Having got onto the button it set out for is reason enough,
        // whatever was done a moment ago.
        const invited = arrived && this.bound === base.id.key;
        if (arrived) this.bound = null;
        if (!(time >= this.rested || invited)) return null;
        const seat = this.sit(p, base, facing, height, energy, world, time);
        if (seat) return seat;
        const wish = this.attend(p, base, facing, height, world, time, body);
        if (wish) return wish;
        if (t.mounts > 0 && time >= this.rested && this.next() < t.mounts) {
            const hop = this.mount(p, base, energy, world, time, body);
            if (hop) return { go: hop };
        }
        if (t.hurdles > 0 && energy > 0.45 && time >= this.rested && time >= this.sought && this.headed == null &&
            this.next() < 1.2 * t.hurdles) {
            // Looked for, found or not, it is not looked for again at once.
            this.sought = time + 9 + 9 * this.next();
            const way = this.seek(p, base, energy, world, time, body);
            if (way) return { go: way };
        }
        return null;
    }
    seconds(act) {
        switch (act) {
            case "watch": return 1.3 + 1.3 * this.next();
            case "touch": return 2.1 + 1.5 * this.next();
            case "bat": return 1.9 + 1.5 * this.next();
            default: return 2.6 + 2.8 * this.next();
        }
    }
    /// What comes naturally after the thing that has just run its course.
    follow(done, p, base, facing, height, world, time, body) {
        const t = this.temper;
        switch (done.act) {
            case "watch": {
                // Having looked at it long enough, a paw goes out.
                if (!(t.touches > 0 && this.next() < 0.3 + 0.7 * t.touches)) return null;
                const found = find(done.subject, world);
                if (!found) return null;
                const act = t.swats ? "bat" : "touch";
                const spot = this.stand(found[1], p, base, height, facing, world.scale);
                if (spot == null) return null;
                return this.approach(act, found[0], found[1], spot, p, base, facing, height, world.scale, time, body);
            }
            case "touch":
            case "bat": {
                // And having had a go at the thing underfoot, it is sat on.
                const frame = base.perch?.frame;
                if (!(t.sits > 0 && frame && Math.abs(done.subject.maxY - base.y) < 1.5 &&
                    Math.abs(frame.minX - done.subject.minX) < 4 && this.next() < Math.min(0.6, 0.8 * t.sits))) {
                    return null;
                }
                return this.sit(p, base, facing, height, 0, world, time, true);
            }
            default:
                return null;
        }
    }

    sit(p, base, facing, height, energy, world, time, sure = false) {
        const t = this.temper;
        // A check box is something to stand on for a moment. To sit there
        // would be to sit on the head of a pin.
        const frame = base.perch?.frame;
        if (!(t.sits > 0 && frame && frame.w >= 0.2 * height)) return null;
        if (!sure) {
            if (!(time >= this.seated)) return null;
            let liking;
            switch (base.kind) {
                case "button": liking = 1; break;
                case "icon": liking = t.likesSmall ? 1 : 0.7; break;
                case "field": case "slider": liking = 0.6; break;
                case "text": case "separator": liking = 0.2; break;
                default: liking = 0.25;
            }
            const again = this.familiar(frame, time);
            // Tired legs sit sooner.
            if (!(this.next() < t.sits * liking * (1.1 - 0.6 * energy) * (1 - 0.8 * again))) return null;
        }
        if (t.dangles) {
            // Legs go over the edge. Whatever lies right under the seat
            // would be in the way of them.
            const under = world.impact({ x: p.x, y: base.y - 1 }, { x: p.x, y: world.ground.y }, base.id);
            if (!(base.y - (under ? under[0].y : world.ground.y) >= 0.3 * height)) return null;
        }
        const ahead = { x: p.x + facing * 0.6 * height, y: base.y + 0.3 * height };
        const pause = this.seconds("sit") * (1.3 - 0.4 * energy);
        const long = t.dangles ? Math.max(3.05, pause) : pause;
        this.seated = time + long + 16 + 14 * this.next();
        return this.begin("sit", base.kind, frame, ahead, p, base, facing, time, long);
    }

    /// Where a paw would meet the thing if the body stood at `x`, and
    /// which way the body would face. Null when it cannot.
    contact(rect, base, height, facing, x) {
        const t = this.temper;
        const low = base.y + t.low * height, high = base.y + t.high * height;
        // Standing on it: the spot just ahead of the feet.
        if (Math.abs(rect.maxY - base.y) < 1.5 && x >= rect.minX - 1 && x <= rect.maxX + 1) {
            const reach = t.near + 0.3 * (t.far - t.near);
            // Leave room for the paw. At the very corner the other end of
            // the same thing may be the more natural reach.
            const room = facing > 0 ? rect.maxX - x : x - rect.minX;
            const face = room < 0.6 * reach * height && rect.w - room > room + 0.09 * height ? -facing : facing;
            const ahead = x + face * reach * height;
            return { point: { x: Math.min(rect.maxX - 1, Math.max(rect.minX + 1, ahead)), y: rect.maxY }, face };
        }
        if (!(rect.maxY > low && rect.minY < high)) return null;
        const y = Math.min(rect.maxY - 1, Math.max(rect.minY + 1, base.y + t.rest * height));
        if (x < rect.minX - t.near * height * 0.6) {
            if (!(rect.minX - x <= t.far * height)) return null;
            return { point: { x: rect.minX, y }, face: 1 };
        }
        if (x > rect.maxX + t.near * height * 0.6) {
            if (!(x - rect.maxX <= t.far * height)) return null;
            return { point: { x: rect.maxX, y }, face: -1 };
        }
        // It floats in front of the body. Reach to the part of it that
        // lies the way the body faces.
        const ahead = x + facing * t.near * height;
        if (!(ahead >= rect.minX && ahead <= rect.maxX)) return null;
        return { point: { x: ahead, y }, face: facing };
    }
    /// The nearest place on this edge from which the thing can be reached.
    stand(rect, p, base, height, facing, h) {
        const t = this.temper;
        const middle = (t.near + t.far) * 0.5 * height;
        const spots = [p.x, rect.minX - middle, rect.maxX + middle];
        if (Math.abs(rect.maxY - base.y) < 1.5) spots.push(Math.min(rect.maxX - 2, Math.max(rect.minX + 2, p.x)));
        let best = null;
        for (const spot of spots) {
            if (!(base.contains(spot) && Math.abs(spot - p.x) < 2.8 * h)) continue;
            const turned = spot < rect.minX ? 1 : spot > rect.maxX ? -1 : facing;
            if (this.contact(rect, base, height, turned, spot) == null) continue;
            if (Math.abs(spot - p.x) < Math.abs((best ?? Infinity) - p.x)) best = spot;
        }
        return best;
    }
    /// Does it here, or walks the few steps first.
    approach(act, kind, rect, spot, p, base, facing, height, h, time, body) {
        if (Math.abs(spot - p.x) < 0.1 * h) {
            const turned = p.x < rect.minX ? 1 : p.x > rect.maxX ? -1 : facing;
            const reach = this.contact(rect, base, height, turned, p.x);
            if (!reach) return null;
            return this.begin(act, kind, rect, reach.point, p, base, reach.face, time, this.seconds(act));
        }
        this.pending = { act, kind, subject: rect, spot, rail: base.id.key, until: time + 6 };
        this.remember(rect, time);
        // A curious walk, not a sprint.
        return {
            go: makeAim({
                edge: base, end: base.point(spot), launchX: spot, side: spot > p.x ? 1 : -1, lift: 0,
                pace: body.run * 0.6, intent: "trot",
            }),
        };
    }
    attend(p, base, facing, height, world, time, body) {
        const t = this.temper;
        const roll = this.next();
        const hands = roll < t.touches;
        if (!(hands || roll < t.touches + t.watches * (1 - t.touches))) return null;
        const h = world.scale;
        let best = null;
        for (const [kind, rect] of things(world)) {
            const liking = t.cares(kind);
            if (!(liking > 0 && Math.abs(rect.midX - p.x) < 3.4 * h + rect.w / 2 && Math.abs(rect.midY - p.y) < 1.6 * h)) {
                continue;
            }
            const spot = this.stand(rect, p, base, height, facing, h);
            // A paw needs to get there. Eyes do not.
            if (hands && spot == null) continue;
            const walk = spot != null ? Math.abs(spot - p.x) / h : null;
            const away = Math.max(0, Math.abs(rect.midX - p.x) - rect.w / 2) / h;
            let score = liking - 0.3 * (walk ?? away) - 1.6 * this.familiar(rect, time) + 0.55 * this.next();
            if (t.likesSmall && rect.w < 0.5 * h) score += 0.2;
            if (Math.abs(rect.maxY - base.y) < 1.5) score += 0.1;
            if (score > (best ? best.score : 0.25)) best = { score, kind, rect, spot };
        }
        if (!best) return null;
        if (hands && best.spot != null) {
            return this.approach(
                t.swats ? "bat" : "touch", best.kind, best.rect, best.spot, p, base, facing, height, h, time, body);
        }
        // Stops where it is and looks.
        const middle = { x: Math.min(best.rect.maxX, Math.max(best.rect.minX, p.x)), y: best.rect.midY };
        const face = Math.abs(best.rect.midX - p.x) < 0.15 * h ? facing : best.rect.midX > p.x ? 1 : -1;
        return this.begin("watch", best.kind, best.rect, middle, p, base, face, time, this.seconds("watch"));
    }

    /// A button or an icon within a jump, to get on top of.
    mount(p, base, energy, world, time, body) {
        const t = this.temper, h = world.scale;
        const guide = new Curiosity(body, 1);
        let best = null;
        for (const edge of world.rails) {
            if (!(edge.id.key !== base.id.key && !edge.isFloor)) continue;
            const kind = edge.kind, r = edge.perch?.frame;
            if (!(kind && (kind === "button" || kind === "icon" || kind === "slider") && r)) continue;
            const x = (edge.low + edge.high) / 2;
            const away = distance(p, edge.point(x)) / h;
            if (!(away < 3.2 && this.familiar(r, time) < 0.2)) continue;
            const luck = this.next();
            const plan = guide.route(edge, x, p, base, world, energy, luck);
            if (!plan) continue;
            const score = t.cares(kind) - 0.25 * away + 0.4 * luck + (t.likesSmall && r.w < h ? 0.2 : 0);
            if (score > (best ? best.score : 0.2)) best = { score, plan, id: edge.id.key };
        }
        this.bound = best ? best.id : null;
        return best ? best.plan : null;
    }

    /// A low thing with no side to grip, standing on the way: a line of
    /// writing, an icon, a small button. Standing too close to it, the body
    /// first backs off for a run-up; `after` is then the thing it means to
    /// come back for.
    hurdle(p, base, facing, energy, world, time, body, only = null, dry = false) {
        if (body.wings) return null;
        const h = world.scale, cat = isCat(body.actor);
        const clear = Math.min(body.jump * (0.84 + energy * 0.16), (world.top - base.y) / h - 1.058);
        let best = null;
        for (const edge of world.rails) {
            if (!(edge.id.key !== base.id.key && !edge.isFloor)) continue;
            const r = edge.perch?.frame;
            if (!(r && (edge.side(1) == null || edge.side(-1) == null) && r.h >= 6)) continue;
            if (only && (Math.abs(r.minX - only.rect.minX) > 3 || Math.abs(r.maxY - only.rect.maxY) > 3)) continue;
            const rise = (edge.y - base.y) / h;
            // It has to stand in the way of the legs, and be low and short
            // enough to go over.
            if (!(rise > 0.045 && rise < Math.min(0.5, clear - 0.129) && r.minY < base.y + 0.3 * h &&
                r.minY > base.y - 0.12 * h && r.w < 1.7 * h)) {
                continue;
            }
            const side = r.midX > p.x ? 1 : -1;
            const near = side > 0 ? r.minX : r.maxX, far = side > 0 ? r.maxX : r.minX;
            const gap = (near - p.x) * side;
            if (!(gap > 0.05 * h && gap < 4.6 * h)) continue;
            // The same leap that was stepped back for. Failing that, a
            // harder or an easier one.
            const first = only ? only.draw : this.next();
            for (const luck of [first, fmod(first + 0.37, 1), fmod(first + 0.71, 1)]) {
                const pad = cat ? 0.38 : 0.235;
                const reach = 0.73 + 0.11 * luck + (cat ? 0.15 : 0);
                const launch = base.nearest(near - side * h * reach), land = base.nearest(far + side * h * reach);
                const span = side * (land - launch) / h;
                if (!(span > 0.8)) continue;
                // From here, or from a few steps further back.
                const ready = gap > 0.46 * h && (launch - p.x) * side > -0.084 * h;
                const back = base.nearest(launch - side * h * (0.7 + 0.5 * luck));
                if (!ready) {
                    if (!((launch - back) * side > 0.45 * h && Math.abs(back - p.x) < 2.6 * h &&
                        !walled(p.x, back, base, world, edge.id, body))) {
                        continue;
                    }
                }
                const start = ready ? p.x : back;
                const u = ((near - launch) * side / h - pad) / span, v = ((land - far) * side / h - pad) / span;
                const ratio = Math.min(4 * u * (1 - u), 4 * v * (1 - v));
                if (!(ratio > 0.15)) continue;
                const pace = body.run * (0.94 + 0.06 * energy);
                const needed = body.gravity * span * span / (8 * pace * pace * 1.38);
                const lift = Math.max((rise + (cat ? 0.175 : 0.128)) / ratio, needed);
                // A walk back costs a little breath. Leave room for that.
                if (!(lift < clear - (ready ? 0 : 0.03))) continue;
                let power = Math.min(clear, lift + 0.065 + 0.083 * luck) * h;
                // How high the soles are at `x` along the way over.
                const arc = (x) => {
                    const s = (x - launch) * side / (span * h);
                    return 4 * power * s * (1 - s);
                };
                // Nothing may stand in the way: neither the side of a box
                // on the run-up or in the air, nor a top the feet would
                // come down on before the landing.
                if (walled(start, launch, base, world, edge.id, body)) continue;
                const crowded = () => world.rails.some((other) => {
                    if (!(other.id.key !== edge.id.key && other.id.key !== base.id.key && !other.isFloor &&
                        other.y > base.y + 0.08 * h)) {
                        return false;
                    }
                    const above = other.y - base.y;
                    const face = other.side(side);
                    const bottom = side > 0 ? other.climbLeft : other.climbRight;
                    if (face != null && bottom != null && (face - launch) * side > 0 && (land - face) * side > 0) {
                        // Its side would be met below its top.
                        const y = arc(face - side * 0.27 * h);
                        if (y < above - 0.08 * h && base.y + y + 0.64 * h > bottom && above - y <= (body.reach + 0.05) * h) {
                            return true;
                        }
                    }
                    // Whatever reaches as far as the landing is landed on.
                    const middle = (launch + land) / 2;
                    const from = side > 0 ? Math.max(other.low, middle) : Math.min(other.high, middle);
                    const to = side > 0 ? Math.min(other.high, land) : Math.max(other.low, land);
                    if (!((to - from) * side > 0)) return false;
                    return arc(from) > above && arc(to) <= above;
                });
                if (crowded()) {
                    // A flatter leap may pass under what the higher one
                    // comes down on.
                    power = Math.min(clear, lift + 0.03) * h;
                    if (crowded()) continue;
                }
                const score =
                    (side === facing ? 0.4 : 0) - 0.14 * Math.abs(near - p.x) / h - 1.2 * this.familiar(r, time) +
                    0.5 * luck + (edge.kind === "text" ? 0.25 : 0) - (ready ? 0 : 0.35);
                if (!(score > (best ? best.score : -0.4))) continue;
                if (ready) {
                    best = {
                        score,
                        aim: makeAim({
                            edge: base, end: base.point(land), launchX: launch, side, lift: power, pace,
                            intent: "vault", obstacle: edge,
                        }),
                        after: null, rect: r, draw: luck,
                    };
                } else {
                    best = {
                        score,
                        aim: makeAim({
                            edge: base, end: base.point(back), launchX: back, side: -side, lift: 0,
                            pace: body.run * 0.7, intent: "trot",
                        }),
                        after: { rect: r, draw: luck }, rect: r, draw: luck,
                    };
                }
                break;
            }
        }
        if (!best) return null;
        if (best.after == null && !dry) this.remember(best.rect, time);
        return best;
    }

    /// An edge within a move from here with something low standing on it.
    seek(p, base, energy, world, time, body) {
        const h = world.scale;
        const guide = new Curiosity(body, 1);
        const cost = (lane) => Math.abs(lane.y - p.y) + Math.abs(lane.nearest(p.x) - p.x);
        const lanes = world.rails
            .filter((lane) => lane.width >= 1.5 * h && Math.abs(lane.y - p.y) < 2.4 * h &&
                Math.abs(lane.nearest(p.x) - p.x) < 4.2 * h)
            .sort((m, n) => cost(m) - cost(n));
        let best = null;
        for (const lane of lanes.slice(0, 8)) {
            for (const part of [0.08, 0.5, 0.92]) {
                const x = lane.low + lane.width * part;
                const leap = this.hurdle(lane.point(x), lane, part < 0.5 ? 1 : -1, energy, world, time, body, null, true);
                if (!leap) continue;
                // From where it would run, or from where it would first step back to.
                const start = leap.after == null ? x : leap.aim.end.x;
                const luck = this.next();
                let plan;
                if (lane.id.key === base.id.key) {
                    if (!(Math.abs(start - p.x) > 0.3 * h && !walled(p.x, start, base, world, base.id, body))) continue;
                    plan = makeAim({
                        edge: base, end: base.point(start), launchX: start, side: start > p.x ? 1 : -1, lift: 0,
                        pace: body.run * 0.7, intent: "trot",
                    });
                } else {
                    plan = guide.route(lane, start, p, base, world, energy, luck);
                    if (!plan) continue;
                }
                const away = distance(p, lane.point(start)) / h;
                const score = 0.5 * luck - 0.2 * away - 1.2 * this.familiar(leap.rect, time);
                if (score > (best ? best.score : -1.2)) {
                    best = { score, plan, lane: lane.id.key, rect: leap.rect, draw: leap.draw };
                }
            }
        }
        if (!best) return null;
        this.headed = { lane: best.lane, rect: best.rect, until: time + 9, draw: best.draw };
        return best.plan;
    }

    /// Called when the stage has been read again. False when the thing that
    /// was being looked at or touched is no longer there.
    revalidate(world, time) {
        if (this.pending && find(this.pending.subject, world) == null) this.pending = null;
        const now = this.current;
        if (!now || now.act === "sit") return true;
        if (find(now.subject, world) != null) return true;
        this.finish(time, false);
        return false;
    }

    /// Ends what the world has moved away from, and gives the motor the
    /// seat, the paw and the eyes for this step. Returns where to look.
    drive(motor, foot, height, support, busy, time) {
        motor.seat = 0;
        motor.reach = 0;
        const now = this.current;
        if (!now) return null;
        if (!(time < now.ends)) {
            this.finish(time, true);
            return null;
        }
        const base = support;
        if (!(!busy && base && same(now, base) && Math.abs(foot.x - now.spot.x) < 0.22 * height + 4 &&
            Math.abs(foot.y - now.spot.y) < 3 &&
            distance(base.perch ? base.perch.frame.origin : { x: 0, y: 0 }, now.anchor) < 3)) {
            this.finish(time, false);
            return null;
        }
        const t = time - now.began, left = now.ends - time, eye = this.temper.eye;
        const dx = (now.point.x - foot.x) / height, dy = (now.point.y - foot.y) / height;
        const look = Math.atan2(dy - eye, Math.max(0.2, Math.abs(dx)));
        switch (now.act) {
            case "sit":
                // Up again a moment before leaving.
                motor.seat = ease(left / 0.35);
                return null;
            case "watch":
                return look;
            case "touch": {
                // Out, then pat, pat, pat, and back.
                const weight = ease(t / 0.32) * ease(left / 0.3);
                const tempo = 0.59 + 0.093 * Math.sin(now.began * 2.33);
                const progress = Math.max(0, t - 0.32) / tempo;
                const beat = 0.5 - 0.5 * Math.cos(2 * Math.PI * progress + 0.34 * Math.sin(progress * 4.81));
                const away = 1 - beat;
                motor.reach = weight;
                motor.reachAt = { x: dx - now.face * 0.05 * away, y: dy + 0.04 * away };
                return look;
            }
            default: {
                // Three quick swats, a pause with the paw held back, again.
                const period = 0.263 + 0.037 * Math.sin(now.began * 2.13);
                const cycle = fmod(Math.max(0, t - 0.25), period * 3 + 0.47);
                const swatting = t > 0.25 && cycle < period * 3;
                const fraction = Math.min(3, cycle / period);
                const swing = swatting
                    ? 0.5 - 0.5 * Math.cos(2 * Math.PI * fraction + 0.32 * Math.sin(fraction * Math.PI)) : 0;
                const away = 1 - swing;
                motor.reach = ease(t / 0.2) * ease(left / 0.25) * (swatting ? 1 : 0.55);
                motor.reachAt = { x: dx - now.face * 0.079 * away, y: dy + 0.158 * away };
                return look;
            }
        }
    }
}

export { Rect };
