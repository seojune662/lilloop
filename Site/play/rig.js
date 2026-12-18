// The skeleton of a four-legged character. A port of the app's Swift
// (LoopArt: Skin, Paces, Quadruped). The mesh is fixed; at display time the
// only input is one set of joints, worked out here from the live motion.
// Lengths are body lengths, angles are radians.

const { sin, cos, sqrt, min, max, abs, PI } = Math;
const f32 = Math.fround;
const sat = (v) => min(1, max(0, v));
const ease = (v) => {
    const t = sat(v);
    return t * t * (3 - 2 * t);
};
const mix = (a, b, t) => a + (b - a) * t;
const mix2 = (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t];
const add2 = (a, b) => [a[0] + b[0], a[1] + b[1]];
const sub2 = (a, b) => [a[0] - b[0], a[1] - b[1]];
const mul2 = (a, b) => [a[0] * b[0], a[1] * b[1]];
const len2 = (a) => Math.hypot(a[0], a[1]);
const angleDown = (p) => Math.atan2(p[0], -p[1]);
const turned = (p, angle) => {
    const s = sin(angle), c = cos(angle);
    return [p[0] * c - p[1] * s, p[0] * s + p[1] * c];
};

// Rotations as nine numbers, one column after another.
const rx = (a) => [1, 0, 0, 0, cos(a), sin(a), 0, -sin(a), cos(a)];
const ry = (a) => [cos(a), 0, -sin(a), 0, 1, 0, sin(a), 0, cos(a)];
const rz = (a) => [cos(a), sin(a), 0, -sin(a), cos(a), 0, 0, 0, 1];
const identity = [1, 0, 0, 0, 1, 0, 0, 0, 1];
function mul(a, b) {
    const out = new Array(9);
    for (let c = 0; c < 3; c++) {
        for (let r = 0; r < 3; r++) {
            out[c * 3 + r] = a[r] * b[c * 3] + a[3 + r] * b[c * 3 + 1] + a[6 + r] * b[c * 3 + 2];
        }
    }
    return out;
}
const apply = (m, v) => [
    m[0] * v[0] + m[3] * v[1] + m[6] * v[2], m[1] * v[0] + m[4] * v[1] + m[7] * v[2],
    m[2] * v[0] + m[5] * v[1] + m[8] * v[2],
];

export const Bone = {};
[
    "trunk", "pelvis", "neck", "head", "earL", "earR", "nose", "pad", "ball", "gear",
    "thighL", "thighR", "calfL", "calfR", "shinL", "shinR", "footL", "footR",
    "armL", "armR", "elbowL", "elbowR", "wristL", "wristR", "handL", "handR",
    "wingL", "wingR", "tipL", "tipR",
    ...Array.from({ length: 12 }, (_, i) => `tail${i}`), ...Array.from({ length: 17 }, (_, i) => `cloth${i}`),
].forEach((name, i) => (Bone[name] = i));
export const BONES = 59;
const cloth = Array.from({ length: 17 }, (_, i) => Bone.cloth0 + i);
const tail = Array.from({ length: 12 }, (_, i) => Bone.tail0 + i);

