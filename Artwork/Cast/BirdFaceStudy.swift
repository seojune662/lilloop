import CoreGraphics
import Foundation
import LoopCore
import simd

/// Local feather and eye studies shared by the chick, macaw and penguin.
/// Their existing original profile photographs supply the albedo; the
/// photograph's eye is replaced with neighbouring skin before projection.
enum BirdFaceStudy {
    private final class Photo: @unchecked Sendable {
        let width: Int, height: Int, bytes: [UInt8]
        init?(_ actor: DesktopActor) {
            guard let image = Plumage.solidPhoto(actor, 11) else { return nil }
            width = image.width; height = image.height
            var data = [UInt8](repeating: 0, count: width * height * 4)
            data.withUnsafeMutableBytes { raw in
                let c = CGContext(data: raw.baseAddress, width: image.width, height: image.height,
                                  bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                c.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            }
            bytes = data
        }
        func sample(_ uv: UV) -> V {
            let x = min(Float(width - 1), max(0, uv.x * Float(width) - 0.5))
            let y = min(Float(height - 1), max(0, uv.y * Float(height) - 0.5))
            let ix = Int(x), iy = Int(y), fx = x - Float(ix), fy = y - Float(iy)
            func color(_ x: Int, _ y: Int) -> V {
                let q = (y * width + x) * 4
                return V(Float(bytes[q]), Float(bytes[q + 1]), Float(bytes[q + 2])) / 255
            }
            let right = min(width - 1, ix + 1), below = min(height - 1, iy + 1)
            return mix3(mix3(color(ix, iy), color(right, iy), fx), mix3(color(ix, below), color(right, below), fx), fy)
        }
    }
    private static let chick = Photo(.chick), parrot = Photo(.parrot), penguin = Photo(.penguin)

    static func chickFeather(_ p: V, fallback: V) -> V {
        guard let chick else { return fallback }
        var uv = UV(0.69 + p.x / 0.52355, 0.274 - p.y / 0.566)
        let q = (uv - UV(0.817, 0.143)) / UV(0.062, 0.060)
        if simd_length_squared(q) < 1.4 { uv = UV(0.72, 0.20) + (uv - UV(0.817, 0.143)) * 0.30 }
        let photo = chick.sample(uv)
        let mean = V(0.83, 0.74, 0.50)
        let detail = simd_clamp(photo / mean, V(repeating: 0.74), V(repeating: 1.18))
        return fallback * mix3(V(repeating: 1), detail, 0.65)
    }

