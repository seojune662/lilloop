// The ginger tabby cat: what it has besides the rig it shares with other
// four-legged bodies, and how each of its turns (antics.js) looks. A port of
// the app's Swift (LoopArt: Cast/Tabby, with the eyelids of
// Cast/FelinePortrait and the floor contact of Cast/Coat). The parts
// themselves (eyelids, a jaw, a bowl, a cushion, a ball of yarn) are in the
// mesh; this places them, and re-poses the body for a turn, on every frame.

import {
    Bone, Skeleton, Take, add2, add3, apply, cloth, column, cross3, dot3, ease, f32, identity, len3, mix, mix3, mul,
    mulAll, norm3, rot, rx, ry, rz, sat, scale3, sub3, tail, transpose, turned, up3,
} from "../skeleton.js";

const { sin, cos, sqrt, atan, atan2, exp, min, max, abs, PI } = Math;

// Measures

/// The rig's own measures of this cat, which it keeps to itself.
const Made = (() => {
    /// Body heights to one width of the side photograph.
    const across = 1.765 * 0.69;
    /// Where each vertebra is along the back, from the middle of it.
    const n = cloth.length, rings = 73;
    const sum = new Array(n).fill(0), count = new Array(n).fill(0);
    for (let ring = 0; ring <= rings; ring++) {
        const x = mix(0.205, 0.84, ring / rings);
        const i = min(n - 1, Math.trunc(ring * n / (rings + 1)));
        sum[i] += (x - 0.5365) * across;
        count[i] += 1;
    }
    return {
        /// Half the way from hip to shoulder.
        half: 0.5 * (0.729 - 0.344) * across,
        /// Where the tail leaves the back, from the middle of it.
        tail: [-0.2965, 0.09],
        vertebrae: sum.map((v, i) => v / max(1, count[i])),
    };
})();

/// Places on the head, in its own axes: x to the nose from where the neck
/// meets the skull, y up, z to the near side.
const Head = {
    hinge: [0.112, -0.016, 0],
    lips: [0.176, -0.012, 0],
    /// Where the made skull has its eye sockets, near and far. The app
    /// seats each eye on the surface when it builds the head, so these are
    /// read off the mesh it made: the middle of each eye there, less the
    /// 0.0015 the eye stands out along its own axis.
    sockets: [[0.16088986, 0.055, 0.04989778], [0.16144788, 0.055, -0.05025607]],
    /// How far round from straight out to the side the eye looks.
    eyeTurn: 1.0,
    socket(side) {
        return this.sockets[side > 0 ? 0 : 1];
    },
    eyeAxes(side) {
        return ry(side > 0 ? this.eyeTurn : PI - this.eyeTurn);
    },
};

/// The spare bones its parts are made on.
const Part = {
    lidL: Bone.prop0, lidR: Bone.prop1, jaw: Bone.prop2,
    bowl: Bone.prop3, food: Bone.prop4,
    crumbs: [Bone.prop5, Bone.prop6, Bone.prop7],
    zed: [Bone.prop8, Bone.prop9],
    mark: Bone.prop10,
    cushion: Bone.prop11,
    yarn: Bone.prop12,
    thread: [Bone.prop13, Bone.prop14, Bone.prop15, Bone.prop16, Bone.prop17, Bone.prop18],
};

/// The four legs: near fore, far fore, near hind, far hind.
const limbs = [
    { upper: Bone.armL, lower: Bone.elbowL, end: Bone.wristL, paw: Bone.handL, fore: true },
    { upper: Bone.armR, lower: Bone.elbowR, end: Bone.wristR, paw: Bone.handR, fore: true },
    { upper: Bone.thighL, lower: Bone.calfL, end: Bone.shinL, paw: Bone.footL, fore: false },
    { upper: Bone.thighR, lower: Bone.calfR, end: Bone.shinR, paw: Bone.footR, fore: false },
];

const down3 = [0, -1, 0];
const lengthSquared = (v) => dot3(v, v);
/// From 0 to 1 as the end of a turn comes: between `from` and `to` seconds
/// before it.
const ending = (take, from, to) => ease((from - (take.length - take.t)) / max(0.0001, from - to));

// From one turn part of the way to another

/// A turn as four numbers: an axis scaled by the sine of half its angle,
/// and the cosine of that.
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

/// The turn part of the way from `a` to `b`, by the shorter way round.
function between(a, b, t) {
    const p = quaternion(a);
    let q = quaternion(b);
    if (p[0] * q[0] + p[1] * q[1] + p[2] * q[2] + p[3] * q[3] < 0) q = q.map((v) => -v);
    const angle = 2 * atan2(
        Math.hypot(p[0] - q[0], p[1] - q[1], p[2] - q[2], p[3] - q[3]),
        Math.hypot(p[0] + q[0], p[1] + q[1], p[2] + q[2], p[3] + q[3]));
    const sinc = (x) => (x === 0 ? 1 : sin(x) / x);
    const s = 1 - t, each = 1 / sinc(angle);
    const blend = p.map((v, i) => sinc(s * angle) * each * s * v + sinc(t * angle) * each * t * q[i]);
    const n = Math.hypot(blend[0], blend[1], blend[2], blend[3]);
    const x = blend[0] / n, y = blend[1] / n, z = blend[2] / n, w = blend[3] / n;
    return [
        1 - 2 * (y * y + z * z), 2 * (x * y + z * w), 2 * (x * z - y * w),
        2 * (x * y - z * w), 1 - 2 * (x * x + z * z), 2 * (y * z + x * w),
        2 * (x * z + y * w), 2 * (y * z - x * w), 1 - 2 * (x * x + y * y),
    ];
}

// Small life, always

/// What the face and ears show this frame. Turns write to it.
class Mien {
    /// From open (0) to shut (1), each eye.
    lidL = 0;
    lidR = 0;
    /// How far the jaw hangs, in radians.
    jaw = 0;
    /// Ears tipped back and laid out sideways, in radians.
    earsBack = 0;
    earsFlat = 0;
    earL = 0;
    earR = 0;
    get lids() {
        return max(this.lidL, this.lidR);
    }
    set lids(value) {
        this.lidL = value;
        this.lidR = value;
    }
}

/// A short pulse now and then: 1 for a moment, 0 otherwise. The clock is
/// kept as coarsely as the app keeps it: minutes in, that rounding is what
/// decides how far a blink has got.
function now(t, period, phase, seconds) {
    const x = f32(f32(t / f32(period)) + f32(phase));
    const s = f32((x - Math.floor(x)) * f32(period));
    return ease(s / (0.3 * seconds)) * ease((seconds - s) / (0.6 * seconds));
}

