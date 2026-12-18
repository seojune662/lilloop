// The raccoon: what it does besides the rig it shares, and how each of its
// turns looks. A port of the app's Swift (LoopArt: Cast/Raccoon). Its spare
// bones: a wash tray on prop0 with its water on prop1, a nut on prop2 and
// two drops on prop3 and prop4, a box on prop5 with its lid on prop6 and its
// latch on prop7, something shiny on prop8, a pouch on prop9 with its neck
// on prop10 and its two cords on prop11 and prop12, a cloth on prop13, a
// glint on prop14, a magnifying glass on prop15 with its handle on prop23,
// scales on prop16…20, a comb on prop21 and a tuft of fur on prop22.

import {
    Bone, Skeleton, Take, add3, apply, column, dot3, identity, len3, mix3, mul, norm3, rx, ry, rz, sat, scale3, sub3,
    tail,
} from "../skeleton.js";
import { cycle, dress, look, reach } from "./wild.js";

const { sin, cos, exp, sqrt, atan2, hypot, max, min, PI } = Math;

const down = [0, -1, 0];

// Rotations as four numbers, for turning part of the way from one to another
// exactly as the app does.

function quaternion(m) {
    const trace = m[0] + m[4] + m[8];
    if (trace >= 0) {
        const r = 2 * sqrt(1 + trace);
        return [(m[5] - m[7]) / r, (m[6] - m[2]) / r, (m[1] - m[3]) / r, r / 4];
    }
    if (m[0] >= m[4] && m[0] >= m[8]) {
        const r = 2 * sqrt(1 - m[4] - m[8] + m[0]);
        return [r / 4, (m[1] + m[3]) / r, (m[2] + m[6]) / r, (m[5] - m[7]) / r];
    }
    if (m[4] >= m[8]) {
        const r = 2 * sqrt(1 - m[0] - m[8] + m[4]);
        return [(m[1] + m[3]) / r, r / 4, (m[5] + m[7]) / r, (m[6] - m[2]) / r];
    }
    const r = 2 * sqrt(1 - m[0] - m[4] + m[8]);
    return [(m[2] + m[6]) / r, (m[5] + m[7]) / r, r / 4, (m[1] - m[3]) / r];
}
function rotation([x, y, z, w]) {
    return [
        x * x - y * y - z * z + w * w, 2 * (x * y + z * w), 2 * (x * z - y * w),
        2 * (x * y - z * w), y * y - z * z + w * w - x * x, 2 * (y * z + x * w),
        2 * (z * x + y * w), 2 * (y * z - x * w), z * z + w * w - x * x - y * y,
    ];
}
/// The shorter way round from one rotation to another, `t` of the way.
function slerp(from, to, t) {
    const q = from[0] * to[0] + from[1] * to[1] + from[2] * to[2] + from[3] * to[3] >= 0 ? to : to.map((v) => -v);
    const angle = 2 * atan2(hypot(...from.map((v, i) => v - q[i])), hypot(...from.map((v, i) => v + q[i])));
    const sinc = (x) => (x === 0 ? 1 : sin(x) / x);
    const a = sinc((1 - t) * angle) / sinc(angle) * (1 - t), b = sinc(t * angle) / sinc(angle) * t;
    const mixed = from.map((v, i) => a * v + b * q[i]);
    const length = hypot(...mixed);
    return length === 0 ? [0, 0, 0, 1] : mixed.map((v) => v / length);
}

function directTouchAndRest(m) {
    const a = Take.of(m);
    if (!a) return;
    if (a.name === "stash") m.load += 0.18 * a.during(0.10, 0.40) * a.w;
    if (a.name === "treasurePolish") m.sit = max(m.sit, 0.62 * a.during(0.10, 0.90, 0.12) * a.w);
}

function directHabits(m) {
    const a = Take.of(m);
    if (!a) return;
    if (a.name === "balance") m.load += 0.13 * a.during(0.10, 0.55) * a.w;
    if (a.name === "tailComb") m.load += 0.10 * a.during(0.18, 0.85) * a.w;
}

