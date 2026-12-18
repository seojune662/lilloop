// The joints every body is drawn from, and the tools for placing them. A port
// of the app's Swift (LoopArt: Skin's Skeleton, and Cast/Stagecraft). Lengths
// are body heights, angles are radians. Axes of the body: x ahead of it, y
// up, z to the side the viewer sees when it faces right.

const { sin, cos, sqrt, min, max, abs, PI } = Math;
export const f32 = Math.fround;
export const sat = (v) => min(1, max(0, v));
export const ease = (v) => {
    const t = sat(v);
    return t * t * (3 - 2 * t);
};
export const mix = (a, b, t) => a + (b - a) * t;

// Points on a photograph: two numbers.
export const mix2 = (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t];
export const add2 = (a, b) => [a[0] + b[0], a[1] + b[1]];
export const sub2 = (a, b) => [a[0] - b[0], a[1] - b[1]];
export const mul2 = (a, b) => [a[0] * b[0], a[1] * b[1]];
export const len2 = (a) => Math.hypot(a[0], a[1]);
export const angleDown = (p) => Math.atan2(p[0], -p[1]);
export const turned = (p, angle) => {
    const s = sin(angle), c = cos(angle);
    return [p[0] * c - p[1] * s, p[0] * s + p[1] * c];
};

// Points in space: three numbers.
export const v3 = (x, y, z) => [x, y, z];
export const add3 = (a, b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]];
export const sub3 = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
export const scale3 = (a, k) => [a[0] * k, a[1] * k, a[2] * k];
export const dot3 = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
export const cross3 = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
export const len3 = (a) => Math.hypot(a[0], a[1], a[2]);
export const norm3 = (a) => {
    const n = len3(a);
    return [a[0] / n, a[1] / n, a[2] / n];
};
export const mix3 = (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];
export const right3 = [1, 0, 0], up3 = [0, 1, 0], front3 = [0, 0, 1];

// Rotations as nine numbers, one column after another.
export const identity = [1, 0, 0, 0, 1, 0, 0, 0, 1];
export const rx = (a) => [1, 0, 0, 0, cos(a), sin(a), 0, -sin(a), cos(a)];
export const ry = (a) => [cos(a), 0, -sin(a), 0, 1, 0, sin(a), 0, cos(a)];
export const rz = (a) => [cos(a), sin(a), 0, -sin(a), cos(a), 0, 0, 0, 1];
/// A turn by `angle` about any axis of length one.
export function rot(axis, angle) {
    const [x, y, z] = axis, c = cos(angle), s = sin(angle), t = 1 - c;
    return [
        t * x * x + c, t * x * y + s * z, t * x * z - s * y,
        t * x * y - s * z, t * y * y + c, t * y * z + s * x,
        t * x * z + s * y, t * y * z - s * x, t * z * z + c,
    ];
}
export function mul(a, b) {
    const out = new Array(9);
    for (let c = 0; c < 3; c++) {
        for (let r = 0; r < 3; r++) {
            out[c * 3 + r] = a[r] * b[c * 3] + a[3 + r] * b[c * 3 + 1] + a[6 + r] * b[c * 3 + 2];
        }
    }
    return out;
}
/// Several turns, the last applied first, as they are written in the app.
export const mulAll = (...list) => list.reduce(mul);
export const apply = (m, v) => [
    m[0] * v[0] + m[3] * v[1] + m[6] * v[2], m[1] * v[0] + m[4] * v[1] + m[7] * v[2],
    m[2] * v[0] + m[5] * v[1] + m[8] * v[2],
];
export const transpose = (m) => [m[0], m[3], m[6], m[1], m[4], m[7], m[2], m[5], m[8]];
export const column = (m, i) => [m[i * 3], m[i * 3 + 1], m[i * 3 + 2]];
export const columns = (x, y, z) => [x[0], x[1], x[2], y[0], y[1], y[2], z[0], z[1], z[2]];
/// Axes with y along `axis` and z as near `facing` as that allows.
export function axes(axis, facing = front3) {
    const y = norm3(axis);
    const other = abs(dot3(y, facing)) > 0.998 ? (abs(y[0]) < 0.95 ? right3 : up3) : facing;
    const x = norm3(cross3(y, other));
    return columns(x, y, cross3(x, y));
}

