// A fixed-step dynamics world: gravity, momentum, footholds, a run-up, a
// jump, a grip on a lip, a toy thrown and fetched, a pole climbed. A port
// of the app's Swift (LoopCore: PlaySimulation). It knows nothing about the
// page, the clock on the wall or how often a frame is drawn. All memory is
// local to one play session.

import { canRide, launch } from "./ballplay.js";
import { Playfield, distance, lerp } from "./field.js";
import { Interest } from "./interest.js";
import { MotorControl, STEP, blendMotion, withoutPlayObjects } from "./motor.js";
import {
    Ability, Curiosity, catchX, grips, inOpenAir, isCat, makeAim, playsBall, runningJump, wearsGear,
} from "./planner.js";
import { PoleRide } from "./pole.js";

export { STEP };

function blendSample(a, b, f) {
    const result = { ...b };
    result.foot = lerp(a.foot, b.foot, f);
    result.height = a.height + (b.height - a.height) * f;
    if (a.ball && b.ball) result.ball = a.ball.interpolating(b.ball, f);
    else result.ball = f < 0.5 ? a.ball : b.ball;
    result.motion = blendMotion(a.motion, b.motion, f);
    if (a.shadow != null && b.shadow != null && Math.abs(b.shadow - a.shadow) < a.height * 0.3) {
        result.shadow = a.shadow + (b.shadow - a.shadow) * f;
    }
    return result;
}
const approach = (current, desired, amount) => current + Math.min(amount, Math.max(-amount, desired - current));
const clamp = (v, lo, hi) => Math.min(hi, Math.max(lo, v));

export class PlaySimulation {
    constructor(terrain, p, {
        seat = null, actor, stage = "adult", right = true, seed, velocity = { x: 0, y: 0 }, continuing = null,
    }) {
        const map = new Playfield(terrain);
        const ability = new Ability(actor, stage);
        this.world = map;
        this.ability = ability;
        this.stage = stage;
        /// What the visitor asked for, `{action, turn, at, until}`, the
        /// round of the toy game in progress and the pole being ridden.
        this.request = null;
        this.pass = null;
        this.ride = null;
        this.nextTrick = (playsBall(actor) || actor === "silk" || actor === "jet" ? 5 : 11) +
            Number(BigInt.asUintN(64, BigInt(seed)) % 7n);
        this.manualTurnUntil = 0;
        this.nextApproach = 0;
        this.looseBall = null;
        this.returns = 0;
        this.banks = 0;
        this.rides = 0;
        this.velocity = { ...velocity };
        this.time = 0;
        this.energy = 1;
        this.intent = "consider";
        this.arrivals = 0;
        this.decisions = 0;
        this.catches = 0;
        this.clearances = 0;
        this.releases = 0;
        this.tired = false;
        this.distracted = false;
        /// Where the pointer is. It steers the next choice and is never
        /// written anywhere.
        this.lure = null;
        this.lureSeen = null;
        this.chased = null;
        this.reachedLure = null;
        this.patience = 7.0;
        this.mind = new Curiosity(ability, seed);
        this.motor = new MotorControl(right);
        this.interest = new Interest(actor, stage, seed);
        // A body that was being moved by hand keeps the pose it had.
        if (continuing) this.motor.pose = withoutPlayObjects(continuing);
        this.aim = null;
        this.nextChoice = 0;
        this.chosenAt = 0;
        this.loading = 0;
        this.skip = null;
        this.remainder = 0;
        this.before = null;
        this.attached = false;
        this.liftOff = 0;
        this.attachedAt = 0;
        this.lastMoved = 0;
        this.followVelocity = { x: 0, y: 0 };
        this.followGoal = null;
        this.glanceAt = 0;
        this.noticeUntil = 0;
        this.noticeAgain = 0;
        this.attentionSide = 0;
        this.gaze = 0;
        this.settle = 0;
        this.gripTarget = null;
        this.catchHeight = 0;
        this.otherTarget = null;
        this.lastObserve = 0;
        this.aimSpeed = { x: 0, y: 0 };
        this.lastAimChange = -100.0;
        const base = (seat && map.rail(seat)) ||
            (p.y <= map.ground.y + 0.51 && this.velocity.y <= 0 ? map.ground : null);
        this.support = base;
        this.height = base ? base.headroom : map.scale;
        this.foot = base ? base.point(p.x)
            : { x: map.ground.nearest(p.x), y: Math.min(map.top - this.height, Math.max(p.y, map.ground.y)) };
        this.shadow = base ? base.y : null;
        this.nextChoice = 0.14 + 0.17 * this.mind.next();
        if (base) this.mind.remember(this.foot, base, this.time);
    }

    get h() {
        return this.world.scale;
    }
    get g() {
        return this.world.scale * this.ability.gravity;
    }
    get keen() {
        return this.lure != null && (this.reachedLure != null ? this.time - this.reachedLure < this.patience : true);
    }
    get occupied() {
        return this.pass != null || this.ride != null || this.request != null;
    }
    get following() {
        return this.keen && !this.occupied && this.time >= this.manualTurnUntil;
    }
    get isOnPole() {
        return this.ride != null;
    }
    get isPlayingCatch() {
        return this.pass != null;
    }
    get poleReach() {
        return Math.min(0.93, this.ability.reach);
    }
    get influenced() {
        return this.distracted || this.time < this.noticeUntil;
    }
    get isPursuing() {
        return this.lure != null && this.reachedLure == null;
    }
    get actor() {
        return this.ability.actor;
    }
    get target() {
        return this.aim ? this.aim.end : null;
    }
    get isClimbing() {
        return this.attached;
    }
    get motion() {
        return this.motor.pose;
    }
    get engagement() {
        return this.interest.current;
    }
    get isCurious() {
        return this.interest.enabled;
    }
    set isCurious(value) {
        this.interest.enabled = value;
    }
    /// Whether it does turns of its own between one move and the next.
    get isPlayful() {
        return this.interest.playful;
    }
    set isPlayful(value) {
        this.interest.playful = value;
    }
    /// Whether the visitor allows the rude ones.
    get isCheeky() {
        return this.interest.cheeky;
    }
    set isCheeky(value) {
        this.interest.cheeky = value;
    }
    /// The turn it is doing right now, if any.
    get antic() {
        return this.interest.turn ? this.interest.turn.antic : null;
    }
    get repertoire() {
        return this.interest.repertoire;
    }
    /// How many turns it has begun since the session began.
    get turns() {
        return this.interest.turns;
    }
    get current() {
        return {
            foot: { ...this.foot }, height: this.height, motion: { ...this.motor.pose }, shadow: this.shadow,
            airborne: this.support == null, ball: this.looseBall ? this.looseBall.copy() : null,
        };
    }
    get sample() {
        if (this.before) return blendSample(this.before, this.current, Math.min(1, this.remainder / STEP));
        return this.current;
    }