/// Sixteen numbers a joint: three axes and where it is. The fourth number
/// of the last is how brightly that part is lit.
export class Skeleton {
    constructor(motion) {
        this.joints = new Float32Array(BONES * 16);
        for (let i = 0; i < BONES; i++) {
            this.joints.set([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1], i * 16);
        }
        this.view = ry(-f32(motion.heading));
    }
    place(bone, at, rot = identity, scale = [1, 1, 1], gain = 1) {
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
}

/// A periodic contact, not a list of poses. While planted the paw travels
/// backwards at exactly ground speed. Released, it follows a recovery arc
/// that leaves and meets the ground without a corner.
function footfall(cycles, duty, span, rise) {
    const phase = cycles - Math.floor(cycles);
    if (phase < duty) return { offset: (duty / 2 - phase) * span, height: 0, toe: 0, airborne: 0 };
    const u = (phase - duty) / (1 - duty);
    const hump = sin(u * PI);
    return {
        offset: span * (-duty / 2 - (1 - duty) * u + ease(u)), height: rise * hump * hump,
        toe: -sin(2 * u * PI) * hump, airborne: hump,
    };
}
const blendFall = (a, b, f) => ({
    offset: mix(a.offset, b.offset, f), height: mix(a.height, b.height, f), toe: mix(a.toe, b.toe, f),
    airborne: mix(a.airborne, b.airborne, f),
});

/// What every kind of body reads from the motion.
function drive(m, speed) {
    const d = {};
    d.t = f32(m.seconds);
    d.cycles = f32(m.stride % 1024);
    d.phase = d.cycles * 2 * PI;
    d.pace = f32(m.pace);
    d.run = sat(f32(m.speed) / speed);
    d.grip = f32(m.grip);
    d.air = f32(m.air) * (1 - d.grip);
    d.load = f32(m.load);
    d.gaze = f32(m.gaze);
    d.lean = f32(m.lean);
    d.wobble = f32(m.wobble);
    d.tired = f32(m.tired);
    const side = min(1, max(-1, cos(f32(m.heading)) * 1.3));
    // A support can vanish under a seated figure. The paws and hips let
    // go as the flight takes over, also during a turn.
    const planted = (1 - d.air) * (1 - d.grip);
    d.sit = f32(m.sit) * planted;
    d.aim = [f32(m.touchAt.x) * side, f32(m.touchAt.y)];
    d.touch = f32(m.touch) * planted * ease((abs(side) - 0.22) / 0.78);
    d.hand = [f32(m.hand.x) * side, f32(m.hand.y)];
    d.other = m.otherHand ? [f32(m.otherHand.x) * side, f32(m.otherHand.y)] : d.hand;
    d.look = f32(m.alert);
    d.reach = f32(m.vertical);
    d.dtail = sin(1.7 * d.t + 0.62 * sin(0.76 * d.t));
    d.stance = f32(m.stance);
    d.lead = f32(m.lead);
    d.headLead = f32(m.headLead);
    d.breath = sin(d.t * 2.17 + f32(m.breathOffset) + 0.13 * sin(d.t * 0.89));
    d.stretch = Math.tanh(d.reach * 0.34);
    d.yaw = d.headLead + (0.04 + 0.17 * (1 - d.look)) * (0.53 + 0.47 * sin(d.t * 1.49));
    return d;
}

/// Measured on the photograph of each animal, from its top left corner.
const studies = {
    tabby: {
        size: 0.69, aspect: 1.765, hip: [0.344, 0.431], shoulder: [0.729, 0.438], ear: [0.839, 0.265],
        backStart: 0.205, backEnd: 0.84,
        tail: [[0.293, 0.304], [0.241, 0.361], [0.197, 0.577], [0.157, 0.709], [0.089, 0.789], [0.014, 0.795]],
        paws: [[0.327, 0.947], [0.744, 0.947]], thickness: 1, step: 1.26, speed: 2.76, supple: 1, cat: true,
        pinna: { low: 0.866, high: 0.945, base: 0.16, spread: 0.065, lean: 0.283 },
    },
};

const RINGS = 73;
const vertebra = (ring) => min(cloth.length - 1, Math.trunc(ring * cloth.length / (RINGS + 1)));

export class Quadruped {
    constructor(actor) {
        const s = studies[actor];
        if (!s) throw new Error(`no study for ${actor}`);
        this.actor = actor;
        this.s = s;
        this.units = [s.aspect * s.size, -s.size];
        this.pivot = [(s.hip[0] + s.shoulder[0]) * 0.5, (s.hip[1] + s.shoulder[1]) * 0.5];
        this.footHeight = min(0.057, 0.034 * s.thickness);
        this.tailLength = 0;
        for (let i = 0; i + 1 < s.tail.length; i++) {
            this.tailLength += len2(mul2(sub2(s.tail[i + 1], s.tail[i]), this.units));
        }
        this.segment = this.tailLength / tail.length;
        // Where each vertebra sits at rest, along the body from the middle
        // of the back.
        const sum = new Array(cloth.length).fill(0), n = new Array(cloth.length).fill(0);
        for (let ring = 0; ring <= RINGS; ring++) {
            const x = mix(s.backStart, s.backEnd, ring / RINGS);
            sum[vertebra(ring)] += (x - this.pivot[0]) * this.units[0];
            n[vertebra(ring)] += 1;
        }
        this.vertebrae = sum.map((v, i) => v / max(1, n[i]));
    }
    fur(fraction) {
        const tailPoints = this.s.tail;
        let remaining = this.tailLength * fraction;
        for (let i = 0; i + 1 < tailPoints.length; i++) {
            const a = tailPoints[i], b = tailPoints[i + 1];
            const length = len2(mul2(sub2(b, a), this.units));
            if (length >= remaining) return mix2(a, b, remaining / length);
            remaining -= length;
        }
        return tailPoints[tailPoints.length - 1];
    }
    lengths(front) {
        const s = this.s;
        const reach = s.size * (1 - (front ? s.shoulder[1] : s.hip[1])) - this.footHeight;
        return front ? [0.47 * reach, 0.441 * reach, 0.117 * reach] : [0.487 * reach, 0.448 * reach, 0.231 * reach];
    }

