import CoreGraphics
import Foundation
import simd

/// Small, solid natural-history props. Each cast appends this colour page
/// after its own pages; the meshes keep their existing animated joints.
enum BirdProps {
    private static let colors = Swatches([
        0xF0EBDD, 0xDFD7C4, 0xFCF8EB, 0xC7BBA5, // chalk and shell membrane
        0x65786F, 0xA4B6AF, 0xD9DED3, 0x172724, // sand-eel back, silver, belly, eye
        0xA68449, 0x705633, 0xC4AC76, 0x66734A, // dry stems and living reed
        0x9D6035, 0xBD8550, 0x754B2E, 0xD0A36A, // fallen leaf
        0xB58A3E, 0xD4B26B, 0x775324, 0xE2C785, // brushed brass
    ])
    static func pages() -> [CGImage] { [colors.page()].compactMap { $0 } }
    private static func ink(_ mesh: Skin, _ n: Int, gloss: Float = 0, light: Float = 1) -> Paint {
        colors.paint(n, on: mesh.textile.swatches.count - 1, gloss: gloss, light: light)
    }
    private static func noise(_ i: Int, _ j: Int) -> Float {
        let n = sin(Float(i * 127 + j * 311 + 19) * 0.137) * 43758.547
        return n - floor(n)
    }

    /// A continuous curved tube, including the ends. Used for wire,
    /// veins and straw, rather than disconnected straight cylinders.
    static func stem(_ mesh: inout Skin, _ bone: Bone, _ paint: Paint, path: [V], radius: Float, end: Float? = nil, sides: Int = 6) {
        guard path.count > 1 else { return }
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        for j in path.indices {
            let tangent = simd_normalize(path[min(j + 1, path.count - 1)] - path[max(0, j - 1)])
            let guide = abs(tangent.y) < 0.9 ? V(0, 1, 0) : V(1, 0, 0)
            let a = simd_normalize(simd_cross(tangent, guide)), b = simd_cross(tangent, a)
            let r = mixf(radius, end ?? radius, Float(j) / Float(path.count - 1))
            for k in 0..<sides {
                let theta = Float(k) * 2 * .pi / Float(sides), n = a * cos(theta) + b * sin(theta)
                points.append((path[j] + r * n, n, nil))
                if j > 0 {
                    let p = UInt32((j - 1) * sides + k), q = UInt32((j - 1) * sides + (k + 1) % sides), s = UInt32(sides)
                    triangles += [p, q, p + s, q, q + s, p + s]
                }
            }
        }
        let last = UInt32((path.count - 1) * sides)
        for k in 1..<(sides - 1) {
            triangles += [0, UInt32(k + 1), UInt32(k), last, last + UInt32(k), last + UInt32(k + 1)]
        }
        mesh.add(bone, paint, points: points, triangles: triangles)
    }