function idle(m) {
    const t = f32(m.seconds);
    const mien = new Mien();
    const blink = max(now(t, 4.3, 0.2, 0.22), now(t, 7.9, 0.55, 0.26));
    mien.lids = max(0.1 + 0.3 * f32(m.tired), blink);
    mien.earL = 0.5 * now(t, 6.1, 0.7, 0.3);
    mien.earR = 0.5 * now(t, 8.7, 0.35, 0.34);
    return mien;
}

/// Hang the made parts of the face on the head, wherever a turn has left it.
function dress(sk, mien) {
    const skull = sk.turn(Bone.head);
    for (const [bone, own, side] of [[Bone.earL, mien.earL, 1], [Bone.earR, mien.earR, -1]]) {
        const back = mien.earsBack + own, flat = mien.earsFlat;
        if (!(abs(back) > 0.0005 || abs(flat) > 0.0005)) continue;
        sk.move([bone], { turn: mulAll(skull, rx(side * flat), rz(back), transpose(skull)), about: sk.origin(bone) });
    }
    for (const [bone, shut, side] of [[Part.lidL, mien.lidL, 1], [Part.lidR, mien.lidR, -1]]) {
        // A lid hangs from the top of its eye and is drawn down over it.
        const axes = Head.eyeAxes(side);
        sk.attach(
            bone, Bone.head, add3(Head.socket(side), apply(axes, [0, 0.012, 0])), axes, [1, max(0.001, sat(shut)), 1]);
    }
    const open = max(0, mien.jaw);
    if (open > 0.002) sk.attach(Part.jaw, Bone.head, Head.hinge, rz(-open), ease(open / 0.1));
}

// The body, posed again

/// The back as the rig bends it: one arc between hip and shoulder.
class Trunk {
    /// `root` is the middle between hip and shoulder, `bank` the pitch of
    /// the line through them (nose up is positive), `bend` how far the back
    /// arches and `sway` how far the hips are carried to the near side, the
    /// chest staying.
    constructor(root, bank, bend, sway = 0) {
        this.root = root;
        this.bank = bank;
        this.bend = bend;
        this.sway = sway;
    }
    copy() {
        return new Trunk([...this.root], this.bank, this.bend, this.sway);
    }
    arc(x) {
        const limit = 1.12 * Made.half;
        const inside = max(-limit, min(limit, x));
        const k = this.bend / Made.half;
        const p = abs(k) < 0.0001
            ? [inside, -0.5 * k * inside * inside] : [sin(k * inside) / k, (cos(k * inside) - 1) / k];
        const a = -k * inside;
        return { p: [p[0] + cos(a) * (x - inside), p[1] + sin(a) * (x - inside)], a };
    }
    /// A place on the line of the back and which way it runs there.
    line(x) {
        const here = this.arc(x), sag = this.arc(Made.half).p[1];
        return { at: add2(this.root, turned([here.p[0], here.p[1] - sag], this.bank)), turn: this.bank + here.a };
    }
    side(x) {
        return this.sway * (Made.half - x) / (2 * Made.half);
    }
    get yaw() {
        return atan(this.sway / (2 * Made.half));
    }
    place(x, y) {
        const l = this.line(x);
        const p = add2(l.at, turned([0, y], l.turn));
        return [p[0], p[1], this.side(x)];
    }
    get hip() {
        return this.place(-Made.half, 0);
    }
    get chest() {
        return this.place(Made.half, 0);
    }
}

/// What a turn may change about the body. It is read from what the rig
/// made, so a turn that changes nothing leaves the rig's pose as it is.
class Cat {
    constructor(sk) {
        const hip = scale3(add3(sk.origin(Bone.thighL), sk.origin(Bone.thighR)), 0.5);
        const chest = scale3(add3(sk.origin(Bone.armL), sk.origin(Bone.armR)), 0.5);
        const a = column(sk.turn(Bone.cloth0), 0), b = column(sk.turn(Bone.cloth16), 0);
        const mid = scale3(add3(hip, chest), 0.5), d = sub3(chest, hip);
        this.trunk = new Trunk(
            [mid[0], mid[1]], atan2(d[1], d[0]), (atan2(a[1], a[0]) - atan2(b[1], b[0])) / 2.24);
        /// Each paw, the angle of the last part of its leg from straight
        /// down, and which way its knee or elbow points.
        this.toes = limbs.map((leg) => sk.origin(leg.paw));
        this.ankles = limbs.map((leg) => {
            const last = sub3(sk.origin(leg.paw), sk.origin(leg.end));
            return atan2(last[0], -last[1]);
        });
        this.poles = limbs.map((leg) => (leg.fore ? [-1, 0, 0] : [1, 0, 0]));
        /// The head: carried further, and turned in its own axes.
        this.nod = [0, 0, 0];
        this.pitch = 0;
        this.yaw = 0;
        this.tilt = 0;
        /// The way each link of the tail points, from root (0) to tip (1),
        /// and how much of the tail that has.
        this.tail = null;
        this.tailWeight = 0;
        /// Fur on end: the tail's, and the coat's.
        this.puff = 0;
        this.swell = 0;
        /// How far the paws lie flat whatever the legs above them do.
        this.level = 0;
    }
    copy() {
        return Object.assign(Object.create(Cat.prototype), this, {
            trunk: this.trunk.copy(), toes: this.toes.map((p) => [...p]), ankles: [...this.ankles],
            poles: this.poles.map((p) => [...p]), nod: [...this.nod],
        });
    }
}

/// Where the head comes to when the chest has moved.
function head(sk, was, cat) {
    const x = Made.half;
    const before = was.trunk.line(x).turn - was.trunk.bank, after = cat.trunk.line(x).turn - cat.trunk.bank;
    const carry = cat.trunk.bank - was.trunk.bank + 0.3 * (after - before);
    const chest = add3(sk.origin(Bone.neck), sub3(cat.trunk.place(x, 0), was.trunk.place(x, 0)));
    let nape = add3(add3(chest, apply(rz(carry), sub3(sk.origin(Bone.head), sk.origin(Bone.neck)))), cat.nod);
    // A neck is only so long.
    const rest = sk.rests[Bone.neck];
    const n = sub3(nape, chest), l = len3(n);
    if (rest > 0.001 && l > 0.0001) nape = add3(chest, scale3(n, max(0.56 * rest, min(1.17 * rest, l)) / l));
    const skull = mulAll(rz(0.48 * carry), sk.turn(Bone.head), ry(-cat.yaw), rz(cat.pitch), rx(cat.tilt));
    return { chest, nape, skull };
}

