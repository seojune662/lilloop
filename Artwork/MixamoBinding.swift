import Foundation
import simd

/// What a whole model rigged with Mixamo's joints (Tripo's people: the
/// football and soccer players, CastFigure's members) needs before it
/// moves on our rig, whoever made it. Our rig has no collarbones and holds
/// its hands its own way; the model's hands are laid out as Tripo left
/// them, open and flat.
enum MixamoBinding {
    static func at(_ model: RiggedModel, _ name: String) -> V? {
        model.joint("mixamorig:" + name).map(model.position)
    }

    /// The model's hand as our rig holds a hand: the fingers along -y, and
    /// x across the knuckles from the little finger to the index, so that
    /// the palm is where the rig turns it (-z on the near hand, +z on the
    /// far one) and a glove closes on what the rig closes it on. Laid as a
    /// plain segment, with x as near ahead as it goes, a hand was off by as
    /// much as a quarter turn round its fingers, depending on how the model
    /// held its hands when it was made. `side` is "Right" (our near hand)
    /// or "Left".
    static func hand(_ model: RiggedModel, _ side: String, wrist: V, knuckle: V) -> BoneOnModel? {
        guard let index = at(model, side + "HandIndex1"), let little = at(model, side + "HandPinky1") else { return nil }
        let y = -simd_normalize(knuckle - wrist)
        var x = index - little
        x -= simd_dot(x, y) * y
        guard simd_length_squared(x) > 1e-8 else { return nil }
        x = simd_normalize(x)
        return BoneOnModel(anchor: wrist, frame: Rotation(columns: (x, y, simd_cross(x, y))))
    }

    /// The model's collarbones carry part of each sleeve and of the
    /// shoulder under it, and our rig has no collarbones: they go with the
    /// chest, and a raised arm came out of a sleeve left on the chest, long
    /// and bare from mid-chest. What hangs below the shoulder joint round
    /// the upper arm, that the arm already shares, goes with the arm; the
    /// pad above it and the chest beside it stay with the chest. Distances
    /// are in upper-arm lengths, as measured on the football player (0.151).
    static func shouldered(_ model: RiggedModel) -> RiggedModel {
        var out = model
        func step(_ a: Float, _ b: Float, _ x: Float) -> Float { ease((x - a) / (b - a)) }
        for side in ["Right", "Left"] {
            guard let collar = model.joint("mixamorig:\(side)Shoulder"), let arm = model.joint("mixamorig:\(side)Arm"),
                let elbow = model.joint("mixamorig:\(side)ForeArm")
            else { continue }
            let shoulder = model.position(arm)
            let along = model.position(elbow) - shoulder
            let unit = simd_length(along) / 0.151
            guard unit > 0.2 else { continue }
            let axis = simd_normalize(along)
            for i in model.positions.indices {
                let joints = model.joints[i]
                var weights = out.weights[i]
                guard let c = (0..<4).first(where: { joints[$0] == collar && weights[$0] > 0 }),
                    let a = (0..<4).first(where: { joints[$0] == arm && weights[$0] > 0 })
                else { continue }
                let share = weights[a] / (weights[a] + weights[c])
                // Below the shoulder joint, and round the upper arm rather
                // than on the chest beside it or the pad above it.
                let offset = model.positions[i] - shoulder
                let around = simd_length(offset - simd_dot(offset, axis) * axis)
                let moved = weights[c] * step(0, 0.035 * unit, -offset.y) * step(0.12, 0.4, share)
                    * (1 - step(0.055 * unit, 0.075 * unit, around))
                weights[c] -= moved
                weights[a] += moved
                out.weights[i] = weights
            }
        }
        return out
    }

    /// A hand's joints hold only what is on their own arm. Tripo's weights
    /// can leave a patch of something the hand was made near (the soccer
    /// player's far thigh) following a finger a little: on our rig it
    /// bulged where the arm hung and was drawn out of the shorts in a flap
    /// when the arm went up. A point that mostly follows something other
    /// than that arm lets go of its hand.
    static func ownHands(_ model: RiggedModel) -> RiggedModel {
        var out = model
        // For each joint of the skin, which arm it is of below the
        // shoulder (0 or 1), and whether it is of the hand.
        let parts: [(arm: Int, hand: Bool)?] = model.names.map { name in
            let full = name.replacingOccurrences(of: "mixamorig:", with: "")
            for (index, side) in ["Right", "Left"].enumerated() where full.hasPrefix(side) {
                let part = full.dropFirst(side.count)
                if part == "Arm" || part == "ForeArm" || part.hasPrefix("Hand") { return (index, part.hasPrefix("Hand")) }
            }
            return nil
        }
        for i in model.positions.indices {
            let joints = model.joints[i]
            var weights = model.weights[i]
            var total: Float = 0, onArm: [Float] = [0, 0], onHand: [Float] = [0, 0]
            for k in 0..<4 where weights[k] > 0 {
                total += weights[k]
                guard joints[k] < parts.count, let part = parts[joints[k]] else { continue }
                onArm[part.arm] += weights[k]
                if part.hand { onHand[part.arm] += weights[k] }
            }
            var kept = total
            for arm in 0..<2 where onHand[arm] > 0 && onArm[arm] < 0.5 * total {
                for k in 0..<4 where weights[k] > 0 {
                    guard joints[k] < parts.count, let part = parts[joints[k]], part.arm == arm, part.hand else { continue }
                    kept -= weights[k]
                    weights[k] = 0
                }
            }
            guard kept < total, kept > 0 else { continue }
            out.weights[i] = weights * (total / kept)
        }
        return out
    }

