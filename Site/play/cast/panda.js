// The panda: what it does besides the rig it shares, and how each of its
// turns looks. A port of the app's Swift (LoopArt: Cast/Panda). Its spare
// bones: a bamboo stem on prop0 with its leaves on prop1 and a bitten shoot
// on prop2, a log on prop3, a leaf on prop4 and a torn strip of it on prop5,
// a basket and its lid on prop6 and prop7, an ink dish on prop8, paper on
// prop9 with a paw mark on prop10 and its stand on prop15, a flute on
// prop11 and three notes on prop12…14.

import { Bone, Take, add3, apply, identity, mix3, mul, rx, ry, rz, scale3, sub3 } from "../skeleton.js";
import { cycle, dress, look, reach } from "./wild.js";

const { sin, abs, max, PI } = Math;

const notes = [Bone.prop12, Bone.prop13, Bone.prop14];

function directTouchAndRest(m) {
    const a = Take.of(m);
    if (a?.name === "leafSort") m.sit = max(m.sit, 0.82 * a.during(0.10, 0.90, 0.12) * a.w);
}

function directHabits(m) {
    const a = Take.of(m);
    if (!a) return;
    switch (a.name) {
    case "basketGuard":
        m.sit = max(m.sit, 0.56 * a.during(0.12, 0.89, 0.12) * a.w);
        break;
    case "pawPrint":
        m.load += 0.24 * a.during(0.12, 0.80) * a.w;
        break;
    case "bambooFlute":
        m.sit = max(m.sit, 0.68 * a.during(0.12, 0.90, 0.12) * a.w);
        break;
    }
}

function finishIndividuality(sk, m) {
    const a = Take.of(m);
    if (!a || !(a.w > 0.0005)) return;
    const w = a.w, u = a.u;
    const near = sk.toViewer[2] >= 0, side = near ? 1 : -1;
    if (a.name !== "bamboo" && a.name !== "logroll") return;
    const work = a.during(0.05, 0.93, 0.10);
    if (a.name === "bamboo") {
        const hold = a.ramp(0.09, 0.28) * (1 - a.ramp(0.80, 0.92));
        const chew = a.during(0.33, 0.76) * sin(a.t * 19);
        look(sk, -0.30 * work + 0.035 * chew, 0, w);
        const mouth = sk.point(Bone.head, [0.16, -0.045, side * 0.025]);
        const grip = mix3([0.48, 0.18, side * 0.10], sub3(mouth, [0.025, 0.12, 0]), hold);
        const hand = reach(sk, near, grip, work * w);
        const stem = mix3([0.48, 0.19, side * 0.10], hand, hold);
        const tilt = rz(-0.35 + 0.40 * hold + 0.025 * chew);
        sk.put(Bone.prop0, stem, tilt, work * w);
        sk.put(Bone.prop1, add3(stem, apply(tilt, [0, 0.14, 0])), tilt, work * w * (1 - 0.65 * a.ramp(0.35, 0.77)));
        sk.put(Bone.prop2, mouth, rz(-0.70), work * w * a.during(0.40, 0.72));
        reach(sk, !near, sub3(stem, [0, 0.09, side * 0.04]), work * w * hold);
    } else {
        const roll = a.during(0.20, 0.79) * sin((u - 0.2) * PI * 4);
        const at = [0.34 + 0.095 * roll, 0.07, 0];
        sk.put(Bone.prop3, at, mul(ry(PI / 2), rx(roll * 1.3)), work * w);
        look(sk, -0.4 * work, 0, w);
        for (const nearSide of [true, false]) {
            reach(sk, nearSide, add3(at, [0, 0.065, nearSide ? 0.10 : -0.10]), work * w);
        }
        // A heavy bear shifts its shoulders after the rolling log, while
        // the hind feet stay planted.
        sk.move([Bone.head, Bone.neck, Bone.earL, Bone.earR], { by: scale3([0.025 * roll, 0.01 * abs(roll), 0], w) });
    }
}

// Touch responses and quiet moments.
function finishTouchAndRest(sk, m) {
    const a = Take.of(m);
    if (!a || !(a.w > 0.0005)) return;
    const w = a.w;
    const near = sk.toViewer[2] >= 0, side = near ? 1 : -1;
    const work = a.during(0.05, 0.94, 0.10);
    if (a.name === "noseTickle") {
        const rub = a.during(0.22, 0.67);
        const sneeze = a.during(0.61, 0.75) * sin(a.t * 21);
        look(sk, -0.16 * rub - 0.14 * sneeze, side * 0.10 * rub, w);
        const nose = sk.point(Bone.head, [0.17, -0.032, side * 0.028]);
        const hand = reach(
            sk, near, add3(nose, [-0.02, -0.025, side * (0.025 + 0.025 * sin(a.t * 9) * rub)]), work * w, 0.25 * rub);
        const leaf = add3(hand, [0.035, 0.01, side * 0.07]);
        sk.put(Bone.prop4, leaf, mul(rx(side * 0.95), rz(0.25 * sin(a.t * 9) * rub)), work * w);
        reach(sk, !near, sk.point(Bone.head, [0.04, -0.07, -side * 0.04]), a.during(0.51, 0.80) * w);
    } else if (a.name === "leafSort") {
        const sort = a.during(0.23, 0.79);
        look(sk, -0.28 * work, 0, w);
        const shoulder = sk.origin(near ? Bone.armL : Bone.armR);
        const support = reach(sk, near, add3(shoulder, [0.10, -0.11, 0]), work * w);
        const leaf = add3(support, [0.075, 0.018, side * 0.07]);
        sk.put(Bone.prop4, leaf, mul(rx(side * 0.85), rz(0.06 * sin(a.t * 3))), work * w);
        const pluck = a.ramp(0.36, 0.47) * (1 - a.ramp(0.59, 0.69));
        const off = reach(
            sk, !near, add3(leaf, [-0.035 - 0.055 * pluck, 0.02 + 0.025 * pluck, -side * 0.025]), work * w);
        const fall = a.ramp(0.63, 0.78);
        if (sort > 0.0001) {
            sk.put(
                Bone.prop5, mix3(off, [off[0], 0.015, off[2]], fall), rz(-fall * 2), work * w * a.ramp(0.40, 0.46));
        }
    }
}