/// Bring the mouth to a point, the head pitched so.
function bring(cat, sk, was, mouth, pitch, k) {
    const plain = cat.copy();
    plain.nod = [0, 0, 0];
    plain.pitch = 0;
    plain.yaw = 0;
    plain.tilt = 0;
    const frame = head(sk, was, plain);
    const ahead = column(frame.skull, 0);
    cat.nod = scale3(sub3(sub3(mouth, apply(rz(pitch), Head.lips)), frame.nape), k);
    cat.pitch = (pitch - atan2(ahead[1], ahead[0])) * k;
}

/// The tail again, link by link from `root`: carried round by `carried`,
/// and as much as `weight` says in the `shape` given.
function layTail(sk, root, { carried = 0, shape = null, weight = 0, puff = 0 }) {
    const link = len3(sub3(sk.origin(Bone.tail1), sk.origin(Bone.tail0)));
    let at = root;
    tail.forEach((bone, i) => {
        const t = i / 11;
        let r = mul(rz(carried * (1 - t)), sk.turn(bone));
        if (shape && weight > 0.0005) r = between(r, shape(t), min(1, weight));
        const wide = 1 + puff * (0.55 + 0.75 * sin(PI * min(1, t * 1.1)));
        sk.put(bone, at, r, [wide, 1, wide]);
        at = add3(at, apply(r, [0, -link, 0]));
    });
}

/// Write a changed body back to the bones, as changes to what is there.
function pose(sk, was, cat) {
    const half = Made.half;
    const neck = head(sk, was, cat);
    const nape = sk.origin(Bone.head);
    const turn = mul(neck.skull, transpose(sk.turn(Bone.head)));
    const unyaw = ry(cat.trunk.yaw - was.trunk.yaw);
    [...cloth, Bone.trunk].forEach((band, i) => {
        const x = band === Bone.trunk ? 0 : Made.vertebrae[i];
        const a = was.trunk.line(x), b = cat.trunk.line(x);
        const from = [a.at[0], a.at[1], was.trunk.side(x)], to = [b.at[0], b.at[1], cat.trunk.side(x)];
        sk.move([band], { by: sub3(to, from), turn: mulAll(rz(b.turn), unyaw, rz(-a.turn)), about: from });
        if (cat.swell > 0.0005 && band !== Bone.trunk) {
            const tall = len3(column(sk.basis(band), 1));
            sk.put(band, sk.origin(band), sk.turn(band), [1, tall * (1 + cat.swell), 1 + cat.swell]);
        }
    });
    limbs.forEach((leg, i) => {
        const x = leg.fore ? half : -half;
        const carried = sub3(cat.trunk.place(x, 0), was.trunk.place(x, 0));
        const toe = cat.toes[i], a = cat.ankles[i];
        const changed =
            lengthSquared(carried) + lengthSquared(sub3(toe, was.toes[i])) + abs(a - was.ankles[i]) +
            lengthSquared(sub3(cat.poles[i], was.poles[i]));
        if (!(changed > 1e-9)) return;
        const length = sk.rests[leg.end];
        const down = [sin(a), -cos(a), 0];
        const reach = sk.limb(
            leg.upper, leg.lower, add3(sk.origin(leg.upper), carried), sub3(toe, scale3(down, length)), cat.poles[i]);
        let last = sub3(toe, reach.end);
        const l = len3(last);
        last = l > 0.0001 ? scale3(last, 1 / l) : down;
        const end = add3(reach.end, scale3(last, max(0.52 * length, min(1.2 * length, l))));
        sk.lay(leg.end, reach.end, end, true);
        sk.put(leg.paw, end, mul(rz((a - was.ankles[i]) * (1 - cat.level)), sk.turn(leg.paw)));
    });
    if (
        lengthSquared(sub3(neck.nape, nape)) > 1e-12 || abs(cat.pitch) + abs(cat.yaw) + abs(cat.tilt) > 1e-6 ||
        lengthSquared(sub3(neck.chest, sk.origin(Bone.neck))) > 1e-12
    ) {
        sk.move([Bone.head, Bone.earL, Bone.earR], { by: sub3(neck.nape, nape), turn, about: nape });
        sk.lay(Bone.neck, neck.chest, neck.nape, true);
    }
    const pelvis = cat.trunk.line(-half).turn - was.trunk.line(-half).turn;
    const root = sub3(cat.trunk.place(Made.tail[0], Made.tail[1]), was.trunk.place(Made.tail[0], Made.tail[1]));
    if (lengthSquared(root) > 1e-12 || abs(pelvis) > 1e-6 || cat.tailWeight > 0.0005 || cat.puff > 0.0005) {
        layTail(sk, add3(sk.origin(Bone.tail0), root), {
            carried: pelvis, shape: cat.tail, weight: cat.tailWeight, puff: cat.puff,
        });
    }
}

/// The side of the body the viewer sees: 1 when it faces right.
const viewer = (sk) => (sk.toViewer[2] >= 0 ? 1 : -1);

/// The height of a hop that begins at `start` and lasts `time`.
function hop(t, start, time) {
    const x = t - start;
    return x > 0 && x < time ? 0.5 * 13.4 * x * (time - x) : 0;
}

// Emptying the bowl

