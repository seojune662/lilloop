// The continuous inputs to the skeleton, and the springs that produce them.
// A port of the app's Swift (LoopCore: LiveMotion). Lengths and speeds are
// in body lengths and seconds.

import { distance, lerp } from "./field.js";
import { isBird, isCat } from "./planner.js";

export function liveMotion() {
    return {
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
    };
}
export const facesRight = (m) => m.heading < Math.PI / 2;

const scalars = [
    "seconds", "stride", "pace", "lead", "speed", "vertical", "heading", "gaze", "lean", "load", "air", "grip", "lift",
    "flutter", "wobble", "tired", "alert", "headLead", "breathOffset", "stance", "sit", "touch",
];
export function blendMotion(a, b, f) {
    const out = { ...a };
    for (const key of scalars) out[key] = a[key] + f * (b[key] - a[key]);
    out.hand = lerp(a.hand, b.hand, f);
    if (a.otherHand != null || b.otherHand != null) {
        out.otherHand = lerp(a.otherHand ?? a.hand, b.otherHand ?? b.hand, f);
    }
    out.touchAt = lerp(a.touchAt, b.touchAt, f);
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
        // A damped turn passes through facing the viewer.
        const target = this.face > 0 ? 0 : Math.PI;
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
