import LoopCore
import simd

/// How the rig carries the ball in the far hand, so that wherever a dance
/// moves that hand the ball goes with it, held as it was.
private struct Carried {
    let offset: V, rot: Rotation
    init(_ sk: Skeleton) {
        let hand = sk.turn(.handR)
        offset = hand.transpose * (sk.origin(.ball) - sk.origin(.handR))
        rot = hand.transpose * sk.turn(.ball)
    }
    func hold(_ sk: inout Skeleton) {
        let hand = sk.turn(.handR)
        sk.put(.ball, at: sk.origin(.handR) + hand * offset, rot: hand * rot)
    }
}

extension FootballCast {
    /// The dab, twice. A bounce on the spot with the fists pumping, then a
    /// snap into it: the head dropped into the crook of one arm held bent
    /// across the face, the other arm flung straight up and out the same
    /// way. Held, let go with a bounce, and again to the other side, the
    /// ball still in the far hand whichever arm it is.
    func dab(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips, _ m: LiveMotion) {
        let t = take.t
        let carried = Carried(sk)
        let end = take.length - 0.25
        let w = take.w * (1 - take.rise(end - 0.3, end))
        let snap: Float = 0.14
        let first: Float = 1.0, second: Float = 2.1
        let hold: Float = 0.5
        let a = take.rise(first, first + snap) * (1 - take.rise(first + snap + hold, first + snap + hold + 0.22))
        let b = take.rise(second, second + snap) * (1 - take.rise(second + snap + hold, second + snap + hold + 0.22))
        let dabbing = max(a, b)
        // Bouncing on the beat before, between and after.
        let beat: Float = 0.4
        let live = take.rise(0.1, 0.35) * (1 - take.rise(end - 0.6, end - 0.25))
        let bob = (0.5 - 0.5 * cos(2 * .pi * (t - 0.2) / beat)) * live * (1 - dabbing)
        let step = sin(.pi * (t - 0.2) / beat) * live * (1 - dabbing)
        // A little give in the knees as each dab lands.
        let land = pulse(t, first + snap * 0.7, 0.06, 0.3) + pulse(t, second + snap * 0.7, 0.06, 0.3)

        var s = Stance()
        let toward = a - b
        s.hips = V(-0.01 * live, -0.03 * live - 0.035 * bob - 0.03 * land, 0.03 * step - 0.03 * toward)
        s.lean = 0.05 * live + 0.08 * dabbing + 0.04 * land
        s.tilt = 0.06 * toward - 0.05 * step
        s.twist = -0.08 * toward
        s.nearHeel = 0.35 * max(0, -step)
        s.farHeel = 0.35 * max(0, step)
        s.splay = 0.25 * live
        s.near = V(0, 0, 0.03 * live)
        s.far = V(0, 0, -0.03 * live)
        stand(&sk, s, w)

        // Fists pumping down on the beat, close to the ribs.
        let sn = sk.origin(.armL), sf = sk.origin(.armR)
        let pump = bob
        arm(&sk, near: true, wrist: sn + V(0.15, -0.2 - 0.05 * pump, 0.03), elbow: V(-0.6, -1, 0.5),
            fingers: V(0.5, 0.4, -0.2), palm: V(0, 0.2, -1), w * live)
        arm(&sk, near: false, wrist: sf + V(0.15, -0.2 - 0.05 * pump, -0.03), elbow: V(-0.6, -1, -0.5),
            fingers: V(0.5, 0.4, 0.2), palm: V(0, 0.3, 1), w * live)

        // Into the dab: one arm bent across the face, the other straight out,
        // both pointing up to the same side. `side` 1 points them to the far side.
        func dabArms(_ side: Float, _ k: Float) {
            guard k * w > 0.001 else { return }
            let bentNear = side > 0
            let bentShoulder = bentNear ? sn : sf, straightShoulder = bentNear ? sf : sn
            let zb: Float = bentNear ? 1 : -1
            // The crook of the bent arm in front of the face, the forearm across it.
            let elbowAt = bentShoulder + 0.165 * simd_normalize(V(0.78, 0.48, -0.42 * zb))
            let wristAt = elbowAt + 0.16 * simd_normalize(V(0.22, 0.5, -0.84 * zb))
            let mid = (bentShoulder + wristAt) * 0.5
            arm(&sk, near: bentNear, wrist: wristAt, elbow: elbowAt - mid, fingers: V(0.2, 0.45, -0.87 * zb),
                palm: V(-0.2, -0.6, 0), w * k)
            let out = simd_normalize(V(0.14, 0.62, -0.77 * zb))
            arm(&sk, near: !bentNear, wrist: straightShoulder + out * 0.33, elbow: V(-0.3, -0.4, zb * -0.2),
                fingers: out, palm: V(0.9, 0.1, 0.2), w * k)
        }
        dabArms(1, a)
        dabArms(-1, b)
        carried.hold(&sk)

        // The head goes down into the crook of the bent arm.
        let nod = -0.06 * pump * live - 0.42 * dabbing
        sk.swivel(.head, rx(0.3 * toward * w) * ry(0.18 * toward * w) * rz(nod * w))

        let flat = Grip(index: 0.05, middle: 0.05, rest: 0.1, thumb: 0.2)
        grips.near = Grip.loose.toward(.fist, w * live).toward(.loose, w * a).toward(flat, w * b)
        grips.far = Grip.hold.toward(.fist, w * live * 0.4)
    }
}