function feast(take, was, cat, mien, sk) {
    const w = take.w, t = take.t, v = viewer(sk);
    const begin = 1.05, end = take.length - 1.9;
    const eaten = sat((t - begin) / max(0.5, end - begin));
    // The bowl is set down in front of it and is taken away empty.
    const size = w * take.rise(0.05, 0.4) * (1 - ending(take, 0.5, 0.2));
    const bowl = [0.53, 0, 0];
    const settle = 1 + 0.3 * sin(PI * take.rise(0.1, 0.55));
    const heap = max(0.04, 1 - 0.96 * eaten);
    sk.put(Part.bowl, bowl, identity, [1.12 * size, 1.12 * size * settle, 1.12 * size]);
    sk.put(Part.food, add3(bowl, [0, 0.024, 0]), identity, [1.12 * size, 1.12 * size * heap, 1.12 * size]);
    // Head down in it, rump up, bolting the food and gulping.
    const down = w * take.rise(0.5, 1.05) * (1 - ending(take, 1.9, 1.45));
    cat.trunk.root = add2(cat.trunk.root, [0.04 * down, -0.075 * down]);
    cat.trunk.bank -= 0.2 * down;
    const chew = sin(2 * PI * 3.3 * t);
    const gulp = now(t - begin, 1.45, 0.62, 0.42) * take.rise(begin, begin + 0.3);
    const mouth = add3(bowl, [-0.015, 0.034 + 0.09 * heap + 0.014 * abs(chew) + 0.07 * gulp, 0]);
    bring(cat, sk, was, mouth, -1.0 + 0.5 * gulp, down);
    // Then it looks up at whoever might fill it again, and says so.
    const asks = w * ending(take, 1.6, 1.25) * (1 - ending(take, 0.5, 0.25));
    const meow = ending(take, 1.15, 1.0) * (1 - ending(take, 0.8, 0.62));
    cat.yaw += 0.9 * v * asks;
    cat.pitch += 0.14 * asks;
    cat.nod = add3(cat.nod, scale3([-0.01, 0.025, 0], asks));
    mien.jaw = down * (0.1 + 0.16 * abs(chew) + 0.2 * gulp) + asks * 0.5 * meow;
    mien.lids = mix(mien.lids, 0.5, down) * (1 - 0.9 * asks);
    mien.earsBack = -0.12 * w * take.span(0.1, 0.9, 0.2) + 0.25 * down;
    // The tail goes straight up and shivers.
    cat.tail = (p) => rz(-PI + 0.3 - 0.55 * p * p + 0.07 * sin(2 * PI * 8 * t - 6 * p));
    cat.tailWeight = max(down, asks);
    // Crumbs fly out of it, fall, bounce once and lie there.
    Part.crumbs.forEach((crumb, k) => {
        const start = begin + 0.5 + 0.95 * k + 0.3 * take.seed;
        const x = t - start;
        if (!(x > 0 && start < end - 0.2)) return;
        const vx = [-0.6, 0.42, -0.32][k], vz = [0.5, -0.3, 0.75][k] * v;
        const from = add3(bowl, [0, 0.1, 0]);
        const vy = 2.1, g = 13.4, floor = 0.016;
        const first = (vy + sqrt(vy * vy + 2 * g * (from[1] - floor))) / g;
        let p;
        if (x < first) {
            p = add3(from, [vx * x, vy * x - 0.5 * g * x * x, vz * x]);
        } else {
            const y = x - first, back = 0.8, second = 2 * back / g;
            p = add3([from[0] + vx * first, floor, vz * first], scale3([vx, 0, vz], 0.45 * min(y, second)));
            if (y < second) p[1] += back * y - 0.5 * g * y * y;
        }
        sk.put(crumb, p, rz(-vx * 9 * min(x, first + 0.12)), size * ease(x / 0.07));
    });
}

// Washing its face

/// The tail laid round on the ground beside it, as it sits.
const laidRound = (time) => (p) => mul(
    Skeleton.swing(down3, [-cos(2.2 * p), -1.1 * sat(1 - p / 0.35), sin(2.2 * p)]), rz(0.12 * p * sin(1.7 * time)));

function wash(take, was, cat, mien, sk) {
    const w = take.w, t = take.t;
    const up = w * take.rise(0.6, 1.05) * (1 - ending(take, 1.0, 0.55));
    const licking = take.span(1.0, 2.35, 0.2);
    const washing = take.rise(2.35, 2.7) * (1 - ending(take, 1.15, 0.9));
    const lick = sin(2 * PI * 3.2 * t);
    const c = 2 * PI * (t - 2.35) / 0.8;
    // The head comes down to the paw and pushes into each stroke.
    cat.nod = scale3([0.01, -0.05 + 0.01 * lick * licking, 0], up);
    cat.pitch = up * (-0.42 + washing * (0.16 + 0.1 * cos(c)));
    cat.tilt = up * washing * 0.28;
    const frame = head(sk, was, cat);
    // Licked in front of the mouth, then drawn from behind the ear over
    // the eye to the nose, round and round.
    const licked = [0.212, -0.04 + 0.012 * lick, 0.022];
    const stroke = [0.105 + 0.085 * sin(c), 0.05 + 0.062 * cos(c), 0.088 - 0.022 * sin(c)];
    cat.toes[0] = mix3(cat.toes[0], add3(frame.nape, apply(frame.skull, mix3(licked, stroke, washing))), up);
    cat.ankles[0] += (2.7 - cat.ankles[0]) * up;
    cat.poles[0] = mix3(cat.poles[0], [0.25, -1, 0.3], up);
    mien.jaw = up * licking * (0.2 + 0.08 * lick);
    mien.lidL = mix(mien.lidL, 1, up * max(0.45 * licking, washing));
    mien.lidR = mix(mien.lidR, 0.6, up * max(licking, washing));
    mien.earL += 0.7 * up * washing * sat(0.5 + 0.5 * cos(c + 0.5));
    cat.tail = laidRound(t);
    cat.tailWeight = w * take.rise(0.2, 0.9) * (1 - ending(take, 0.7, 0.3));
}

// Stretching and yawning

function stretch(take, cat, mien, sk) {
    const w = take.w, t = take.t, v = viewer(sk);
    // Front down and rump up first, then one hind leg drawn out behind.
    const bow = w * take.rise(0.3, 1.1) * (1 - take.rise(2.5, 3.1));
    const trail = w * take.rise(2.9, 3.5) * (1 - ending(take, 1.0, 0.45));
    const quiver = sin(2 * PI * 11 * t);
    cat.trunk.root = add2(cat.trunk.root, [0.045 * bow + 0.085 * trail, -0.103 * bow + 0.012 * trail]);
    cat.trunk.bank += -0.52 * bow + 0.1 * trail;
    cat.trunk.bend += (-0.3 + 0.012 * quiver) * bow - 0.14 * trail;
    for (let i = 0; i < 2; i++) {
        // The forepaws walk out, one and then the other, and back.
        const start = 0.3 + 0.2 * i, back = 2.5 + 0.2 * i;
        const step = take.rise(start, start + 0.32), home = take.rise(back, back + 0.32);
        cat.toes[i][0] += (0.3 - 0.03 * i) * w * step * (1 - home);
        cat.toes[i][1] += 0.05 * w * (sin(PI * step) + sin(PI * home));
        cat.ankles[i] += (1.3 - cat.ankles[i]) * bow;
        cat.poles[i] = mix3(cat.poles[i], [-0.4, 1, 0], bow);
    }
    const hind = v > 0 ? 2 : 3;
    cat.toes[hind] = add3(cat.toes[hind], scale3([-0.3, 0.1 + 0.006 * quiver, 0], trail));
    cat.ankles[hind] += (-1.15 - cat.ankles[hind]) * trail;
    const yawn = w * take.span(0.9, 2.5, 0.5);
    cat.nod = add3(scale3([-0.04, 0.085, 0], bow), scale3([0.03, -0.02, 0], trail));
    cat.pitch = 0.5 * bow + 0.35 * yawn - 0.1 * trail;
    mien.jaw = 0.95 * yawn;
    mien.lids = mix(mien.lids, 1, max(yawn, 0.6 * bow, 0.5 * trail));
    mien.earsBack = 0.5 * yawn;
    mien.earsFlat = 0.4 * yawn;
    cat.tail = (p) => rz(-2.1 - 1.7 * p);
    cat.tailWeight = max(bow, 0.6 * trail);
}

