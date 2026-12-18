import Foundation
import LoopCore
import simd

/// Static anatomical corrections in each existing bone's coordinates.
/// The rig's landmarks, bill/foot contacts and every pose stay untouched.
enum BirdSilhouette {
    private static func bump(_ x: Float, _ width: Float) -> Float { exp(-pow(x / width, 2)) }

    static func bill(_ keys: [V4]) -> [V4] {
        guard keys.count > 2 else { return keys }
        var points = [V4]()
        for i in 0..<(keys.count - 1) {
            let a = keys[max(0, i - 1)], b = keys[i], c = keys[i + 1], d = keys[min(keys.count - 1, i + 2)]
            let q0 = b * 2
            let q1 = c - a
            let q2 = a * 2 - b * 5 + c * 4 - d
            let q3 = -a + b * 3 - c * 3 + d
            for k in 0..<4 {
                let t = Float(k) / 4
                var p = (q0 + q1 * t + q2 * (t * t) + q3 * (t * t * t)) * 0.5
                p.z = max(0.0006, p.z); p.w = max(0.0006, p.w)
                points.append(p)
            }
        }
        points.append(keys.last!)
        return points
    }

    static func shape(_ mesh: inout Skin, actor: DesktopActor) {
        func warp(_ p: V) -> V {
            switch actor {
            case .chick:
                let d = (p - V(0.028, 0.145, 0)) / V(0.200, 0.183, 0.176)
                let rear = max(0, -d.x), breast = max(0, d.x)
                let side = bump(d.y - 0.40, 0.28) * bump(abs(d.z) - 0.86, 0.23)
                let change = 1 - side * 0.92
                return p + V(-0.029 * rear * rear, -0.016 * rear * max(0, d.y),
                    p.z * (-0.065 + 0.035 * breast)) * change
            case .penguin:
                let d = (p - V(0.025, 0.20, 0)) / V(0.185, 0.33, 0.145)
                let front = ease((d.x + 0.15) / 0.75)
                let keel = 0.012 * bump(d.y - 0.34, 0.30) - 0.006 * bump(d.y + 0.58, 0.26)
                let taper = 1 - 0.12 * bump(d.y - 0.74, 0.23) - 0.06 * bump(d.y + 0.70, 0.24)
                return V(p.x + front * keel, p.y, p.z * taper)
            case .puffin:
                let d = (p - V(0.040, 0.13, 0)) / V(0.25, 0.225, 0.150)
                let upper = bump(d.y - 0.65, 0.28), front = ease(d.x / 0.8)
                return p + V(-0.010 * upper * front, 0, -p.z * 0.05 * upper)
            case .mallard:
                let breast = ease((p.x - 0.13) / 0.16) * ease((p.y - 0.07) / 0.17)
                return p - V(0.016 * breast, 0, 0)
            default: return p
            }
        }
        let bone = Float(Bone.trunk.rawValue)
        let referenced = Set(mesh.indices.filter { mesh.vertices[Int($0)].point.w == bone })
        var bounds = Region()
        for index in referenced.sorted() {
            let i = Int(index), old = mesh.vertices[i], p = V(old.point.x, old.point.y, old.point.z)
            let epsilon: Float = 0.00015
            let x = (warp(p + right3 * epsilon) - warp(p - right3 * epsilon)) / (2 * epsilon)
            let y = (warp(p + up3 * epsilon) - warp(p - up3 * epsilon)) / (2 * epsilon)
            let z = (warp(p + front3 * epsilon) - warp(p - front3 * epsilon)) / (2 * epsilon)
            let jacobian = Rotation(columns: (x, y, z))
            let n = simd_normalize(simd_transpose(simd_inverse(jacobian)) * V(old.normal.x, old.normal.y, old.normal.z))
            let q = warp(p)
            mesh.vertices[i].point = V4(q, bone)
            mesh.vertices[i].normal = V4(n, old.normal.w)
            bounds.add(q)
        }
        mesh.regions[Bone.trunk.rawValue] = bounds
    }