    private static func shellPoint(_ t: Float, _ a: Float, inner: Bool) -> V {
        let theta = 1.42 * t
        // The fracture is a continuous saw-toothed rim, not applied dots.
        let tooth = 0.006 * sin(a * 13 + 0.8) + 0.004 * sin(a * 23 - 0.2)
        let r: Float = inner ? 0.0905 : 0.093
        let y = 0.093 * (1 - cos(theta)) + tooth * pow(t, 10)
        return V(max(0.0003, r * sin(theta)) * cos(a), y + (inner ? 0.003 : 0),
                 max(0.0003, r * sin(theta)) * sin(a))
    }
    static func shell(_ mesh: inout Skin, _ bone: Bone) {
        let rows = 22, sides = 104
        for inner in [false, true] {
            for j in 0..<rows {
                for k in 0..<sides {
                    let t = Float(j) / Float(rows), u = Float(j + 1) / Float(rows)
                    let a = Float(k) * 2 * .pi / Float(sides), b = Float(k + 1) * 2 * .pi / Float(sides)
                    let ps = [shellPoint(t, a, inner: inner), shellPoint(t, b, inner: inner),
                              shellPoint(u, a, inner: inner), shellPoint(u, b, inner: inner)]
                    let points = ps.map { p -> (p: V, n: V, uv: UV?) in
                        let n = simd_normalize(V(p.x, p.y - 0.093, p.z)) * (inner ? -1 : 1)
                        return (p, n, nil)
                    }
                    let shade = (inner ? 0.94 : 1) + (noise(j, k) - 0.5) * 0.035
                    mesh.add(bone, ink(mesh, inner ? 1 : 0, gloss: 0.06, light: shade), points: points,
                             triangles: inner ? [0, 2, 1, 1, 2, 3] : [0, 1, 2, 1, 3, 2])
                }
            }
        }
        for k in 0..<sides {
            let a = Float(k) * 2 * .pi / Float(sides), b = Float(k + 1) * 2 * .pi / Float(sides)
            let ps = [shellPoint(1, a, inner: false), shellPoint(1, b, inner: false),
                      shellPoint(1, a, inner: true), shellPoint(1, b, inner: true)]
            mesh.add(bone, ink(mesh, 2), points: ps.map { ($0, V(0, 1, 0), nil) }, triangles: [0, 2, 1, 1, 2, 3])
        }
        // Fine cracks run down from three valleys and stay on the shell.
        for a: Float in [0.55, 2.8, 4.6] {
            let path = (0...8).map { j -> V in
                let t = 1 - Float(j) * 0.038, angle = a + 0.025 * sin(Float(j) * 2.1)
                var p = shellPoint(t, angle, inner: false)
                p += simd_normalize(V(p.x, p.y - 0.093, p.z)) * 0.00015
                return p
            }
            stem(&mesh, bone, ink(mesh, 3, light: 1.05), path: path, radius: 0.00045, end: 0.00012, sides: 4)
        }
    }
    /// Support of the real shell including its irregular lip, for rocking.
    static func shellLow(_ turn: Rotation) -> Float {
        var low: Float = 0
        for j in 0...22 { for k in 0..<104 {
            low = min(low, (turn * shellPoint(Float(j) / 22, Float(k) * 2 * .pi / 104, inner: false)).y)
        } }
        return low - 0.0005
    }

    static func emperorEgg(_ mesh: inout Skin, _ bone: Bone) {
        let rows = 32, sides = 48
        for j in 0..<rows {
            for k in 0..<sides {
                var points = [(p: V, n: V, uv: UV?)]()
                for (row, col) in [(j, k), (j, k + 1), (j + 1, k), (j + 1, k + 1)] {
                    let a = Float(col) * 2 * .pi / Float(sides), v = Float(row) / Float(rows), y = -cos(.pi * v)
                    let radius = 0.047 * sin(.pi * v) * (1 - 0.15 * y)
                    let p = V(radius * cos(a), 0.071 * y, radius * sin(a))
                    let n = simd_normalize(V(p.x / 0.047, y * 0.66 + 0.10, p.z / 0.047))
                    points.append((p, n, nil))
                }
                // Emperor eggs are pale and unspotted; shell grain stays
                // within a few percent of the continuous chalk colour.
                let shade: Float = 0.985 + 0.028 * noise(j, k)
                mesh.add(bone, ink(mesh, 0, gloss: 0.085, light: shade), points: points, triangles: [0, 1, 2, 1, 3, 2])
            }
        }
    }

