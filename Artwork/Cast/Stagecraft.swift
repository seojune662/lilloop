import CoreGraphics
import Foundation
import LoopCore
import simd

func mix3(_ a: V, _ b: V, _ t: Float) -> V { a + (b - a) * t }

/// The turn in progress, as whoever choreographs it wants it.
struct Take {
    let name: String
    /// Seconds since it began, and how many it lasts.
    let t: Float
    let length: Float
    /// From 0 to 1 through it.
    let u: Float
    /// How much of the body the turn has, from 0 to 1. It rises as the turn
    /// begins, falls over its last quarter of a second, and falls at once
    /// when something interrupts. Blend every change to the pose by this
    /// and nothing is ever cut to.
    let w: Float
    /// From 0 up to 1, fixed for this one performance.
    let seed: Float

    init?(_ m: LiveMotion) {
        guard let act = m.act else { return nil }
        name = act.name
        t = Float(act.time)
        length = Float(act.length)
        u = Float(act.progress)
        w = Float(act.presence) * ease((length - t) / 0.25)
        seed = Float(act.seed)
    }

    /// From 0 to 1 between two moments of the turn, given as parts of it.
    func ramp(_ a: Float, _ b: Float) -> Float { ease((u - a) / max(0.0001, b - a)) }
    /// 1 between two moments of the turn, rising and falling over `soft`.
    func during(_ a: Float, _ b: Float, soft: Float = 0.06) -> Float {
        ease((u - a) / soft) * ease((b - u) / soft)
    }
    /// The same two in seconds.
    func rise(_ from: Float, _ to: Float) -> Float { ease((t - from) / max(0.0001, to - from)) }
    func span(_ from: Float, _ to: Float, soft: Float = 0.12) -> Float {
        ease((t - from) / soft) * ease((to - t) / soft)
    }
    /// Which beat this is and how far through it, for beats of `seconds`.
    func beat(_ seconds: Float, from start: Float = 0) -> (index: Int, part: Float) {
        let x = max(0, t - start) / seconds
        return (Int(x), x - floor(x))
    }
}

extension Skeleton {
    // Everything here is in the body's own axes: x ahead, y up, z to its
    // near side, in body heights, from the ground under it. The camera is
    // applied when a bone is stored and taken off again when it is read.

    private var camera: Rotation { view }
    private func stored(_ bone: Bone) -> JointTransform { joints[bone.rawValue] }

    /// Where a bone is. For a limb segment that is its upper joint: the
    /// shoulder for `armL`, the elbow for `elbowL`, the knee for `calfL`.
    func origin(_ bone: Bone) -> V { camera.transpose * stored(bone).position - frame }
    /// Its axes, as columns, including any stretch the rig gave it.
    func basis(_ bone: Bone) -> Rotation { camera.transpose * stored(bone).rotation }
    /// The same without the stretch.
    func turn(_ bone: Bone) -> Rotation {
        let r = basis(bone)
        func unit(_ v: V) -> V { simd_length_squared(v) > 1e-12 ? simd_normalize(v) : v }
        return Rotation(columns: (unit(r.columns.0), unit(r.columns.1), unit(r.columns.2)))
    }
    /// A point given in a bone's own axes.
    func point(_ bone: Bone, _ local: V) -> V { origin(bone) + turn(bone) * local }
    /// How brightly a bone is lit. The rig dims the far limbs a little.
    func brightness(_ bone: Bone) -> Float { stored(bone).origin.w }

    /// Put a bone somewhere, keeping its brightness.
    mutating func put(_ bone: Bone, at: V, rot: Rotation = eye3, scale: V = V(repeating: 1)) {
        set(bone, at, rot: rot, scale: scale, gain: brightness(bone))
    }
    mutating func put(_ bone: Bone, at: V, rot: Rotation = eye3, scale: Float) {
        put(bone, at: at, rot: rot, scale: V(repeating: scale))
    }
    /// Out of sight: no size, at a place that does not widen the picture.
    mutating func hide(_ bone: Bone, at: V? = nil) {
        set(bone, at ?? origin(.trunk), rot: eye3, scale: .zero, gain: 1)
    }
    /// Hang one bone on another: a place and axes in that bone's own frame.
    /// A prop in a hand, a visor on a head. It takes the brightness of what
    /// it hangs on.
    mutating func attach(
        _ bone: Bone, to parent: Bone, at offset: V = .zero, rot: Rotation = eye3, scale: V = V(repeating: 1)
    ) {
        let r = turn(parent)
        set(bone, origin(parent) + r * offset, rot: r * rot, scale: scale, gain: brightness(parent))
    }
    /// Move bones as one rigid piece: turned about a pivot, then shifted.
    mutating func move(_ bones: [Bone], by shift: V = .zero, turn r: Rotation = eye3, about pivot: V = .zero) {
        let seen = camera * r * camera.transpose
        let centre = camera * (pivot + frame), offset = camera * shift
        for bone in bones {
            var j = joints[bone.rawValue]
            let p = centre + seen * (j.position - centre) + offset
            let x = seen * V(j.x.x, j.x.y, j.x.z), y = seen * V(j.y.x, j.y.y, j.y.z), z = seen * V(j.z.x, j.z.y, j.z.z)
            j.x = V4(x, 0); j.y = V4(y, 0); j.z = V4(z, 0)
            j.origin = V4(p, j.origin.w)
            joints[bone.rawValue] = j
        }
    }
    /// The whole figure, spare bones and all: a hop, a somersault, a roll.
    mutating func moveAll(by shift: V = .zero, turn r: Rotation = eye3, about pivot: V = .zero) {
        move(Bone.allCases, by: shift, turn: r, about: pivot)
    }
    /// Turn one bone about its own origin: a nod, a tilt of the head.
    mutating func swivel(_ bone: Bone, _ r: Rotation) { move([bone], turn: r, about: origin(bone)) }