export const Bone = {};
[
    "trunk", "pelvis", "neck", "head", "earL", "earR", "nose", "pad", "ball", "gear",
    "thighL", "thighR", "calfL", "calfR", "shinL", "shinR", "footL", "footR",
    "armL", "armR", "elbowL", "elbowR", "wristL", "wristR", "handL", "handR",
    "wingL", "wingR", "tipL", "tipR",
    ...Array.from({ length: 12 }, (_, i) => `tail${i}`), ...Array.from({ length: 17 }, (_, i) => `cloth${i}`),
    // Spare joints for what one character has and its rig does not: a prop,
    // an eyelid. Out of sight unless its cast member puts them somewhere.
    ...Array.from({ length: 24 }, (_, i) => `prop${i}`),
].forEach((name, i) => (Bone[name] = i));
export const BONES = 83;
export const cloth = Array.from({ length: 17 }, (_, i) => Bone.cloth0 + i);
export const tail = Array.from({ length: 12 }, (_, i) => Bone.tail0 + i);
export const prop = Array.from({ length: 24 }, (_, i) => Bone.prop0 + i);
export const everyBone = Array.from({ length: BONES }, (_, i) => i);

const ones = [1, 1, 1];
const unit = (v) => (dot3(v, v) > 1e-12 ? norm3(v) : v);

/// Sixteen numbers a joint: three axes and where it is. The fourth number
/// of the last is how brightly that part is lit.
export class Skeleton {
    constructor(motion) {
        this.joints = new Float32Array(BONES * 16);
        for (let i = 0; i < BONES; i++) {
            this.joints.set([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1], i * 16);
        }
        this.view = ry(-f32(motion.heading));
        this.back = transpose(this.view);
        /// The made length of each limb segment, as the rig last gave it.
        this.rests = new Float32Array(BONES);
    }
    place(bone, at, rot = identity, scale = ones, gain = 1) {
        const r = mul(this.view, rot), o = apply(this.view, at), j = this.joints, k = bone * 16;
        j[k] = r[0] * scale[0]; j[k + 1] = r[1] * scale[0]; j[k + 2] = r[2] * scale[0]; j[k + 3] = 0;
        j[k + 4] = r[3] * scale[1]; j[k + 5] = r[4] * scale[1]; j[k + 6] = r[5] * scale[1]; j[k + 7] = 0;
        j[k + 8] = r[6] * scale[2]; j[k + 9] = r[7] * scale[2]; j[k + 10] = r[8] * scale[2]; j[k + 11] = 0;
        j[k + 12] = o[0]; j[k + 13] = o[1]; j[k + 14] = o[2]; j[k + 15] = gain;
    }
    flat(bone, at, z, angle = 0, span = 1, gain = 1) {
        this.place(bone, [at[0], at[1], z], rz(angle), [1, span, 1], gain);
    }
    length(bone, a, b, z, rest, gain = 1) {
        const d = sub2(b, a);
        this.rests[bone] = rest;
        this.flat(bone, a, z, angleDown(d), max(0.52, min(1.2, len2(d) / max(0.001, rest))), gain);
    }
    /// Two links and a knee or an elbow, bent to the side given.
    static hinge(a, b, l1, l2, pole) {
        const delta = sub2(b, a);
        const length = max(0.0001, len2(delta));
        const axis = [delta[0] / length, delta[1] / length];
        // A limb pulled to its full length locks, and the joint then snaps
        // sideways as it unlocks. The last part of the reach is taken up
        // gradually, so a knee keeps a little bend.
        const full = l1 + l2, soft = 0.035 * full, firm = full - soft;
        const reach = length > firm ? firm + soft * (1 - Math.exp((firm - length) / soft)) : length;
        const d = min(full - 0.00001, max(abs(l1 - l2) + 0.00001, reach));
        const x = (l1 * l1 - l2 * l2 + d * d) / (2 * d);
        const y = sqrt(max(0, l1 * l1 - x * x)) * pole;
        const k = x * length / d;
        return [a[0] + axis[0] * k - axis[1] * y, a[1] + axis[1] * k + axis[0] * y];
    }

    // What follows is for whoever choreographs a turn. Everything is in the
    // body's own axes, from the ground under it. The camera is applied when
    // a bone is stored and taken off again when it is read.