    private static func feather(_ actor: DesktopActor, _ d: V) -> V {
        if actor == .parrot {
            var red = parrot?.sample(UV(0.844 + d.x * 0.032, 0.047 - d.y * 0.025)) ?? tint(0xB72D24)
            let phase: Float = d.y * 190 + d.x * 38
            let barbs: Float = 0.035 * sin(phase) * sin(d.z * 113)
            let fine: Float = 0.075 * noise(d * 91)
            let lat = asin(min(1, max(-1, d.y))), lon = atan2(d.z, d.x)
            let featherRow = floor((lat + .pi / 2) / 0.075)
            let across = lon / 0.095 + featherRow * 0.5
            let x = across - floor(across) - 0.5
            let y = (lat + .pi / 2) / 0.075 - featherRow
            let edge = exp(-pow((y - 0.72 + x * x * 0.7) / 0.10, 2)) * 0.055
            let clump: Float = 0.075 * noise(d * 29)
            red *= V(0.90, 0.72, 0.78) * (1 + fine + barbs + clump - edge)
            let uv = UV(0.873 + d.x * 0.103, 0.123 - d.y * 0.131)
            let eye = (uv - UV(0.915, 0.085)) / UV(0.025, 0.035)
            let cheek = UV(uv.x, min(0.145, max(0.06, uv.y)))
            var skin = parrot?.sample(cheek) ?? tint(0xDAD0C2)
            let fill = parrot?.sample(UV(uv.x, min(0.145, uv.y + 0.045))) ?? tint(0xDAD0C2)
            skin = mix3(skin, fill, 1 - ease((simd_length_squared(eye) - 0.45) / 0.85))
            // Avoid projecting a photographed bill or crown into bare skin.
            if skin.x > skin.y * 1.35 || skin.x < 0.42 { skin = tint(0xDDD5C8) }
            let face = ease((abs(d.z) - 0.26) / 0.40) * ease((d.x - 0.08) / 0.16)
                * (1 - ease((d.y - 0.35) / 0.30)) * ease((d.y + 0.83) / 0.25)
            let row = sin((d.y + 0.10 * d.x) * 140 + 0.8 * sin(d.x * 15))
            let filament = max(0, row - 0.68) * ease((d.x + 0.15) / 0.3) * (1 - ease((d.y - 0.03) / 0.3))
            skin = mix3(skin, tint(0x9A554D), filament * 0.46)
            return mix3(red, skin, face)
        }
        var uv = UV(0.55 + d.x * 0.115, 0.080 - d.y * 0.070)
        let eye = (uv - UV(0.618, 0.042)) / UV(0.045, 0.037)
        if simd_length_squared(eye) < 1.3 { uv = UV(0.55, 0.050) + (uv - UV(0.618, 0.042)) * 0.22 }
        var dark = penguin?.sample(uv) ?? tint(0x22282B)
        // The source's yellow auricular feathers belong behind the eye,
        // rather than forming a separate oval pasted onto the cheek.
        let width = 0.15 + 0.08 * ease((d.y + 0.8) / 0.8)
        let shape = pow((d.x + 0.56 + 0.03 * d.y) / width, 2) + pow((d.y + 0.24) / 0.57, 2)
        let ear = (1 - ease((shape - 0.72) / 0.38)) * ease((abs(d.z) - 0.35) / 0.40)
        if dark.x > dark.z * 1.65 || max(dark.x, max(dark.y, dark.z)) > 0.30 {
            dark = penguin?.sample(UV(0.54, 0.045)) ?? tint(0x22282B)
        }
        let gold = penguin?.sample(UV(0.458 + d.x * 0.012, 0.070 - d.y * 0.042)) ?? tint(0xDCA72E)
        let grain = 1 + 0.18 * noise(d * 103) + 0.08 * noise(d * 37)
        return mix3(dark * grain, gold, ear * 0.94)
    }
    private static func image(_ width: Int, _ height: Int, pixel: (Float, Float) -> V) -> CGImage? {
        var data = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height { for x in 0..<width {
            let c = simd_clamp(pixel((Float(x) + 0.5) / Float(width), (Float(y) + 0.5) / Float(height)), .zero, V(repeating: 1))
            let q = (y * width + x) * 4
            data[q] = UInt8(c.x * 255); data[q + 1] = UInt8(c.y * 255); data[q + 2] = UInt8(c.z * 255)
        } }
        guard let source = CGDataProvider(data: Data(data) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: source, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
    private static func headPage(_ actor: DesktopActor) -> CGImage? {
        image(512, 256) { u, v in
            let a = (u - 0.5) * 2 * Float.pi, b = (0.5 - v) * Float.pi
            return feather(actor, V(cos(b) * cos(a), sin(b), cos(b) * sin(a)))
        }
    }
    private static func irisPage(_ actor: DesktopActor) -> CGImage? {
        image(128, 128) { u, v in
            let x = (u - 0.5) * 2, y = (v - 0.5) * 2, r = sqrt(x * x + y * y), a = atan2(y, x)
            let base = tint(actor == .parrot ? 0xD6CCA3 : actor == .chick ? 0x5A4230 : 0x66533B)
            let fiber = sin(a * 79 + 1.2 * sin(a * 23) + r * 11) * sin(a * 37 - r * 9)
            var c = base * (0.88 + 0.10 * fiber + 0.07 * noise(V(x, y, r) * 75))
            c = mix3(c, tint(0x191712), ease((r - 0.86) / 0.13))
            if actor != .parrot { c = mix3(c, tint(0x090B0C), 1 - ease((r - 0.47) / 0.09)) }
            return c
        }
    }
    private static let parrotHead = headPage(.parrot), penguinHead = headPage(.penguin)
    private static let chickIris = irisPage(.chick), parrotIris = irisPage(.parrot), penguinIris = irisPage(.penguin)
    static func pages(_ actor: DesktopActor) -> [CGImage] {
        switch actor {
        case .chick: [chickIris].compactMap { $0 }
        case .parrot: [parrotHead, parrotIris].compactMap { $0 }
        default: [penguinHead, penguinIris].compactMap { $0 }
        }
    }
    static func penguinCollar() -> CGImage? {
        image(256, 128) { u, v in
            let a = u * 2 * Float.pi
            let front = ease((-cos(a) + 0.15) / 0.82)
            let down = 1 - ease((v - 0.22) / 0.62)
            let black = tint(0x242A2D), breast = tint(0xDEDCD0)
            var throat = mix3(black, breast, down)
            let warmth = exp(-pow((v - 0.31) / 0.23, 2)) * abs(sin(a)) * 0.20
            throat = mix3(throat, tint(0xCDB36B), warmth)
            return mix3(black, throat, front) * (1 + 0.035 * noise(V(u * 250, v * 170, 17)))
        }
    }
    static func frame(_ out: V) -> Rotation {
        let y = simd_normalize(up3 - out * simd_dot(up3, out))
        return Rotation(columns: (simd_cross(y, out), y, out))
    }
    static func head(_ mesh: inout Skin, page: Int, center: V, radii: V, eyes: [V]) {
        let rows = 36, sides = 64
        func shape(_ d: V) -> V {
            var p = center + d * radii
            for eye in eyes {
                let out = simd_normalize((eye - center) / (radii * radii))
                let q = (p - eye) / V(0.020, 0.017, 0.019)
                p -= out * (0.0020 * exp(-simd_length_squared(q)))
            }
            return p
        }
        func direction(_ a: Float, _ b: Float) -> V { V(cos(b) * cos(a), sin(b), cos(b) * sin(a)) }
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        for j in 0...rows { for i in 0...sides {
            let u = Float(i) / Float(sides), v = Float(j) / Float(rows)
            let a = (u - 0.5) * 2 * Float.pi, b = (0.5 - v) * Float.pi
            let d = direction(a, b), p = shape(d), e: Float = 0.008
            let da = shape(direction(a + e, b)) - shape(direction(a - e, b))
            let db = shape(direction(a, b + e)) - shape(direction(a, b - e))
            let cross = simd_cross(db, da)
            var n = simd_length_squared(cross) > 1e-12 ? simd_normalize(cross) : V(0, d.y > 0 ? 1 : -1, 0)
            if simd_dot(n, p - center) < 0 { n = -n }
            points.append((p, n, UV(u, v)))
            if j < rows, i < sides {
                let q = UInt32(j * (sides + 1) + i), stride = UInt32(sides + 1)
                triangles += [q, q + 1, q + stride, q + 1, q + stride + 1, q + stride]
            }
        } }
        mesh.add(.head, Paint(page, 0.5, 0.5, gloss: 0.055), points: points, triangles: triangles)
    }
    /// Orbital skin follows the skull's curvature around a shallow cornea.
    static func rim(_ mesh: inout Skin, paint: Paint, at center: V, out: V, radius: Float, width: Float) {
        let frame = frame(out), sides = 40
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        for ring in 0...2 { for i in 0...sides {
            let a = Float(i) / Float(sides) * 2 * .pi, r = radius + Float(ring) * width / 2
            let local = V(cos(a) * r, sin(a) * r * 0.88, -r * r / 0.17 + 0.0009)
            let n = simd_normalize(out + frame * V(cos(a) * 0.1, sin(a) * 0.1, 0))
            points.append((center + frame * local, n, nil))
            if ring < 2, i < sides {
                let q = UInt32(ring * (sides + 1) + i), stride = UInt32(sides + 1)
                triangles += [q, q + 1, q + stride, q + 1, q + stride + 1, q + stride]
            }
        } }
        mesh.add(.head, paint, points: points, triangles: triangles)
    }
    private static func noise(_ p: V) -> Float {
        let x = UInt32(truncatingIfNeeded: Int32(floor(p.x))), y = UInt32(truncatingIfNeeded: Int32(floor(p.y)))
        let z = UInt32(truncatingIfNeeded: Int32(floor(p.z)))
        var h = x &* 73_856_093 ^ y &* 19_349_663 ^ z &* 83_492_791
        h ^= h >> 16; h &*= 0x7FEB352D; h ^= h >> 15
        return Float(h & 65_535) / 65_535 - 0.5
    }
}
