// The continuous inputs to the skeleton, and the springs that produce them.
// A port of the app's Swift (LoopCore: LiveMotion). Lengths and speeds are
// in body lengths and seconds.

import { distance, lerp } from "./field.js";
import { Ability, isBird, isCat } from "./planner.js";

/// The length of one step of the dynamics, in seconds.
export const STEP = 1.0 / 120;

export function liveMotion() {
    return {
        // The toy is out in the world, not with the body.
        hasLooseBall: false,
        // How much of a fetched toy shows between the jaws, the arm or paw
        // that throws and picks up, and two hands closing on a catch.
        fetched: 0, ballGesture: 0, catching: 0,
        // Where a rope is made fast, from the soles, in body lengths.
        tether: null, thrust: 0,
        seconds: 0, stride: 0, pace: 0,
        lead: 1, // weight on the left or right limb at takeoff
        speed: 0, vertical: 0,
        heading: 0, // 0 right, pi/2 faces the viewer, pi left
        gaze: 0, lean: 0, load: 0, air: 0, grip: 0,
        hand: { x: 0, y: 0 }, otherHand: null,
        lift: 0, flutter: 0, wobble: 0, tired: 0, alert: 0, headLead: 0, breathOffset: 0, stance: 1,
        // Sitting down, 0...1, and one paw held out to a point given like
        // `hand`: from the soles, in body lengths.
        sit: 0, touch: 0, touchAt: { x: 0, y: 0 },
        // A turn of the character's own, while one is on: which entry of
        // its repertoire, seconds since it began and how many it lasts, a
        // number fixed for this one performance, and how much of the body
        // the turn has, 0...1.
        act: null,
    };
}
export const facesRight = (m) => m.heading < Math.PI / 2;

/// Objects belong to the old world. A body that is picked up or put into
/// a new simulation keeps its pose and lets go of its rope and its toy.
export function withoutPlayObjects(m) {
    return { ...m, hasLooseBall: false, fetched: 0, ballGesture: 0, catching: 0, thrust: 0, tether: null };
}

const scalars = [
    "fetched", "ballGesture", "catching", "thrust", "seconds", "stride", "pace", "lead", "speed", "vertical", "heading",
    "gaze", "lean", "load", "air", "grip", "lift", "flutter", "wobble", "tired", "alert", "headLead", "breathOffset",
    "stance", "sit", "touch",
];
export function blendMotion(a, b, f) {
    const out = { ...a };
    for (const key of scalars) out[key] = a[key] + f * (b[key] - a[key]);
    out.hasLooseBall = f < 0.5 ? a.hasLooseBall : b.hasLooseBall;
    out.tether = a.tether && b.tether ? lerp(a.tether, b.tether, f) : f < 0.5 ? a.tether : b.tether;
    out.hand = lerp(a.hand, b.hand, f);
    if (a.otherHand != null || b.otherHand != null) {
        out.otherHand = lerp(a.otherHand ?? a.hand, b.otherHand ?? b.hand, f);
    }
    out.touchAt = lerp(a.touchAt, b.touchAt, f);
    if (a.act && b.act && a.act.index === b.act.index && a.act.seed === b.act.seed) {
        out.act = {
            ...a.act, time: a.act.time + f * (b.act.time - a.act.time),
            presence: a.act.presence + f * (b.act.presence - a.act.presence),
        };
    } else {
        out.act = f < 0.5 ? a.act : b.act;
    }
    return out;
}

const unit = (x) => Math.min(1, Math.max(0, x));

