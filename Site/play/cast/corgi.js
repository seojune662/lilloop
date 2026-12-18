// The Welsh corgi: what it does besides the rig it shares, and how each of
// its turns looks. A port of the app's Swift (LoopArt: Cast/Corgi). Its
// spare bones: the braid of a tug rope on prop0…3 with its knot on prop4 and
// its peg on prop8, three balls on prop5…7, a pillow on prop9, the fetched
// tennis ball on prop11, a slipper on prop12, a grooming brush on prop13 and
// three scent marks on prop14…16.

import {
    Bone, Skeleton, Take, add3, cloth, f32, identity, len3, mix3, ry, rz, sat, scale3, sub3, tail,
} from "../skeleton.js";
import { dress, face, look, reach, stepOf } from "./wild.js";

const { sin, max, min, atan2, PI } = Math;

const rope = [Bone.prop0, Bone.prop1, Bone.prop2, Bone.prop3];
const flock = [Bone.prop5, Bone.prop6, Bone.prop7];
const scents = [Bone.prop14, Bone.prop15, Bone.prop16];
const down = [0, -1, 0];
/// Where a carried ball sits between the jaws, on the head.
const fetchedMouth = [0.213, -0.024, 0];

/// The neck again, from the shoulders to wherever the head has been taken.
function carryNeck(sk) {
    sk.lay(Bone.neck, sk.origin(Bone.neck), sk.origin(Bone.head), true);
}

/// It goes down on its forelegs for a ball on the ground.
function directFetch(m) {
    const low = sat(-f32(m.ballGesture));
    m.load += 0.55 * low;
    m.gaze -= 0.35 * low;
}

function directTouchAndRest(m) {
    const a = Take.of(m);
    if (a?.name === "chinRest") m.load += 0.58 * a.during(0.14, 0.87, 0.12) * a.w;
}

function directHabits(m) {
    const a = Take.of(m);
    if (!a) return;
    switch (a.name) {
    case "slipperGuard":
        m.sit = max(m.sit, 0.28 * a.during(0.14, 0.88) * a.w);
        break;
    case "cheekBrush":
        m.load += 0.22 * a.during(0.18, 0.87) * a.w;
        break;
    case "scentTrail":
        m.load += 0.42 * a.during(0.10, 0.77, 0.12) * a.w;
        break;
    }
}

function finishIndividuality(sk, m) {
    const a = Take.of(m);
    if (!a || !(a.w > 0.0005)) return;
    const w = a.w, u = a.u;
    if (a.name !== "tug" && a.name !== "herd") return;
    const work = a.during(0.06, 0.90, 0.10);
    if (a.name === "tug") {
        const pull = a.during(0.25, 0.73) * (0.5 + 0.5 * sin(a.t * 8));
        // Lean against the braid without driving the planted soles down.
        sk.moveAll({ by: [-0.055 * pull * w, 0, 0] });
        look(sk, -0.25 * work + 0.11 * pull, 0, w);
        const mouth = sk.point(Bone.head, [0.17, -0.045, 0]);
        const peg = [0.67, 0.025, 0];
        sk.put(Bone.prop8, peg, identity, work * w);
        const end = mix3([0.42, 0.025, 0], mouth, a.ramp(0.09, 0.22) * (1 - a.ramp(0.77, 0.87)));
        const at = (t) => {
            const point = mix3(end, peg, t);
            const sag = (0.055 - 0.045 * pull) * sin(PI * t);
            // Loose braid rests on the shelf; its mouth and peg ends stay
            // fixed as the middle lifts under tension.
            point[1] -= min(sag, max(0, point[1] - 0.016));
            return point;
        };
        rope.forEach((bone, i) => {
            const p = at(i / 4), d = sub3(at((i + 1) / 4), p);
            sk.put(bone, p, Skeleton.swing(down, d), [work * w, len3(d) / 0.12 * work * w, work * w]);
        });
        sk.put(Bone.prop4, end, identity, work * w);
        for (const nearSide of [true, false]) {
            const home = sk.origin(nearSide ? Bone.handL : Bone.handR);
            reach(sk, nearSide, add3(home, [0.05 * pull, 0, 0]), w * work);
        }
        sk.move(tail, { turn: ry(0.35 * sin(a.t * 15) * w * work), about: sk.origin(Bone.tail0) });
    } else {
        // Three loose balls are nosed into a tidy little flock, one at a time.
        const phase = min(2, stepOf(u, 0.16, 0.21));
        const t = sat((u - 0.16 - phase * 0.21) / 0.21);
        const push = sin(PI * t);
        look(sk, -0.35 * work - 0.24 * push, 0.16 * sin(a.t * 3), w);
        // The nose does the nudge; the planted paws stay above their soles.
        sk.moveAll({ by: [0.035 * push * w, 0, 0] });
        flock.forEach((bone, i) => {
            const start = [0.44 + i * 0.065, 0.065, (i - 1) * 0.14], end = [0.66, 0.065, (i - 1) * 0.12];
            const roll = a.ramp(0.16 + i * 0.21, 0.32 + i * 0.21);
            sk.put(bone, mix3(start, end, roll), rz(-roll * 3.8), work * w);
        });
    }
}