// Personal habits and equipment.
function finishHabits(sk, m) {
    const a = Take.of(m);
    if (!a || !(a.w > 0.0005)) return;
    const w = a.w;
    const near = sk.toViewer[2] >= 0, side = near ? 1 : -1;
    const work = a.during(0.05, 0.94, 0.10);
    if (a.name === "basketGuard") {
        const hug = a.ramp(0.16, 0.35) * (1 - a.ramp(0.75, 0.91));
        const wanted = sk.point(Bone.head, [0.04, -0.15, 0]);
        const basket = mix3([0.42, 0.055, 0], wanted, hug);
        const palms = [true, false].map(
            (nearSide) => reach(sk, nearSide, add3(basket, [-0.05, 0.015, (nearSide ? 1 : -1) * 0.13]), work * w));
        const held = add3(scale3(add3(palms[0], palms[1]), 0.5), [0.05, -0.015, 0]);
        const at = mix3(basket, held, a.ramp(0.17, 0.30) * (1 - a.ramp(0.82, 0.92)));
        const sway = ry(0.06 * sin(a.t * 4) * hug);
        sk.put(Bone.prop6, at, sway, work * w);
        sk.put(Bone.prop7, add3(at, [0, 0.060, 0]), sway, work * w);
        look(sk, -0.20 * hug, side * 0.14 * sin(a.t * 3) * a.during(0.40, 0.71), w);
    } else if (a.name === "pawPrint") {
        const stretch = a.during(0.12, 0.88);
        const move = a.ramp(0.31, 0.52);
        const ink = [0.29, 0.01, -side * 0.07], paper = [0.45, 0.086, side * 0.075];
        const board = rx(side * 0.55);
        sk.put(Bone.prop8, ink, identity, work * w);
        sk.put(Bone.prop9, paper, board, work * w);
        sk.put(Bone.prop15, [paper[0], 0, paper[2]], ry(side > 0 ? 0 : PI), work * w);
        const stamp = add3(
            mix3(add3(ink, [0, 0.04, 0]), add3(paper, apply(board, [-0.02, 0.024, 0])), move),
            [0, 0.10 * sin(PI * move), 0]);
        // Lift the inked paw away so the finished mark can be seen in profile.
        const withdraw = a.ramp(0.64, 0.78);
        const rest = add3(sk.origin(near ? Bone.handL : Bone.handR), [-0.035, 0.045, 0]);
        reach(sk, near, mix3(stamp, rest, withdraw), stretch * w);
        const print = a.ramp(0.54, 0.62);
        sk.put(Bone.prop10, add3(paper, apply(board, [-0.02, 0.006, 0])), mul(board, ry(-0.35)), work * w * print);
        look(sk, -0.33 * stretch + 0.10 * a.during(0.76, 0.87), 0, w);
    } else if (a.name === "bambooFlute") {
        const play = a.during(0.24, 0.81, 0.12);
        look(sk, -0.13 * play, 0, w);
        const mouth = sk.point(Bone.head, [0.16, -0.032, 0]);
        const rest = sk.point(Bone.trunk, [0.23, 0.03, side * 0.06]);
        const at = mix3(rest, mouth, play);
        const turn = mul(rz(0.32), rx(side * 0.18));
        sk.put(Bone.prop11, at, turn, work * w);
        // The near paw takes the flute higher up than the far one.
        for (const [nearSide, y] of [[near, -0.055], [!near, -0.12]]) {
            reach(
                sk, nearSide, add3(at, apply(turn, [0, y, (nearSide ? 1 : -1) * 0.018])), work * w,
                0.035 * sin(a.t * 12 + y * 30) * play);
        }
        // Notes rise from the mouthpiece one after another and face the viewer.
        notes.forEach((bone, i) => {
            const age = cycle(a.t, 0.7, i, 0.33);
            const seen = sin(PI * age) * play * work * w;
            if (seen > 0.0001) {
                sk.put(
                    bone, add3(mouth, [0.07 + age * 0.08, 0.03 + age * 0.20, side * 0.08]),
                    mul(sk.facingViewer, rz(0.12 * sin(a.t * 3 + i))), seen);
            }
        });
    }
}

export default {
    direct(m) {
        directTouchAndRest(m);
        directHabits(m);
    },
    finish(sk, m) {
        finishIndividuality(sk, m);
        finishTouchAndRest(sk, m);
        finishHabits(sk, m);
        dress(sk, m, "panda");
    },
};
