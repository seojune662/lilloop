import Foundation
import simd

/// Garment construction shared only by the two athletes. The cloth is made
/// once; a small joint palette lets its waist give with the hips and its
/// shorts turn with the thighs. Hands and soles keep the
/// original rig's joint frames and inverse kinematics.
enum AthleteTailoring {
    static let waist = Array(Bone.cloth.prefix(9))
    static let hipL = Array(Bone.cloth[9...12])
    static let hipR = Array(Bone.cloth[13...16])

    static func profile(_ keys: [(Float, Float)], _ x: Float) -> Float {
        guard let first = keys.first, let last = keys.last else { return 0 }
        if x <= first.0 { return first.1 }
        if x >= last.0 { return last.1 }
        var i = 0
        while i + 2 < keys.count, keys[i + 1].0 < x { i += 1 }
        let a = keys[i], b = keys[i + 1]
        let before = keys[max(0, i - 1)], after = keys[min(keys.count - 1, i + 2)]
        let span = b.0 - a.0, u = (x - a.0) / span, u2 = u * u, u3 = u2 * u
        let m0 = (b.1 - before.1) / (b.0 - before.0) * span
        let m1 = (after.1 - a.1) / (after.0 - a.0) * span
        return (2 * u3 - 3 * u2 + 1) * a.1 + (u3 - 2 * u2 + u) * m0
            + (-2 * u3 + 3 * u2) * b.1 + (u3 - u2) * m1
    }

    static func bump(_ x: Float, _ width: Float) -> Float {
        let t = x / width
        return exp(-t * t)
    }

    /// The row coordinates remain in trunk space, including the original
    /// printing. No texture or per-frame vertex data needs to be regenerated.
    static func bindWaist(_ mesh: inout Skin, bottom: Float = -0.028, top: Float = 0.17) {
        for i in mesh.vertices.indices where mesh.vertices[i].point.w == Float(Bone.trunk.rawValue) {
            let y = mesh.vertices[i].point.y
            guard y < top else { continue }
            let row = Int((sat((y - bottom) / (top - bottom)) * Float(waist.count - 1)).rounded())
            mesh.vertices[i].point.w = Float(waist[row].rawValue)
        }
    }

    static func poseWaist(_ sk: inout Skeleton) {
        let chest = sk.joints[Bone.trunk.rawValue], hips = sk.joints[Bone.pelvis.rawValue]
        let a = sk.origin(.trunk), b = sk.origin(.pelvis)
        let first = simd_quatf(sk.turn(.trunk)), last = simd_quatf(sk.turn(.pelvis))
        func scale(_ j: JointTransform) -> V {
            V(simd_length(V(j.x.x, j.x.y, j.x.z)), simd_length(V(j.y.x, j.y.y, j.y.z)),
              simd_length(V(j.z.x, j.z.y, j.z.z)))
        }
        let startScale = scale(chest), endScale = scale(hips)
        for (i, bone) in waist.enumerated() {
            let t = Float(i) / Float(waist.count - 1)
            let weight = 0.58 * (1 - ease(t))
            sk.set(bone, mix3(a, b, weight), rot: Rotation(simd_slerp(first, last, weight)),
                   scale: mix3(startScale, endScale, weight), gain: mixf(chest.origin.w, hips.origin.w, weight))
        }
    }

    /// The top of a pair of shorts belongs to the pelvis; its lower cloth
    /// travels with the quadriceps. These rows keep a raised thigh from
    /// pushing a rigid round cap through the shirt or the opposite leg.
    static func bindHips(_ mesh: inout Skin) {
        for i in mesh.vertices.indices {
            let p = mesh.vertices[i].point
            guard p.y >= -0.052 else { continue }
            let bones: [Bone]
            if p.w == Float(Bone.thighL.rawValue) { bones = hipL }
            else if p.w == Float(Bone.thighR.rawValue) { bones = hipR }
            else { continue }
            let row = Int((sat((p.y + 0.052) / 0.078) * Float(bones.count - 1)).rounded())
            mesh.vertices[i].point.w = Float(bones[row].rawValue)
        }
    }