    /// The stage was read again. Supports that moved carry the body along;
    /// ones that vanished release its momentum.
    observe(terrain) {
        const world = this.world;
        if (!(!world.terrain.sameMaps(terrain) || world.scale !== terrain.field.height ||
            !world.frame.eq(terrain.field.visible) || world.ground.y !== terrain.floor)) {
            return;
        }
        const h0 = this.h;
        const map = new Playfield(terrain);
        const noticed = this.mind.notice(map, world, this.foot, this.support, this.time);
        if (noticed && this.support != null && this.loading === 0) {
            this.gaze = Math.atan2(noticed.y - this.foot.y - h0 * 0.43, Math.max(0.26 * h0, Math.abs(noticed.x - this.foot.x)));
            this.glanceAt = this.time + 0.44;
            if (this.aim == null && Math.abs(this.velocity.x) < 0.11 * h0 && Math.abs(noticed.x - this.foot.x) > 0.26 * h0) {
                this.motor.face = noticed.x > this.foot.x ? 1 : -1;
            }
        }
        const more = map.rails.length > world.rails.length;
        this.world = map;
        const h = this.h;
        if (this.ride) this.followPole(this.ride, map);
        if (!this.interest.revalidate(map, this.time)) this.nextChoice = Math.min(this.nextChoice, this.time + 0.18);
        const elapsed = Math.max(1.0 / 60, Math.min(0.15, this.time - this.lastObserve));
        this.lastObserve = this.time;
        const base = this.support;
        if (base) {
            const found = map.match(base, this.followGoal ? this.followGoal.x : this.foot.x);
            if (found && distance(this.foot, found[0].point(found[1])) < h * 0.96) {
                const [next, x] = found;
                const nextFoot = next.point(x);
                const old = this.followGoal ?? this.foot;
                this.support = next;
                if (distance(old, nextFoot) > 0.02) {
                    this.followGoal = nextFoot;
                    this.followVelocity = {
                        x: clamp((nextFoot.x - old.x) / elapsed, -3 * h, 3 * h),
                        y: clamp((nextFoot.y - old.y) / elapsed, -3 * h, 3 * h),
                    };
                    this.motor.balance(this.followVelocity.x / h * 0.74);
                    this.settle = Math.min(0.36, this.settle + 0.14);
                    this.nextChoice = Math.max(this.nextChoice, this.time + 0.22);
                    if (this.aim != null) {
                        this.aim = null;
                        this.loading = 0;
                    }
                    this.intent = "balance";
                }
            } else {
                this.detach();
            }
        }
        const obstacle = this.aim ? this.aim.obstacle : null;
        const op = obstacle ? obstacle.perch : null;
        if (obstacle && op && this.support != null) {
            // A run-up is still a decision. Once airborne, momentum is
            // conserved even if the thing vanishes.
            const matched = map.match(obstacle, op.foot.x);
            const now = matched && matched[0].perch ? matched[0].perch.frame : null;
            const moved = now
                ? distance(now.origin, op.frame.origin) + Math.abs(now.w - op.frame.w) + Math.abs(now.h - op.frame.h) > 0.042 * h
                : true;
            if (moved) {
                this.aim = null;
                this.loading = 0;
                this.nextChoice = this.time + 0.07;
                this.intent = "consider";
            }
        }
        if (this.aim && this.aim.edge) {
            const plan = { ...this.aim };
            const goal = plan.edge;
            const found = map.match(goal, plan.end.x);
            if (found) {
                const [next, x] = found;
                const delta = distance(plan.end, next.point(x));
                const side = next.side(plan.side);
                if ((grips(plan) && side == null) || (this.attached && delta > h * 0.22) || delta > h * 1.17) {
                    this.miss();
                } else {
                    if (grips(plan)) plan.lip = side;
                    const shift = { x: x - plan.end.x, y: next.y - plan.end.y };
                    if (Math.hypot(shift.x, shift.y) > 0.013 * h) {
                        // Only a short, repeatedly observed drift is
                        // extrapolated.
                        const speed = (v) => Math.max(-2.8 * h, Math.min(2.8 * h, v / elapsed));
                        const measured = { x: speed(shift.x), y: speed(shift.y) };
                        this.aimSpeed = this.time - this.lastAimChange < 0.165
                            ? lerp(this.aimSpeed, measured, 0.54) : { x: 0, y: 0 };
                        this.lastAimChange = this.time;
                    }
                    plan.edge = next;
                    const oldEndX = this.aim ? this.aim.end.x : x;
                    plan.end = next.point(x);
                    if (this.support) plan.launchX = this.support.nearest(plan.launchX + x - oldEndX);
                    this.aim = plan;
                }
            } else {
                this.miss();
            }
        }
        if ((more || noticed != null) && this.support != null && !this.attached && this.loading === 0 &&
            this.time - this.chosenAt > 0.6) {
            // A new object can divert a walk but cannot reverse a jump.
            if ((this.aim && this.aim.intent === "trot") || (this.aim == null && this.intent !== "recover")) {
                this.aim = null;
                this.nextChoice = Math.min(this.nextChoice, this.time + 0.19);
            }
        }
    }

    /// A stalled display never advances seconds of action in one frame.
    advance(elapsed) {
        if (!(Number.isFinite(elapsed) && elapsed > 0)) return;
        this.remainder += Math.min(0.25, elapsed);
        while (this.remainder + 1e-10 >= STEP) {
            this.before = this.current;
            this.tick(STEP);
            this.remainder = Math.max(0, this.remainder - STEP);
        }
    }

    /// A pointer nearby is enough to be acknowledged. Habituation keeps a
    /// resting pointer from freezing the play.
    acknowledge(side, touch = false) {
        if (!(side !== 0 || touch)) return;
        if (!(this.time >= this.noticeAgain || touch)) return;
        this.noticeUntil = this.time + (touch ? 1.17 : 0.52);
        this.noticeAgain = this.time + (touch ? 2.8 : 3.6);
        this.attentionSide = side === 0 ? this.motor.face : side > 0 ? 1 : -1;
        if (touch) {
            this.interest.poke(this.time);
            this.motor.impact(1.14);
            this.motor.balance(0.85 * this.attentionSide);
            this.energy = Math.min(1, this.energy + 0.07);
        }
    }

    /// A push at the shoulders. The same notice as a touch, with a sway
    /// the body has to catch.
    shove(side) {
        this.acknowledge(side, true);
        this.motor.balance(2.3 * this.attentionSide);
    }

    /// One turn of the repertoire, by name, where it stands. False when it
    /// cannot just now.
    perform(name) {
        const base = this.support;
        if (!(!this.occupied && base && !this.attached && this.loading === 0 && Math.abs(this.velocity.x) < 0.6 * this.h)) {
            return false;
        }
        const seconds = this.interest.beginTurn(name, this.foot, base, this.motor.face, this.time);
        if (seconds == null) return false;
        this.aim = null;
        this.chosenAt = this.time;
        this.intent = "investigate";
        this.nextChoice = this.time + seconds;
        return true;
    }

    /// A jump asked for by the visitor is an impulse in the same world.
    jump() {
        const h = this.h;
        if (this.ride) {
            this.detach();
            this.velocity = { x: -this.motor.face * 1.08 * h, y: h };
            this.aim = null;
            return true;
        }
        if (!(this.support != null && this.world.top - this.foot.y - this.height > 0.12 * h)) return false;
        this.request = null;
        if (!this.looseBall) this.pass = null;
        this.manualTurnUntil = 0;
        const lift = Math.min(this.ability.jump * h * 0.89, this.world.top - this.foot.y - this.height);
        this.velocity.y = Math.sqrt(2 * this.g * lift);
        this.velocity.x += this.motor.face * 0.32 * h;
        this.liftOff = this.time;
        this.support = null;
        this.aim = null;
        this.loading = 0;
        this.followGoal = null;
        this.intent = "jump";
        return true;
    }

    detach() {
        const h = this.h;
        this.ride = null;
        this.releases += 1;
        this.aimSpeed = { x: 0, y: 0 };
        this.lastAimChange = -100;
        if (this.support != null) {
            this.velocity.x += Math.min(2 * h, Math.max(-2 * h, this.followVelocity.x));
            this.velocity.y = Math.min(1.3 * h, Math.max(-2 * h, this.followVelocity.y));
        }
        this.attached = false;
        this.support = null;
        this.loading = 0;
        this.skip = null;
        this.liftOff = this.time;
        this.followGoal = null;
        this.followVelocity = { x: 0, y: 0 };
        this.gripTarget = null;
        this.otherTarget = null;
        this.intent = "descend";
        this.aim = this.mind.refuge(this.foot, this.velocity, this.world, this.time);
    }

    miss() {
        const plan = this.aim;
        if (plan) this.mind.remember(plan.end, plan.edge, this.time, true);
        this.aim = null;
        this.loading = 0;
        if (this.support == null) {
            this.detach();
        } else {
            this.nextChoice = this.time + 0.15;
            this.intent = "consider";
        }
    }

