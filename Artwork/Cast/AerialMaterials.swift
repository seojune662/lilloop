import CoreGraphics
import Foundation
import simd

/// Fictional studio portraits, with procedural cloth and equipment.
/// Albedo contains pores, fibre and wear; broad form and light belong to the
/// mesh and renderer, so these adults remain coherent from every heading.
enum AerialMaterials {
    enum Person { case silk, jet }
    enum Kind: Int { case face, skin, hair, cloth, leather, metal, sclera, enamel, accent, webbing }

    static func paint(_ kind: Kind, _ base: Int, gloss: Float = 0) -> Paint {
        let paint = Paint(base + kind.rawValue, 0.5, 0.5, gloss: gloss)
        switch kind {
        case .cloth, .accent, .webbing: return paint.finished(.woven)
        case .leather: return paint.finished(.rubber)
        case .metal: return paint.finished(.metal)
        case .enamel: return paint.finished(.enamel)
        case .skin: return paint.finished(.skin)
        case .hair: return paint.finished(.hair)
        default: return paint
        }
    }

    static func pages(_ person: Person) -> [CGImage] {
        [Kind.face, .skin, .hair, .cloth, .leather, .metal, .sclera, .enamel, .accent, .webbing].compactMap { page($0, person) }
    }

    private static func noise(_ x: Int, _ y: Int, _ salt: Int = 0) -> Float {
        var h = UInt32(truncatingIfNeeded: x &* 73_856_093 ^ y &* 19_349_663 ^ salt &* 83_492_791)
        h ^= h >> 13; h = h &* 1_274_126_177; h ^= h >> 16
        return Float(h & 65_535) / 65_535
    }

    static func bump(_ x: Float, _ width: Float) -> Float { exp(-pow(x / width, 2)) }

