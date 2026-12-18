import CoreGraphics
import Foundation
import LoopCore
import simd

/// Two calibrated, closed-mouth studies. Coordinates are local to one
/// 384-by-512 exposure; a page keeps that pair and a small material strip.
enum WildPortrait {
    struct Study {
        let cell: UV
        let frontNose, frontEye, frontFarEye, sideNose, sideEye: UV
        let eye: V
        let nose: V
        let backX, backU: Float
        let iris: Float
    }
    static func study(_ actor: DesktopActor) -> Study {
        switch actor {
        case .corgi:
            Study(
                cell: UV(0, 0), frontNose: UV(0.520, 0.590), frontEye: UV(0.367, 0.423), frontFarEye: UV(0.658, 0.420),
                sideNose: UV(0.928, 0.563), sideEye: UV(0.582, 0.417),
                eye: V(0.129, 0.096, 0.053), nose: V(0.259, 0.043, 0), backX: -0.09, backU: 0.13, iris: 14)
        case .panda:
            Study(
                cell: UV(2, 0), frontNose: UV(0.542, 0.582), frontEye: UV(0.393, 0.421), frontFarEye: UV(0.670, 0.418),
                sideNose: UV(0.940, 0.571), sideEye: UV(0.679, 0.420),
                eye: V(0.167, 0.043, 0.064), nose: V(0.248, -0.027, 0), backX: -0.115, backU: 0.14, iris: 12)
        case .raccoon:
            Study(
                cell: UV(0, 1), frontNose: UV(0.539, 0.597), frontEye: UV(0.384, 0.431), frontFarEye: UV(0.670, 0.430),
                sideNose: UV(0.934, 0.573), sideEye: UV(0.609, 0.413),
                eye: V(0.144, 0.048, 0.050), nose: V(0.237, -0.018, 0), backX: -0.090, backU: 0.12, iris: 13)
        default:
            Study(
                cell: UV(2, 1), frontNose: UV(0.518, 0.604), frontEye: UV(0.336, 0.453), frontFarEye: UV(0.673, 0.455),
                sideNose: UV(0.862, 0.586), sideEye: UV(0.565, 0.437),
                eye: V(0.094, 0.073, 0.054), nose: V(0.176, 0.036, 0), backX: -0.080, backU: 0.32, iris: 17)
        }
    }
    private static let rabbitOutline: [(Float, Float)] = [
        (0, 0.40), (0.25, 0.34), (0.35, 0.29), (0.45, 0.25),
        (0.55, 0.23), (0.65, 0.28), (0.80, 0.25), (1, 0.20),
    ]
    private final class Store: @unchecked Sendable {
        let lock = NSLock()
        var pages: [DesktopActor: CGImage] = [:]
    }
    private static let store = Store()