// Loafing and nodding off

function loaf(take, was, cat, mien, sk) {
    const w = take.w, t = take.t, v = viewer(sk);
    const folding = take.rise(0.2, 1.2), rising = ending(take, 0.85, 0.2);
    const fold = w * folding * (1 - rising);
    const asleep = take.rise(1.6, 3.0) * (1 - ending(take, 1.5, 1.2));
    const breath = sin(2 * PI * 0.42 * t);
    cat.trunk.root[1] += (0.156 + 0.006 * breath - cat.trunk.root[1]) * fold;
    cat.trunk.bend += 0.2 * fold;
    cat.level = fold;
    // Paws tucked under the chest, hocks on the ground.
    const lift = 0.03 * w * (sin(PI * folding) + sin(PI * rising));
    for (let i = 0; i < 4; i++) {
        const fore = i < 2;
        cat.toes[i][0] += (fore ? -0.045 : 0.1) * fold;
        cat.toes[i][1] += lift;
        cat.ankles[i] += ((fore ? -1.2 : 1.35) - cat.ankles[i]) * fold;
        cat.poles[i] = mix3(cat.poles[i], fore ? [-1, 0.35, 0] : [1, 0.45, 0], fold);
    }
    // The head sinks, and comes up again with a start.
    const cycle = max(0, t - 2.2) / 2.6;
    const part = cycle - Math.floor(cycle);
    const sink = asleep * (part < 0.84 ? ease(part / 0.84) : 1 - ease((part - 0.84) / 0.16));
    cat.nod = scale3([-0.035, -0.02 - 0.03 * sink, 0], fold);
    cat.pitch = -0.4 * sink * fold;
    mien.lids = mix(mien.lids, 0.55 + 0.45 * sink, fold * asleep);
    mien.earsFlat = 0.3 * fold * asleep;
    cat.tail = (p) => {
        const round = 2.7 * sat((p - 0.25) / 0.75);
        return mul(
            Skeleton.swing(down3, [-cos(round), -1.3 * sat(1 - p / 0.4), v * sin(round) + 0.001]),
            rz(0.1 * p * sin(1.3 * t)));
    };
    cat.tailWeight = fold;
    // What it breathes out floats up and thins away. Each letter starts
    // again from nothing, on the frame the app's coarser clock says.
    const frame = head(sk, was, cat);
    Part.zed.forEach((zed, k) => {
        const since = f32(f32(t - f32(2.2)) - f32(f32(1.3) * k));
        if (!(since > 0)) return;
        const rounds = f32(since / f32(2.6));
        const u = rounds - Math.floor(rounds);
        const size = w * asleep * ease(u / 0.2) * (1 - ease((u - 0.6) / 0.4)) * (0.55 + 0.45 * u);
        const at = add3(frame.nape, [0.1 + 0.16 * u + 0.03 * sin(5 * u), 0.14 + 0.44 * u, 0.2 * v]);
        sk.put(zed, at, mul(sk.facingViewer, rz(0.25 * sin(4 * u))), size);
    });
}

// Startled, with its fur on end

/// Returns how far off the ground it is.
function puff(take, cat, mien, sk) {
    const w = take.w, t = take.t, v = viewer(sk);
    const up = w * take.rise(0.06, 0.28) * (1 - ending(take, 0.95, 0.4));
    const fluffed = w * take.rise(0.06, 0.22) * (1 - ending(take, 0.45, 0.1));
    const flinch = w * take.span(0, 0.14, 0.07);
    cat.trunk.root[1] += -0.05 * flinch + 0.04 * up;
    cat.trunk.bend += 0.95 * up;
    cat.swell = 0.09 * fluffed;
    cat.puff = 1.7 * fluffed;
    cat.tail = (p) => rz(-PI + 0.1 - 0.25 * p + 0.05 * sin(2 * PI * 13 * t - 4 * p));
    cat.tailWeight = fluffed;
    cat.nod = scale3([-0.035, -0.06, 0], up);
    cat.yaw = 0.75 * v * up;
    cat.pitch = -0.12 * up;
    mien.lids = mien.lids * (1 - up);
    mien.earsFlat = 1.0 * up;
    mien.earsBack = 0.45 * up;
    mien.jaw = 0.5 * w * take.span(0.5, take.length - 1.0, 0.2);
    // Straight up off all four feet, then two stiff little hops.
    const height = hop(t, 0.12, 0.4) + hop(t, 0.95, 0.17) + hop(t, 1.3, 0.17);
    return [0, w * height, 0];
}

// On its back, belly up

function flop(take, cat, mien, sk) {
    const w = take.w, t = take.t, v = viewer(sk);
    const down = w * take.rise(0, 0.5) * (1 - ending(take, 0.5, 0.1));
    const over = w * take.rise(0.3, 1.0) * (1 - ending(take, 1.05, 0.4));
    const wriggle = sin(2 * PI * 1.5 * t);
    cat.trunk.root[1] += (0.2 - cat.trunk.root[1]) * down;
    cat.trunk.bend += (-0.12 + 0.05 * wriggle) * over;
    // Legs folded loosely over the belly, the forepaws treading air.
    const chest = cat.trunk.chest, hip = cat.trunk.hip;
    for (let i = 0; i < 4; i++) {
        const fore = i < 2, side = i % 2 === 0 ? 1 : -1;
        const paddle = sin(2 * PI * 2.1 * t + (i % 2 === 0 ? 0 : PI));
        const to = fore
            ? add3(chest, [0.07 + 0.02 * paddle, -0.19 + 0.035 * paddle, 0.06 * side])
            : add3(hip, [0.13 + 0.03 * paddle, -0.2, 0.085 * side]);
        cat.toes[i] = mix3(cat.toes[i], to, over);
        cat.ankles[i] += ((fore ? 0.9 : 0.8) - cat.ankles[i]) * over;
    }
    cat.nod = scale3([0.02, -0.13, 0], over);
    cat.pitch = 0.25 * over;
    mien.lids = mix(mien.lids, 0.7, over);
    mien.jaw = 0.12 * over;
    const roll = -v * (2.3 + 0.16 * wriggle) * over;
    return { shift: [0, (0.18 - cat.trunk.root[1]) * over, 0], roll, over };
}

/// The surface of each leg as the app made it: the points of the mesh on
/// every bone of a leg, in that bone's own axes. Empty until `record`.
const surface = new Map();

