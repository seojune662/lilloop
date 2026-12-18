import Foundation
import LoopCore
import simd

/// Smooth the measured torso's piecewise sections once, before its fur
/// is baked. Joint positions and every runtime pose remain unchanged.
enum QuadrupedContour {
    static func finish(_ mesh: inout Skin, actor: DesktopActor, page: Int) {
        let rows = 73, sides = 34, count = (rows + 1) * sides
        let body = Set(Bone.cloth.map { $0.rawValue })
        guard mesh.vertices.count >= count,
            mesh.vertices.prefix(count).allSatisfy({ body.contains(Int($0.point.w)) }) else { return }
        let original = Array(mesh.vertices.prefix(count))
        let pattern = CoatPattern(actor), material = mesh[page]
        for j in 0...rows {
            let t = Float(j) / Float(rows)
            for i in 0..<sides {
                let k = j * sides + i
                let section = pattern.torso(t, Float(i) * 2 * .pi / Float(sides))
                mesh.vertices[k].point.y = section.height
                mesh.vertices[k].point.z = section.width
                let uv = material.tex(section.uv)
                mesh.vertices[k].uv = V4(uv.x, uv.y, -1, -1)
            }
        }
        for j in 1..<rows {for i in 0..<sides {
            func point(_ row: Int, _ col: Int) -> V {
                let p = mesh.vertices[row * sides + (col + sides) % sides].point
                return V(p.x, p.y, p.z)
            }
            let tangent = point(j + 1, i) - point(j - 1, i)
            let arc = point(j, i + 1) - point(j, i - 1)
            var n = simd_cross(arc, tangent)
            let k = j * sides + i, old = original[k].normal
            if simd_length_squared(n) > 1e-18 {
                if simd_dot(n, V(old.x, old.y, old.z)) < 0 { n = -n }
                mesh.vertices[k].normal = V4(simd_normalize(n), old.w)
            }
        }}
        // Old hairs would float over the rounded contour. Retain the skin
        // triangles and grow their replacements from the new surface.
        var indices = [UInt32]()
        indices.reserveCapacity(mesh.indices.count)
        for i in stride(from: 0, to: mesh.indices.count - 2, by: 3) {
            let tri = mesh.indices[i...i + 2]
            if tri.allSatisfy({ body.contains(Int(mesh.vertices[Int($0)].point.w)) }),
               tri.contains(where: { $0 >= UInt32(count) }) { continue }
            indices += tri
        }
        mesh.indices = indices
        AnimalCoat.grow(&mesh, actor: actor, bones: Set(Bone.cloth),
            photographicOnly: false, density: 7200, bridgeJoints: true)
    }
}
