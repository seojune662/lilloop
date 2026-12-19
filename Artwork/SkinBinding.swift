import Foundation
import simd

/// Up to four of our bones a point of a bound model follows, and how much.
/// Mirrors `Influence` in Kinetic.metal.
struct Influence {
    var bones = SIMD4<UInt32>(repeating: 0)
    var weights = V4(1, 0, 0, 0)
}

/// How one of our bones sees a bound model: rows that take a point on the
/// model into the bone's own axes, the shift in w. The identity for every
/// bone nothing is bound to. Mirrors `BindFrame` in Kinetic.metal.
struct BindFrame {
    var x = V4(1, 0, 0, 0), y = V4(0, 1, 0, 0), z = V4(0, 0, 1, 0)
    func local(_ p: V) -> V {
        V(simd_dot(V(x.x, x.y, x.z), p) + x.w, simd_dot(V(y.x, y.y, y.z), p) + y.w, simd_dot(V(z.x, z.y, z.z), p) + z.w)
    }
}

/// Where one of our bones lies on a model made elsewhere: its origin on the
/// model, its axes there, and how much longer our segment is than the
/// model's along its length (-y), so that the model's limb ends where ours does.
struct BoneOnModel {
    var anchor: V
    var frame: Rotation = eye3
    var stretch: Float = 1
    /// How much thicker than the model's the segment is made across its
    /// length (x and z), so that one drawn out is not also drawn thin.
    var girth: Float = 1

    var bind: BindFrame {
        let shift = -(frame.transpose * anchor)
        let x = frame.columns.0 * girth, y = frame.columns.1 * stretch, z = frame.columns.2 * girth
        return BindFrame(x: V4(x, shift.x * girth), y: V4(y, shift.y * stretch), z: V4(z, shift.z * girth))
    }

    /// A segment from `start` toward `end`, as our rig lays one: its
    /// length along -y and its x as near ahead (+x) as it can be. It is
    /// drawn out to `made` long, or kept as it is.
    static func segment(_ start: V, _ end: V, made: Float?) -> Self {
        let d = end - start
        let y = -simd_normalize(d)
        var x = V(1, 0, 0) - y * y.x
        if simd_length_squared(x) < 1e-6 { x = V(0, 0, 1) - y * y.z }
        x = simd_normalize(x)
        let stretch = made.map { $0 > 0 ? $0 / simd_length(d) : 1 } ?? 1
        return Self(anchor: start, frame: Rotation(columns: (x, y, simd_cross(x, y))), stretch: stretch)
    }
}

extension Skin {
    /// Points of a bound model carry this plus the index of their influence
    /// in `w`, where everything else carries its one bone.
    static let bound: Float = 1000

    /// The whole model as one surface on our rig. `follow` names our bone
    /// for each joint of the model's skin (nil for the ones to fold into
    /// their neighbours'), `place` where each of those bones is on it.
    /// `page` is the model's colour texture among ours.
    /// `finish` gives each point a material and how glossy it is (see
    /// `Paint.Material`, `Paint.finish`); without it all is a plain photograph.
    mutating func bind(
        _ model: RiggedModel, page: Int, follow: [Bone?], place: [Bone: BoneOnModel], finish: [UV]? = nil
    ) {
        precondition(influences.isEmpty, "one bound model per body")
        for (bone, on) in place { binds[bone.rawValue] = on.bind }
        let sheet = self[page]
        let base = UInt32(vertices.count)
        for i in model.positions.indices {
            var share = [Bone: Float]()
            for k in 0..<4 where model.weights[i][k] > 0.001 {
                let joint = model.joints[i][k]
                guard joint < follow.count, let bone = follow[joint], place[bone] != nil else { continue }
                share[bone, default: 0] += model.weights[i][k]
            }
            if share.isEmpty { share[.trunk] = 1 }
            let top = share.sorted { $0.value > $1.value }.prefix(4)
            let total = top.reduce(0) { $0 + $1.value }
            var influence = Influence(weights: .zero)
            for (k, item) in top.enumerated() {
                influence.bones[k] = UInt32(item.key.rawValue)
                influence.weights[k] = item.value / total
            }
            let p = model.positions[i]
            // A point between two bones lies between where each would put
            // it, so it is inside the union of their boxes.
            for (bone, _) in top { regions[bone.rawValue].add(binds[bone.rawValue].local(p)) }
            let uv = sheet.tex(model.uvs[i])
            let material = finish?[i] ?? UV(-0.25, -1)
            vertices.append(MeshPoint(
                point: V4(p, Self.bound + Float(influences.count)), normal: V4(model.normals[i], 1),
                uv: V4(uv.x, uv.y, material.x, material.y)))
            influences.append(influence)
        }
        indices += model.indices.map { base + $0 }
    }

    /// Where the points that follow mostly `bone` are, in its own axes,
    /// for bodies that are partly or wholly a bound model.
    func boundPoints(on bone: Bone) -> [V] {
        guard !influences.isEmpty else { return [] }
        let frame = binds[bone.rawValue]
        var points = [V]()
        for v in vertices where v.point.w >= Self.bound {
            let influence = influences[Int(v.point.w - Self.bound)]
            if influence.bones.x == UInt32(bone.rawValue) && influence.weights.x > 0.5 {
                points.append(frame.local(V(v.point.x, v.point.y, v.point.z)))
            }
        }
        return points
    }
}