/// How low the surface on these bones comes, as they are now.
function lowest(sk, bones) {
    let low = Infinity;
    for (const bone of bones) {
        const points = surface.get(bone);
        if (!points) continue;
        const r = sk.basis(bone), height = sk.origin(bone)[1];
        for (let i = 0; i < points.length; i += 3) {
            low = min(low, height + r[1] * points[i] + r[4] * points[i + 1] + r[7] * points[i + 2]);
        }
    }
    return low;
}

/// Roll an elbow's bending plane upward while the shoulder and wrist stay
/// fixed. Choose the least change that clears the actual furred segments.
function clearJoint(sk, upper, lower, end) {
    const bones = [upper, lower], floor = 0.002;
    const initial = lowest(sk, bones);
    if (!(initial < floor)) return;
    const a = sk.origin(upper), b = sk.origin(end), elbow = sk.origin(lower);
    const delta = sub3(b, a);
    if (!(lengthSquared(delta) > 1e-8)) return;
    const axis = norm3(delta);
    let pole = sub3(elbow, a);
    pole = sub3(pole, scale3(axis, dot3(pole, axis)));
    let high = sub3(up3, scale3(axis, dot3(up3, axis)));
    if (!(lengthSquared(pole) > 1e-8 && lengthSquared(high) > 1e-8)) return;
    pole = norm3(pole);
    high = norm3(high);
    const angle = atan2(dot3(axis, cross3(pole, high)), dot3(pole, high));
    const lengths = [len3(sub3(elbow, a)), len3(sub3(b, elbow))];
    const both = () => [upper, lower].map((bone) => sk.joints.slice(bone * 16, bone * 16 + 16));
    /// The two segments with the joint rolled part of the way up: how low
    /// they then come, and the joints themselves.
    const candidate = (amount) => {
        const reach = sk.limb(upper, lower, a, b, apply(rot(axis, angle * amount), pole), lengths);
        sk.lay(upper, a, reach.joint, true);
        sk.lay(lower, reach.joint, b, true);
        return { low: lowest(sk, bones), joints: both() };
    };
    let best = both(), bestLow = initial, before = 0;
    for (let step = 1; step <= 6; step++) {
        const amount = step / 6, trial = candidate(amount);
        if (trial.low > bestLow) {
            best = trial.joints;
            bestLow = trial.low;
        }
        if (trial.low >= floor) {
            let lo = before, hi = amount;
            for (let pass = 0; pass < 4; pass++) {
                const middle = (lo + hi) * 0.5, finer = candidate(middle);
                if (finer.low >= floor) {
                    hi = middle;
                    best = finer.joints;
                } else {
                    lo = middle;
                }
            }
            break;
        }
        before = amount;
    }
    sk.joints.set(best[0], upper * 16);
    sk.joints.set(best[1], lower * 16);
}

/// A folded paw meets the shelf during the roll. Rebend just that leg,
/// keeping its horizontal contact and leaving the belly and other legs alone.
function settleFlopPaws(sk) {
    for (const leg of limbs) {
        const axes = sk.basis(leg.paw), turn = sk.turn(leg.paw);
        const scale = [len3(column(axes, 0)), len3(column(axes, 1)), len3(column(axes, 2))];
        const root = sk.origin(leg.upper), knee = sk.origin(leg.lower), ankle = sk.origin(leg.end);
        const lengths = [len3(sub3(knee, root)), len3(sub3(ankle, knee))];
        let pole = sub3(knee, scale3(add3(root, ankle), 0.5));
        if (lengthSquared(pole) < 1e-8) pole = [leg.fore ? -1 : 1, 0.2, 0];
        for (let pass = 0; pass < 3; pass++) {
            const low = lowest(sk, [leg.end, leg.paw]), rootLow = lowest(sk, [leg.upper]);
            const lift = max(0, 0.002 - low), tuck = max(0, 0.002 - rootLow);
            if (lift < 0.0001 && tuck < 0.0001) break;
            const target = add3(sk.origin(leg.paw), [0, lift, 0]);
            const offset = sub3(sk.origin(leg.paw), sk.origin(leg.end));
            const joint = sub3(target, offset);
            const start = add3(sk.origin(leg.upper), [0, tuck, 0]);
            const reach = sk.limb(leg.upper, leg.lower, start, joint, pole, lengths);
            sk.lay(leg.upper, start, reach.joint, true);
            sk.lay(leg.lower, reach.joint, joint, true);
            sk.lay(leg.end, joint, target, true);
            sk.put(leg.paw, target, turn, scale);
        }
        clearJoint(sk, leg.upper, leg.lower, leg.end);
    }
}

// Turning its back

function snub(take, cat, mien, sk) {
    const w = take.w, t = take.t, v = viewer(sk);
    const away = w * take.rise(0.15, 0.9) * (1 - ending(take, 0.8, 0.15));
    const high = w * take.rise(0.7, 1.15) * (1 - ending(take, 0.95, 0.6));
    const hmph = take.rise(1.9, 2.15) * (1 - ending(take, 1.0, 0.8));
    const flick = now(t, 0.9, 0.3, 0.3) * take.rise(1.3, 1.5);
    cat.tail = (p) => rz(-PI + 0.08 + 0.3 * p * p + 0.5 * p * flick);
    cat.tailWeight = high;
    cat.nod = scale3([0, 0.03, 0], away);
    cat.pitch = 0.3 * hmph * away;
    mien.lids = mix(mien.lids, 0.5 + 0.5 * hmph, away);
    mien.earsBack = 0.3 * hmph * away;
    return { spin: v * 1.2 * away, high, hmph };
}

// Asking for more

function beg(take, cat, mien) {
    const w = take.w, t = take.t;
    // Sitting up to whoever touched it, one paw beside its head, beckoning.
    const up = w * take.rise(0.5, 0.9) * (1 - ending(take, 0.85, 0.45));
    const wave = sin(2 * PI * 2.3 * t);
    const chest = cat.trunk.chest;
    cat.toes[0] = mix3(cat.toes[0], [chest[0] + 0.1 + 0.03 * wave, chest[1] + 0.2, 0.21], up);
    cat.ankles[0] += (2.3 + 0.55 * wave - cat.ankles[0]) * up;
    cat.poles[0] = mix3(cat.poles[0], [0, -1, 0.6], up);
    // And it says so, twice.
    const meow = max(take.span(1.0, 1.55, 0.15), take.span(2.1, 2.75, 0.15)) * (1 - ending(take, 0.7, 0.5));
    mien.jaw = 0.55 * w * meow;
    cat.pitch = up * (0.1 + 0.12 * meow);
    cat.tilt = up * 0.2 * sin(2 * PI * 0.55 * t);
    cat.nod = scale3([0, 0.015 * meow, 0], up);
    mien.lids = mien.lids * (1 - up);
    mien.earsBack = -0.15 * up;
    cat.tail = laidRound(t);
    cat.tailWeight = w * take.rise(0.2, 0.9) * (1 - ending(take, 0.7, 0.3));
}

