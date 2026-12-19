import Foundation
import LoopCore
import simd

/// Two whole-body moves the acrobat and the mechanic share: a forward
/// somersault in the air and a braced landing. Both work on the solved
/// skeleton, in the body's own axes (x ahead, y up), after everything else
/// a cast member has posed.
extension AerialRig {
    /// Knees drawn to the chest and hands on the shins. The tuck opens
    /// again at both ends of the turn. Pose this before the fingers are
    /// hung on the hands, and `tumble` after everything else.
    static func tuck(_ sk: inout Skeleton, _ m: LiveMotion) {
        // Either way round: negative is a back tuck off a wall.
        let spin = abs(Float(m.tumble))
        guard spin > 0.001 else { return }
        let tuck = sin(min(1, spin / (2 * .pi)) * .pi)
        for side: Float in [-1, 1] {
            let b = limbs(side), hip = sk.origin(b.thigh)
            foot(&sk, side, hip + V(0.07, -0.16, side * 0.035), tuck, pitch: -0.35, pole: V(1, 0.7, side * 0.15))
            hand(&sk, side, hip + V(0.19, -0.03, side * 0.075), tuck, pole: V(-0.2, -0.5, side))
        }
        sk.swivel(.head, rz(-0.4 * tuck))
    }

    /// The whole figure, props and all, turned about its middle: forward
    /// for a positive `tumble`, backward for a negative one.
    static func tumble(_ sk: inout Skeleton, _ m: LiveMotion) {
        let spin = Float(m.tumble)
        guard abs(spin) > 0.001 else { return }
        let middle = sk.origin(.pelvis) + V(0.03, 0.1, 0)
        sk.moveAll(turn: rz(-spin), about: middle)
    }

    /// Down on the lead foot with the other knee on the ground, one hand
    /// flat in front and the other arm out behind, eyes up and ahead.
    /// `planted` is the side whose hand takes the ground.
    static func brace(_ sk: inout Skeleton, _ m: LiveMotion, planted: Float = -1) {
        let w = sat(Float(m.brace))
        guard w > 0.001 else { return }
        let hips = sk.origin(.pelvis)
        let lean: Float = 0.8
        sk.moveAll(by: V(-0.03 * w, (0.215 - hips.y) * w, 0), turn: rz(-lean * w), about: hips)
        let lead = -planted
        // The lean turned the feet too; turn them back flat, or onto the toes.
        foot(&sk, lead, V(0.18, 0, lead * 0.075), w, pitch: lean, pole: V(1, 0.45, lead * 0.1))
        foot(&sk, planted, V(-0.23, 0.035, planted * 0.06), w, pitch: lean - 1.15, pole: V(0.5, -1, planted * 0.1))
        hand(&sk, planted, V(0.21, 0.014, planted * 0.11), w, pole: V(-0.2, 0.2, planted), wrist: rx(planted * 0.25))
        hand(&sk, lead, V(-0.17, 0.42, lead * 0.24), w, pole: V(-0.4, -0.6, lead))
        sk.swivel(.head, rz(0.7 * w))
    }
}
