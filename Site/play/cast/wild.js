// What the corgi, the panda and the raccoon share at display time: a made
// face with eyes that blink and a jaw, and the two moves their turns are
// built from. A port of the app's Swift (LoopArt: Cast/Coat's
// NaturalAnimalHead, Cast/WildPortrait, and the helpers each of the three
// cast members carries).

import {
    Bone, Take, add3, columns, cross3, dot3, ease, f32, mix3, mul, norm3, rx, ry, rz, sat, scale3, sub3, up3,
} from "../skeleton.js";

const { sin, abs, max, floor, trunc } = Math;

/// The head and what the rig hangs on it.
export const face = [Bone.head, Bone.earL, Bone.earR, Bone.nose];

/// Nod and turn the head where the neck meets it. The face details stay
/// together: the eyes, lids and jaw are hung on the head afterwards.
export function look(sk, pitch, yaw, w) {
    sk.move(face, { turn: mul(ry(yaw * w), rz(pitch * w)), about: sk.origin(Bone.head) });
}

/// Bring a front paw toward `target` by `w`, solving the reach with the
/// rig's actual segment lengths. The paw keeps its place on the wrist and
/// tips by `angle`. Returns where it comes to.
export function reach(sk, near, target, w, angle = 0) {
    const side = near ? "L" : "R";
    const upper = Bone[`arm${side}`], lower = Bone[`elbow${side}`];
    const wrist = Bone[`wrist${side}`], hand = Bone[`hand${side}`];
    const old = sk.origin(hand), oldTurn = sk.turn(hand);
    const offset = sub3(old, sk.origin(wrist));
    const goal = sub3(mix3(old, target, sat(w)), offset);
    const shoulder = sk.origin(upper);
    const bend = sub3(sk.origin(lower), scale3(add3(shoulder, old), 0.5));
    const pole = dot3(bend, bend) > 1e-8 ? norm3(bend) : [-1, 0, near ? 0.2 : -0.2];
    const { end: tip } = sk.limb(upper, lower, shoulder, goal, pole);
    const end = add3(tip, offset);
    sk.lay(wrist, tip, end, true);
    sk.put(hand, end, mul(rz(angle * w), oldTurn));
    return end;
}

/// Which whole step of `width` the moment `u` of a turn is in, counted from
/// `from`. In single precision, as the app has it, so that the step changes
/// on the same frame.
export const stepOf = (u, from, width) => trunc(f32(f32(max(0, u - f32(from))) / f32(width)));

/// How far through its round something is that comes round `rate` times a
/// second: the `i`th of several, set `apart`. In single precision too, so
/// that it starts again on the same frame.
export const cycle = (t, rate, i = 0, apart = 0) => {
    const x = f32(f32(t * f32(rate)) + f32(i * f32(apart)));
    return x - trunc(x);
};

/// Where each animal's eye is on its head, which way it looks out of it,
/// and how large it is.
const eyes = {
    corgi: { at: [0.129, 0.096, 0.053], out: [0.88, 0.07, 0.47], radius: 0.0135 },
    panda: { at: [0.167, 0.043, 0.064], out: [0.95, 0.04, 0.31], radius: 0.0125 },
    raccoon: { at: [0.144, 0.048, 0.05], out: [0.91, 0.07, 0.41], radius: 0.0125 },
};
function eye(actor, side) {
    const e = eyes[actor];
    const out = norm3([e.out[0], e.out[1], side * e.out[2]]), across = norm3(cross3(up3, out));
    return {
        at: sub3([e.at[0], e.at[1], side * e.at[2]], scale3(out, e.radius * 0.12)),
        axes: columns(across, cross3(out, across), out),
    };
}

const drowsy = ["chinRest", "leafSort", "treasurePolish"], chewing = ["bamboo", "bambooFlute", "rinse"];
/// Where the jaw turns, on the head.
const hinge = [0.11, -0.031, 0];

/// The eyes, the lids and the jaw, hung on the head wherever a turn has
/// left it: irises on `tipL` and `tipR`, lids on `wingL` and `wingR`, the
/// jaw on `gear`. Every frame, after everything else.
export function dress(sk, m, actor) {
    // A blink every few seconds, not quite regularly. The time is taken in
    // single precision as the app takes it: after some minutes its rounding
    // is no longer small beside how quick a blink is.
    const t = f32(m.seconds), slot = floor(f32(t / f32(3.8)));
    const since = f32(t - f32(slot * f32(3.8))) - 0.8 - 0.55 * sin(f32(slot * f32(2.7)));
    let shut = max(ease(1 - abs(since - 0.09) / 0.09), 0.45 * f32(m.tired));
    const take = Take.of(m);
    if (take && drowsy.includes(take.name)) shut = max(shut, 0.30 * take.during(0.25, 0.85) * take.w);
    for (const side of [-1, 1]) {
        const e = eye(actor, side);
        const glance = mul(ry(0.035 * sin(t * 0.8) * side), rx(0.025 * f32(m.gaze)));
        sk.attach(side > 0 ? Bone.tipL : Bone.tipR, Bone.head, e.at, mul(e.axes, glance));
        sk.attach(side > 0 ? Bone.wingL : Bone.wingR, Bone.head, e.at, mul(e.axes, rx(-1.56 * (1 - shut))));
    }
    const chew = take && chewing.includes(take.name) ? 0.045 * abs(sin(take.t * 6)) * take.w : 0;
    const held = sat(f32(m.fetched));
    // The corgi's opens round what it carries, the others' as they chew.
    const jaw = actor === "corgi" ? 0.55 * held : chew * 0.5;
    sk.attach(Bone.gear, Bone.head, hinge, rz(-jaw));
}
