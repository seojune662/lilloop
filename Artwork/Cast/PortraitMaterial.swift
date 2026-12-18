import CoreGraphics
import Foundation
import simd

/// Diffuse skin for four independently sculpted heads. The atlas contains
/// paired views of fictional adults. Project it only once per complexion.
/// Hair, the back of the skull, ears and moving eyelids stay on the rig.
enum PortraitMaterial {
    enum Subject: Int {
        case silk, jet, firefighter, soccer

        var landmarks: Landmarks {
            switch self {
            case .silk:
                Landmarks(
                    centre: 194, ear: 545, eye: 198, nose: 250, lip: 310, chin: 377,
                    eyeFraction: 0.439, noseFraction: 0.627, lipFraction: 0.789, half: 116)
            case .jet:
                Landmarks(
                    centre: 960, ear: 1307, eye: 193, nose: 250, lip: 307, chin: 382,
                    eyeFraction: 0.439, noseFraction: 0.627, lipFraction: 0.789, half: 122)
            case .firefighter:
                Landmarks(
                    centre: 199, ear: 536, eye: 704, nose: 759, lip: 820, chin: 900,
                    eyeFraction: 0.5105, noseFraction: 0.658, lipFraction: 0.808, half: 127)
            case .soccer:
                Landmarks(
                    centre: 962, ear: 1305, eye: 704, nose: 757, lip: 820, chin: 895,
                    eyeFraction: 0.470, noseFraction: 0.651, lipFraction: 0.795, half: 124)
            }
        }
    }

    struct Landmarks {
        let centre, ear, eye, nose, lip, chin: Float
        let eyeFraction, noseFraction, lipFraction, half: Float

        func row(_ v: Float) -> Float {
            if v <= eyeFraction { return eye - (eyeFraction - v) * (eye > 500 ? 384 : 395) }
            if v <= noseFraction { return mixf(eye, nose, (v - eyeFraction) / (noseFraction - eyeFraction)) }
            if v <= lipFraction { return mixf(nose, lip, (v - noseFraction) / (lipFraction - noseFraction)) }
            return mixf(lip, chin, (v - lipFraction) / (1 - lipFraction))
        }
    }

    /// Suspend the cervical section between the two posed bones so that
    /// looking down or turning never separates the jaw from the collar.
    static func connectNeck(_ sk: inout Skeleton, collar: V) {
        let top = sk.point(.head, V(0.012, 0.015, 0))
        let delta = sk.point(.trunk, collar) - top
        guard simd_length_squared(delta) > 0.00001 else { return }
        sk.put(
            .neck, at: top, rot: Skeleton.swing(from: V(0, -1, 0), to: delta),
            scale: V(1, simd_length(delta) / 0.1, 1))
    }