    static func poseHips(_ sk: inout Skeleton) {
        let pelvis = simd_quatf(sk.turn(.pelvis))
        for near in [false, true] {
            let parent: Bone = near ? .thighL : .thighR
            let thigh = simd_quatf(sk.turn(parent)), at = sk.origin(parent)
            let basis = sk.basis(parent)
            let span = V(simd_length(basis.columns.0), simd_length(basis.columns.1), simd_length(basis.columns.2))
            for (i, bone) in (near ? hipL : hipR).enumerated() {
                let t = ease(Float(i) / 3)
                sk.set(bone, at, rot: Rotation(simd_slerp(thigh, pelvis, t)),
                       scale: mix3(span, V(repeating: 1), t), gain: sk.brightness(parent))
            }
        }
    }

    static func jointTube(_ mesh: inout Skin, upper: Bone, lower: Bone, rings: [Bone],
                          length: Float, span: Float, radii: (Float, Float), paint: Paint,
                          uv: (Float, Float) -> UV) {
        let sides = 36, first = UInt32(mesh.vertices.count)
        for row in 0...4 {
            let t = Float(row) / 4
            let bone = row == 0 ? upper : row == 4 ? lower : rings[row - 1]
            let y: Float = row == 0 ? -length + span : row == 4 ? -span : 0
            var points = [(p: V, n: V, uv: UV?)]()
            for i in 0..<sides {
                let u = Float(i) / Float(sides), a = u * 2 * Float.pi
                let r = mixf(radii.0, radii.1, t)
                points.append((V(r * cos(a), y, r * sin(a) * 0.94), V(cos(a), 0, sin(a) / 0.94), uv(t, u)))
            }
            mesh.add(bone, paint, points: points, triangles: [])
        }
        for row in 0..<4 { for i in 0..<sides {
            let a = first + UInt32(row * sides + i), b = first + UInt32(row * sides + (i + 1) % sides)
            let c = a + UInt32(sides), d = b + UInt32(sides)
            mesh.indices += [a, b, c, b, d, c]
        } }
    }

    static func poseJointTube(_ sk: inout Skeleton, upper: Bone, lower: Bone, rings: [Bone],
                              length: Float, span: Float) {
        let a = sk.origin(upper) + sk.basis(upper) * V(0, -length + span, 0), b = sk.origin(lower)
        let c = sk.origin(lower) + sk.basis(lower) * V(0, -span, 0)
        let r0 = simd_quatf(sk.turn(upper)), r1 = simd_quatf(sk.turn(lower))
        for (i, bone) in rings.enumerated() {
            let t = Float(i + 1) / 4, s = 1 - t
            sk.set(bone, s * s * a + 2 * s * t * b + t * t * c,
                   rot: Rotation(simd_slerp(r0, r1, t)),
                   gain: mixf(sk.brightness(upper), sk.brightness(lower), t))
        }
    }

    /// Replacing photographed parts leaves their unreferenced source points
    /// behind. Retain only the live surface and its actual per-joint bounds.
    static func compact(_ mesh: inout Skin) {
        var remap = [UInt32](repeating: .max, count: mesh.vertices.count)
        var vertices = [MeshPoint]()
        vertices.reserveCapacity(mesh.vertices.count)
        var bounds = [Region](repeating: Region(), count: Bone.allCases.count)
        for i in mesh.indices.indices {
            let old = Int(mesh.indices[i])
            if remap[old] == .max {
                remap[old] = UInt32(vertices.count)
                let vertex = mesh.vertices[old]
                vertices.append(vertex)
                bounds[Int(vertex.point.w)].add(V(vertex.point.x, vertex.point.y, vertex.point.z))
            }
            mesh.indices[i] = remap[old]
        }
        mesh.vertices = vertices
        mesh.regions = bounds
    }
}