export class MotorControl {
    constructor(right) {
        this.pose = liveMotion();
        this.compression = 0;
        this.spring = 0;
        this.spin = 0;
        this.wobbleSpeed = 0;
        this.leanSpeed = 0;
        this.aim = 0;
        this.face = right ? 1 : -1;
        this.lastVelocity = 0;
        this.gripVelocity = 0;
        this.seatVelocity = 0;
        this.cadenceRate = 0;
        this.flightRate = 0;
        this.paceRate = 0;
        this.shock = 0;
        this.sideShock = 0;
        this.lead = 1;
        this.free = false;
        // What the body is asked to show besides moving. Whoever drives
        // the motor sets these each step.
        this.seat = 0;
        this.reach = 0;
        this.reachAt = { x: 0, y: 0 };
        // The turn being performed, `{index, name, length, seed}`, and
        // whether the body turns to the screen for it.
        this.show = null;
        this.front = false;
        this.showRate = 0;
        this.pose.heading = right ? 0 : Math.PI;
    }
    /// A landing reaches the body through its legs over a few hundredths
    /// of a second.
    impact(force) {
        this.shock = Math.min(29, this.shock + Math.max(0, force) * 4.1);
        this.sideShock -= Math.min(4, force * 0.6);
    }
    balance(force) {
        this.wobbleSpeed = Math.min(7, Math.max(-7, this.wobbleSpeed - force));
    }
    step(dt, body, v, traveled, gap, windup, climbing, hold, second, air, flight, energy, attention, footing,
        observed = false) {
        const pose = this.pose;
        const damp = (a, b, k) => a + (b - a) * (1 - Math.exp(-k * dt));
        const speed = Math.abs(v.x);
        const acceleration = Math.min(13, Math.max(-13, (v.x - this.lastVelocity) / dt));
        const effort = Math.min(1, speed / body.run);
        pose.seconds += dt;
        // The faster breathing rhythm is integrated, so a small change of
        // effort cannot make it flicker after minutes of running.
        pose.breathOffset += dt * (0.61 * pose.tired + 0.32 * effort);
        // A collision can stop translation in one tick. The legs still
        // have inertia.
        this.cadenceRate += (544 * (speed - pose.speed) - 46 * this.cadenceRate) * dt;
        pose.speed = Math.max(0, pose.speed + this.cadenceRate * dt);
        pose.vertical = damp(pose.vertical, v.y, 24);
        pose.tired = damp(pose.tired, 1 - energy, 3.7);
        pose.stance = damp(pose.stance, Math.min(1, Math.max(0.27, footing)), 12);
        // A change of intention produces an acceleration, without a jump
        // in hip velocity at the start of a sit or a stand.
        const targetSeat = air ? 0 : this.seat;
        const stiffness = targetSeat > pose.sit ? 134 : 267;
        this.seatVelocity += (stiffness * (targetSeat - pose.sit) - 2 * Math.sqrt(stiffness) * this.seatVelocity) * dt;
        pose.sit = unit(pose.sit + this.seatVelocity * dt);
        pose.touchAt = pose.touch < 0.04 ? this.reachAt : lerp(pose.touchAt, this.reachAt, Math.min(1, dt * 26));
        pose.touch = damp(pose.touch, air ? 0 : this.reach, 12);
        // A turn takes the body over gradually and gives it back the same
        // way, whether it ends or is interrupted. Its own clock runs on
        // meanwhile, so that nothing about it is ever cut to.
        const wanted = air ? null : this.show;
        let on = pose.act;
        if (wanted && !(on && on.index === wanted.index && on.seed === wanted.seed)) {
            on = { index: wanted.index, name: wanted.name, time: 0, length: wanted.length, seed: wanted.seed, presence: 0 };
            this.showRate = 0;
        }
        if (on) {
            const k = wanted ? 13 : air ? 30 : 15;
            this.showRate += (k * k * ((wanted ? 1 : 0) - on.presence) - 2 * k * this.showRate) * dt;
            const presence = unit(on.presence + this.showRate * dt);
            if (!wanted && presence < 0.003) {
                on = null;
                this.showRate = 0;
            } else {
                on = { ...on, time: on.time + dt, presence };
            }
        }
        pose.act = on;
        if (air && !this.free) {
            // The last planted foot decides which knee drives upward.
            this.lead = Math.cos((pose.stride - 0.21) * 2 * Math.PI) >= 0 ? -1 : 1;
        }
        this.free = air;
        pose.lead = damp(pose.lead, this.lead, 29);
        // Extend before impact. A fast fall needs more distance for the
        // same preparation time.
        const descent = unit(gap / Math.max(0.16, -v.y * 0.129) - 0.27);
        const airborne = air ? (v.y >= 0 || flight ? 1 : descent) : 0;
        const response = airborne < pose.air ? 37 : 23;
        this.flightRate += dt * (response * response * (airborne - pose.air) - 1.91 * response * this.flightRate);
        pose.air = unit(pose.air + this.flightRate * dt);
        // The gait fades in and out without a corner.
        const gait = air ? 0 : unit(speed * 2.2);
        this.paceRate += (484 * (gait - pose.pace) - 44 * this.paceRate) * dt;
        pose.pace = unit(pose.pace + this.paceRate * dt);
        if (pose.pace === 0 || pose.pace === 1) this.paceRate = 0;
        const taken = 1 - Math.exp(-dt / 0.026);
        this.spring = Math.min(29, this.spring + this.shock * taken);
        this.wobbleSpeed += this.sideShock * taken;
        this.shock -= this.shock * taken;
        this.sideShock -= this.sideShock * taken;
        const pressure = hold == null ? 0 : 1;
        this.gripVelocity += dt * (357 * (pressure - pose.grip) - 32 * this.gripVelocity);
        pose.grip = unit(pose.grip + dt * this.gripVelocity);
        if (hold != null) {
            pose.hand = pose.grip < 0.08 ? hold : lerp(pose.hand, hold, climbing ? 0.83 : 0.51);
        }
        if (second != null) {
            const before = pose.otherHand ?? pose.hand;
            const fraction = Math.min(0.83, dt * 4.82 / Math.max(0.0001, distance(before, second)));
            pose.otherHand = lerp(before, second, fraction);
        } else if (pose.grip < 0.01) {
            pose.otherHand = null;
        }
        const aero = flight || (air && isBird(body.actor));
        pose.lift = damp(pose.lift, aero ? 1 : 0, aero ? 18 : 8);
        pose.flutter += dt * (3.1 + 0.91 * effort + 0.68 * unit(v.y / 2)) * (aero ? 1 : 0.2);
        const pelvisStep = Math.max(0.29, body.stride * (0.69 + 0.31 * effort));
        if (climbing) {
            pose.stride += dt * Math.abs(v.y) / 0.43;
        } else if (air) {
            pose.stride += dt * (0.12 + 0.54 * (1 - pose.air) * effort);
        } else {
            pose.stride += traveled / pelvisStep;
        }
        // A damped turn passes through facing the viewer, and stops there
        // for a turn that is done to the screen.
        const target = this.front && this.show && !air ? Math.PI / 2 : this.face > 0 ? 0 : Math.PI;
        // The face leads the chest round the turn by a few degrees.
        const k = isCat(body.actor) ? 113 : isBird(body.actor) ? 124 : 99;
        this.spin += dt * (k * (target - pose.heading) - 1.85 * Math.sqrt(k) * this.spin);
        this.spin = Math.min(9.6, Math.max(-9.6, this.spin));
        const toLook = observed ? Math.PI * 0.5 : target;
        pose.headLead = damp(
            pose.headLead, Math.min(0.44, Math.max(-0.44, (toLook - pose.heading) * (observed ? 0.7 : 0.34))), 14);
        pose.heading = Math.max(0, Math.min(Math.PI, pose.heading + this.spin * dt));
        if (Math.abs(pose.heading - target) < 0.001) {
            pose.heading = target;
            this.spin = 0;
        }
        const pitch = Math.min(1, Math.max(-1, this.aim)) * (0.78 + 0.14 * attention) + 0.08 * Math.sin(pose.seconds * 2.07);
        pose.gaze = damp(pose.gaze, pitch, 8.5);
        pose.alert = damp(pose.alert, attention, 6);
        const bank = Math.min(0.86, Math.max(-0.86, this.face * (v.x * 0.17 + acceleration * 0.037))) + 0.27 * windup;
        this.leanSpeed += ((bank - pose.lean) * 219 - 24 * this.leanSpeed) * dt;
        pose.lean += dt * this.leanSpeed;
        this.spring += ((windup - this.compression) * 440 - 28 * this.spring) * dt;
        this.compression += dt * this.spring;
        pose.load = Math.max(-0.12, Math.min(1, this.compression));
        this.wobbleSpeed += dt * (-135 * pose.wobble - 9 * this.wobbleSpeed - acceleration * this.face * 0.82);
        pose.wobble = Math.max(-0.94, Math.min(0.94, pose.wobble + this.wobbleSpeed * dt));
        this.lastVelocity = v.x;
    }
}

