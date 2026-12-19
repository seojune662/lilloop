import CoreGraphics
import Foundation
import LoopCore
import simd

/// Procedural cloth and equipment, with a tone-adapted projection of the
/// original workshop portrait. No manufacturer or team artwork is sampled.
enum FootballMaterials {
    enum Kind: Int, CaseIterable {
        case jersey, trousers, skin, leather, glove, rubber, sock, whiteCloth, lining
    }

    private final class Tile: NSObject {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }
    private final class Cache: @unchecked Sendable {
        let images = NSCache<NSString, Tile>()
        init() { images.countLimit = 16; images.totalCostLimit = 12 * 1024 * 1024 }
    }
    private static let cache = Cache()

    static func uv(_ kind: Kind, _ point: UV) -> UV {
        UV((Float(kind.rawValue) + 0.02 + 0.96 * sat(point.x)) / Float(Kind.allCases.count),
           0.02 + 0.96 * sat(point.y))
    }

    static func page(_ kit: SportsKit) -> CGImage? {
        let tile = 96, height = 192, width = tile * Kind.allCases.count
        let c = kit.colors(for: .football)
        let palette = [c.shirt, c.shorts, kit.tone.rgb, 0x995332, 0xF5F5F0, 0x161B21, c.socks, 0xF5F5EF, 0x252A30]
        // A number or haircut changes geometry/printing, not these fabrics.
        // Reuse their raster study while the rig builds the selected details.
        let key = "\(c.shirt)/\(c.shorts)/\(kit.tone.rgb)/\(c.socks)" as NSString
        if let saved = cache.images.object(forKey: key) { return saved.image }
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for kind in Kind.allCases {
            let color = tint(palette[kind.rawValue])
            for y in 0..<height {
                for x in 0..<tile {
                    let hash = UInt32(truncatingIfNeeded: x &* 73_856_093 ^ y &* 19_349_663 ^ kind.rawValue &* 83_492_791)
                    let noise = Float((hash ^ (hash >> 13)) & 255) / 255 - 0.5
                    var grain: Float
                    var shift = V(repeating: 1)
                    switch kind {
                    case .jersey, .trousers, .sock, .whiteCloth:
                        // Pants are a fine, tight knit: at this scale its
                        // rows would print as a coarse quilted grid.
                        let knit: Float = kind == .trousers ? 0.3 : 1
                        let warp: Float = (x.isMultiple(of: 3) ? -0.025 : 0.008) * knit
                        let weft: Float = (y.isMultiple(of: 3) ? -0.018 : 0.005) * knit
                        grain = 1 + warp + weft + noise * 0.018
                        if kind == .jersey, (x + (y / 6 % 2) * 3) % 6 == 0, y % 6 == 0 { grain -= 0.045 }
                    case .skin:
                        // Living skin is blotchy at a finger's breadth: a
                        // little darker and redder in places, never one flat
                        // colour. Periodic across the tile, so a limb that
                        // wraps it round shows no seam.
                        let t = (Float(x) / Float(tile) - 0.02) / 0.96, w = (Float(y) / Float(height) - 0.02) / 0.96
                        let m = 0.6 * mottle(t, w, cells: (7, 10), seed: 11) + 0.4 * mottle(t, w, cells: (15, 22), seed: 29) - 0.5
                        grain = 1 + noise * 0.018
                        shift = V(1 + 0.06 * m, 1 + 0.085 * m, 1 + 0.09 * m)
                    case .leather:
                        let px = Float((x + (y / 5 % 2) * 2) % 5) - 2
                        let py = Float(y % 5) - 2
                        grain = 0.93 + 0.105 * max(0, 1 - (px * px + py * py) / 8) + noise * 0.025
                    case .glove: grain = 0.90 + ((x + y).isMultiple(of: 4) ? 0.014 : 0) + noise * 0.014
                    case .rubber: grain = 1 + noise * 0.045
                    case .lining: grain = 1 + noise * 0.07
                    }
                    let rgb = simd_clamp(color * grain * shift, V.zero, V(repeating: 1))
                    let i = (y * width + kind.rawValue * tile + x) * 4
                    bytes[i] = UInt8(rgb.x * 255)
                    bytes[i + 1] = UInt8(rgb.y * 255)
                    bytes[i + 2] = UInt8(rgb.z * 255)
                }
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        guard let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                                 space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                 bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                 provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        cache.images.setObject(Tile(image), forKey: key, cost: bytes.count)
        return image
    }

    /// Smooth value noise over the unit square, `cells` across and down,
    /// wrapping round in x so both edges of a tile agree.
    static func mottle(_ x: Float, _ y: Float, cells: (Int, Int), seed: UInt32) -> Float {
        func lattice(_ i: Int, _ j: Int) -> Float {
            let column = ((i % cells.0) + cells.0) % cells.0
            var h = UInt32(truncatingIfNeeded: column &* 374_761_393 &+ j &* 668_265_263) ^ seed
            h = (h ^ (h >> 13)) &* 1_274_126_177
            return Float((h ^ (h >> 16)) & 0xFFFF) / 65535
        }
        let fx = x * Float(cells.0), fy = y * Float(cells.1)
        let i = Int(floor(fx)), j = Int(floor(fy))
        let sx = ease(fx - floor(fx)), sy = ease(fy - floor(fy))
        let low = mixf(lattice(i, j), lattice(i + 1, j), sx), high = mixf(lattice(i, j + 1), lattice(i + 1, j + 1), sx)
        return mixf(low, high, sy)
    }

    static func weave(_ c: CGContext) {
        c.flush()
        guard let bytes = c.data?.assumingMemoryBound(to: UInt8.self) else { return }
        let warp = KitWeave.coverage(c.width, pitch: 3, width: 0.6, phase: 1)
        let weft = KitWeave.coverage(c.height, pitch: 3, width: 0.6, phase: 2)
        let stride = c.bytesPerRow
        for (y, row) in weft.enumerated() {
            let shade = 1 - 0.032 * row
            for (x, column) in warp.enumerated() {
                let shine = 0.038 * column
                let start = y * stride + x * 4
                for i in start..<(start + 3) {
                    let base = Float(bytes[i])
                    bytes[i] = UInt8(((base + (255 - base) * shine) * shade).rounded())
                }
            }
        }
    }

    /// A continuous, retinted head study. Only the upper row belongs to the
    /// footballer; no photographed hair, clothing or background is projected.
    static func face(_ tone: Int) -> CGImage? {
        let key = "face/\(tone)" as NSString
        if let saved = cache.images.object(forKey: key) { return saved.image }
        let width = 768, height = 384, base = tint(tone) * 255
        let source = Art.workshopPortraits()
        var photograph = [UInt8]()
        if let source {
            photograph = [UInt8](repeating: 0, count: source.width * source.height * 4)
            photograph.withUnsafeMutableBytes { pixels in
                let c = CGContext(data: pixels.baseAddress, width: source.width, height: source.height,
                                  bitsPerComponent: 8, bytesPerRow: source.width * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                c.draw(source, in: CGRect(x: 0, y: 0, width: source.width, height: source.height))
            }
        }
        func sample(_ x: Float, _ y: Float) -> V {
            guard let source, !photograph.isEmpty else { return base }
            let px = min(source.width - 1, max(0, Int(x * Float(source.width))))
            let py = min(source.height / 2 - 1, max(0, Int(y * Float(source.height))))
            let i = (py * source.width + px) * 4
            return V(Float(photograph[i]), Float(photograph[i + 1]), Float(photograph[i + 2]))
        }
        func mean(_ x: Float, _ y: Float) -> V {
            var sum = V.zero
            for j in -3...3 { for i in -3...3 { sum += sample(x + Float(i) * 0.001, y + Float(j) * 0.001) } }
            return sum / 49
        }
        func ramp(_ a: Float, _ b: Float, _ x: Float) -> Float { ease((x - a) / (b - a)) }
        let front = (mean(0.18, 0.255) + mean(0.32, 0.255)) * 0.5
        let side = mean(0.826, 0.255)
        let gain = base / simd_max(front, V(repeating: 1))
        let sideGain = front / simd_max(side, V(repeating: 1))
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for j in 0..<height {
            let v = Float(j) / Float(height - 1)
            let y: Float
            if v < 0.441 { y = 0.184 - (0.441 - v) * 0.26 }
            else if v < 0.615 { y = mixf(0.184, 0.243, (v - 0.441) / 0.174) }
            else if v < 0.783 { y = mixf(0.243, 0.294, (v - 0.615) / 0.168) }
            else { y = mixf(0.294, 0.377, (v - 0.783) / 0.217) }
            let jaw = ramp(0.25, 0.377, y)
            let half: Float = 0.13 * (1 - 0.22 * jaw)
            for i in 0..<width {
                let a = (Float(i) / Float(width - 1) - 0.5) * 2 * Float.pi
                let x = 0.25 - sin(a) * half
                let profile = ramp(0.82, 1.30, abs(a))
                let visible = ramp(0.105, 0.132, y) * (1 - ramp(0.36, 0.377, y))
                    * (1 - ramp(1.48, 1.92, abs(a)))
                var detail = sample(x, y)
                if profile > 0 { detail = mix3(detail, sample(0.76 + 0.17 * max(0, cos(a)), y) * sideGain, profile) }
                let eye = (1 - ramp(0.004, 0.013, abs(y - 0.184)))
                    * (1 - ramp(0.010, 0.022, abs(abs(x - 0.25) - 0.052))) * (1 - profile)
                let brightest = max(detail.x, max(detail.y, detail.z))
                let darkest = min(detail.x, min(detail.y, detail.z))
                let sclera = ramp(80, 145, darkest) * (1 - ramp(15, 80, brightest - darkest))
                var tinted = detail * mix3(gain, V(repeating: 1), eye * sclera * 0.9)
                // Shine in the source photograph would clip to white on a
                // light tone and read as paint; roll it off, sclera aside.
                let luma = V(0.299, 0.587, 0.114)
                let level = simd_dot(tinted, luma) / max(1, simd_dot(base, luma))
                if level > 1 { tinted *= mixf((1 + (level - 1) * 0.35) / level, 1, eye * sclera) }
                let rgb = simd_clamp(mix3(base, tinted, visible), .zero, V(repeating: 255))
                let q = (j * width + i) * 4
                bytes[q] = UInt8(rgb.x); bytes[q + 1] = UInt8(rgb.y); bytes[q + 2] = UInt8(rgb.z)
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        cache.images.setObject(Tile(image), forKey: key, cost: bytes.count)
        return image
    }

    /// A curved cloth or anatomical section, with normals measured from the
    /// surface itself. The duplicated last column keeps its material seam tidy.
    static func surface(_ mesh: inout Skin, _ bone: Bone, _ paint: Paint, rows: Int = 24, sides: Int = 32,
                        material: Kind? = nil, texture: ((Float, Float) -> UV)? = nil, at point: (Float, Float) -> V) {
        let columns = sides + 1
        var grid = [V](), points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        for j in 0...rows {
            for i in 0...sides { grid.append(point(Float(j) / Float(rows), Float(i == sides ? 0 : i) / Float(sides))) }
        }
        let center = grid.reduce(V.zero, +) / Float(grid.count)
        var normals = [V](), facing: Float = 0
        for j in 0...rows {
            for i in 0...sides {
                let left = i == 0 ? sides - 1 : i - 1, right = i == sides ? 1 : i + 1
                let du = grid[j * columns + right] - grid[j * columns + left]
                let dv = grid[min(rows, j + 1) * columns + i] - grid[max(0, j - 1) * columns + i]
                let cross = simd_cross(dv, du)
                let normal = simd_length_squared(cross) > 1e-12 ? simd_normalize(cross) : (j == 0 ? up3 : -up3)
                normals.append(normal)
                facing += simd_dot(normal, grid[j * columns + i] - center)
            }
        }
        for j in 0...rows {
            for i in 0...sides {
                let q = j * columns + i
                let tex = texture?(Float(j) / Float(rows), Float(i) / Float(sides))
                    ?? material.map { uv($0, UV(Float(i) / Float(sides), Float(j) / Float(rows))) }
                points.append((grid[q], normals[q] * (facing < 0 ? -1 : 1), tex))
                if j < rows, i < sides {
                    let a = UInt32(q), b = a + UInt32(columns)
                    triangles += [a, a + 1, b, a + 1, b + 1, b]
                }
            }
        }
        mesh.add(bone, paint, points: points, triangles: triangles)
    }
}