    landed(edge, x) {
        const h = this.h, plan = this.aim;
        if (plan && plan.obstacle && plan.obstacle.perch) {
            const obstacle = plan.obstacle, r = obstacle.perch.frame;
            const cleared = plan.side > 0 ? x > r.maxX : x < r.minX;
            this.mind.remember(obstacle.point(r.midX), obstacle, this.time, !cleared);
            if (cleared) this.clearances += 1;
        }
        if (plan && plan.edge && plan.edge.id.key !== edge.id.key) {
            this.mind.remember(plan.end, plan.edge, this.time, true);
        }
        const force = Math.abs(this.velocity.y) / h;
        this.motor.impact(force);
        this.support = edge;
        this.foot = edge.point(x);
        this.velocity.x *= Math.min(0.89, edge.width / h);
        this.velocity.y = 0;
        this.attached = false;
        this.skip = null;
        this.gripTarget = null;
        this.otherTarget = null;
        this.arrivals += 1;
        this.mind.landed(this.foot, edge, this.time, h);
        this.aim = null;
        this.intent = "balance";
        this.settle = Math.min(0.35, 0.09 + force * 0.018);
        const curious = isCat(this.ability.actor) && edge.width < h && this.mind.next() > 0.42;
        this.nextChoice = this.time + this.settle + this.mind.next() * (this.isPursuing ? 0.16 : curious ? 1.45 : 0.42);
        this.gaze = Math.min(0.6, Math.max(-0.8, 0.5 - force * 0.14));
        this.glanceAt = this.time + 0.24;
    }

    choose(base) {
        const h = this.h, mind = this.mind, motor = this.motor;
        this.decisions += 1;
        this.aimSpeed = { x: 0, y: 0 };
        this.lastAimChange = -100;
        if (this.energy < 0.19) {
            this.intent = "recover";
            this.nextChoice = this.time + 1.75 + 1.9 * mind.next();
            return;
        }
        if (this.spontaneous(base)) return;
        this.chased = this.following ? this.lure : null;
        const answer = this.interest.react(
            this.foot, base, motor.face, this.height, this.energy, this.world, this.time, this.ability);
        if (answer) {
            // The visitor touched it a moment ago, and it has an answer.
            if (answer.stay != null) {
                motor.face = answer.face;
                this.chosenAt = this.time;
                this.intent = "investigate";
                this.nextChoice = this.time + answer.stay;
                return;
            }
            this.aim = answer.go;
        } else if (this.lure && this.following) {
            const lure = this.lure;
            this.aim = mind.pursue(lure, this.foot, base, this.energy, this.world, this.time);
            if (this.aim == null) {
                // As near as the footholds allow. Stay a while and watch it.
                if (this.reachedLure == null) {
                    this.reachedLure = this.time;
                    this.patience = 3 + 4 * mind.next();
                }
                this.chosenAt = this.time;
                this.intent = "investigate";
                this.nextChoice = this.time + 0.35 + 0.5 * mind.next();
                if (Math.abs(lure.x - this.foot.x) > 0.2 * h) motor.face = lure.x > this.foot.x ? 1 : -1;
                return;
            }
            // A way that was closed by a failed jump has opened again.
            this.reachedLure = null;
        } else {
            // With a moment to spare it may sit down, go and pat something,
            // or take a line of writing as a hurdle. Otherwise the planner.
            const wish = this.interest.decide(
                this.foot, base, motor.face, this.height, this.energy, this.world, this.time, this.ability);
            if (wish && wish.stay != null) {
                motor.face = wish.face;
                this.chosenAt = this.time;
                this.intent = "investigate";
                this.nextChoice = this.time + wish.stay;
                return;
            } else if (wish && wish.go) {
                this.aim = wish.go;
            } else {
                this.aim = mind.choose(this.foot, base, motor.face, this.energy, this.world, this.time, this.lure);
            }
        }
        this.chosenAt = this.time;
        this.lastMoved = this.time;
        const aim = this.aim;
        if (!aim) {
            this.intent = "investigate";
            this.nextChoice = this.time + 0.61;
            return;
        }
        const delta = aim.launchX - this.foot.x;
        this.intent = Math.abs(delta) > 0.18 * h ? "trot" : aim.intent;
        motor.face = Math.abs(delta) > 0.095 * h ? (delta > 0 ? 1 : -1) : aim.side;
    }

    groundStep(dt, base) {
        const h = this.h, motor = this.motor, ability = this.ability;
        // Inertia belongs to the moving support.
        this.followVelocity.x *= Math.exp(-14 * dt);
        this.followVelocity.y *= Math.exp(-14 * dt);
        if (this.followGoal) {
            const goal = this.followGoal;
            const t = Math.min(1, dt * 32);
            const gap = distance(this.foot, goal);
            this.foot = gap < 0.4 ? { ...goal } : lerp(this.foot, goal, t);
            if (this.foot.x === goal.x && this.foot.y === goal.y) this.followGoal = null;
            this.velocity = { x: 0, y: 0 };
            return 0;
        }
        const played = this.playStep(dt, base);
        if (played != null) return played;
        if (this.following && this.loading === 0 && this.time - this.chosenAt > 0.2 && this.lure &&
            (this.chased ? distance(this.chased, this.lure) > 0.4 * h : true)) {
            // The pointer went somewhere else. Turn the run towards it
            // without stopping first.
            this.aim = null;
            this.nextChoice = Math.min(this.nextChoice, this.time);
        }
        if (!this.occupied && this.aim == null && this.time >= this.nextChoice && !this.influenced && this.settle === 0) {
            this.choose(base);
        }
        if (this.influenced && !this.occupied && this.loading === 0 && this.time >= this.manualTurnUntil) {
            if (this.time < this.noticeUntil && Math.abs(this.velocity.x) < 0.29 * h && this.interest.turn == null) {
                motor.face = this.attentionSide;
            }
            this.aim = null;
            this.nextChoice = Math.max(this.nextChoice, this.time + 0.24);
            this.intent = "investigate";
        }
        let desired = 0;
        const plan = this.aim;
        if (plan) {
            const delta = plan.launchX - this.foot.x, gap = Math.abs(delta);
            const sign = delta > 0 ? 1 : -1;
            const aligned = Math.cos(motor.pose.heading) * motor.face;
            const pace = plan.pace * h * (this.tired ? 0.73 : 1);
            const running = runningJump(plan) && this.velocity.x * plan.side > 0.69 * h && sign === plan.side;
            if (running && gap < 0.128 * Math.abs(this.velocity.x)) {
                // Compress over the last planted stride, keeping momentum.
                this.loading += dt;
                desired = this.velocity.x;
                this.intent = plan.intent;
                if (gap < Math.max(0.018 * h, Math.abs(this.velocity.x) * dt) || this.loading >= 0.137) {
                    this.launch(plan, base);
                    return 0;
                }
            } else if (gap > 0.065 * h && this.loading === 0) {
                motor.face = sign;
                if (aligned > 0.26) {
                    const brake = runningJump(plan) && sign === plan.side ? pace : Math.sqrt(2 * 9.3 * h * gap);
                    desired = Math.min(brake, pace) * sign;
                }
                if (Math.abs(this.velocity.x) > 0.16 * h) this.lastMoved = this.time;
                if (this.time - this.lastMoved > 0.86 || this.time - this.chosenAt > 14) this.miss();
            } else if (plan.intent === "trot") {
                if (Math.abs(this.velocity.x) < h * 0.34) {
                    this.mind.remember(this.foot, base, this.time);
                    this.aim = null;
                    this.intent = "investigate";
                    this.nextChoice = this.time + 0.22 + 0.81 * this.mind.next();
                }
            } else {
                motor.face = plan.side;
                this.intent = plan.intent;
                if (Math.cos(motor.pose.heading) * plan.side > 0.72) {
                    this.loading += dt;
                    const preload = plan.intent === "descend" ? 0.065 : 0.126 + 0.038 * plan.lift / h;
                    if (this.loading >= preload) {
                        this.launch(plan, base);
                        return 0;
                    }
                }
            }
        }
        const decel = desired === 0 || desired * this.velocity.x <= 0 || Math.abs(desired) < Math.abs(this.velocity.x);
        this.velocity.x = approach(this.velocity.x, desired, (decel ? 12.8 : 6.5) * h * dt);
        const old = this.foot.x;
        const next = base.nearest(old + this.velocity.x * dt);
        if ((next === base.low && this.velocity.x < 0) || (next === base.high && this.velocity.x > 0)) {
            if (Math.abs(this.velocity.x) > 0.5 * h) motor.balance(this.velocity.x / h);
            this.velocity.x = 0;
        }
        // A raised box on the current floor has a solid side when its top
        // is within a jump and an arm's length.
        const impact = Math.abs(next - old) > 0.001
            ? this.sideHit(this.foot, { x: next, y: this.foot.y }, (ability.jump + ability.reach - 0.06) * h)
            : null;
        if (impact) {
            this.foot = { x: base.nearest(impact.x), y: this.foot.y };
            const side = impact.edge.side(impact.sign);
            if (side != null) {
                const endX = impact.edge.nearest(side + impact.sign * 0.34 * h);
                const high = impact.edge.y - this.foot.y;
                const grip = high > h * Math.min(0.84, ability.jump - 0.2);
                this.aim = makeAim({
                    edge: impact.edge, end: impact.edge.point(endX), launchX: this.foot.x, lip: grip ? side : null,
                    side: impact.sign, lift: Math.min(ability.jump * h, high + (grip ? -0.53 : 0.18) * h),
                    pace: ability.run, intent: grip ? "climb" : "jump",
                });
                this.loading = 0;
                this.chosenAt = this.time;
                motor.face = impact.sign;
            }
            this.velocity.x = 0;
        } else {
            this.foot = { x: next, y: this.foot.y };
        }
        return Math.abs(this.foot.x - old) / h;
    }

