import Foundation
import LoopCore
import simd

/// Fingers are built in the palm's axes. Their spare joints copy the
/// original transform exactly when a hand is loose or manipulating a prop.
/// A pole hold brings the wrist in, closes at the knuckles first and then
/// curls the fingertips back opposite the thumb.
enum PoleGlove {
    static func proximal(_ side: Float) -> Bone { side > 0 ? .wingL : .wingR }
    static func distal(_ side: Float) -> Bone { side > 0 ? .shinL : .shinR }

    static func fit(_ sk: inout Skeleton, _ motion: LiveMotion, suited: Bool) {
        let grip = Float(motion.poleGrip)
        let close = ease((grip - 0.36) / 0.54)
        for s: Float in [1, -1] {
            let bones = AerialRig.limbs(s)
            if grip > 0.001 {
                let d = Drive(motion, run: 3)
                let target = s > 0 ? d.hand : d.other
                let depth: Float = suited ? 0.033 : 0.025
                let palm: Float = suited ? 0.044 : 0.025
                let goal = V(target.x - palm, target.y + 0.001, s * depth)
                let angle = ry(s * 0.18) * rz(1.53)
                clasp(&sk, bones, goal: goal, turn: angle, side: s, weight: ease(grip / 0.91))
            }
            let first = proximal(s), last = distal(s)
            let palm = sk.joints[bones.hand.rawValue]
            guard close > 0 else {
                sk.joints[first.rawValue] = palm
                sk.joints[last.rawValue] = palm
                continue
            }
            let start: Float = suited ? 0.058 : 0.034
            let knuckle = V(0, -start, -s * 0.001)
            let middle = V(0, -start - 0.019, -s * 0.004)
            let p = rx(s * close * (suited ? 0.86 : 1.03))
            let q = p * rx(s * close * (suited ? 0.90 : 1.02))
            let fixed = knuckle - p * knuckle
            sk.attach(first, to: bones.hand, at: fixed, rot: p)
            sk.attach(last, to: bones.hand, at: fixed + p * middle - q * middle, rot: q)
        }
    }

    /// Move the wrist off the plane of the shoulder without adding roll
    /// to the cuff. Rotating from the current arm also keeps the elbow
    /// on one branch as the wrist passes above or below it.
    private static func clasp(_ sk: inout Skeleton, _ b: AerialRig.Limbs, goal: V,
                              turn: Rotation, side: Float, weight: Float) {
        let a = sk.origin(b.arm), elbow = sk.origin(b.fore), wrist = sk.origin(b.hand)
        let shoulderTurn = sk.turn(b.arm), lowerTurn = sk.turn(b.fore)
        let first = sk.rests[b.arm.rawValue], last = sk.rests[b.fore.rawValue]
        let old = simd_quatf(sk.turn(b.hand))
        let bend = V(0.026, -0.20, side * 0.085)
        let hit = sk.limb(b.arm, b.fore, from: a, to: goal, pole: bend)
        let joint = mix3(elbow, hit.joint, weight), end = mix3(wrist, hit.end, weight)
        let upper = Skeleton.swing(from: elbow - a, to: joint - a) * shoulderTurn
        let lower = Skeleton.swing(from: wrist - elbow, to: end - joint) * lowerTurn
        sk.put(b.arm, at: a, rot: upper, scale: V(1, simd_length(joint - a) / first, 1))
        sk.put(b.fore, at: joint, rot: lower, scale: V(1, simd_length(end - joint) / last, 1))
        sk.put(b.hand, at: end, rot: Rotation(simd_slerp(old, simd_quatf(turn), weight)))
    }
}