function finishIndividuality(sk, m) {
    const a = Take.of(m);
    if (!a || !(a.w > 0.0005)) return;
    const w = a.w;
    const near = sk.toViewer[2] >= 0, side = near ? 1 : -1;
    if (a.name !== "rinse" && a.name !== "lockbox") return;
    const work = a.during(0.05, 0.94, 0.10);
    look(sk, -0.38 * work, 0, w);
    if (a.name === "rinse") {
        const tray = [0.43, 0.006, side * 0.02];
        sk.put(Bone.prop0, tray, identity, work * w);
        sk.put(
            Bone.prop1, add3(tray, [0, 0.036 + 0.002 * sin(a.t * 12), 0]), identity,
            scale3([1 + 0.04 * sin(a.t * 9), 1, 1 - 0.04 * sin(a.t * 9)], work * w));
        const rub = a.during(0.22, 0.65);
        const lift = a.ramp(0.66, 0.77) * (1 - a.ramp(0.83, 0.92));
        const nut = add3(tray, [0.02 * sin(a.t * 11) * rub, 0.061 + 0.19 * lift, side * 0.025]);
        sk.put(Bone.prop2, nut, ry(a.t * 2 * rub), work * w);
        for (const nearSide of [true, false]) {
            const z = nearSide ? 1 : -1;
            reach(sk, nearSide, add3(nut, [0.012 * sin(a.t * 12 + z), 0.01, z * 0.035]), work * w);
        }
        // Drops fly up from the tray, one to each side.
        [Bone.prop3, Bone.prop4].forEach((bone, i) => {
            const f = cycle(a.t, 2.8, i, 0.5);
            sk.put(
                bone, add3(tray, [0.09 * (i * 2 - 1) * f, 0.06 + 0.10 * sin(PI * f), side * 0.11]), identity,
                rub * sin(PI * f) * work * w);
        });
    } else {
        const box = [0.44, 0.065, 0];
        const open = a.ramp(0.27, 0.40) * (1 - a.ramp(0.78, 0.9));
        const retrieve = a.ramp(0.44, 0.57) * (1 - a.ramp(0.66, 0.76));
        sk.put(Bone.prop5, box, identity, work * w);
        sk.put(Bone.prop6, add3(box, [0, 0.065, -0.085]), rx(-1.65 * open), work * w);
        sk.put(Bone.prop7, add3(box, [0, 0.045, 0.10]), rx(0.85 * a.during(0.18, 0.33)), work * w);
        const shiny = mix3(add3(box, [0, 0.015, 0]), sk.point(Bone.head, [0.12, -0.055, side * 0.025]), retrieve);
        sk.put(Bone.prop8, shiny, ry(a.t * 2), work * w * open);
        reach(
            sk, near,
            mix3(add3(box, [0, 0.045, side * 0.09]), add3(shiny, [0, -0.02, side * 0.025]), a.ramp(0.35, 0.45)),
            work * w);
        reach(sk, !near, add3(box, [-0.06, 0.06, -side * 0.06]), work * w * open);
        look(sk, 0.25 * retrieve, 0.16 * sin(a.t * 4) * retrieve, w);
    }
}