    launch(plan, base) {
        const h = this.h, g = this.g, ability = this.ability;
        const impulse = Math.max(
            0, Math.min(plan.lift, this.world.top - this.foot.y - Math.min(this.height, plan.edge ? plan.edge.headroom : this.height)));
        this.velocity.y = Math.sqrt(2 * g * impulse);
        const gap = plan.end.y - this.foot.y;
        const duration = Math.max(0.14, this.velocity.y / g + Math.sqrt(2 * Math.max(0, impulse - gap) / g));
        const run = ability.run * h;
        if (grips(plan)) {
            const t = Math.max(0.14, this.velocity.y / g * 0.88);
            this.velocity.x = Math.min(1.25 * run, Math.max(-1.25 * run, (catchX(plan, h) - this.foot.x) / t));
        } else if (plan.intent === "fly") {
            this.velocity.y = Math.min(3.5 * h, Math.max(1.52 * h, gap * 1.92));
            this.velocity.x = Math.min(run, Math.max(-run, (plan.end.x - this.foot.x) * 2.2));
        } else {
            this.velocity.x = Math.min(1.32 * run, Math.max(-1.32 * run, (plan.end.x - this.foot.x) / duration));
        }
        if (plan.end.y < this.foot.y - 0.5) this.skip = base.id;
        this.support = null;
        this.loading = 0;
        this.liftOff = this.time;
        this.followVelocity = { x: 0, y: 0 };
        this.energy = Math.max(0, this.energy - 0.038 - 0.038 * impulse / h);
    }