    static func page(_ actor: DesktopActor) -> CGImage? {
        if let image = store.lock.withLock({ store.pages[actor] }) { return image }
        guard let atlas = Art.wildPortraits(), let source = Textiles([atlas])?.swatches.first,
            let c = CGContext(
                data: nil, width: 768, height: 640, bitsPerComponent: 8, bytesPerRow: 768 * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
            let pixels = c.data?.assumingMemoryBound(to: UInt8.self)
        else { return nil }
        let s = study(actor)
        func read(_ x: Int, _ y: Int) -> V {
            let xx = min(1535, max(0, Int(s.cell.x) * 384 + x))
            let yy = min(1023, max(0, Int(s.cell.y) * 512 + y))
            let i = source.offset + yy * source.rowBytes + xx * 4
            return V(Float(source.data[i]), Float(source.data[i + 1]), Float(source.data[i + 2]))
        }
        func write(_ x: Int, _ y: Int, _ rgb: V) {
            let i = (y * 768 + x) * 4
            pixels[i] = UInt8(min(255, max(0, rgb.x)))
            pixels[i + 1] = UInt8(min(255, max(0, rgb.y)))
            pixels[i + 2] = UInt8(min(255, max(0, rgb.z)))
            pixels[i + 3] = 255
        }
        for y in 0..<512 { for x in 0..<768 { write(x, y, read(x, y)) } }

        for view in 0..<2 {
            // The rabbit has neutral grey guard hairs contiguous with
            // this backdrop. A colour flood enters its cheek and replaces
            // real fibres by horizontal nearest-pixel scanlines. Its
            // calibrated nape projection stays inside the original fur.
            if actor == .rabbit { continue }
            // Neutral white snout fur connects to the gray backdrop in this
            // exposure; its measured profile outline below is safer.
            if actor == .panda, view == 1 { continue }
            var outside = [Bool](repeating: false, count: 384 * 512), queue = [Int]()
            func background(_ x: Int, _ y: Int) -> Bool {
                let c = read(view * 384 + x, y), mean = (c.x + c.y + c.z) / 3
                return max(c.x, max(c.y, c.z)) - min(c.x, min(c.y, c.z)) < 14 && mean > 145 && mean < 232
            }
            func add(_ x: Int, _ y: Int) {
                guard x >= 0, x < 384, y >= 0, y < 512 else { return }
                let i = y * 384 + x
                if !outside[i], background(x, y) { outside[i] = true; queue.append(i) }
            }
            for x in 0..<384 { add(x, 0); add(x, 511) }
            for y in 0..<512 { add(0, y); add(383, y) }
            var next = 0
            while next < queue.count {
                let at = queue[next], x = at % 384, y = at / 384
                next += 1
                add(x - 1, y); add(x + 1, y); add(x, y - 1); add(x, y + 1)
            }
            for y in 0..<512 {
                var right = [Int](repeating: -1, count: 384), seen = -1
                for x in stride(from: 383, through: 0, by: -1) {
                    if !outside[y * 384 + x] { seen = x }
                    right[x] = seen
                }
                var left = -1
                for x in 0..<384 {
                    if !outside[y * 384 + x] { left = x; continue }
                    let r = right[x]
                    let nearest = left < 0 ? r : r < 0 ? left : (x - left < r - x ? left : r)
                    if nearest >= 0 { write(view * 384 + x, y, read(view * 384 + nearest, y)) }
                }
            }
        }

        // Whiskers can interrupt a background flood near the panda's convex
        // snout. Extend the interior of the calibrated profile instead of
        // carrying those isolated backdrop pixels onto the muzzle.
        if actor == .panda {
            let outline: [(Float, Float)] = [
                (0, 145), (55, 172), (95, 218), (135, 250), (180, 274),
                (215, 281), (245, 309), (270, 349), (293, 367),
                (318, 350), (345, 321), (370, 290), (415, 273), (511, 300),
            ]
            for y in 0..<512 {
                let row = Float(y)
                let j = min(outline.count - 2, max(0, outline.lastIndex { $0.0 <= row } ?? 0))
                let a = outline[j], b = outline[j + 1]
                let edge = Int(mixf(a.1, b.1, sat((row - a.0) / (b.0 - a.0))))
                let fur = read(384 + max(0, edge - 9), y)
                for x in max(0, edge - 1)..<384 { write(384 + x, y, fur) }
            }
        }

        // Inpaint only the iris core under each cornea. Keep the photographic
        // brow, black eye patch and lid edges, so there is only one eye.
        let centres = [
            s.frontEye * UV(384, 512),
            s.frontFarEye * UV(384, 512),
            s.sideEye * UV(384, 512) + UV(384, 0),
        ]
        for centre in centres {
            let r = s.iris
            var surround = V.zero
            for delta in [V(-1.6, -0.3, 0), V(1.6, -0.3, 0), V(-1.3, 1.1, 0), V(1.3, 1.1, 0), V(0, 1.7, 0)] {
                surround += read(Int(centre.x + delta.x * r), Int(centre.y + delta.y * r)) / 5
            }
            for y in max(0, Int(centre.y - r - 3))...min(511, Int(centre.y + r + 3)) {
                for x in max(0, Int(centre.x - r - 3))...min(767, Int(centre.x + r + 3)) {
                    let distance = simd_length((UV(Float(x), Float(y)) - centre) / r)
                    let amount = 1 - ease((distance - 0.64) / 0.45)
                    write(x, y, mix3(read(x, y), surround, amount))
                }
            }
        }
        // The original iris, rather than a brightly painted replacement.
        for y in 512..<640 {
            for x in 0..<768 {
                let u = (Float(x % 128) - 63.5) / 60, v = (Float(y - 512) - 63.5) / 60
                let grain = Float((x * 73 + y * 37) % 19) / 19
                let rgb: V
                if x < 128 {
                    let eye = s.frontEye * UV(384, 512)
                    rgb = read(Int(eye.x + u * s.iris), Int(eye.y + v * s.iris))
                } else if x < 256 {
                    let at = s.frontNose * UV(384, 512)
                    rgb = read(Int(at.x + u * 17), Int(at.y + v * 14))
                } else if x < 384 {
                    rgb = V(21, 18, 16) * (0.94 + grain * 0.08)
                } else if x < 512 {
                    rgb = V(174, 147, 133) * (0.94 + grain * 0.09)
                } else if x < 640 {
                    rgb = V(219, 211, 194) * (0.95 + grain * 0.07)
                } else {
                    rgb = V(132, 119, 99) * (0.92 + grain * 0.14)
                }
                write(x, y, rgb)
            }
        }
        let image = c.makeImage()
        if let image { store.lock.withLock { store.pages[actor] = image } }
        return image
    }

    static func front(_ actor: DesktopActor, _ point: V) -> UV {
        let s = study(actor)
        var x =
            point.z >= 0
            ? s.frontNose.x - point.z / s.eye.z * (s.frontNose.x - s.frontEye.x)
            : s.frontNose.x - point.z / s.eye.z * (s.frontFarEye.x - s.frontNose.x)
        let y = s.frontNose.y - (point.y - s.nose.y) / (s.eye.y - s.nose.y) * (s.frontNose.y - s.frontEye.y)
        if actor == .rabbit {
            // Sideways temples extend beyond the frontal exposure. Sample
            // just inside its real fur outline rather than the grey set.
            let outline = rabbitOutline
            let j = min(outline.count - 2, max(0, outline.lastIndex { $0.0 <= y } ?? 0))
            let a = outline[j], b = outline[j + 1]
            let left = mixf(a.1, b.1, sat((y - a.0) / (b.0 - a.0))) + 0.012
            x = min(1.03 - left, max(left, x))
        }
        return UV(0.5 * min(0.96, max(0.04, x)), min(0.97, max(0.02, y)) * 0.8)
    }
    static func profile(_ actor: DesktopActor, _ point: V) -> UV {
        let s = study(actor)
        let x: Float
        if point.x < s.eye.x {
            x = mixf(s.backU, s.sideEye.x, sat((point.x - s.backX) / (s.eye.x - s.backX)))
        } else {
            x = s.sideEye.x + (point.x - s.eye.x) / (s.nose.x - s.eye.x) * (s.sideNose.x - s.sideEye.x)
        }
        let y = s.sideNose.y - (point.y - s.nose.y) / (s.eye.y - s.nose.y) * (s.sideNose.y - s.sideEye.y)
        return UV(0.5 + 0.5 * min(0.96, max(0.04, x)), min(0.97, max(0.02, y)) * 0.8)
    }
    /// The renderer already supports calibrated frontal albedo on a side study.
    static func project(
        _ mesh: inout Skin, actor: DesktopActor, page: Int, from start: Int,
        origin: V = .zero, axes: Rotation = eye3, frontalOnly: Bool = false
    ) {
        let picture = mesh[page]
        for i in start..<mesh.vertices.count {
            let v = mesh.vertices[i].point
            let point = origin + axes * V(v.x, v.y, v.z)
            let a = picture.tex(frontalOnly ? front(actor, point) : profile(actor, point))
            let b = picture.tex(front(actor, point))
            mesh.vertices[i].uv = frontalOnly ? V4(a.x, a.y, -1, -1) : V4(a.x, a.y, b.x + 2, b.y)
        }
    }
    static func iris(_ page: Int) -> Paint { Paint(page, 64 / 768, 576 / 640, gloss: 0.7) }
    static var irisPatch: UV { UV(58 / 768, 58 / 640) }
    static func nose(_ page: Int) -> Paint { Paint(page, 192 / 768, 576 / 640, gloss: 0.55) }
    static func dark(_ page: Int) -> Paint { Paint(page, 320 / 768, 576 / 640) }
    static func pale(_ page: Int) -> Paint { Paint(page, 576 / 768, 576 / 640) }
}