    static func sandEel(_ mesh: inout Skin, _ bone: Bone, bend: Float) {
        let rows = 30, sides = 20
        func center(_ t: Float) -> V { V(-0.11 + 0.21 * t, bend * sin(.pi * t) + 0.004 * sin(2 * .pi * t), 0) }
        for k in 0..<sides {
            var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
            let a = Float(k) * 2 * .pi / Float(sides), b = Float(k + 1) * 2 * .pi / Float(sides)
            for j in 0...rows {
                let t = Float(j) / Float(rows), r = 0.001 + 0.007 * pow(sin(.pi * t), 0.55)
                for f in [a, b] {
                    let n = V(0.07 * (t - 0.5), sin(f), cos(f))
                    points.append((center(t) + V(0, r * sin(f), r * 0.72 * cos(f)), n, nil))
                }
                if j > 0 { let q = UInt32((j - 1) * 2); triangles += [q, q + 1, q + 2, q + 1, q + 3, q + 2] }
            }
            let up = sin((a + b) * 0.5), color = up > 0.5 ? 4 : up < -0.35 ? 6 : 5
            mesh.add(bone, ink(mesh, color, gloss: 0.38), points: points, triangles: triangles)
        }
        for side: Float in [-1, 1] {
            let eye = center(0.91) + V(0, 0.001, side * 0.0039)
            mesh.ball(bone, ink(mesh, 6, gloss: 0.35), at: eye, radii: V(0.0026, 0.0026, 0.001), rings: 7, sides: 10)
            mesh.ball(bone, ink(mesh, 7, gloss: 0.45), at: eye + V(0.0004, 0, side * 0.0008),
                      radii: V(0.0016, 0.0017, 0.0005), rings: 6, sides: 9)
            let gill = (0...5).map { i -> V in
                let a = Float(i) * .pi / 5
                return center(0.82) + V(-0.002 * sin(a), 0.006 * cos(a), side * (0.001 + 0.0038 * sin(a)))
            }
            stem(&mesh, bone, ink(mesh, 4), path: gill, radius: 0.0004, sides: 4)
            let tail = [V(-0.107, 0, 0), V(-0.137, side * 0.014, 0), V(-0.124, side * 0.001, 0)]
            mesh.add(bone, ink(mesh, 4, gloss: 0.2), points: tail.map { ($0, V(0, 0, side), nil) }, triangles: [0, 1, 2, 0, 2, 1])
        }
        for j in 4..<23 {
            let t = Float(j) / Float(rows), u = Float(j + 1) / Float(rows)
            let p = center(t) + V(0, 0.007, 0), q = center(u) + V(0, 0.007, 0)
            let height = 0.003 * sin(.pi * (t - 0.1) / 0.75)
            mesh.add(bone, ink(mesh, 4, gloss: 0.18),
                     points: [(p, V(0, 0, 1), nil), (q, V(0, 0, 1), nil),
                              (p + V(0, height, 0), V(0, 0, 1), nil), (q + V(0, height, 0), V(0, 0, 1), nil)],
                     triangles: [0, 1, 2, 1, 3, 2, 0, 2, 1, 1, 2, 3])
        }
    }

    static func nest(_ mesh: inout Skin, _ bone: Bone) {
        for j in 0..<38 {
            let f = Float(j), ring = Float(j % 5) / 4, radius = 0.055 + 0.039 * ring
            let path = (0...28).map { k -> V in
                let a = Float(k) / 28 * 2 * .pi + f * 2.3999
                return V(radius * cos(a), 0.005 + 0.019 * ring + 0.0025 * sin(a * 5 + f), radius * 0.70 * sin(a))
            }
            stem(&mesh, bone, ink(mesh, 8 + j % 3), path: path, radius: 0.0014 + noise(j, 1) * 0.0008, sides: 5)
        }
        // A shallow woven floor remains visible through the open bowl.
        for j in 0..<17 {
            let z = (Float(j) - 8) * 0.005, reach = sqrt(max(0, 0.058 * 0.058 - z * z))
            let path = (0...8).map { k -> V in
                let x = mixf(-reach, reach, Float(k) / 8)
                return V(x, 0.003 + 0.001 * sin(Float(k) * 2 + Float(j)), z)
            }
            stem(&mesh, bone, ink(mesh, 8 + j % 3), path: path, radius: 0.0013, sides: 5)
        }
    }
    static func reed(_ mesh: inout Skin, _ bone: Bone, secondary: Bool = false) {
        let bottom: Float = secondary ? -0.09 : 0, top: Float = secondary ? 0.08 : 0.17
        stem(&mesh, bone, ink(mesh, secondary ? 8 : 11),
             path: [V(0, bottom, 0), V(0.002, (bottom + top) * 0.5, 0), V(-0.004, top, 0.002)], radius: 0.003, end: 0.0018, sides: 8)
        for k in 1...3 {
            let y = mixf(bottom, top, Float(k) / 4)
            mesh.lathe(bone, ink(mesh, 10), at: V(0.001, y, 0), profile: [(-0.001, 0.0031), (0.001, 0.0033), (0.002, 0.0029)], sides: 10)
        }
    }
    static func reedLeaves(_ mesh: inout Skin, _ bone: Bone) {
        for j in 0..<5 {
            let sign: Float = j & 1 == 0 ? 1 : -1, base = V(0, -0.055 + Float(j) * 0.024, 0)
            var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
            for k in 0...12 {
                let t = Float(k) / 12, mid = base + V(sign * (0.018 * t + 0.006 * t * t), 0.105 * t - 0.025 * t * t, 0.007 * sin(.pi * t))
                let wide = 0.006 * pow(sin(.pi * t), 0.75)
                for u: Float in [-1, 0, 1] { points.append((mid + V(0, -0.0012 * abs(u), wide * u), V(0.1 * sign, 0.35, u), nil)) }
                if k > 0 { for c in 0..<2 { let a = UInt32((k - 1) * 3 + c); triangles += [a, a + 1, a + 3, a + 1, a + 4, a + 3] } }
            }
            mesh.add(bone, ink(mesh, j < 3 ? 11 : 10), points: points, triangles: triangles + triangles.reversed())
        }
    }