    /// It does not scale walls. A side is solid only where its lip can be
    /// gripped from here. A taller one is backdrop: the body passes in
    /// front of it.
    sideHit(a, b, reach) {
        const h = this.h;
        const sign = b.x > a.x ? 1 : -1;
        const margin = 0.27 * h;
        if (!(Math.abs(b.x - a.x) > 0.0001)) return null;
        let nearest = null;
        for (const edge of this.world.rails) {
            if (!(!edge.isFloor && (this.skip == null || edge.id.key !== this.skip.key) &&
                edge.y > Math.min(a.y, b.y) + h * 0.08)) {
                continue;
            }
            const face = edge.side(sign);
            if (face == null) continue;
            const x = face - sign * margin;
            if (!((a.x - x) * sign <= 0.0001 && (b.x - x) * sign >= 0 &&
                Math.abs(a.x - x) < (nearest ? Math.abs(a.x - nearest.x) : Infinity))) {
                continue;
            }
            const y = a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x);
            const base = sign > 0 ? edge.climbLeft : edge.climbRight;
            if (!(y < edge.y - h * 0.08 && y + 0.64 * h > (base ?? edge.y) && edge.y - y <= reach)) continue;
            nearest = { edge, x, sign };
        }
        return nearest;
    }

    beginClimb(plan) {
        const h = this.h;
        if ((plan.edge ? plan.edge.id.key : null) !== (this.aim && this.aim.edge ? this.aim.edge.id.key : null)) {
            // An intervening lip can intercept the jump. Remember that the
            // intended destination was missed.
            const intended = this.aim;
            if (intended && intended.edge) this.mind.remember(intended.end, intended.edge, this.time, true);
            this.aimSpeed = { x: 0, y: 0 };
            this.lastAimChange = -100;
        }
        const up = Math.max(-0.12 * h, Math.min(this.ability.climb * h, this.velocity.y));
        this.velocity = { x: 0, y: up };
        this.support = null;
        this.attached = true;
        this.attachedAt = this.time;
        this.catches += 1;
        this.loading = 0;
        this.skip = null;
        this.aim = plan;
        this.intent = plan.intent;
        this.motor.face = plan.side;
        this.catchHeight = this.foot.y;
        this.motor.balance(0.83 * plan.side);
    }

    get targetDrift() {
        const confidence = Math.exp(-Math.max(0, this.time - this.lastAimChange - 0.05) * 18);
        return { x: this.aimSpeed.x * confidence, y: this.aimSpeed.y * confidence };
    }

    ascend(dt, plan) {
        const h = this.h, ability = this.ability;
        const lip = plan.lip;
        if (lip == null) {
            this.detach();
            return;
        }
        const remaining = (plan.end.y - this.foot.y) / h;
        const grip = ability.reach;
        const rate = ability.climb * h * (0.72 + 0.28 * this.energy) * (this.tired ? 0.79 : 1);
        // Alternating loads drive the body upward. The paws stay on the
        // lip between catches.
        const effort = 0.89 + 0.21 * Math.sin(this.motor.pose.stride * 4 * Math.PI);
        const drift = this.targetDrift;
        const desiredY = Math.min(rate, Math.max(0.23 * h, remaining * 4.5 * h));
        const rise = remaining <= 0 ? Math.max(-2.6 * h, remaining * h * 21.6) : desiredY * effort;
        this.velocity.y = approach(this.velocity.y, rise + drift.y, 10.3 * h * dt);
        const pull = Math.max(0, Math.min(1, (0.47 - remaining) / 0.405));
        const ease = pull * pull * (3 - 2 * pull);
        const aimX = catchX(plan, h) + (plan.end.x - catchX(plan, h)) * ease;
        const desiredX = drift.x + Math.min(2.4 * h, Math.max(-2.4 * h, 12.8 * (aimX - this.foot.x)));
        this.velocity.x = approach(this.velocity.x, desiredX, 14.2 * h * dt);
        const fx = this.foot.x + this.velocity.x * dt;
        const nextY = this.foot.y + this.velocity.y * dt;
        this.foot = { x: fx, y: remaining >= 0 ? Math.min(plan.end.y, nextY) : Math.max(plan.end.y, nextY) };
        const nextHold = (phase) => {
            const step = h * 0.43;
            const along = (this.foot.y - this.catchHeight) / step + phase;
            const plant = Math.floor(along);
            const u = Math.max(0, Math.min(1, (along - plant - 0.51) / 0.49));
            // Both paws arrive at the first hold.
            const reachY = this.catchHeight + grip * h + Math.max(0, plant - phase + u * u * (3 - 2 * u)) * step;
            const top = plan.end.y;
            const free = reachY < top ? 0.064 * h * Math.sin(u * Math.PI) : 0;
            return { x: lip - plan.side * free, y: Math.min(top, reachY) };
        };
        this.gripTarget = nextHold(0);
        this.otherTarget = nextHold(0.5);
        const edge = plan.edge;
        if (edge && Math.abs(this.foot.y - plan.end.y) < 0.014 * h && Math.abs(this.foot.x - plan.end.x) < 0.039 * h &&
            edge.contains(this.foot.x, 0.009 * h)) {
            this.velocity.x -= drift.x;
            this.velocity.y = -0.87 * h;
            this.landed(edge, this.foot.x);
        } else if (this.time - this.attachedAt > 3.0 + this.world.frame.h / Math.max(1, rate) * 1.7) {
            this.miss();
        }
    }

    airStep(dt) {
        const h = this.h, g = this.g, ability = this.ability, world = this.world, motor = this.motor;
        const before = { ...this.foot };
        let ay = -g;
        const run = ability.run * h;
        const flying = this.aim != null && this.aim.intent === "fly";
        const plan = this.aim;
        if (plan) {
            const dx = plan.end.x - this.foot.x, dy = plan.end.y - this.foot.y;
            const drift = this.targetDrift;
            if (flying) {
                const away = Math.abs(dx) / h;
                const cruise = Math.min(world.top - this.height * 1.03, plan.end.y + h * Math.min(0.55, away * 0.91));
                const goalY = Math.min(2.77 * h, Math.max(-2.95 * h, 4.83 * (cruise - this.foot.y) + drift.y));
                const beat = Math.sin(2 * Math.PI * motor.pose.flutter);
                ay = Math.min(1.38 * g, Math.max(-g, 9 * (goalY - this.velocity.y) + 0.19 * g * beat));
                this.velocity.x = approach(this.velocity.x, Math.min(run, Math.max(-run, dx * 4.8 + drift.x)), dt * 9 * h);
                if (away < 0.29 && Math.abs(dy) < h * 0.31 && this.velocity.y < 0.07 * h) ay = -g * 0.46;
                if (inOpenAir(plan) && away < 0.37 && Math.abs(dy) < 0.64 * h) {
                    this.mind.remember(this.foot, null, this.time);
                    // Keep the current velocity through the bank.
                    this.aim = this.mind.refuge(this.foot, this.velocity, world, this.time);
                    if (this.aim) {
                        motor.face = this.aim.side;
                        this.aim.intent = "fly";
                        this.liftOff = this.time;
                    }
                    this.intent = this.aim ? this.aim.intent : "descend";
                }
                if (this.time - this.liftOff > 2 + 1.6 * world.frame.w / run + world.frame.h / (2 * h)) this.miss();
            } else if (grips(plan) && plan.lip != null) {
                const lip = plan.lip;
                const x = catchX(plan, h);
                const horizontal = (x - this.foot.x) * plan.side;
                // The paws take the lip itself, never the face below it.
                const inReach = dy <= (ability.reach + 0.05) * h;
                const reachable = horizontal >= -0.14 * h && horizontal < 0.57 * h && dy > h * 0.13 && inReach;
                if (reachable) {
                    this.gripTarget = { x: lip, y: Math.min(plan.end.y, this.foot.y + ability.reach * h) };
                    if (horizontal < 0.055 * h && (this.velocity.y < 1.9 * h || dy < 0.58 * h)) {
                        this.beginClimb(plan);
                        return;
                    }
                }
                const goal = Math.min(1.25 * run, Math.max(-1.25 * run, (x - this.foot.x) / Math.max(0.06, this.velocity.y / g)));
                this.velocity.x = approach(this.velocity.x, goal, dt * h * 5.2);
            } else {
                const t = this.velocity.y / g + Math.sqrt(Math.max(0, this.velocity.y * this.velocity.y - 2 * g * dy)) / g;
                if (t > 0.02) {
                    const lead = drift.x * Math.min(1, 0.32 / t);
                    const goal = Math.max(-run * 1.38, Math.min(run * 1.38, dx / t + lead));
                    this.velocity.x = approach(this.velocity.x, goal, dt * h * 3.7);
                }
            }
        }
        const foot = { x: this.foot.x + this.velocity.x * dt, y: this.foot.y + this.velocity.y * dt + 0.5 * ay * dt * dt };
        this.foot = foot;
        this.velocity.y = Math.max(-8.6 * h, this.velocity.y + ay * dt);
        const aimEdge = this.aim ? this.aim.edge : null;
        const crown = world.top - Math.min(this.height, aimEdge ? aimEdge.headroom : this.height);
        if (foot.y > crown) {
            foot.y = Math.max(world.ground.y, crown);
            this.velocity.y = Math.min(this.velocity.y, 0);
        }
        const left = Math.min(before.x, world.ground.low), right = Math.max(before.x, world.ground.high);
        if (foot.x < left || foot.x > right) {
            foot.x = Math.max(left, Math.min(right, foot.x));
            if (!(this.aim && inOpenAir(this.aim))) {
                this.velocity.x = -0.53 * this.velocity.x;
                motor.face = this.velocity.x > 0 ? 1 : -1;
                motor.balance(this.velocity.x / h);
            }
        }
        // Feet that will be above the lip by the time they are over it are
        // not stopped short of the corner.
        const clears = (lip) => {
            const t = 0.27 * h / Math.max(1, Math.abs(this.velocity.x));
            return lip <= 0.24 * h && this.velocity.y > 0 && this.velocity.y * t - 0.5 * g * t * t > lip;
        };
        const order = this.request;
        if (order && order.action === "pole" && this.velocity.y >= 0) {
            // On the way up past the line it was asked to climb.
            const handY = foot.y + this.poleReach * h;
            const line = world.poles.find(
                (pole) => Math.abs(pole.x - foot.x) < 0.4 * h && handY >= pole.rect.minY + 0.08 * h &&
                    handY < pole.rect.maxY && (order.at ? Math.abs(order.at.x - pole.x) <= 18 : true));
            if (line && this.catchPole(line, foot.x < line.x ? 1 : -1)) return;
        }
        const hit = !flying ? this.sideHit(before, foot, (ability.reach + 0.05) * h) : null;
        if (hit && !clears(hit.edge.y - foot.y)) {
            foot.x = hit.x;
            const face = hit.edge.side(hit.sign);
            if (face != null && hit.edge.y - foot.y > 0.24 * h && this.velocity.y > -3.5 * h) {
                const end = hit.edge.point(face + hit.sign * 0.34 * h);
                this.beginClimb(makeAim({
                    edge: hit.edge, end, launchX: before.x, lip: face, side: hit.sign, lift: 0, pace: ability.run,
                    intent: "climb",
                }));
                return;
            }
            this.velocity.x *= -0.17;
        }
        const struck = world.impact(before, foot, this.skip);
        if (struck) {
            this.landed(struck[0], struck[1]);
        } else if (foot.y <= world.ground.y && this.velocity.y <= 0) {
            this.landed(world.ground, foot.x);
        }
    }

    tick(dt) {
        const mind = this.mind, motor = this.motor;
        this.time += dt;
        const h = this.h;
        if (this.lure) {
            // A hand resting on the mouse is not a new destination.
            if (this.lureSeen ? distance(this.lureSeen, this.lure) > 0.3 * h : true) {
                this.lureSeen = this.lure;
                this.reachedLure = null;
            }
        } else {
            // Going back to exploring can divert a run, but must not
            // interrupt a committed takeoff or release a grip.
            if (this.chased != null && this.support != null && this.loading === 0 && !this.attached) {
                this.aim = null;
                this.nextChoice = Math.min(this.nextChoice, this.time);
            }
            this.lureSeen = null;
            this.reachedLure = null;
            this.chased = null;
        }
        this.settle = Math.max(0, this.settle - dt);
        if (this.pass) this.advancePass(dt);
        const oldFoot = this.foot;
        let traveled = 0;
        if (this.support) {
            traveled = this.groundStep(dt, this.support);
        } else if (this.ride) {
            this.rideStep(dt);
        } else if (this.attached && this.aim) {
            this.ascend(dt, this.aim);
        } else {
            this.gripTarget = null;
            this.otherTarget = null;
            this.airStep(dt);
        }
        const world = this.world, aim = this.aim, foot = this.foot;
        const resting = this.support != null && Math.abs(this.velocity.x) < h * 0.05 && this.loading === 0;
        const cost = this.attached ? 0.083
            : aim && aim.intent === "fly" ? 0.052 : 0.019 + Math.abs(this.velocity.x) / h * 0.015;
        this.energy = Math.min(
            1, Math.max(0, this.energy + dt * (resting ? (this.intent === "recover" ? 0.33 : 0.122) : -cost * (this.tired ? 1.75 : 1))));
        if (this.time > this.glanceAt) {
            this.glanceAt = this.time + 0.43 + 0.75 * mind.next();
            this.gaze = mind.next() * 1.28 - 0.44;
        }
        if (aim) {
            const delta = Math.abs(aim.end.x - foot.x);
            motor.aim = Math.atan2(aim.end.y - foot.y - 0.16 * h, Math.max(0.27 * h, delta));
        } else if (this.lure && this.following && this.support != null && this.time >= this.noticeUntil) {
            // Waiting beside the pointer, the eyes stay on it.
            motor.aim = Math.atan2(this.lure.y - foot.y - 0.8 * this.height, Math.max(0.27 * h, Math.abs(this.lure.x - foot.x)));
        } else {
            motor.aim = this.time < this.noticeUntil ? 0.49 : this.gaze;
        }
        const look = this.interest.drive(
            motor, foot, this.height, this.support, this.occupied || this.following || this.influenced || aim != null,
            this.occupied || (this.following && !this.interest.isReacting) || this.distracted || aim != null, this.time);
        if (look != null) motor.aim = look;
        if (this.looseBall) {
            const ball = this.looseBall.center;
            motor.aim = Math.atan2(ball.y - foot.y - this.height * 0.68, Math.max(0.24 * h, Math.abs(ball.x - foot.x)));
        } else if (this.ride) {
            motor.aim = this.ride.descending ? -0.74 : 0.79;
        }
        const limit = Math.min(h, (world.top - foot.y) / 1.045);
        const targetH = Math.min(limit, this.support ? this.support.headroom : aim && aim.edge ? aim.edge.headroom : h);
        this.height = Math.max(
            Math.min(limit, h * 0.42), Math.min(limit, this.height + (targetH - this.height) * (1 - Math.exp(-9 * dt))));
        if (this.support) {
            this.shadow = this.support.y;
        } else if (this.attached) {
            this.shadow = null;
        } else {
            const closest = world.impact(foot, { x: foot.x, y: world.ground.y }, this.skip);
            this.shadow = closest ? closest[0].y : null;
        }
        const gap = Math.max(0, (foot.y - (this.shadow ?? world.ground.y)) / h);
        const height = this.height;
        const hand = this.gripTarget ? { x: (this.gripTarget.x - foot.x) / height, y: (this.gripTarget.y - foot.y) / height } : null;
        const second = this.otherTarget ? { x: (this.otherTarget.x - foot.x) / height, y: (this.otherTarget.y - foot.y) / height } : null;
        const localV = { x: this.velocity.x / h, y: this.velocity.y / h };
        const speed = this.support == null ? localV : { x: localV.x, y: (foot.y - oldFoot.y) / (dt * h) };
        const landing = this.support ?? (this.velocity.y < 0 && gap < 1.25 && aim ? aim.edge : null);
        const footing = landing ? (landing.perch ? landing.perch.frame.w : h) / (h * 0.71) : 1;
        motor.step(
            dt, this.ability, speed, traveled, gap, Math.min(1, this.loading * 10), this.attached, hand, second,
            this.support == null, aim != null && aim.intent === "fly" && this.support == null, this.energy,
            this.influenced || aim != null ? 1 : 0.33, footing,
            this.time < this.noticeUntil && this.support != null && !this.occupied);
        this.poseTrick();
    }

    // What the visitor asks for, and games with loose things.

    /// `action` is "toss", "bank", "pole" or `{ turn: name }`, and `at` a
    /// place for it. Asked for during a jump, it waits for the landing. It
    /// comes before turns of its own and a pointer that rests.
    play(action, at = null) {
        if (at && !(Number.isFinite(at.x) && Number.isFinite(at.y))) return false;
        const turn = action != null && typeof action === "object" ? action.turn : null;
        const kind = turn != null ? "turn" : action;
        if (kind === "pole") {
            if (!(canRide(this.actor, this.stage) &&
                this.world.poles.some((line) => PoleRide.limits(line, this.world, this.poleReach) != null))) {
                return false;
            }
        } else if (kind === "turn") {
            const wanted = this.repertoire.antics.find((antic) => antic.name === turn);
            if (!(wanted && (!wanted.cheeky || (this.isCheeky && this.interest.grown)))) return false;
        } else if (kind !== "toss" && kind !== "bank") {
            return false;
        }
        if (this.ride) this.detach();
        if (this.support) {
            this.aim = null;
            this.loading = 0;
        }
        this.request = { action: kind, turn, at: at ? { x: at.x, y: at.y } : null, until: this.time + 14 };
        this.nextChoice = this.time;
        this.nextApproach = 0;
        this.manualTurnUntil = 0;
        this.nextTrick = this.time + 13;
        return true;
    }

    /// Takes hold of the line where the body was let go. Put on the upper
    /// part of it, it goes straight into a slide.
    grabPole(at) {
        const h = this.h, foot = this.foot, world = this.world;
        if (!(canRide(this.actor, this.stage) && this.pass == null && !this.attached)) return false;
        let line = null;
        for (const pole of world.poles) {
            if (!pole.rect.insetBy(-12, -2).contains(at)) continue;
            if (!line || Math.abs(pole.x - at.x) < Math.abs(line.x - at.x)) line = pole;
        }
        const span = line && PoleRide.limits(line, world, this.poleReach);
        if (!(span && Math.abs(foot.x - line.x) <= 0.48 * h && foot.y >= span[0] - 0.35 * h && foot.y <= span[1] + 0.45 * h)) {
            return false;
        }
        const side = foot.x > line.x || line.x < world.ground.low + 0.26 * h ? -1 : 1;
        return this.catchPole(line, side);
    }

    catchPole(line, side) {
        const h = this.h, world = this.world;
        const span = PoleRide.limits(line, world, this.poleReach);
        if (!(span && world.ground.contains(line.x - side * 0.245 * h))) return false;
        const [bottom, top] = span;
        const descending = this.foot.y > bottom + (top - bottom) * 0.58;
        const y = Math.max(bottom, Math.min(top, this.foot.y));
        this.ride = new PoleRide(line, side, bottom, top, descending, y);
        this.foot = { x: this.foot.x, y };
        this.rides += 1;
        this.attached = true;
        this.attachedAt = this.time;
        this.motor.face = side;
        this.velocity = { x: 0, y: 0 };
        this.support = null;
        this.aim = null;
        this.skip = null;
        this.followGoal = null;
        this.loading = 0;
        this.request = null;
        this.intent = "climb";
        this.gripTarget = { x: line.x, y: y + this.poleReach * h };
        this.otherTarget = this.gripTarget;
        return true;
    }

    /// With a moment to itself it may throw its toy or go up a pole.
    spontaneous(base) {
        const actor = this.actor;
        if (!(this.isPlayful && this.isCurious && !this.keen && !this.occupied && this.time >= this.nextTrick &&
            !this.tired && this.energy > 0.39 && this.interest.turn == null && this.interest.current == null &&
            base.width > this.h * 0.58)) {
            return false;
        }
        const pick = this.mind.next();
        const lined = this.world.poles.length > 0;
        const action = canRide(actor, this.stage) && lined && pick < (playsBall(actor) ? 0.24 : 0.64) ? "pole"
            : playsBall(actor) && lined && pick < 0.69 ? "bank" : "toss";
        const accepted = this.play(action);
        this.nextTrick = this.time + (playsBall(actor) ? 10 : 19) + 9 * this.mind.next();
        return accepted;
    }

    /// Towards the thing through the same side contacts, takeoffs,
    /// footholds and landings as any walk. Planned again only on the
    /// ground, and a few times a second at most.
    approachObject(point, base) {
        const h = this.h, ability = this.ability, foot = this.foot;
        if (!(this.loading === 0 && this.time >= this.nextApproach && (this.aim == null || this.aim.intent === "trot"))) {
            return;
        }
        this.nextApproach = this.time + 0.19;
        const x = base.nearest(point.x);
        if (Math.abs(point.y - base.y) < 0.28 * h && Math.abs(point.x - x) < 0.36 * h) {
            this.aim = makeAim({
                edge: base, end: base.point(x), launchX: x, side: x > foot.x ? 1 : -1, lift: 0, pace: ability.run,
                intent: "trot",
            });
        } else {
            this.aim = this.mind.pursue(point, foot, base, this.energy, this.world, this.time);
            if (this.aim == null && point.y < base.y - 0.25 * h && !base.isFloor) {
                // Straight under a long shelf: step off it. Its sides need
                // not be within reach for that.
                const ground = this.world.ground;
                this.aim = makeAim({
                    edge: ground, end: ground.point(point.x), launchX: base.nearest(point.x),
                    side: point.x > foot.x ? 1 : -1, lift: 0, pace: ability.run, intent: "descend",
                });
            }
        }
        const aim = this.aim;
        if (aim) {
            this.intent = aim.intent;
            this.motor.face = Math.abs(aim.launchX - foot.x) > 0.07 * h ? (aim.launchX > foot.x ? 1 : -1) : aim.side;
            this.chosenAt = this.time;
            this.lastMoved = this.time;
        }
    }

    stopForPlay(dt, base) {
        const h = this.h;
        this.aim = null;
        this.loading = 0;
        const old = this.foot.x;
        this.velocity.x = approach(this.velocity.x, 0, 13.5 * dt * h);
        this.foot = { x: base.nearest(old + this.velocity.x * dt), y: this.foot.y };
        this.intent = "investigate";
        return Math.abs(this.foot.x - old) / h;
    }

    /// From the middle of a wide stage a throw would stop well short of
    /// the wall. Where to walk to first, or back to from a line too near.
    positionForBank(base) {
        const h = this.h, world = this.world;
        const floor = this.foot.y, start = this.foot.x;
        let nearest = null;
        for (const pole of world.poles) {
            if (!(pole.rect.maxY > floor + 0.18 * h && pole.rect.minY < floor + 1.62 * h)) continue;
            if (!nearest || Math.abs(pole.x - start) < Math.abs(nearest.x - start)) nearest = pole;
        }
        const x = nearest ? nearest.x : start < world.frame.midX ? world.frame.minX : world.frame.maxX;
        const gap = Math.abs(x - start);
        if (!(gap < 1.05 * h || gap > 5.75 * h)) return null;
        const sign = start < x ? -1 : 1;
        let goal = x + sign * 2.74 * h;
        if (Math.abs(base.nearest(goal) - x) < h) goal = x - sign * 2.74 * h;
        const away = Math.abs(base.nearest(goal) - x);
        if (base.contains(goal) || (away > 1.15 * h && away < 5.6 * h)) return base.point(goal);
        return world.ground.point(goal);
    }

    /// What the feet do for a game or a request. Returns how far they
    /// went, or null when the step is the planner's as usual.
    playStep(dt, base) {
        const h = this.h, world = this.world, actor = this.actor, ability = this.ability, motor = this.motor;
        const pass = this.pass;
        if (pass) {
            if (actor === "corgi" && pass.pickup != null && this.time - pass.pickup >= 0.52) {
                if (pass.delivering != null) return this.stopForPlay(dt, base);
                // The edge it threw from may have gone during the chase.
                const target = this.time - pass.pickup > 6 ? world.ground.point(pass.home.x) : pass.home;
                if ((Math.abs(this.foot.x - target.x) <= 0.20 * h && Math.abs(this.foot.y - target.y) < 0.17 * h) ||
                    this.time - pass.pickup > 10) {
                    pass.delivering = this.time;
                    return this.stopForPlay(dt, base);
                }
                this.approachObject(target, base);
                return null;
            }
            const ball = this.looseBall, height = this.height;
            if (!(ball && pass.pickup == null && ball.age > 0.18)) return this.stopForPlay(dt, base);
            const d = ball.center.x - this.foot.x;
            if (pass.catchTime != null && ball.age < pass.catchTime + 0.14) {
                const arrival = d * pass.side / height;
                if (ball.hits > 0 && ball.speed.x * pass.side < 0 && arrival >= 0.18 && arrival <= 0.33 &&
                    Math.abs(ball.center.y - this.foot.y - 0.65 * height) < 0.15 * height) {
                    pass.caught = true;
                    pass.pickup = this.time;
                    pass.pickedAt = { ...ball.center };
                }
                return this.stopForPlay(dt, base);
            }
            const near = Math.abs(ball.center.y - ball.radius - this.foot.y) < 0.17 * height;
            const pickupDistance = actor === "corgi" ? 0.54 : 0.4;
            if (Math.abs(d) <= pickupDistance * height && near && Math.abs(ball.speed.x) < 2.25 * h &&
                Math.abs(ball.speed.y) < 1.85 * h) {
                pass.pickup = this.time;
                pass.pickedAt = { ...ball.center };
                if (Math.abs(d) > 0.02 * h) motor.face = d > 0 ? 1 : -1;
                return this.stopForPlay(dt, base);
            }
            // Ahead of a rolling toy, then slower, to stop just behind it.
            const lead = Math.max(-h, Math.min(h, ball.speed.x * 0.21));
            const offset = actor === "corgi" ? 0.45 : playsBall(actor) ? 0.18 : 0.24;
            this.approachObject({
                x: ball.center.x + lead - (d > 0 ? 1 : -1) * offset * height,
                y: ball.resting ? ball.center.y - ball.radius : Math.min(base.y, ball.center.y - ball.radius),
            }, base);
            return null;
        }
        const order = this.request;
        if (!order) return null;
        if (!(this.time < order.until)) {
            this.request = null;
            this.aim = null;
            this.nextChoice = this.time;
            return null;
        }
        if (order.action === "bank" && order.until > this.time + 4) {
            const position = this.positionForBank(base);
            if (position && distance(position, this.foot) > 0.18 * h) {
                this.approachObject(position, base);
                return null;
            }
        }
        if (order.action === "pole") {
            const reach = this.poleReach, foot = this.foot;
            const wanted = order.at ?? foot;
            const cost = (line) => Math.abs(line.x - wanted.x) + Math.max(0, line.rect.minY - wanted.y);
            let line = null;
            for (const pole of world.poles) {
                if (!(PoleRide.limits(pole, world, reach) != null &&
                    (order.at == null || pole.rect.insetBy(-18, -12).contains(wanted)))) {
                    continue;
                }
                if (!line || cost(pole) < cost(line)) line = pole;
            }
            if (!line) {
                this.request = null;
                return null;
            }
            const [low, high] = PoleRide.limits(line, world, reach);
            let side = line.x >= foot.x ? 1 : -1;
            if (!world.ground.contains(line.x - side * 0.245 * h)) side = -side;
            const goal = { x: line.x - side * 0.245 * h, y: Math.min(high, Math.max(low, foot.y)) };
            if (Math.abs(foot.x - goal.x) <= 0.14 * h && Math.abs(foot.y - goal.y) <= 0.12 * h) {
                motor.face = side;
                if (Math.abs(this.velocity.x) > 0.78 * h) return this.stopForPlay(dt, base);
                if (this.catchPole(line, side)) return 0;
            }
            if (goal.y > foot.y + 0.12 * h && goal.y - foot.y < ability.jump * h * 0.92 && Math.abs(goal.x - foot.x) < 0.15 * h) {
                // A hop up to where the hands can take the line.
                motor.face = side;
                this.support = null;
                this.aim = null;
                this.loading = 0;
                this.velocity = { x: 0, y: Math.sqrt(2 * this.g * (goal.y - foot.y + 0.08 * h)) };
                this.liftOff = this.time;
                this.intent = "jump";
                return 0;
            }
            const y = goal.y - foot.y < ability.jump * h * 0.92 && goal.y >= foot.y ? foot.y : goal.y;
            this.approachObject({ x: goal.x, y }, base);
            return null;
        }
        const travel = this.stopForPlay(dt, base);
        if (!(Math.abs(this.velocity.x) < 0.08 * h)) return travel;
        this.request = null;
        if (order.action === "turn") {
            if (this.perform(order.turn)) this.manualTurnUntil = this.nextChoice;
        } else {
            const side = this.foot.x > world.frame.midX ? -1 : 1;
            const wall = order.action === "bank";
            const direction = wall ? -side : this.mind.next() < 0.69 ? side : -side;
            const power = this.mind.next(), arc = this.mind.next();
            this.pass = launch({
                actor, foot: this.foot, height: this.height, world, wall, target: order.at, direction, power, arc,
                time: this.time,
            });
            motor.face = this.pass.side;
            this.nextApproach = 0;
        }
        return travel;
    }

    /// The toy for this step: held through the wind-up, loose in the
    /// world, then taken up again.
    advancePass(dt) {
        const pass = this.pass, h = this.h, actor = this.actor, height = this.height, foot = this.foot;
        if (pass.pickup != null && pass.pickedAt) {
            const origin = pass.pickedAt, ball = this.looseBall;
            if (pass.caught) {
                const t = Math.min(1, (this.time - pass.pickup) / 0.32);
                const tucked = { x: foot.x + pass.side * height * 0.13, y: foot.y + height * 0.63 };
                if (ball) ball.center = lerp(origin, tucked, 1 - Math.pow(1 - t, 2));
                if (t >= 1) {
                    this.returns += 1;
                    this.finishPass();
                }
                return;
            }
            const f = Math.min(1, (this.time - pass.pickup) / 0.52);
            const lift = Math.max(0, (f - 0.36) / 0.64);
            const forward = actor === "soccer" ? 0.22 : actor === "football" ? 0.1 : 0.32;
            const y = actor === "soccer" ? 0.074 : actor === "football" ? 0.58 : 0.32;
            const end = { x: foot.x + this.motor.face * height * forward, y: foot.y + y * height };
            if (ball) ball.center = lerp(origin, end, lift * lift * (3 - 2 * lift));
            if (actor === "corgi") {
                if (pass.delivering != null) {
                    if (this.time - pass.delivering >= 0.61) {
                        this.returns += 1;
                        this.finishPass();
                    }
                } else if (f >= 1) {
                    this.looseBall = null;
                } else if (ball) {
                    // Down to the nose, then it is in the mouth.
                    const nose = { x: foot.x + Math.cos(this.motor.pose.heading) * 0.47 * height, y: foot.y + 0.054 * height };
                    const roll = Math.min(1, f * 2.2);
                    ball.center = lerp(origin, nose, roll * roll * (3 - 2 * roll));
                    ball.opacity = Math.min(1, Math.max(0, (0.63 - f) * 4));
                }
                return;
            }
            if (ball) ball.opacity = playsBall(actor) ? 1 : Math.min(1, (1 - f) * 4);
            if (f >= 1) {
                this.returns += 1;
                this.finishPass();
            }
            return;
        }
        if (this.time - pass.start < pass.windup) {
            if (this.support == null) this.finishPass();
            return;
        }
        const ball = this.looseBall ?? pass.ball.copy();
        const previous = ball.hits;
        ball.move(dt, this.world);
        this.banks += ball.hits - previous;
        // A window may move out of reach under a resting toy. Send it
        // rolling over the lip before giving up on this round.
        if (ball.resting && ball.age > 5 && ball.age < 11 && ball.center.y > this.world.ground.y + 2 * ball.radius &&
            Math.abs(foot.y + ball.radius - ball.center.y) > 0.44 * h) {
            ball.speed.x = (foot.x > ball.center.x ? 1 : -1) * 1.85 * h;
        }
        if (ball.age > 13) ball.opacity = Math.max(0, 1 - (ball.age - 13) * 2);
        this.looseBall = ball;
        if (ball.opacity <= 0) this.finishPass();
    }

    finishPass() {
        this.looseBall = null;
        this.pass = null;
        if (this.support) {
            this.aim = null;
            this.loading = 0;
        }
        this.nextChoice = this.time + 0.38;
        this.nextTrick = Math.max(this.nextTrick, this.time + 7);
    }

    /// The stage was read again during a ride. Both hands must still have
    /// the line under them; a line that moved a little carries them along.
    followPole(trip, map) {
        const h = map.scale, reach = this.poleReach;
        const line = trip.line.match(map, this.gripTarget);
        const span = line && PoleRide.limits(line, map, reach);
        if (!span) {
            this.detach();
            return;
        }
        const [bottom, top] = span;
        const dy = line.window.maxY - trip.line.window.maxY;
        const y = this.foot.y + dy;
        const other = this.otherTarget;
        if (!(y >= bottom - h * 0.08 && y <= top + h * 0.08 && map.ground.contains(line.x - trip.side * 0.245 * h) &&
            (other ? other.y + dy >= line.rect.minY && other.y + dy <= line.rect.maxY : true))) {
            this.detach();
            return;
        }
        this.foot = { x: this.foot.x + (line.x - trip.line.x), y: Math.max(bottom, Math.min(top, y)) };
        trip.line = line;
        trip.bottom = bottom;
        trip.top = top;
        trip.origin += dy;
        this.gripTarget = trip.hold(0, h, reach, this.foot);
        this.otherTarget = trip.hold(0.5, h, reach, this.foot);
    }

    rideStep(dt) {
        const h = this.h, trip = this.ride, side = trip.side, reach = this.poleReach;
        const oldX = this.foot.x;
        const x = approach(oldX, trip.line.x - 0.245 * h * side, dt * 1.57 * h);
        let y = this.foot.y;
        const slow = this.tired ? 0.78 : 1;
        if (trip.pause > 0) {
            trip.pause -= dt;
            this.velocity.y = 0;
        } else if (trip.descending) {
            const speed = this.actor === "firefighter" ? 2.9 : isCat(this.actor) ? 1.28 : 1.83;
            this.velocity.y = approach(this.velocity.y, -speed * h * slow, dt * 6.2 * h);
            y = Math.max(trip.bottom, y + dt * this.velocity.y);
            if (y <= trip.bottom) {
                this.foot = { x, y };
                this.ride = null;
                this.attached = false;
                this.gripTarget = null;
                this.otherTarget = null;
                this.skip = null;
                this.nextTrick = Math.max(this.nextTrick, this.time + 9);
                if (y <= this.world.ground.y + 0.01) {
                    this.landed(this.world.ground, x);
                } else {
                    this.intent = "descend";
                    this.liftOff = this.time;
                    this.velocity.x = -side * 0.43 * h;
                }
                return;
            }
        } else {
            // Hand over hand: the pull comes and goes with each grip.
            const drive = 0.84 + 0.25 * Math.cos((y - trip.origin) * Math.PI / (0.08 * h));
            this.velocity.y = approach(this.velocity.y, this.ability.climb * slow * drive * h, 8 * h * dt);
            y = Math.min(trip.top, y + this.velocity.y * dt);
            if (y >= trip.top) {
                trip.descending = true;
                trip.pause = 0.34;
            }
        }
        this.foot = { x, y };
        this.velocity.x = (x - oldX) / dt;
        this.gripTarget = trip.hold(0, h, reach, this.foot);
        this.otherTarget = trip.hold(0.5, h, reach, this.foot);
    }

    /// What the skeleton is told about the toy: the arm or paw that throws
    /// and picks up, the hands that catch, the toy carried in the mouth.
    poseTrick() {
        const pose = this.motor.pose, pass = this.pass, actor = this.actor, ball = this.looseBall;
        pose.hasLooseBall = ball != null;
        pose.ballGesture = 0;
        pose.fetched = 0;
        pose.catching = 0;
        if (!pass) return;
        if (pass.caught && pass.pickup != null) {
            pose.catching = Math.max(0, 1 - (this.time - pass.pickup) / 0.32);
            return;
        }
        if (pass.catchTime != null && ball && pass.pickup == null) {
            pose.catching = Math.max(
                0, Math.min(1, (ball.age - pass.catchTime + 0.33) * 5, (pass.catchTime + 0.18 - ball.age) * 6));
        }
        if (pass.pickup != null) {
            const phase = Math.min(1, (this.time - pass.pickup) / 0.52);
            const release = pass.delivering != null ? Math.min(1, (this.time - pass.delivering) / 0.61) : null;
            const load = Math.sin(Math.PI * (release ?? phase));
            if (actor === "corgi") {
                pose.fetched = Math.min(1, Math.max(0, (phase - 0.38) * 4)) * Math.min(1, Math.max(0, (0.78 - (release ?? 0)) * 4));
            }
            pose.ballGesture = -load;
            if (!playsBall(actor)) pose.load = Math.max(pose.load, load * 0.89);
        } else {
            const f = (this.time - pass.start) / pass.windup;
            const reach = f < 1 ? Math.max(0, (f - 0.26) / 0.74) : Math.max(0, 1 - (f - 1) * 1.71);
            pose.ballGesture = reach * reach * (3 - 2 * reach);
            if (f < 1) pose.load = Math.max(pose.load, 0.51 * Math.sin(Math.PI * f));
            if (!playsBall(actor) && f < 1.6) {
                pose.touch = pose.ballGesture;
                pose.touchAt = { x: 0.38 * pass.side, y: wearsGear(actor) ? 0.63 : 0.28 };
            }
        }
    }
}