// Treading a cushion

function knead(take, cat, mien, sk) {
    const w = take.w, t = take.t;
    const size = w * take.rise(0.05, 0.45) * (1 - ending(take, 0.4, 0.12));
    const on = w * take.rise(0.3, 0.9) * (1 - ending(take, 1.0, 0.5));
    const working = take.rise(0.95, 1.4) * (1 - ending(take, 1.3, 1.0));
    const push = sin(2 * PI * 1.7 * t);
    // The cushion gives under whichever paw is pressing.
    sk.put(Part.cushion, [0.25, 0, 0], identity, [size, size * (1 - 0.22 * working * abs(push)), size]);
    for (let i = 0; i < 2; i++) {
        const mine = max(0, i === 0 ? push : -push) * working, other = max(0, i === 0 ? -push : push) * working;
        const start = 0.3 + 0.2 * i, end = 0.95 - 0.2 * i;
        const step = take.rise(start, start + 0.3), off = ending(take, end, end - 0.3);
        const k = w * step * (1 - off);
        cat.toes[i][1] +=
            0.108 * k + (0.055 * other - 0.03 * mine) * on + 0.05 * w * (sin(PI * step) + sin(PI * off));
        cat.toes[i][0] += 0.035 * k;
        cat.ankles[i] += 0.35 * other * on;
    }
    cat.trunk.root = add2(cat.trunk.root, [0.02 * on, (-0.022 - 0.012 * abs(push) * working) * on]);
    cat.trunk.bank -= 0.09 * on;
    cat.trunk.bend += 0.1 * on;
    cat.nod = scale3([0.02, -0.05 + 0.003 * sin(2 * PI * 23 * t), 0], on);
    cat.pitch = (-0.32 + 0.05 * push * working) * on;
    mien.lids = mix(mien.lids, 0.94, on * take.rise(0.8, 1.6));
    mien.earsFlat = 0.3 * on;
    cat.tail = (p) => rz(-PI + 0.3 - 0.95 * p * p + 0.16 * sin(1.6 * t - 2 * p));
    cat.tailWeight = on;
}

// After its own tail

const Chase = {
    from: 0.3, spin: 2.9, fall: 4.0,
    /// How many times round it has been.
    turns(t) {
        const x = sat((t - this.from) / this.spin);
        return 3 * x * x * x * (x * (6 * x - 15) + 10);
    },
};

function chase(take, cat, mien, sk) {
    const w = take.w, t = take.t, v = viewer(sk);
    // Bent round after it, snapping, faster and faster.
    const going = w * take.rise(0.15, 0.6) * (1 - take.rise(2.95, 3.35));
    cat.trunk.sway += 0.07 * v * going;
    cat.yaw = 0.95 * v * going;
    cat.nod = scale3([-0.02, -0.03, 0], going);
    mien.jaw = 0.4 * going * max(0, sin(2 * PI * 2.3 * t));
    mien.lids = mien.lids * (1 - going);
    cat.tail = (p) => mul(
        Skeleton.swing(down3, [-cos(2.5 * p), 0.12, v * sin(2.5 * p) + 0.001]),
        rz(0.25 * p * sin(2 * PI * 3 * t - 4 * p)));
    cat.tailWeight = going;
    // Then the room goes on turning without it.
    const dizzy = w * take.rise(3.1, 3.45) * (1 - ending(take, 0.9, 0.5));
    const reel = sin(2 * PI * 1.5 * t), round = cos(2 * PI * 1.5 * t);
    cat.trunk.bank += 0.05 * dizzy * reel;
    cat.tilt = 0.3 * dizzy * reel;
    cat.pitch = 0.16 * dizzy * round;
    mien.lids = mix(mien.lids, 0.62, dizzy);
    // And it goes over sideways, all four legs out, and lies there.
    const since = t - Chase.fall;
    let drop = 0;
    if (since > 0) {
        const x = since - 0.34;
        drop = x < 0 ? (since / 0.34) * (since / 0.34) : 1 - 0.07 * exp(-9 * x) * abs(sin(15 * x));
    }
    const lying = w * drop * (1 - ending(take, 0.9, 0.35));
    const lean = 0.1 * dizzy * (0.5 + 0.5 * reel) * (1 - drop);
    cat.nod = add3(cat.nod, scale3([0, -0.06, 0], lying));
    for (const i of [v > 0 ? 1 : 0, v > 0 ? 3 : 2]) {
        // The legs it lands on fold in under it.
        cat.toes[i] = add3(cat.toes[i], scale3([0, 0.1, 0.05 * v], lying));
    }
    mien.lids = mix(mien.lids, 1, lying);
    mien.jaw = max(mien.jaw, 0.28 * lying);
    const turn = 2 * PI * Chase.turns(t);
    const spin = v * w * atan2(sin(turn), cos(turn));
    return { shift: [0, (0.14 - cat.trunk.root[1]) * lying, 0], roll: -v * (1.45 * lying + lean), spin };
}

// Batting a ball of yarn

/// Reach one forepaw toward a point, with the leg's own lengths. Returns
/// where the paw comes to.
function reachPaw(sk, near, target, w, angle) {
    const upper = near ? Bone.armL : Bone.armR, lower = near ? Bone.elbowL : Bone.elbowR;
    const hand = near ? Bone.handL : Bone.handR, wrist = near ? Bone.wristL : Bone.wristR;
    const old = sk.origin(hand), oldTurn = sk.turn(hand);
    const offset = sub3(old, sk.origin(wrist));
    const goal = sub3(mix3(old, target, sat(w)), offset);
    const shoulder = sk.origin(upper);
    const bend = sub3(sk.origin(lower), scale3(add3(shoulder, old), 0.5));
    const pole = lengthSquared(bend) > 1e-8 ? norm3(bend) : [-1, 0, near ? 0.2 : -0.2];
    const reach = sk.limb(upper, lower, shoulder, goal, pole);
    const end = add3(reach.end, offset);
    sk.lay(wrist, reach.end, end, true);
    sk.put(hand, end, mul(rz(angle * w), oldTurn));
    return end;
}