    stored(bone) {
        const j = this.joints, k = bone * 16;
        return [j[k], j[k + 1], j[k + 2], j[k + 4], j[k + 5], j[k + 6], j[k + 8], j[k + 9], j[k + 10]];
    }
    position(bone) {
        const j = this.joints, k = bone * 16;
        return [j[k + 12], j[k + 13], j[k + 14]];
    }
    /// Where a bone is. For a limb segment that is its upper joint: the
    /// shoulder for `armL`, the elbow for `elbowL`, the knee for `calfL`.
    origin(bone) {
        return apply(this.back, this.position(bone));
    }
    /// Its axes, as columns, including any stretch the rig gave it.
    basis(bone) {
        return mul(this.back, this.stored(bone));
    }
    /// The same without the stretch.
    turn(bone) {
        const r = this.basis(bone);
        return columns(unit(column(r, 0)), unit(column(r, 1)), unit(column(r, 2)));
    }
    /// A point given in a bone's own axes.
    point(bone, local) {
        return add3(this.origin(bone), apply(this.turn(bone), local));
    }
    /// How brightly a bone is lit. The rig dims the far limbs a little.
    brightness(bone) {
        return this.joints[bone * 16 + 15];
    }
    /// Put a bone somewhere, keeping its brightness. `scale` is one number
    /// or three.
    put(bone, at, rot = identity, scale = ones) {
        this.place(bone, at, rot, typeof scale === "number" ? [scale, scale, scale] : scale, this.brightness(bone));
    }
    /// Out of sight: no size, at a place that does not widen the picture.
    hide(bone, at = null) {
        this.place(bone, at ?? this.origin(Bone.trunk), identity, [0, 0, 0], 1);
    }
    /// Hang one bone on another: a place and axes in that bone's own frame.
    /// It takes the brightness of what it hangs on.
    attach(bone, parent, at = [0, 0, 0], rot = identity, scale = ones) {
        const r = this.turn(parent);
        this.place(
            bone, add3(this.origin(parent), apply(r, at)), mul(r, rot),
            typeof scale === "number" ? [scale, scale, scale] : scale, this.brightness(parent));
    }
    /// Move bones as one rigid piece: turned about a pivot, then shifted.
    move(bones, { by = [0, 0, 0], turn = identity, about = [0, 0, 0] } = {}) {
        const seen = mul(mul(this.view, turn), this.back);
        const centre = apply(this.view, about), offset = apply(this.view, by);
        const j = this.joints;
        for (const bone of bones) {
            const k = bone * 16;
            const p = add3(add3(centre, apply(seen, sub3([j[k + 12], j[k + 13], j[k + 14]], centre))), offset);
            const x = apply(seen, [j[k], j[k + 1], j[k + 2]]), y = apply(seen, [j[k + 4], j[k + 5], j[k + 6]]);
            const z = apply(seen, [j[k + 8], j[k + 9], j[k + 10]]);
            j[k] = x[0]; j[k + 1] = x[1]; j[k + 2] = x[2]; j[k + 3] = 0;
            j[k + 4] = y[0]; j[k + 5] = y[1]; j[k + 6] = y[2]; j[k + 7] = 0;
            j[k + 8] = z[0]; j[k + 9] = z[1]; j[k + 10] = z[2]; j[k + 11] = 0;
            j[k + 12] = p[0]; j[k + 13] = p[1]; j[k + 14] = p[2];
        }
    }
    /// The whole figure, spare bones and all: a hop, a somersault, a roll.
    moveAll(how) {
        this.move(everyBone, how);
    }
    /// Turn one bone about its own origin: a nod, a tilt of the head.
    swivel(bone, r) {
        this.move([bone], { turn: r, about: this.origin(bone) });
    }
    /// One segment from `a` toward `b`. It keeps its made length unless
    /// `stretched`, when it is drawn out or in to end at `b`, as far as the
    /// rig lets a segment go.
    lay(bone, a, b, stretched = false) {
        const d = sub3(b, a);
        if (!(dot3(d, d) > 1e-10)) return;
        const rest = this.rests[bone];
        const span = stretched && rest > 0.0001 ? max(0.52, min(1.2, len3(d) / rest)) : 1;
        this.put(bone, a, Skeleton.swing([0, -1, 0], d), [1, span, 1]);
    }
    /// The way to the viewer and to the right of the screen, in the body's
    /// axes, whichever way it is turned.
    get toViewer() {
        return apply(this.back, front3);
    }
    get toScreenRight() {
        return apply(this.back, right3);
    }
    /// Axes that face the viewer squarely.
    get facingViewer() {
        return this.back;
    }
    /// The least turn that takes one direction to another.
    static swing(a, b) {
        const u = norm3(a), v = norm3(b);
        const c = dot3(u, v);
        if (c > 0.99999) return identity;
        if (c < -0.99999) {
            // Straight back: any axis across will do. Take the steadier one.
            const side = abs(u[2]) < 0.9 ? front3 : right3;
            return rot(norm3(cross3(u, side)), PI);
        }
        // The shortest arc, as a quaternion and then as axes.
        const w = cross3(u, v);
        const n = Math.hypot(w[0], w[1], w[2], 1 + c);
        const x = w[0] / n, y = w[1] / n, z = w[2] / n, s = (1 + c) / n;
        return [
            1 - 2 * (y * y + z * z), 2 * (x * y + z * s), 2 * (x * z - y * s),
            2 * (x * y - z * s), 1 - 2 * (x * x + z * z), 2 * (y * z + x * s),
            2 * (x * z + y * s), 2 * (y * z - x * s), 1 - 2 * (x * x + y * y),
        ];
    }
    /// Two segments from `a` to `b` in space, the joint between them pushed
    /// toward `pole` (a direction: where the elbow or the knee points).
    /// Returns where the joint and the end come to. The segments keep their
    /// made lengths, as the rig last gave them, unless `lengths` says
    /// otherwise; a target out of reach is met as far as the limb goes. The
    /// end bone (hand, foot) is not touched.
    limb(upper, lower, a, b, pole, lengths = null) {
        const l1 = lengths ? lengths[0] : this.rests[upper], l2 = lengths ? lengths[1] : this.rests[lower];
        if (!(l1 > 0.0001 && l2 > 0.0001)) return { joint: a, end: b };
        let delta = sub3(b, a);
        let d = len3(delta);
        if (d < 0.0001) {
            delta = [0, -0.0001, 0];
            d = 0.0001;
        }
        const axis = scale3(delta, 1 / d);
        // The last of the reach is taken up gradually, as in `hinge`.
        const full = l1 + l2, soft = 0.035 * full, firm = full - soft;
        const reach = d > firm ? firm + soft * (1 - Math.exp((firm - d) / soft)) : d;
        const span = min(full - 0.00001, max(abs(l1 - l2) + 0.00001, reach));
        const along = (l1 * l1 - l2 * l2 + span * span) / (2 * span);
        const out = sqrt(max(0, l1 * l1 - along * along));
        let across = sub3(pole, scale3(axis, dot3(pole, axis)));
        if (dot3(across, across) < 1e-8) {
            across = abs(axis[1]) < 0.9 ? up3 : right3;
            across = sub3(across, scale3(axis, dot3(across, axis)));
        }
        const joint = add3(add3(a, scale3(axis, along)), scale3(norm3(across), out));
        const end = add3(a, scale3(axis, span));
        const down = [0, -1, 0];
        const first = Skeleton.swing(down, sub3(joint, a));
        const second = mul(Skeleton.swing(sub3(joint, a), sub3(end, joint)), first);
        this.put(upper, a, first);
        this.put(lower, joint, second);
        return { joint, end };
    }
}