    private static let atlas: [UInt8]? = {
        guard let image = Art.castPortraits(), image.width == 1536, image.height == 1024 else { return nil }
        var rgba = [UInt8](repeating: 0, count: 1536 * 1024 * 4)
        let ok = rgba.withUnsafeMutableBytes { dst -> Bool in
            guard
                let c = CGContext(
                    data: dst.baseAddress, width: 1536, height: 1024, bitsPerComponent: 8,
                    bytesPerRow: 1536 * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            c.draw(image, in: CGRect(x: 0, y: 0, width: 1536, height: 1024))
            return true
        }
        return ok ? rgba : nil
    }()

    // NSCache serializes its own operations. Published CGImages are immutable.
    private final class Pages: @unchecked Sendable {
        let images = NSCache<NSNumber, CGImage>()
        init() { images.totalCostLimit = 10 * 1024 * 1024 }
    }

    private static let pages = Pages()
    static var available: Bool { atlas != nil }

    static func page(_ person: Subject, tone: Int) -> CGImage? {
        let key = NSNumber(value: (person.rawValue << 24) | tone)
        if let cached = pages.images.object(forKey: key) { return cached }
        guard let atlas else { return nil }
        let result = atlas.withUnsafeBufferPointer { pixels in
            project(person, base: tint(tone) * 255, pixels: pixels)
        }
        if let result {
            pages.images.setObject(result, forKey: key, cost: result.height * result.bytesPerRow)
        }
        return result
    }

    private static func ramp(_ a: Float, _ b: Float, _ x: Float) -> Float {
        let t = min(1, max(0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    private static func project(_ person: Subject, base: V, pixels: UnsafeBufferPointer<UInt8>) -> CGImage? {
        let m = person.landmarks
        let width = 768, height = 384
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard
            let c = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
            let dst = c.data?.assumingMemoryBound(to: UInt8.self)
        else { return nil }
        func sample(_ x: Float, _ y: Float) -> V {
            let i = (Int(y) * 1536 + Int(x)) * 4
            return V(Float(pixels[i]), Float(pixels[i + 1]), Float(pixels[i + 2]))
        }
        // Set the diffuse white point at the cheeks, away from the eyes,
        // mouth and nostrils. The profile is exposed separately.
        func mean(_ x: Float) -> V {
            var sum = V.zero
            for row in -6...6 { for column in -6...6 { sum += sample(x + Float(column), m.nose + Float(row)) } }
            return sum / 169
        }
        let front = (mean(m.centre + 66) + mean(m.centre - 66)) * 0.5
        let profile = mean(m.ear + 100)
        let white = V(repeating: 255)
        let gain = base / simd_max(front, V(repeating: 1))
        let sideGain = front / simd_max(profile, V(repeating: 1))
        let angles = (0..<width).map { column -> (Float, Float, Float) in
            let a = (Float(column) / Float(width - 1) - 0.5) * 2 * Float.pi
            let lateral = sin(a)
            return (abs(a), lateral, cos(a))
        }
        for j in 0..<height {
            let v = Float(j) / Float(height - 1)
            let y = m.row(v)
            let jaw = ramp(m.nose, m.lip + 58, y)
            let half = m.half * (1 - jaw * 0.22 - 0.44 * ramp(m.chin - 51, m.chin, y))
            let top = ramp(m.eye - 109, m.eye - 72, y)
            let bottom = 1 - ramp(m.chin - 23, m.chin - 2, y)
            let eyeBand = 1 - ramp(5, 11, abs(y - m.eye))
            for i in 0..<width {
                let (a, z, forward) = angles[i]
                let blend = ramp(0.76, 1.23, a)
                let visibility =
                    top * bottom * (1 - ramp(1.12, 1.62, a))
                    * (1 - ramp(m.lip, m.chin, y) * ramp(0.40, 0.94, a))
                var rgb = base
                if visibility > 0 {
                    let x = m.centre - z * half
                    var detail = sample(x, y)
                    if blend > 0 {
                        // The two profile cheeks stop before the photographed
                        // ear and eye. The model has its own ears and lids.
                        let cheekY = min(m.lip + 3, max(m.eye + 4, y))
                        let side = sample(m.ear + 73 + 70 * forward + 8 * jaw, cheekY)
                        detail = mix3(detail, side * sideGain, blend)
                    }
                    let eye = eyeBand * (1 - ramp(16, 28, abs(abs(x - m.centre) - 50))) * (1 - blend)
                    let tintGain = mix3(gain, V(repeating: 1), eye * 0.72)
                    let tinted = detail * tintGain
                    rgb = mix3(base, tinted, visibility)
                }
                let pixel = simd_clamp(rgb, .zero, white)
                let index = (j * width + i) * 4
                dst[index] = UInt8(pixel.x)
                dst[index + 1] = UInt8(pixel.y)
                dst[index + 2] = UInt8(pixel.z)
                dst[index + 3] = 255
            }
        }
        return c.makeImage()
    }
}

extension PortraitMaterial {
    /// Follow the direction of growth in the photographic crown and
    /// temple. Fade individual hairs into the selected skin at the roots.
    static func hair(_ cut: HeadStudy.Cut, tone: Int) -> CGImage? {
        let key = NSNumber(value: ((cut.rawValue + 32) << 24) | tone)
        if let cached = pages.images.object(forKey: key) { return cached }
        guard let atlas else { return nil }
        let size = 384
        let complexion = tint(tone) * 255
        let shaved = cut == .stubble
        let tied = cut == .tied || cut == .swept
        // Hair-only patches in the paired views, indexed from the top.
        let tile: (x: Int, y: Int, w: Int, h: Int) = switch cut {
        case .swept, .tied: (465, 81, 121, 107)
        case .underCap: (1216, 103, 119, 76)
        case .curls: (448, 555, 144, 71)
        case .stubble, .crop: (1194, 609, 68, 72)
        }
        func mirror(_ i: Int, _ n: Int) -> Int {
            let x = abs(i) % (n * 2)
            return x < n ? x : 2 * n - 1 - x
        }
        let page = paintPage(width: size, height: size) { c in
            guard let out = c.data?.assumingMemoryBound(to: UInt8.self) else { return }
            for row in 0..<size {
                let v = Float(row) / Float(size - 1)
                let tapY = Int((1 - v) * 176)
                let swing = sin(v * 4.8)
                for column in 0..<size {
                    let u = Float(column) / Float(size - 1), a = abs(u - 0.5) * 6.283185
                    let shift = sin(a * 8 + 2 * swing)
                    let offX = Int(311 * a - 45 * swing + 7 * shift)
                    let tx = tile.x + mirror(offX, tile.w)
                    let ty = tile.y + mirror(tapY + Int(4.3 * shift + 17 * cos(a * 2)), tile.h)
                    let j = (ty * 1536 + tx) * 4
                    let source = V(Float(atlas[j]), Float(atlas[j + 1]), Float(atlas[j + 2]))
                    let grain = Float((column &* 7321 ^ row &* 52_417 ^ (column &* row &* 731)) & 1023) / 1023
                    let side = ramp(0.54, 1.35, a)
                    let root = v + 0.060 * (grain - 0.5) + 0.010 * shift
                    let edge = 1 - ramp(-0.015, tied ? 0.067 : 0.092, root)
                    let fade = side * (1 - ramp(0, 0.27, root))
                    let tint = tied ? V(0.86, 0.84, 0.82) : V(1.02, 0.94, 0.86)
                    let fiber = simd_min(V(repeating: 112), source * tint)
                    let scalp = min(0.92, 0.72 * edge + fade * (tied || cut == .curls ? 0.07 : 0.23))
                    let color: V
                    if shaved {
                        let stubble: Float = grain < 0.31 ? 0.47 : 0.13
                        color = mix3(complexion, fiber, stubble * (1 - 0.83 * scalp))
                    } else {
                        let value = mix3(fiber, tint * 29, cut == .crop ? 0.53 : 0.21)
                        color = mix3(value, complexion, scalp)
                    }
                    let k = c.bytesPerRow * row + column * 4
                    out[k] = UInt8(color.x)
                    out[k + 1] = UInt8(color.y)
                    out[k + 2] = UInt8(color.z)
                    out[k + 3] = 255
                }
            }
        }
        if let page { pages.images.setObject(page, forKey: key, cost: page.height * page.bytesPerRow) }
        return page
    }
}