    private static func page(_ kind: Kind, _ person: Person) -> CGImage? {
        if kind == .face,
           let image = PortraitMaterial.page(person == .silk ? .silk : .jet, tone: person == .silk ? 0xAF7959 : 0xC69A7B)
        {
            return image
        }
        if kind == .hair, let image = PortraitMaterial.hair(
            person == .silk ? .swept : .underCap, tone: person == .silk ? 0xAF7959 : 0xC69A7B)
        {
            return image
        }
        // These two repeating textiles need no portrait-sized page. Keeping
        // them compact also keeps the complete turbine rig in the GPU cache.
        let repeatTile = kind == .accent || kind == .webbing
        let w = kind == .face ? 768 : repeatTile ? 128 : 384
        let h = kind == .face ? 512 : repeatTile ? 128 : 384
        let skin = tint(person == .silk ? 0xAF7959 : 0xC69A7B)
        let fabric = tint(person == .silk ? 0x247C79 : 0xD8D2C2)
        let hair = tint(person == .silk ? 0x241E1A : 0x3C322C)
        var bytes = [UInt8](repeating: 255, count: w * h * 4)
        for row in 0..<h { for col in 0..<w {
            let u = Float(col) / Float(w - 1), v = Float(row) / Float(h - 1)
            let n = noise(col, row), low = noise(col / 9, row / 9, 41)
            var color: V
            switch kind {
            case .face, .skin:
                color = skin * (1 + (n - 0.5) * 0.036 + (low - 0.5) * 0.023)
                if kind == .face {
                    let a = (u - 0.5) * 2 * Float.pi, y = 0.136 - 0.142 * v
                    let front = max(0, cos(a))
                    let cheeks = bump(y - 0.049, 0.020) * (bump(a - 0.67, 0.32) + bump(a + 0.67, 0.32))
                    let nose = bump(a, 0.20) * bump(y - 0.047, 0.017)
                    color = mix3(color, color * V(1.08, 0.88, 0.84), 0.25 * cheeks + 0.19 * nose)
                    let socket = bump(y - 0.074, 0.009) * (bump(a - 0.44, 0.25) + bump(a + 0.44, 0.25))
                    let temple = bump(abs(a) - 1.1, 0.27) * bump(y - 0.08, 0.028)
                    color *= 1 - 0.10 * socket - 0.045 * temple
                    color *= 1 - 0.035 * front * bump(y - 0.012, 0.015)
                    // Gentle nasolabial folds and a few individual freckles.
                    let foldA = 0.18 + (0.048 - y) * 7
                    color *= 1 - 0.035 * bump(abs(a) - foldA, 0.035) * bump(y - 0.031, 0.018)
                    if person == .jet {
                        let beard = front * bump(y - 0.019, 0.025)
                        color = mix3(color, hair, beard * (0.045 + (n > 0.988 ? 0.2 : 0)))
                        if cheeks > 0.25, noise(col, row, 197) > 0.995 { color *= 0.76 }
                    }
                } else {
                    color *= 1 - 0.03 * (bump(u - 0.27, 0.025) + bump(u - 0.74, 0.025))
                }
            case .hair:
                let strand = sin(u * 850 + 2 * sin(v * 8))
                color = hair * (1 + 0.17 * strand + 0.09 * (n - 0.5))
                if person == .jet, noise(col / 2, 4, 91) > 0.96 { color = mix3(color, tint(0x908981), 0.42) }
            case .cloth:
                let warp: Float = col % 3 == 0 ? -0.025 : 0.009
                let weft: Float = row % 3 == 0 ? -0.022 : 0.006
                let twill: Float = (col + row / 2) % 7 < 2 ? 0.014 : 0
                color = fabric * (1 + warp + weft + twill + (n - 0.5) * 0.026)
                if person == .jet {
                    let stain = bump(u - 0.2 - 0.04 * sin(v * 19), 0.04) * bump(v - 0.78, 0.12)
                    color = mix3(color, tint(0x77776D), stain * 0.18)
                }
                // Dye variation stays much broader and quieter than the
                // weave. The actual seams and tension folds are geometry.
                let dye = 0.008 * sin(u * 13 + v * 4) + 0.005 * sin(v * 21 - u * 5)
                color *= 1 + dye
            case .accent:
                let base = tint(person == .silk ? 0xC99D44 : 0x315A8C)
                let rib = 0.015 * sin(Float(col) * 2.2 + Float(row) * 0.11)
                let fibre = 0.014 * (noise(col / 2, row, 32) - 0.5)
                color = base * (1 + rib + fibre + 0.008 * sin(v * 15 + u * 6))
            case .webbing:
                let base = tint(person == .silk ? 0xB78D3B : 0x315A8C)
                let rib: Float = row % 5 == 0 ? -0.045 : 0.010
                let selvedge = bump(u - 0.06, 0.035) + bump(u - 0.94, 0.035)
                color = base * (1 + rib - 0.035 * selvedge + 0.022 * (n - 0.5))
            case .leather:
                let cell = bump(Float(col % 6) - 2.5, 1.8) * bump(Float(row % 5) - 2, 1.5)
                let base = person == .silk ? 0xB78B42 : 0x263E55
                color = tint(base) * (0.94 + cell * 0.09 + (n - 0.5) * 0.05)
                color *= 1 - 0.045 * bump(v - 0.42 - 0.04 * sin(u * 23), 0.006)
            case .metal:
                let brush = noise(col, row / 24, 7)
                color = tint(0x9BA9AE) * (0.96 + brush * 0.08 + (n - 0.5) * 0.016)
                if noise(col / 19, row, 61) > 0.997 { color *= 0.79 }
            case .sclera:
                color = tint(0xD8D3C8) * (1 + (n - 0.5) * 0.015)
            case .enamel:
                color = tint(0xD8D5C8) * (1 + (n - 0.5) * 0.015)
                let joint = bump(v - 0.16, 0.012) + bump(v - 0.73, 0.009)
                color *= 1 - 0.07 * joint
                if noise(col / 3, row / 2, 113) > 0.99, joint > 0.1 { color *= 0.68 }
            }
            let p = (row * w + col) * 4
            bytes[p] = UInt8(sat(color.x) * 255); bytes[p + 1] = UInt8(sat(color.y) * 255)
            bytes[p + 2] = UInt8(sat(color.z) * 255)
        } }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// A sculpted adult head, in the existing head joint's coordinates. The
/// separate cheek, jaw, brow and nose profiles make two original people.
/// Eye whites are small almond surfaces seated directly on that sculpture.
enum AerialPortrait {
    typealias Person = AerialMaterials.Person
    static let scale: Float = 0.9
    private static func study(_ p: Person) -> HeadStudy {
        HeadStudy(p == .jet ? .jet : .silk)
    }

    static func skull(_ y: Float, _ a: Float, _ p: Person) -> V {
        study(p).point(y, a)
    }

    static func face(_ y: Float, _ z: Float, _ p: Person) -> V {
        skull(y, asin(max(-0.995, min(0.995, z / max(0.001, study(p).width(y))))), p)
    }

    static func eye(_ u: Float, _ v: Float, _ side: Float, _ p: Person) -> V {
        let z = side * mixf(0.008, p == .jet ? 0.032 : 0.0295, u)
        let arc = pow(max(0, sin(u * .pi)), 0.75)
        let y = 0.073 + 0.0011 * u + mixf(-0.0025, 0.0032, v) * arc
        return face(y, z, p) + V(0.0012 + 0.0007 * sin(u * .pi) * sin(v * .pi), 0, 0)
    }

    static func lid(_ side: Float, _ p: Person) -> V { eye(0.50, 0.49, side, p) + V(0.0007, 0, 0) }

    /// The neck follows the actual jaw and collar after every flourish,
    /// nod and flight bank, instead of exposing the rig's study-sized neck.
    static func followNeck(_ sk: inout Skeleton) {
        PortraitMaterial.connectNeck(&sk, collar: V(0, 0.254, 0))
    }

    static func build(_ mesh: inout Skin, person p: Person, material base: Int, lids: [Bone]) {
        let skin = AerialMaterials.paint(.skin, base, gloss: 0.055)
        let photographed = PortraitMaterial.available
        let facePaint = AerialMaterials.paint(.face, base, gloss: 0.055).finished(photographed ? .photograph : .plain)
        let hair = AerialMaterials.paint(.hair, base, gloss: 0.08)
        let lip = Paint(base, 0.50, 0.79, gloss: 0.08, light: 0.80)
        AerialRig.surface(&mesh, .head, facePaint, rows: 68, sides: 88) { v, u in
            skull(mixf(0.136, -0.006, v), (u - 0.5) * 2 * .pi, p)
        }
        // The nape continues into the neck when the head turns or looks down.
        mesh.ball(.head, skin, at: V(0.011, 0.008, 0), radii: V(0.024, 0.020, 0.025), rings: 22, sides: 32)
        AerialRig.surface(&mesh, .neck, skin, rows: 24, sides: 40) { v, u in
            let a = (u - 0.5) * 2 * Float.pi, y = mixf(0.012, -0.10, v)
            let r = (p == .jet ? Float(0.0275) : 0.0235) + 0.010 * pow(v, 3) + 0.005 * pow(1 - v, 3)
            let tendon = 0.0011 * sin(2 * a) * sin(.pi * v)
            return V(0.001 + (r + tendon) * cos(a), y, (r + tendon) * sin(a))
        }
        for side: Float in [-1, 1] {
            study(p).ear(&mesh, side: side, skin: skin)
            if photographed {
                mesh.ball(lids[side > 0 ? 0 : 1], skin, radii: V(0.002, 0.004, p == .jet ? 0.011 : 0.010), rings: 14, sides: 24)
                continue
            }
            mesh.ball(.head, skin, at: V(0.078, 0.041, side * 0.007) * scale, radii: V(0.005, 0.0036, 0.0044), rings: 14, sides: 20)
            mesh.ball(.head, lip, at: V(0.081, 0.038, side * 0.006) * scale, radii: V(0.0014, 0.0007, 0.0017), rings: 8, sides: 10)
            AerialRig.surface(&mesh, .head, AerialMaterials.paint(.sclera, base, gloss: 0.2), rows: 8, sides: 24, closed: false) { v, u in
                eye(u, v, side, p)
            }
            // Use a warm off-white swatch, avoiding cartoon-white eyeballs.
            let iris = eye(0.5, 0.48, side, p) + V(0.00055, 0, 0)
            mesh.ball(.head, hair, at: iris, radii: V(0.00075, 0.0023, 0.0027), rings: 14, sides: 20)
            mesh.ball(.head, Paint(base + 2, 0.5, 0.5, gloss: 0.30, light: 0.35), at: iris + V(0.00065, 0, 0),
                      radii: V(0.0004, 0.0014, 0.0015), rings: 10, sides: 14)
            mesh.ball(.head, AerialMaterials.paint(.sclera, base, gloss: 0.1), at: iris + V(0.001, 0.0008, side * 0.0005),
                      radii: V(0.0003, 0.00035, 0.00035), rings: 5, sides: 7)
            for top in [false, true] {
                let path = (0...24).map { eye(Float($0) / 24, top ? 1 : 0, side, p) + V(0.0004, 0, 0) }
                mesh.aerialTube(.head, skin, path, radius: top ? 0.00085 : 0.00065, sides: 7)
                if top { mesh.aerialTube(.head, hair, path.map { $0 + V(0.0003, -0.0004, 0) }, radius: 0.0003, sides: 5) }
            }
            mesh.ball(lids[side > 0 ? 0 : 1], skin, radii: V(0.002, 0.004, p == .jet ? 0.011 : 0.010), rings: 14, sides: 24)
            for i in 0..<42 {
                let u = Float(i) / 41, z = side * mixf(0.007, p == .jet ? 0.036 : 0.033, u)
                let y = 0.084 + 0.002 * sin(u * .pi) - 0.0014 * u
                let from = face(y - 0.0007, z, p) + V(0.0008, 0, 0)
                let to = face(y + 0.0012, z + side * 0.0004, p) + V(0.0008, 0, 0)
                mesh.rod(.head, hair, from: from, to: to, radius: 0.00025, end: 0.00012, sides: 5)
            }
        }
        if photographed {
            buildHair(&mesh, p, base)
            return
        }
        AerialRig.surface(&mesh, .head, lip, rows: 6, sides: 28, closed: false) { v, u in
            let z = mixf(-0.014, 0.014, u), bow = 0.0008 * cos(u * 4 * .pi)
            let y = 0.024 + bow + (v - 0.5) * 0.005 * sin(.pi * u)
            return face(y, z, p) + V(0.0012 * sin(.pi * u) * sin(.pi * v), 0, 0)
        }
        let mouth = (0...28).map { i -> V in
            let u = Float(i) / 28
            return face(0.024 + 0.0007 * cos(u * 4 * .pi), mixf(-0.014, 0.014, u), p) + V(0.001, 0, 0)
        }
        mesh.aerialTube(.head, Paint(base + 2, 0.5, 0.5, light: 0.85), mouth, radius: 0.00035, sides: 6)
        buildHair(&mesh, p, base)
    }

    private static func buildHair(_ mesh: inout Skin, _ p: Person, _ base: Int) {
        let hair = AerialMaterials.paint(.hair, base, gloss: 0.08)
        study(p).hair(&mesh, cut: p == .silk ? .swept : .underCap, paint: hair)
        if p == .silk {
            let bun = V(-0.051, 0.076, -0.004)
            mesh.ball(.head, hair, at: bun, radii: V(0.027, 0.030, 0.028), rings: 24, sides: 36)
            for k in 0..<30 {
                let path = (0...26).map { j -> V in
                    let a = Float(j) * 2 * .pi / 26, t = Float(k) * 2 * .pi / 30
                    return bun + V(-0.025 * cos(a), 0.029 * sin(a) * cos(t), 0.027 * sin(a) * sin(t))
                }
                mesh.aerialTube(.head, Paint(base + 2, 0.4, 0.5, gloss: 0.10, light: k % 5 == 0 ? 1.25 : 0.95),
                                 path, radius: 0.0004, sides: 5)
            }
        }
    }
}
