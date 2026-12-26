import Foundation
import simd

/// One moment of 감스트 off his scooter (or getting on and off it), as his
/// turns script it (GamstActs.swift), in the body's axes: x ahead, y up, z
/// its right (the near side when it faces right), in body heights from the
/// ground under the simulation's foot.
///
/// He stands over `at`, turned `yaw` about the vertical; his hips and hands
/// are given in that frame (they go round with him), his feet where they
/// are on the ground (they stay planted as he walks or turns). A hand can
/// instead be on the top of his head, bring the fork's tips to his mouth,
/// or hold a point of the scooter, wherever the scooter is just then.
struct GamstStance {
    struct Hand {
        /// The wrist, where the elbow points, which way the fingers go and
        /// the back of the hand faces.
        var at, pole, fingers, back: V
        /// 0...1: on the top of his head instead, the fork's tips at his
        /// mouth instead, holding `on` (a point of the scooter as it stands
        /// upright under him) instead.
        var head: Float = 0, mouth: Float = 0, hold: Float = 0
        var on = V.zero
        /// 0...1: the hand closed into a fist (Gamst has no finger joints:
        /// the hand is drawn shorter and thicker). Set by the turns'
        /// overlays after the keys are eased, so not one of `channels`.
        var clench: Float = 0
    }
    struct Foot {
        /// The ankle, where the knee points, which way the toes go and the
        /// top of the foot faces.
        var at, pole, toes, up: V
        /// 0...1: on `on`, a point of the scooter's deck as it stands upright.
        var hold: Float = 0
        var on = V.zero
    }
    var at = V.zero
    var yaw: Float = 0
    var hips = V(0.0073, 0.352, 0)
    /// The pelvis tipped forward and to his right; the chest bent forward,
    /// turned to his left and tipped to his right over it.
    var pitch: Float = 0, roll: Float = 0
    var lean: Float = 0.04, twist: Float = 0, tilt: Float = 0
    /// The head over the chest: turned to his left (ry), nose up (rz),
    /// tipped to his right (rx).
    var look = V(0, 0.04, 0)
    var handL, handR: Hand
    var footL, footR: Foot

    func hand(_ side: Float) -> Hand { side > 0 ? handL : handR }
    func foot(_ side: Float) -> Foot { side > 0 ? footL : footR }
    mutating func setHand(_ side: Float, _ h: Hand) { if side > 0 { handL = h } else { handR = h } }
    mutating func setFoot(_ side: Float, _ f: Foot) { if side > 0 { footL = f } else { footR = f } }

    /// Everything as plain numbers, to be eased from one key to the next.
    var channels: [Float] {
        var c = [Float]()
        c.reserveCapacity(Self.count)
        func put(_ v: V) { c.append(v.x); c.append(v.y); c.append(v.z) }
        put(at); c.append(yaw); put(hips)
        c += [pitch, roll, lean, twist, tilt]
        put(look)
        for h in [handL, handR] {
            put(h.at); put(h.pole); put(h.fingers); put(h.back)
            c += [h.head, h.mouth, h.hold]
            put(h.on)
        }
        for f in [footL, footR] {
            put(f.at); put(f.pole); put(f.toes); put(f.up)
            c.append(f.hold)
            put(f.on)
        }
        return c
    }

    init(at: V = .zero, yaw: Float = 0, hands: (Hand, Hand), feet: (Foot, Foot)) {
        self.at = at; self.yaw = yaw
        handL = hands.0; handR = hands.1
        footL = feet.0; footR = feet.1
    }

    init(channels c: [Float]) {
        var i = 0
        func v() -> V { i += 3; return V(c[i - 3], c[i - 2], c[i - 1]) }
        func f() -> Float { i += 1; return c[i - 1] }
        func hand() -> Hand {
            let a = v(), p = v(), g = v(), b = v()
            let head = f(), mouth = f(), hold = f()
            return Hand(at: a, pole: p, fingers: g, back: b, head: head, mouth: mouth, hold: hold, on: v())
        }
        func foot() -> Foot {
            let a = v(), p = v(), t = v(), u = v()
            let hold = f()
            return Foot(at: a, pole: p, toes: t, up: u, hold: hold, on: v())
        }
        let at = v(), yaw = f(), hips = v()
        let pitch = f(), roll = f(), lean = f(), twist = f(), tilt = f()
        let look = v()
        let hl = hand(), hr = hand(), fl = foot(), fr = foot()
        self.init(at: at, yaw: yaw, hands: (hl, hr), feet: (fl, fr))
        self.hips = hips
        self.pitch = pitch; self.roll = roll; self.lean = lean; self.twist = twist; self.tilt = tilt
        self.look = look
    }

    static let count = 15 + 2 * 18 + 2 * 16
    /// Where each ankle's numbers start, for the lift of a step.
    static let ankles = [15 + 2 * 18, 15 + 2 * 18 + 16]
    /// Where each hand's and foot's `hold` is, and the `on` after it.
    static let holds = [(15 + 14, 15 + 15), (15 + 18 + 14, 15 + 18 + 15), (ankles[0] + 12, ankles[0] + 13),
                        (ankles[1] + 12, ankles[1] + 13)]