// Touch responses and quiet moments.
function finishTouchAndRest(sk, m) {
    const a = Take.of(m);
    if (!a || !(a.w > 0.0005)) return;
    const w = a.w;
    const near = sk.toViewer[2] >= 0, side = near ? 1 : -1;
    const work = a.during(0.05, 0.94, 0.10);
    if (a.name === "stash") {
        const take = a.ramp(0.12, 0.28), put = a.ramp(0.35, 0.50), close = a.ramp(0.52, 0.68);
        const bag = [0.38, 0.04, side * 0.065];
        const mouth = add3(bag, [0, 0.13, 0]);
        const stone = mix3([0.31, 0.035, side * 0.10], add3(mouth, [-0.04, 0.06 * sin(PI * put), 0]), take);
        sk.put(Bone.prop9, bag, identity, scale3([1 + 0.06 * put, 1, 1 + 0.06 * put], work * w));
        sk.put(
            Bone.prop10, add3(bag, [0, 0.10, 0]), identity, scale3([1 - 0.65 * close, 1, 1 - 0.65 * close], work * w));
        if (put < 0.999) sk.put(Bone.prop8, stone, ry(put * 2), (1 - put) * work * w);
        // Each paw draws one cord of the pouch shut.
        for (const [nearSide, bone, z] of [[true, Bone.prop11, 1], [false, Bone.prop12, -1]]) {
            const target = add3(mouth, [z * 0.11 * close, 0.01, z * 0.045]);
            const hand = reach(sk, nearSide, mix3(add3(stone, [0, 0.01, z * 0.025]), target, close), work * w);
            const from = add3(mouth, [0, 0, z * 0.02 * (1 - close)]);
            const delta = sub3(hand, from);
            sk.put(
                bone, from, Skeleton.swing(down, delta),
                scale3([1, max(0.02, len3(delta) / 0.09), 1], work * w * put));
        }
        look(sk, -0.28 * (1 - close), -side * 0.35 * a.during(0.68, 0.87), w);
    } else if (a.name === "treasurePolish") {
        const polish = a.during(0.23, 0.72);
        const shoulder = sk.origin(near ? Bone.armR : Bone.armL);
        const support = reach(sk, !near, [shoulder[0] + 0.14, shoulder[1] - 0.13, side * 0.14], work * w);
        const stone = add3(support, [0.025, 0.024, side * 0.015]);
        sk.put(Bone.prop8, stone, ry(0.45 * sin(a.t * 4) * polish), work * w);
        const rub = scale3([0.025 * sin(a.t * 10), 0.010 * cos(a.t * 10), side * 0.035], polish);
        const hand = reach(sk, near, add3(add3(stone, rub), [0, 0.015, side * 0.02]), work * w);
        sk.put(
            Bone.prop13, add3(hand, [0.01, 0.012, side * 0.035]),
            mul(rx(side * 0.85), rz(0.16 * sin(a.t * 10) * polish)), work * w);
        const shine = a.during(0.74, 0.86);
        if (shine > 0.0001) {
            sk.put(Bone.prop14, add3(stone, [0, 0.025, side * 0.025]), rz(a.t * 2), shine * work * w);
        }
        look(sk, -0.26 * work + 0.10 * shine, side * 0.08 * shine, w);
    }
}