/// Posed last, over whatever the face has been given.
function yarn(take, sk) {
    const w = take.w, t = take.t;
    const near = sk.toViewer[2] >= 0;
    const side = near ? 1 : -1;
    const work = take.during(0.05, 0.94, 0.10);
    const bat = take.during(0.18, 0.73) * (0.5 + 0.5 * sin(t * 6.8));
    const rolled = take.ramp(0.27, 0.72);
    const ball = [0.43 + 0.25 * rolled, 0.075, side * 0.10];
    sk.put(Part.yarn, ball, rz(-rolled * 4.8), work * w);
    // The face looks down at it, lids, jaw and all.
    sk.move([Bone.head, Bone.earL, Bone.earR, Part.lidL, Part.lidR, Part.jaw], {
        turn: mul(ry(0.08 * sin(t * 3) * work * w), rz(-0.34 * work * w)), about: sk.origin(Bone.head),
    });
    const paw = reachPaw(sk, near, [0.39 + 0.10 * bat, 0.035 + 0.12 * bat, side * 0.10], work * w, -0.6 * bat);
    // The loose end trails on the floor until a paw has caught it.
    const caught = take.during(0.37, 0.82);
    const tip = mix3([0.28, 0.008, side * 0.13], paw, caught);
    const along = (f) => {
        const p = mix3(sub3(ball, [0.04, 0.04, 0]), tip, f);
        p[1] = max(0.006, p[1] - 0.085 * sin(PI * f));
        p[2] += 0.017 * sin(f * 6 * PI + t * 2) * (1 - caught);
        return p;
    };
    Part.thread.forEach((bone, i) => {
        const p = along(i / 6), q = along((i + 1) / 6);
        const size = work * w;
        sk.put(bone, p, Skeleton.swing(down3, sub3(q, p)), [size, len3(sub3(q, p)) / 0.10 * size, size]);
    });
    sk.move(tail, { turn: ry(0.10 * sin(t * 4) * w * work), about: sk.origin(Bone.tail0) });
}

// Every frame

export default {
    /// Once, when the body's mesh has arrived: `points[bone]` is every
    /// vertex its triangles use on that bone, x, y and z in turn, in the
    /// bone's own axes. Only the legs are kept, for telling when a folded
    /// paw would go through the floor. Without it "flop" leaves the paws
    /// where they fall, as the app does before it has built a body.
    record(points) {
        surface.clear();
        for (const leg of limbs) {
            for (const bone of [leg.upper, leg.lower, leg.end, leg.paw]) {
                if (points[bone]?.length) surface.set(bone, points[bone]);
            }
        }
    },

    /// Before the rig poses the body: change what it is told.
    direct(m) {
        const take = Take.of(m);
        if (!take) return;
        const w = take.w;
        if (take.name === "wash" || take.name === "beg") {
            const seated = w * take.rise(0, 0.55) * (1 - ending(take, 0.6, 0.15));
            m.sit = max(m.sit, f32(seated));
        } else if (take.name === "chase") {
            // It scurries round on the spot.
            const scurry = w * take.rise(Chase.from, Chase.from + 0.3) * (1 - take.rise(2.9, 3.25));
            m.pace = max(m.pace, f32(scurry));
            m.stride += f32(2.4 * Chase.turns(take.t));
        } else if (take.name === "snub") {
            // It steps round on the spot, and round again to come back.
            const out = take.rise(0.15, 0.9), back = ending(take, 0.8, 0.15);
            m.pace = max(m.pace, f32(w * 4 * (out * (1 - out) + back * (1 - back))));
            m.stride += f32(1.1 * (out - back));
        }
    },

    /// After the rig has posed the body, on every frame, with a turn in
    /// progress or without: place the spare bones and re-pose what the turn
    /// needs.
    finish(sk, m) {
        const mien = idle(m);
        const take = Take.of(m);
        if (take && take.w > 0.001) {
            const was = new Cat(sk), cat = was.copy();
            let shift = [0, 0, 0], roll = 0, spin = 0, flopped = 0, snubbed = null;
            switch (take.name) {
            case "feast":
                feast(take, was, cat, mien, sk);
                break;
            case "wash":
                wash(take, was, cat, mien, sk);
                break;
            case "stretch":
                stretch(take, cat, mien, sk);
                break;
            case "loaf":
                loaf(take, was, cat, mien, sk);
                break;
            case "beg":
                beg(take, cat, mien);
                break;
            case "knead":
                knead(take, cat, mien, sk);
                break;
            case "chase":
                ({ shift, roll, spin } = chase(take, cat, mien, sk));
                break;
            case "puff":
                shift = puff(take, cat, mien, sk);
                break;
            case "flop":
                ({ shift, roll, over: flopped } = flop(take, cat, mien, sk));
                break;
            case "snub":
                snubbed = snub(take, cat, mien, sk);
                spin = snubbed.spin;
                break;
            }
            pose(sk, was, cat);
            if (shift.some((v) => v !== 0) || roll !== 0 || spin !== 0) {
                sk.moveAll({
                    by: shift, turn: mul(ry(spin), rx(roll)), about: [cat.trunk.root[0], cat.trunk.root[1], 0],
                });
            }
            if (take.name === "chase" && abs(roll) > 0.0005) {
                // As the cat stands back up, let the lowest pad take its
                // weight before the sideways roll carries it under the floor.
                let contact = 0;
                for (const leg of limbs) {
                    const toe = sk.point(leg.paw, [0.04, -0.0295, 0]);
                    contact = min(contact, sk.origin(leg.paw)[1] - 0.034, toe[1] - 0.0045);
                }
                if (contact < 0) sk.moveAll({ by: [0, -contact, 0] });
            }
            if (flopped > 0.0005) {
                settleFlopPaws(sk);
                // The head stays the right way up to look at whoever did it,
                // and the tail lies along the ground with its end beating.
                sk.move([Bone.head, Bone.earL, Bone.earR], { turn: rx(-0.7 * roll), about: sk.origin(Bone.head) });
                const time = take.t;
                layTail(sk, sk.origin(Bone.tail0), {
                    shape: (p) => {
                        const beat = 0.5 * sat((p - 0.55) / 0.45) * max(0, sin(2 * PI * 1.1 * time - 2 * p));
                        return Skeleton.swing(down3, [-1, -0.9 * sat(1 - p / 0.3) + beat, 0]);
                    },
                    weight: flopped,
                });
            }
            if (snubbed) {
                // It looks back over its shoulder first, and then will not.
                sk.move([Bone.head, Bone.earL, Bone.earR], {
                    turn: ry(-spin * (0.85 - 0.6 * snubbed.hmph)), about: sk.origin(Bone.head),
                });
                if (snubbed.high > 0.001) {
                    sk.attach(Part.mark, Bone.cloth0, [-0.412, 0.03, 0], ry(-PI / 2), snubbed.high);
                }
            }
        }
        dress(sk, mien);
        if (take && take.name === "yarn" && take.w > 0.0005) yarn(take, sk);
    },
};