    /// The same moment seen in a mirror across his middle: for when the
    /// viewer is on his other side, so that what he does for them is
    /// still done on the side they see.
    func mirrored() -> GamstStance {
        func m(_ v: V) -> V { V(v.x, v.y, -v.z) }
        func hand(_ h: Hand) -> Hand {
            Hand(at: m(h.at), pole: m(h.pole), fingers: m(h.fingers), back: m(h.back), head: h.head, mouth: h.mouth,
                 hold: h.hold, on: m(h.on), clench: h.clench)
        }
        func foot(_ f: Foot) -> Foot {
            Foot(at: m(f.at), pole: m(f.pole), toes: m(f.toes), up: m(f.up), hold: f.hold, on: m(f.on))
        }
        var s = GamstStance(at: m(at), yaw: -yaw, hands: (hand(handR), hand(handL)), feet: (foot(footR), foot(footL)))
        s.hips = m(hips)
        s.pitch = pitch; s.roll = -roll; s.lean = lean; s.twist = -twist; s.tilt = -tilt
        s.look = V(-look.x, look.y, -look.z)
        return s
    }
}

/// Keys in time, eased through with monotone cubic curves (Fritsch and
/// Carlson): nothing overshoots a key, a value held between two keys stays
/// still, and every one starts and ends at rest. A foot that goes from one
/// place on the ground to another between two keys is lifted on the way;
/// one going on or off the scooter or over it (an ankle higher than
/// `stepping` at either key) goes exactly as the keys have it.
struct GamstScript {
    let times: [Float]
    let keys: [[Float]]
    var length: Float { times.last ?? 0 }
    /// An ankle no higher than this at both keys is stepping on the ground
    /// (a hop in a spin included); the foot bar puts it at 0.167.
    static let stepping: Float = 0.14

    func stance(_ t: Float) -> GamstStance {
        let n = times.count
        if n == 1 || t <= times[0] { return GamstStance(channels: keys[0]) }
        if t >= times[n - 1] { return GamstStance(channels: keys[n - 1]) }
        var k = 0
        while k < n - 2 && times[k + 1] <= t { k += 1 }
        let h = times[k + 1] - times[k], s = (t - times[k]) / h
        let s2 = s * s, s3 = s2 * s
        let h00 = 2 * s3 - 3 * s2 + 1, h10 = s3 - 2 * s2 + s
        let h01 = -2 * s3 + 3 * s2, h11 = s3 - s2
        let a = keys[k], b = keys[k + 1]
        var out = a
        for c in out.indices {
            let m0 = slope(k, c), m1 = slope(k + 1, c)
            out[c] = h00 * a[c] + h10 * h * m0 + h01 * b[c] + h11 * h * m1
        }
        for base in GamstStance.ankles where max(a[base + 1], b[base + 1]) < Self.stepping {
            let d = simd_length(SIMD2<Float>(b[base] - a[base], b[base + 2] - a[base + 2]))
            if d > 0.012 { out[base + 1] += min(0.07, max(0.025, 0.45 * d)) * sin(.pi * s) }
        }
        // Taking hold of the scooter or letting go, a hand or foot keeps to
        // the one point of it all the while, not one between it and nothing.
        for (hold, on) in GamstStance.holds where (a[hold] > 0.001) != (b[hold] > 0.001) {
            let held = a[hold] > 0.001 ? a : b
            for i in 0..<3 { out[on + i] = held[on + i] }
        }
        return GamstStance(channels: out)
    }

    private func slope(_ k: Int, _ c: Int) -> Float {
        guard k > 0, k < times.count - 1 else { return 0 }
        let h0 = times[k] - times[k - 1], h1 = times[k + 1] - times[k]
        let d0 = (keys[k][c] - keys[k - 1][c]) / h0, d1 = (keys[k + 1][c] - keys[k][c]) / h1
        guard d0 * d1 > 0 else { return 0 }
        let w1 = 2 * h1 + h0, w2 = h1 + 2 * h0
        return (w1 + w2) / (w1 / d0 + w2 / d1)
    }
}

/// Writing a script: each key is the one before it, changed.
struct GamstKeys {
    private(set) var times: [Float]
    private(set) var stances: [GamstStance]
    var last: GamstStance { stances[stances.count - 1] }
    var end: Float { times[times.count - 1] }

    init(_ first: GamstStance) { times = [0]; stances = [first] }

    mutating func add(_ t: Float, _ change: (inout GamstStance) -> Void = { _ in }) {
        var s = last
        change(&s)
        put(t, s)
    }

    mutating func put(_ t: Float, _ s: GamstStance) {
        precondition(t > end + 0.001, "keys in order: \(t) after \(end)")
        times.append(t)
        stances.append(s)
    }

    /// Changes how he is at the last key.
    mutating func amend(_ change: (inout GamstStance) -> Void) { change(&stances[stances.count - 1]) }

    var script: GamstScript { GamstScript(times: times, keys: stances.map(\.channels)) }
}