    pose(m) {
        const s = this.s, units = this.units, footHeight = this.footHeight, supple = s.supple;
        const d = drive(m, s.speed);
        const sk = new Skeleton(m);
        const stride = s.step * (0.69 + 0.31 * d.run);
        const go = d.pace * (1 - d.air) * (1 - d.grip);
        const gallop = ease((d.run - 0.41) / 0.58);
        const bob = 0.024 * go * (0.5 - 0.5 * cos(2 * d.phase)) + gallop * go * 0.016 * sin(d.phase);
        const pull = d.grip * ease((d.hand[1] - 0.239) / 0.501);
        const press = d.grip * ease((0.654 - d.hand[1]) / 0.315) * ease(d.hand[1] / 0.317);
        const sit = d.sit;
        const bow = d.touch * ease((0.41 - d.aim[1]) / 0.31);
        // The back pitches about the loaded front legs.
        const spine = mul2(sub2(s.shoulder, s.hip), units);
        const drop = max(0, s.size * (1 - s.hip[1]) - 0.024 - 0.132 * sqrt(s.thickness));
        const slope = Math.asin(min(0.76, drop / len2(spine)));
        const pitch = sit * slope - 0.193 * bow;
        // A gallop rocks the whole back: the forehand rises as the front
        // legs push off and comes down again for their next landing.
        const rock = (0.039 + 0.052 * gallop * supple) * sin(d.phase) * go;
        const steady = d.air * d.stretch * 0.46 + pull * 1.176 - 0.091 * d.lean + 0.048 * d.wobble + pitch;
        const bank = steady + rock;
        // Gathered once a stride, after the front legs leave the ground
        // and the hind legs swing under; opened as the hind legs push off.
        // A crouch and a landing fold the back, a leap opens it.
        const gather = cos(d.phase - 2.07);
        const fold =
            supple * (0.3 * gallop * go * gather + 0.028 * (1 - gallop) * go * sin(2 * d.phase)) +
            supple * (0.24 * max(0, d.load) + 0.15 * sit - 0.2 * d.air * d.stretch - 0.12 * pull) + 0.012 * d.breath;
        // The back between hip and shoulder bends as one arc.
        const half = 0.5 * (s.shoulder[0] - s.hip[0]) * units[0], limit = 1.12 * half;
        const archAngle = (x) => -fold * max(-limit, min(limit, x)) / half;
        const archPoint = (x) => {
            const inside = max(-limit, min(limit, x));
            const k = fold / half;
            const p = abs(k) < 0.0001
                ? [inside, -0.5 * k * inside * inside] : [sin(k * inside) / k, (cos(k * inside) - 1) / k];
            const beyond = x - inside;
            if (beyond !== 0) {
                const a = archAngle(x);
                p[0] += cos(a) * beyond;
                p[1] += sin(a) * beyond;
            }
            return p;
        };
        const sag = archPoint(half)[1];
        const rootHeight =
            s.size * (1 - this.pivot[1]) - 0.025 - go * mix(0.052, 0.038, gallop) + bob - d.load * 0.131 +
            d.breath * 0.005;
        const root = [
            -0.014 + 0.033 * d.lean - 0.048 * pull + 0.052 * sit + 0.043 * d.touch,
            rootHeight + 0.125 * pull + 0.16 * press + d.air * 0.064 - 0.5 * drop * sit - 0.035 * bow,
        ];
        // Hip and shoulder keep their height while the back between them
        // rises into an arch or sinks as it opens.
        const place = (uv) => {
            const rest = mul2(sub2(uv, this.pivot), units);
            const bent = add2(archPoint(rest[0]), turned([0, rest[1]], archAngle(rest[0])));
            bent[1] -= sag;
            return add2(root, turned(bent, bank));
        };
        const hip = place(s.hip), shoulder = place(s.shoulder);
        const aim = d.gaze * 0.22 + 0.058 * d.breath + d.wobble * 0.091 - 0.45 * pitch;
        // The neck takes up most of what the chest does, so the eyes
        // travel level while the body works underneath them.
        const carried = steady + 0.3 * rock + 0.3 * archAngle(half);
        const head = add2(shoulder, turned(mul2(sub2(s.ear, s.shoulder), units), carried + aim - 0.22 * pull));
        const roll = rx(0.046 * go * sin(d.phase)), breathing = [1, 1 + 0.016 * d.breath, 1];
        sk.place(Bone.trunk, [root[0], root[1], 0], mul(rz(bank), roll), breathing);
        cloth.forEach((band, i) => {
            const x = this.vertebrae[i];
            const turn = bank + archAngle(x);
            const bent = archPoint(x);
            bent[1] -= sag;
            const at = sub2(add2(root, turned(bent, bank)), turned([x, 0], turn));
            sk.place(band, [at[0], at[1], 0], mul(rz(turn), roll), breathing);
        });
        const skull = mul(
            mul(rz(carried * 0.48 + aim + 0.027 * sin(d.phase * 2) * go), ry(-d.yaw)), rx(0.04 * d.dtail));
        sk.place(Bone.head, [head[0], head[1], 0], skull);
        const ear = s.pinna;
        if (ear) {
            const pivot = [(ear.low + ear.high) * 0.5, ear.base];
            for (const near of [true, false]) {
                const sign = near ? 1 : -1;
                const local = mul2(sub2(pivot, s.ear), units);
                const offset = apply(skull, [local[0], local[1], sign * ear.spread]);
                const restless = Math.pow(sat(0.51 + 0.49 * sin(d.t * 2.73 + 1.2 * sign)), 11);
                // Ears trail what the head does: back in a run, flat as a
                // landing is taken up, thrown by a sudden stop.
                const late = 0.26 * max(0, d.load) + 0.21 * d.wobble;
                const angle = 0.068 * sign + 0.23 * go + 0.131 * d.stretch * d.air + 0.121 * restless + late;
                const axes = mul(mul(mul(skull, rz(angle)), rx(sign * ear.lean)), ry(-0.23 * sign));
                sk.place(
                    near ? Bone.earL : Bone.earR, [head[0] + offset[0], head[1] + offset[1], offset[2]], axes,
                    [1, 1, 1], near ? 1 : 0.946);
            }
        }
        sk.length(Bone.neck, shoulder, head, 0, len2(mul2(sub2(s.ear, s.shoulder), units)));
        if (s.tail.length) {
            const first = place(s.tail[0]);
            let last = [first[0], first[1], 0];
            tail.forEach((bone, i) => {
                const t = i / tail.length;
                const wave = 0.34 * sin(2.9 * d.t - 4.4 * t) + 0.19 * sin(d.phase - 3.1 * t) * go;
                const up = s.cat ? 0.73 * (1 - 0.83 * go) : 0;
                const pelvis = bank - pitch + 0.6 * archAngle(-half);
                // The far end of a tail is late: it hangs below a rising
                // body, streams above a falling one and dips at a landing.
                const trailing = t * (0.42 * d.air * d.stretch + 0.38 * max(0, d.load));
                const sweep = pelvis * (1 - t) + wave - up - 0.44 * d.lean * (1 - t) + 0.48 * d.wobble + trailing;
                const delta = mul2(sub2(this.fur(t + 1 / 12), this.fur(t)), units);
                let theta = angleDown(delta) + sweep;
                if (last[1] < 0.14) theta -= ease((0.14 - last[1]) / 0.13) * 1.14;
                const side = 0.32 * sin(1.94 * d.t - t * 4.2) + 0.27 * d.wobble;
                const basis = mul(rz(theta), rx(side));
                sk.place(bone, last, basis);
                const step = apply(basis, [0, -this.segment, 0]);
                last = [last[0] + step[0], last[1] + step[1], last[2] + step[2]];
            });
        }
        for (const near of [false, true]) {
            const side = near ? 1 : -1;
            const gain = near ? 1.005 : 0.835;
            for (const front of [false, true]) {
                const sign = front ? 1 : -1;
                const l = this.lengths(front);
                const rootJoint = front ? shoulder : hip;
                const z = side * (front ? 0.083 : 0.076) * sqrt(s.thickness);
                const duty = mix(0.57, 0.279, d.run);
                const rise = (0.073 + 0.069 * d.run) * (front ? 0.94 : 1);
                const walk = footfall(d.cycles + (near ? 0 : 0.5) + (front ? 0 : 0.42), duty, stride, rise);
                const bound = footfall(d.cycles + (near ? 0 : 0.145) + (front ? 0 : 0.48), duty, stride, rise);
                const footstep = blendFall(walk, bound, gallop);
                const rest = (front ? s.shoulder[0] - this.pivot[0] : s.hip[0] - this.pivot[0]) * units[0];
                const center = rest * (0.6 + 0.4 * d.stance) + side * 0.029 * (1 - go);
                let toe = [center + go * footstep.offset, footHeight + footstep.height * go];
                const high = d.stretch;
                const extent = (0.167 + 0.087 * high) * (0.66 + 0.39 * d.run) + side * d.lead * 0.051;
                const flying = [
                    rootJoint[0] + sign * extent + high * 0.089,
                    rootJoint[1] - 0.168 + sign * high * 0.128 + 0.041 * side * d.lead + 0.046 * (1 - d.stance),
                ];
                toe = mix2(toe, flying, d.air);
                const cycle = sin(d.phase + (near ? 0 : PI));
                const target = near ? d.hand : d.other;
                const rim = target[1];
                let planted;
                if (front) {
                    // Further onto the top one paw at a time. A contact
                    // below the head is no longer a wall.
                    const step = near ? ease((0.53 - rim) / 0.229) : ease((0.307 - rim) / 0.193);
                    const x = mix(target[0] + 0.021, center, step);
                    planted = [x, rim + footHeight * (0.61 + 0.39 * step) + 0.064 * sin(step * PI)];
                } else {
                    const push = ease((0.37 + side * 0.022 - rim) / 0.158);
                    const step = ease((0.202 + side * 0.019 - rim) / 0.139);
                    const wall = min(0.231 + 0.029 * cycle, target[0] - 0.037);
                    const up = mix(0.139 + 0.094 * cycle, max(0, rim) + 0.038 * sin(step * PI), push);
                    planted = [mix(wall, center, step), footHeight + up];
                }
                toe = mix2(toe, planted, d.grip);
                if (front) {
                    if (near) {
                        const goal = [max(0.031, d.aim[0] - 0.012), max(footHeight, d.aim[1] + 0.011)];
                        toe = mix2(toe, goal, d.touch);
                        toe[1] += 0.109 * sin(d.touch * PI);
                    }
                    toe[0] += 0.021 * sit;
                } else {
                    toe[0] = mix(toe[0], hip[0] + 0.11 + side * 0.022, sit);
                }
                // A compressed hind leg folds at the hock.
                const floor = max(footHeight, rootJoint[1] - l[2] - 0.084);
                const extended = front ? max(d.grip, d.touch, d.air) : 0;
                toe[1] = mix(min(toe[1], floor), toe[1], extended);
                // The chain has a length, whatever gap opens under it.
                const length = (l[0] + l[1] + l[2]) * 1.085;
                const delta = sub2(toe, rootJoint);
                const span = len2(delta);
                if (span * span > length * length) {
                    toe = [rootJoint[0] + delta[0] / span * length, rootJoint[1] + delta[1] / span * length];
                }
                const ankleAngle = front
                    ? 0.072 + 0.38 * footstep.toe * go + 0.71 * pull : 0.26 + 0.34 * footstep.toe * go + 0.56 * pull;
                const ankle = sub2(toe, turned([0, -l[2]], ankleAngle));
                const knee = Skeleton.hinge(rootJoint, ankle, l[0], l[1], front ? -1 : 1);
                const L = near ? "L" : "R";
                sk.length(Bone[(front ? "arm" : "thigh") + L], rootJoint, knee, z, l[0], gain);
                sk.length(Bone[(front ? "elbow" : "calf") + L], knee, ankle, z, l[1], gain);
                sk.length(Bone[(front ? "wrist" : "shin") + L], ankle, toe, z, l[2], gain);
                sk.flat(
                    Bone[(front ? "hand" : "foot") + L], toe, z, 0.61 * footstep.toe * go + 0.47 * d.air * sign + pull * 0.9,
                    1, gain);
            }
        }
        return sk;
    }
}