    private static func leafPoint(_ t: Float, _ u: Float) -> V {
        let width = 0.043 * pow(max(0, sin(.pi * t)), 0.72) * (1 + 0.07 * sin(t * 43))
        let curl = 0.003 + 0.023 * sin(.pi * t) + 0.018 * u * u * sin(.pi * t) + 0.016 * pow(t, 6)
        return V(-0.096 + 0.199 * t, curl, width * u)
    }
    static func leaf(_ mesh: inout Skin, _ bone: Bone) {
        for j in 0..<24 { for k in 0..<10 {
            let t = Float(j) / 24, v = Float(j + 1) / 24, u = Float(k) / 5 - 1, w = Float(k + 1) / 5 - 1
            let ps = [leafPoint(t, u), leafPoint(t, w), leafPoint(v, u), leafPoint(v, w)]
            let n = simd_normalize(simd_cross(ps[1] - ps[0], ps[2] - ps[0]))
            mesh.add(bone, ink(mesh, 12, light: 0.97 + 0.06 * noise(k, j)),
                     points: ps.map { ($0, n, nil) }, triangles: [0, 2, 1, 1, 2, 3, 0, 1, 2, 1, 3, 2])
        } }
        stem(&mesh, bone, ink(mesh, 15), path: (0...24).map { leafPoint(Float($0) / 24, 0) + V(0, 0.0004, 0) }, radius: 0.0009, end: 0.0003, sides: 5)
        stem(&mesh, bone, ink(mesh, 14), path: [V(-0.117, 0.002, 0), leafPoint(0, 0), leafPoint(0.12, 0)], radius: 0.0012, end: 0.0007, sides: 5)
        for j in 1...7 { for side: Float in [-1, 1] {
            let t = Float(j) / 9
            stem(&mesh, bone, ink(mesh, 15, light: 0.87),
                 path: (0...6).map { k in leafPoint(t + Float(k) / 6 * 0.09, side * Float(k) / 6 * 0.88) + V(0, 0.0005, 0) },
                 radius: 0.00045, end: 0.00018, sides: 4)
        } }
    }

    static func bell(_ mesh: inout Skin, _ bone: Bone) {
        let brass = ink(mesh, 16, gloss: 0.65).finished(.metal)
        let rim = ink(mesh, 17, gloss: 0.72).finished(.metal)
        let inside = ink(mesh, 18, gloss: 0.45).finished(.metal)
        stem(&mesh, bone, brass, path: [V(0, 0, 0), V(0, -0.061, 0)], radius: 0.0018, sides: 8)
        let link = (0...28).map { i -> V in
            let a = Float(i) * 2 * .pi / 28
            return V(0.006 * cos(a), -0.067 + 0.008 * sin(a), 0)
        }
        stem(&mesh, bone, rim, path: link, radius: 0.0017, sides: 7)
        mesh.lathe(bone, brass, profile: [(-0.147, 0.051), (-0.143, 0.049), (-0.135, 0.041),
            (-0.117, 0.032), (-0.096, 0.023), (-0.084, 0.014), (-0.080, 0.005), (-0.081, 0)], sides: 48)
        mesh.lathe(bone, inside, profile: [(-0.084, 0), (-0.087, 0.011), (-0.100, 0.020),
            (-0.119, 0.029), (-0.137, 0.038), (-0.147, 0.048), (-0.147, 0.051)], sides: 48)
        let lip = (0...64).map { i -> V in
            let a = Float(i) * 2 * .pi / 64
            return V(0.050 * cos(a), -0.146, 0.050 * sin(a))
        }
        stem(&mesh, bone, rim, path: lip, radius: 0.0023, sides: 8)
        mesh.lathe(bone, rim, profile: [(-0.094, 0.024), (-0.0925, 0.0245), (-0.091, 0.022)], sides: 40)
        mesh.rod(bone, inside, from: V(0, -0.085, 0), to: V(0, -0.143, 0), radius: 0.0017, sides: 8)
        mesh.ball(bone, brass, at: V(0, -0.145, 0), radii: V(0.009, 0.010, 0.009), rings: 12, sides: 18)
    }
}