/// The turn in progress, as whoever choreographs it wants it. Nil when the
/// motion has none.
export class Take {
    static of(m) {
        return m.act ? new Take(m.act) : null;
    }
    constructor(act) {
        this.name = act.name;
        /// Seconds since it began, and how many it lasts.
        this.t = f32(act.time);
        this.length = f32(act.length);
        /// From 0 to 1 through it.
        this.u = f32(act.length > 0 ? min(1, max(0, act.time / act.length)) : 1);
        /// How much of the body the turn has, from 0 to 1. Blend every
        /// change to the pose by this and nothing is ever cut to.
        this.w = f32(act.presence) * ease((this.length - this.t) / 0.25);
        /// From 0 up to 1, fixed for this one performance.
        this.seed = f32(act.seed);
    }
    /// From 0 to 1 between two moments of the turn, given as parts of it.
    ramp(a, b) {
        return ease((this.u - a) / max(0.0001, b - a));
    }
    /// 1 between two moments of the turn, rising and falling over `soft`.
    during(a, b, soft = 0.06) {
        return ease((this.u - a) / soft) * ease((b - this.u) / soft);
    }
    /// The same two in seconds.
    rise(from, to) {
        return ease((this.t - from) / max(0.0001, to - from));
    }
    span(from, to, soft = 0.12) {
        return ease((this.t - from) / soft) * ease((to - this.t) / soft);
    }
    /// Which beat this is and how far through it, for beats of `seconds`.
    beat(seconds, from = 0) {
        const x = max(0, this.t - from) / seconds;
        return { index: Math.trunc(x), part: x - Math.floor(x) };
    }
}

/// A rig together with what one character adds to it. `member` has any of
/// `direct(m)`, which may change the motion it is given, and
/// `finish(sk, m)`, which places the spare bones and re-poses what a turn
/// needs.
export class Performer {
    constructor(base, member = {}) {
        this.base = base;
        this.member = member;
    }
    pose(m) {
        let motion = m;
        if (this.member.direct) {
            motion = { ...m, act: m.act ? { ...m.act } : null };
            this.member.direct(motion);
        }
        const sk = this.base.pose(motion);
        // A spare bone nobody places is out of sight, not at the feet.
        const at = sk.origin(Bone.trunk);
        for (const bone of prop) sk.hide(bone, at);
        if (this.member.finish) this.member.finish(sk, motion);
        return sk;
    }
}