    /// The hands as they hang at rest, not as Tripo laid them out: each
    /// finger bent a little at every joint toward the palm, the thumb in a
    /// little toward the index. Only for hands whose fingers move with the
    /// hand as one (the football player curls his own). Each finger joint
    /// turns what follows it, and every point moves as its weights say, so
    /// the skin bends at the knuckles as it does when the joints turn.
    static func relaxed(_ model: RiggedModel) -> RiggedModel {
        var out = model
        // For every joint of the skin, how it is turned (a rotation about a
        // point), or nil for the ones that stay.
        var turns = [(rotation: Rotation, about: V, shift: V)?](repeating: nil, count: model.names.count)
        for side in ["Right", "Left"] {
            guard let wrist = at(model, side + "Hand"), let knuckle = at(model, side + "HandMiddle1"),
                let frame = hand(model, side, wrist: wrist, knuckle: knuckle)?.frame
            else { continue }
            let near = side == "Right"
            // The palm, by the rig's convention: -z on the near hand, +z on
            // the far one (a right hand laid palm down has its -z down).
            let palm = frame.columns.2 * (near ? -1 : 1)
            let fingers = -frame.columns.1
            // Each finger bends about the line across the knuckles, toward the palm.
            let across = simd_normalize(simd_cross(fingers, palm))
            // Bent at each joint as far as a hand hanging loose is, less
            // what the model already has there.
            let wanted: [Float] = [0.30, 0.42, 0.26]
            for finger in ["Index", "Middle", "Ring", "Pinky"] {
                let chain = (1...4).compactMap { k in model.joint("mixamorig:\(side)Hand\(finger)\(k)") }
                guard chain.count >= 3 else { continue }
                var placed = chain.map(model.position)
                var total = eye3
                for k in 0..<min(3, chain.count - 1) {
                    let from = placed[k]
                    let before = k == 0 ? fingers : simd_normalize(placed[k] - placed[k - 1])
                    let bone = simd_normalize(placed[k + 1] - from)
                    // How far it already bends toward the palm here.
                    let has = atan2(simd_dot(simd_cross(before, bone), across), simd_dot(before, bone))
                    let turn = rot(across, max(0, wanted[k] - max(0, has)))
                    total = turn * total
                    // Everything past this joint goes round it.
                    for j in (k + 1)..<placed.count { placed[j] = from + turn * (placed[j] - from) }
                    let joint = chain[k], original = model.position(joint)
                    turns[joint] = (total, original, placed[k] - original)
                }
                // The tip's own joint, if it has points, goes with the last bone.
                if chain.count > 3 {
                    let original = model.position(chain[3])
                    turns[chain[3]] = (total, original, placed[3] - original)
                }
            }
            // The thumb a little in across the palm, from its root.
            let thumb = (1...4).compactMap { k in model.joint("mixamorig:\(side)HandThumb\(k)") }
            if let first = thumb.first {
                let root = model.position(first)
                let turn = rot(simd_normalize(simd_cross(frame.columns.0, palm)), 0.3)
                for joint in thumb {
                    let original = model.position(joint)
                    turns[joint] = (turn, original, root + turn * (original - root) - original)
                }
            }
        }
        for i in model.positions.indices {
            let joints = model.joints[i], weights = model.weights[i]
            var moved = V.zero, normal = V.zero, share: Float = 0
            for k in 0..<4 where weights[k] > 0 {
                guard joints[k] < turns.count, let t = turns[joints[k]] else { continue }
                let p = model.positions[i]
                moved += weights[k] * (t.about + t.shift + t.rotation * (p - t.about))
                if i < model.normals.count { normal += weights[k] * (t.rotation * model.normals[i]) }
                share += weights[k]
            }
            guard share > 0 else { continue }
            out.positions[i] = moved + (1 - share) * model.positions[i]
            if i < model.normals.count {
                out.normals[i] = simd_normalize(normal + (1 - share) * model.normals[i])
            }
        }
        return out
    }
}