// Personal habits and equipment.
function finishHabits(sk, m) {
    const a = Take.of(m);
    if (!a || !(a.w > 0.0005)) return;
    const w = a.w;
    const near = sk.toViewer[2] >= 0, side = near ? 1 : -1;
    const work = a.during(0.05, 0.94, 0.10);
    if (a.name === "inspectPoke") {
        const peer = a.ramp(0.12, 0.31) * (1 - a.ramp(0.73, 0.90));
        look(sk, -0.07 * peer, side * 0.10 * sin(a.t * 4) * peer, w);
        const eye = add3(sk.point(Bone.head, [0.15, 0.040, side * 0.065]), scale3(sk.toViewer, 0.075));
        const rest = sk.point(Bone.trunk, [0.20, 0.04, side * 0.10]);
        const glass = mix3(rest, eye, peer);
        const hand = reach(sk, near, sub3(glass, [0, 0.14, 0]), work * w);
        sk.put(Bone.prop15, glass, sk.facingViewer, work * w);
        const handleTop = sub3(glass, [0, 0.062, 0]), delta = sub3(hand, handleTop);
        sk.put(Bone.prop23, handleTop, Skeleton.swing(down, delta), scale3([1, len3(delta) / 0.12, 1], work * w));
        reach(sk, !near, sk.point(Bone.trunk, [0.14, 0.04, -side * 0.09]), peer * w);
    } else if (a.name === "balance") {
        const set = a.ramp(0.32, 0.48);
        // The beam swings and settles once the nut is on its pan.
        const since = max(0, a.t - a.length * 0.48);
        const tilt = -0.16 * (1 - set) + 0.10 * sin(since * 11) * exp(-since * 2.6) * set;
        const base = [0.45, 0.005, side * 0.07], beam = add3(base, [0, 0.28, 0]);
        const turn = rz(tilt);
        const left = sub3(add3(beam, apply(turn, [-0.14, 0, 0])), [0, 0.12, 0]);
        const right = sub3(add3(beam, apply(turn, [0.14, 0, 0])), [0, 0.12, 0]);
        sk.put(Bone.prop16, base, identity, work * w);
        sk.put(Bone.prop17, beam, turn, work * w);
        sk.put(Bone.prop18, left, identity, work * w);
        sk.put(Bone.prop19, right, identity, work * w);
        sk.put(Bone.prop20, add3(right, [0, 0.015, 0]), identity, work * w);
        const lift = a.ramp(0.13, 0.34);
        const nut = add3(
            mix3([0.25, 0.05, side * 0.09], add3(left, [0, 0.042, 0]), lift),
            [0, 0.08 * sin(PI * lift) * (1 - set), 0]);
        sk.put(Bone.prop2, nut, rz(-0.15 * set), work * w);
        reach(sk, near, add3(nut, [0, 0.015, side * 0.025]), a.during(0.10, 0.55) * w);
        look(sk, -0.30 * work, 0.08 * sin(a.t * 3) * a.during(0.55, 0.82), w);
    } else if (a.name === "tailComb") {
        const curl = a.ramp(0.12, 0.32) * (1 - a.ramp(0.78, 0.92));
        const points = curledTail(sk, curl * w, side);
        const pass = a.during(0.31, 0.77);
        const stroke = 0.5 + 0.5 * sin(a.t * 6);
        const target = add3(mix3(points[7], points[11], stroke), [0, 0.105, side * 0.045]);
        const hand = reach(sk, near, target, pass * w);
        sk.put(
            Bone.prop21, add3(hand, [0, -0.020, side * 0.015]), mul(sk.facingViewer, rz(0.16 * sin(a.t * 6))),
            work * w * pass);
        const shed = cycle(a.t, 0.8);
        const tuft = sin(PI * shed) * pass * work * w;
        if (tuft > 0.0001) {
            sk.put(
                Bone.prop22, [hand[0] - 0.04 * shed, max(0.02, hand[1] - 0.18 * shed), hand[2]], rz(shed * 2), tuft);
        }
        look(sk, -0.38 * pass, 0, w);
    }
}

/// Let the tail settle onto its fur, including during the entry to a seated
/// pose. The root, the paws, each segment's length and its twist about
/// itself are kept.
function settleGroomingTail(sk) {
    const link = max(0.001, len3(sub3(sk.origin(Bone.tail1), sk.origin(Bone.tail0))));
    const floor = 0.074;
    let at = sk.origin(Bone.tail0);
    for (const bone of tail) {
        const old = sk.turn(bone), direction = scale3(column(old, 1), -1);
        const dy = min(link, max(-link, max(direction[1] * link, floor - at[1])));
        let across = [direction[0], 0, direction[2]];
        if (dot3(across, across) < 1e-8) across = [1, 0, 0];
        const delta = add3(scale3(norm3(across), sqrt(max(0, link * link - dy * dy))), [0, dy, 0]);
        sk.put(bone, at, mul(Skeleton.swing(direction, norm3(delta)), old));
        at = add3(at, delta);
    }
}

/// The tail's own links keep their lengths while its end curls within reach
/// of a paw. Returns where each link begins.
function curledTail(sk, amount, side) {
    const link = max(0.001, len3(sub3(sk.origin(Bone.tail1), sk.origin(Bone.tail0))));
    let at = sk.origin(Bone.tail0);
    return tail.map((bone, i) => {
        const t = (i + 0.5) / 12;
        const wanted = Skeleton.swing(down, [0.20 + 1.0 * t, -0.80 + 0.90 * t, side * 0.85 * (1 - 0.45 * t)]);
        const turn = rotation(slerp(quaternion(sk.turn(bone)), quaternion(wanted), sat(amount)));
        const from = at;
        sk.put(bone, from, turn);
        at = add3(from, apply(turn, [0, -link, 0]));
        return from;
    });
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
        if (m.act && (m.act.name === "treasurePolish" || m.act.name === "tailComb")) settleGroomingTail(sk);
        dress(sk, m, "raccoon");
    },
};