/// A body moved by hand still drives the same springs. The pointer,
/// gravity or a throw supplies the path instead of the planner, and the
/// pose it is let go with is handed on to the simulation.
export class MotionGuide {
    constructor({ actor, stage = "adult", facingRight = true, time, from = null }) {
        this.body = new Ability(actor, stage);
        this.control = new MotorControl(facingRight);
        if (from) this.control.pose = withoutPlayObjects(from);
        this.last = time - STEP;
    }
    /// The pose at `time` of a body moving at `velocity`, in body lengths
    /// a second. `gap` is how far the soles are above what is under them
    /// and `hold` a point the hand has hold of, both in body lengths.
    follow({
        time, facingRight, velocity, airborne, gap = 1, gaze = 0, pressure = 0, hold = null, held = false, reaction = 0,
    }) {
        const control = this.control;
        let dt = Math.min(0.125, Math.max(0, time - this.last));
        this.last = Math.max(this.last, time);
        control.aim = gaze;
        control.face = facingRight ? 1 : -1;
        if (reaction > 0) control.impact(Math.min(reaction, 6));
        while (dt > 0.000001) {
            const step = Math.min(STEP, dt);
            const v = { x: Math.min(6, Math.max(-6, velocity.x)), y: Math.min(9, Math.max(-9, velocity.y)) };
            control.step(
                step, this.body, v, step * Math.abs(v.x), gap, pressure, hold != null, hold, null, airborne, false, 1,
                held ? 0.85 : 0.39, 1);
            dt -= step;
        }
        return { ...control.pose };
    }
}