// Touch responses and quiet moments.
function finishTouchAndRest(sk, m) {
    const a = Take.of(m);
    if (!a || !(a.w > 0.0005)) return;
    const w = a.w;
    const near = sk.toViewer[2] >= 0, side = near ? 1 : -1;
    const work = a.during(0.05, 0.94, 0.10);
    if (a.name === "shakePaw") {
        const offer = a.ramp(0.13, 0.31) * (1 - a.ramp(0.73, 0.89));
        const shake = a.during(0.35, 0.70) * sin(a.t * 11);
        const home = sk.origin(near ? Bone.handL : Bone.handR);
        reach(sk, near, add3(home, [0.11, 0.18 + 0.018 * shake, side * 0.025]), offer * w, -0.45 * offer);
        look(sk, 0.10 * offer, side * 0.16 * offer, w);
        sk.swivel(Bone.earL, rz(0.08 * sin(a.t * 5) * offer * w));
        sk.swivel(Bone.earR, rz(-0.08 * sin(a.t * 5 + 0.8) * offer * w));
        sk.move([Bone.pelvis, ...cloth.slice(0, 4)], { by: [0, 0, 0.012 * sin(a.t * 12) * offer * w] });
    } else if (a.name === "chinRest") {
        const rest = a.during(0.18, 0.84, 0.13);
        const pillow = [0.38, 0.045, side * 0.025];
        sk.put(Bone.prop9, pillow, identity, work * w);
        look(sk, -0.30 * rest, 0, w);
        const head = sk.origin(Bone.head);
        const target = [head[0] + 0.035, 0.17, head[2]];
        sk.move(face, { by: scale3(sub3(target, head), rest * w) });
        carryNeck(sk);
        for (const nearSide of [true, false]) {
            reach(sk, nearSide, add3(pillow, [-0.07, 0.02, (nearSide ? 1 : -1) * 0.07]), rest * w);
        }
        sk.swivel(Bone.earL, rz(0.16 * rest * w));
        sk.swivel(Bone.earR, rz(0.12 * rest * w));
    }
}

// Personal habits and equipment.
function finishHabits(sk, m) {
    const a = Take.of(m);
    if (!a || !(a.w > 0.0005)) return;
    const w = a.w;
    const near = sk.toViewer[2] >= 0, side = near ? 1 : -1;
    const work = a.during(0.05, 0.94, 0.10);
    if (a.name === "slipperGuard") {
        const guardUp = a.during(0.19, 0.82, 0.12);
        const slipper = [0.31, 0.022, side * 0.07];
        sk.put(Bone.prop12, slipper, ry(side * 0.22), work * w);
        reach(sk, near, add3(slipper, [-0.01, 0.055, side * 0.02]), guardUp * w);
        look(sk, -0.12 * guardUp + 0.07 * sin(a.t * 8) * a.during(0.35, 0.58), side * 0.12 * guardUp, w);
        sk.swivel(Bone.earL, rz(0.26 * a.during(0.12, 0.42) * w));
        sk.swivel(Bone.earR, rz(0.22 * a.during(0.12, 0.42) * w));
    } else if (a.name === "cheekBrush") {
        const rub = a.during(0.23, 0.82, 0.11);
        sk.put(Bone.prop13, [0.64, 0, side * 0.035], identity, work * w);
        look(sk, -0.10 * rub, side * 0.12 * sin(a.t * 5) * rub, w);
        sk.move(face, { by: scale3([0.025, -0.035 + 0.012 * sin(a.t * 7), 0], rub * w) });
        carryNeck(sk);
        for (const nearSide of [true, false]) {
            const home = sk.origin(nearSide ? Bone.handL : Bone.handR);
            reach(sk, nearSide, add3(home, [0.025 * rub, 0, 0]), rub * w);
        }
    } else if (a.name === "scentTrail") {
        const search = a.during(0.14, 0.73, 0.11);
        const beat = min(2, stepOf(a.u, 0.20, 0.17));
        const seek = [0.56 + beat * 0.06, 0.055 + 0.004 * sin(a.t * 17), side * 0.055];
        scents.forEach((bone, i) => {
            sk.put(bone, [0.56 + i * 0.06, 0.008, side * 0.055], ry(i * 0.6), work * w);
        });
        // The muzzle goes down to each mark in turn.
        const axis = sk.turn(Bone.head);
        const pitch = atan2(axis[1], axis[0]);
        look(sk, (-0.42 - pitch) * search, 0, w);
        const muzzle = sk.point(Bone.head, fetchedMouth);
        sk.move(face, { by: scale3(sub3(seek, muzzle), search * w) });
        carryNeck(sk);
        const point = a.during(0.72, 0.88);
        const home = sk.origin(near ? Bone.handL : Bone.handR);
        reach(sk, near, add3(home, [0.065, 0.065, 0]), point * w);
        sk.swivel(Bone.earL, rz(-0.10 * point * w));
        sk.swivel(Bone.earR, rz(-0.10 * point * w));
    }
}

/// The carried tennis ball follows the fully posed mouth, even without a
/// turn.
function finishFetch(sk, m) {
    const low = sat(-f32(m.ballGesture));
    if (low > 0.0001) {
        look(sk, -0.30 * low, 0, 1);
        const mouth = sk.point(Bone.head, fetchedMouth);
        sk.move(face, { by: scale3([0.015, 0.054 - mouth[1], 0], low) });
        carryNeck(sk);
    }
    const held = sat(f32(m.fetched));
    if (held > 0.0001) sk.put(Bone.prop11, sk.point(Bone.head, fetchedMouth), sk.turn(Bone.head), held);
}

export default {
    direct(m) {
        directFetch(m);
        directTouchAndRest(m);
        directHabits(m);
    },
    finish(sk, m) {
        finishIndividuality(sk, m);
        finishTouchAndRest(sk, m);
        finishHabits(sk, m);
        finishFetch(sk, m);
        dress(sk, m, "corgi");
    },
};