    /// The base trunk loft (`Avian.build`'s first part: rows + 1 rings of
    /// `sides`) can close its forward end on a sliver that the photograph's
    /// edge puts well below the last full ring. The closing triangles then
    /// lie almost flat along the breast and are culled from the front,
    /// leaving an oval hole in an uncovered breast. Close that end on the
    /// last ring's own axis, and give the final rings the normals of the
    /// rounded end they now make. Everything else in the trunk is unchanged.
    static func closeTrunkFront(_ mesh: inout Skin, rows: Int = 68, sides: Int = 30) {
        let count = (rows + 1) * sides, bone = Float(Bone.trunk.rawValue)
        guard rows > 4, mesh.vertices.count >= count,
              mesh.vertices[0..<count].allSatisfy({ $0.point.w == bone }) else { return }
        func at(_ j: Int, _ i: Int) -> Int { j * sides + i }
        func point(_ j: Int, _ i: Int) -> V { let q = mesh.vertices[at(j, i)].point; return V(q.x, q.y, q.z) }
        func centre(_ j: Int) -> V { (0..<sides).reduce(V.zero) { $0 + point(j, $1) } / Float(sides) }
        // The breast is the end further along the body's facing (+x).
        let forward = centre(rows).x >= centre(0).x
        func ring(_ k: Int) -> Int { forward ? rows - k : k }  // k = 0 is the end ring
        let last = centre(ring(1)), tip = V(centre(ring(0)).x, last.y, 0)
        var middle = UV.zero
        for i in 0..<sides { let t = mesh.vertices[at(ring(1), i)].uv; middle += UV(t.x, t.y) }
        middle /= Float(sides)
        for i in 0..<sides {
            let index = at(ring(0), i), old = mesh.vertices[index].uv
            mesh.vertices[index].point = V4(tip, bone)
            mesh.vertices[index].uv = V4(middle.x, middle.y, old.z, old.w)
        }
        let axis = V(forward ? 1 : -1, 0, 0)
        var normals = [Int: V]()
        for k in 0..<3 {
            let j = ring(k), c = centre(j), toward = ring(max(0, k - 1)), away = ring(k + 1)
            for i in 0..<sides {
                let p = point(j, i)
                let around = point(j, (i + 1) % sides) - point(j, (i + sides - 1) % sides)
                var n = simd_cross(around, point(toward, i) - point(away, i))
                if simd_dot(n, V(0, p.y - c.y, p.z) + axis * 0.02) < 0 { n = -n }
                normals[at(j, i)] = k == 0 || simd_length_squared(n) < 1e-14 ? axis : simd_normalize(n)
            }
        }
        for (index, n) in normals { mesh.vertices[index].normal = V4(n, mesh.vertices[index].normal.w) }
    }

    /// Long, overlapping tarsal feathers enclose the owl's articulated
    /// lower legs. The existing ankle, toes and talon contact plane remain.
    static func owlTarsi(_ mesh: inout Skin, page: Int) {
        for near in [true, false] {
            let thigh: Bone = near ? .thighL : .thighR, calf: Bone = near ? .calfL : .calfR
            for (bone, length, width) in [(thigh, Float(0.1063), Float(0.035)), (calf, 0.0915, 0.029)] {
                let rows = 24, sides = 28
                var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
                for j in 0...rows { for i in 0...sides {
                    let v = Float(j) / Float(rows), a = Float(i) / Float(sides) * 2 * Float.pi
                    let y = mixf(0.012, -length - 0.006, v)
                    let cap = sqrt(max(0.001, min(1, min(v, 1 - v) * 12)))
                    let r = width * (1 - 0.14 * v) * cap
                    points.append((V(r * cos(a), y, r * sin(a) * 0.94),
                        V(cos(a), 0.08, sin(a)), UV(0.56 + 0.065 * cos(a), 0.76 + 0.13 * v)))
                    if j < rows && i < sides {
                        let q = UInt32(j * (sides + 1) + i), down = UInt32(sides + 1)
                        triangles += [q, q + 1, q + down, q + 1, q + down + 1, q + down]
                    }
                } }
                mesh.add(bone, Paint(page, 0.60, 0.82).finished(.photograph), points: points, triangles: triangles)
            }
        }
        Plumage.contour(&mesh, bones: [.thighL, .thighR, .calfL, .calfR], density: 3400,
            length: 0.018, width: 0.0048, lift: 0.0008, flow: V(0, -1, 0), salt: 587) { _, _ in true }
    }
}