    /// One segment from `a` toward `b`: the third part of a paw's leg, a
    /// neck, a link of a tail. It keeps its made length unless `stretched`,
    /// when it is drawn out or in to end at `b`, as far as the rig lets a
    /// segment go.
    mutating func lay(_ bone: Bone, from a: V, to b: V, stretched: Bool = false) {
        let d = b - a
        guard simd_length_squared(d) > 1e-10 else { return }
        let rest = rests[bone.rawValue]
        let span = stretched && rest > 0.0001 ? max(0.52, min(1.2, simd_length(d) / rest)) : 1
        put(bone, at: a, rot: Self.swing(from: V(0, -1, 0), to: d), scale: V(1, span, 1))
    }

    /// The way to the viewer and to the right of the screen, in the body's
    /// axes, whichever way it is turned: for a gesture meant for the
    /// person watching, or a flat picture that should face them.
    var toViewer: V { camera.transpose * front3 }
    var toScreenRight: V { camera.transpose * right3 }
    /// Axes that face the viewer squarely, for `card`s and the like.
    var facingViewer: Rotation { camera.transpose }

    /// The least turn that takes one direction to another.
    static func swing(from a: V, to b: V) -> Rotation {
        let u = simd_normalize(a), v = simd_normalize(b)
        let c = simd_dot(u, v)
        if c > 0.99999 { return eye3 }
        if c < -0.99999 {
            // Straight back: any axis across will do. Take the steadier one.
            let side = abs(u.z) < 0.9 ? front3 : right3
            return rot(simd_normalize(simd_cross(u, side)), .pi)
        }
        return Rotation(simd_quatf(from: u, to: v))
    }

    /// Two segments from `a` to `b` in space, the joint between them pushed
    /// toward `pole` (a direction: where the elbow or the knee points).
    /// Returns where the joint ends up. The segments keep their made
    /// lengths, as the rig last gave them, unless `lengths` says otherwise;
    /// a target out of reach is met as far as the limb goes. The end bone
    /// (hand, foot) is not touched: put it at the returned reach yourself.
    @discardableResult mutating func limb(
        _ upper: Bone, _ lower: Bone, from a: V, to b: V, pole: V, lengths: (Float, Float)? = nil
    ) -> (joint: V, end: V) {
        let l1 = lengths?.0 ?? rests[upper.rawValue], l2 = lengths?.1 ?? rests[lower.rawValue]
        guard l1 > 0.0001, l2 > 0.0001 else { return (a, b) }
        var delta = b - a
        var d = simd_length(delta)
        if d < 0.0001 { delta = V(0, -1, 0) * 0.0001; d = 0.0001 }
        let axis = delta / d
        // The last of the reach is taken up asymptotically, as in `hinge`.
        let full = l1 + l2, soft = 0.035 * full, firm = full - soft
        let reach = d > firm ? firm + soft * (1 - exp((firm - d) / soft)) : d
        let span = min(full - 0.00001, max(abs(l1 - l2) + 0.00001, reach))
        let along = (l1 * l1 - l2 * l2 + span * span) / (2 * span)
        let out = sqrt(max(0, l1 * l1 - along * along))
        var across = pole - simd_dot(pole, axis) * axis
        if simd_length_squared(across) < 1e-8 { across = abs(axis.y) < 0.9 ? up3 : right3; across -= simd_dot(across, axis) * axis }
        let joint = a + axis * along + simd_normalize(across) * out
        let end = a + axis * span
        let down = V(0, -1, 0)
        let first = Self.swing(from: down, to: joint - a)
        let second = Self.swing(from: joint - a, to: end - joint) * first
        let s1 = drawn(upper, l1), s2 = drawn(lower, l2)
        put(upper, at: a, rot: first, scale: V(Self.girth(s1), s1, Self.girth(s1)))
        put(lower, at: joint, rot: second, scale: V(Self.girth(s2), s2, Self.girth(s2)))
        return (joint, end)
    }
}
