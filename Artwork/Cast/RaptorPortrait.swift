import CoreGraphics
import Foundation
import simd

/// The supplied front/profile studies are diffuse feather measurements.
/// Each head is a closed sculpted volume; eyes, lids and bills are separate
/// moving anatomy. Remove those photographed features before projection.
enum RaptorPortrait {
    enum Bird: Int { case owl, puffin }

    static let owlCenter = V(0.025, 0.066, 0)
    static let owlRadii = V(0.128, 0.133, 0.133)
    static let owlEyeR: Float = 0.037
    static func owlEye(_ side: Float) -> V { V(0.118, 0.085, side * 0.0505) }
    static let puffinCenter = V(-0.008, 0.041, 0)
    static let puffinRadii = V(0.101, 0.093, 0.081)
    static let puffinJaw = V(0.071, 0.011, 0)

    static func puffinEye(_ side: Float) -> V {
        let d = simd_normalize(V(0.58, 0.35, side * 0.72))
        return puffinCenter + d * puffinRadii
    }
    static func puffinOut(_ side: Float) -> V {
        simd_normalize((puffinEye(side) - puffinCenter) / (puffinRadii * puffinRadii))
    }
    static func puffinFrame(_ side: Float) -> Rotation {
        let out = puffinOut(side)
        let up = simd_normalize(up3 - out * simd_dot(up3, out))
        return Rotation(columns: (simd_cross(up, out), up, out))
    }

    static func owlSurface(_ d: V) -> V {
        var p = owlCenter + d * owlRadii
        let ahead = ease((d.x - 0.02) / 0.76)
        let brow = exp(-pow((p.y - 0.132) / 0.027, 2))
        let cheek = exp(-pow((abs(p.z) - 0.076) / 0.050, 2) - pow((p.y - 0.027) / 0.076, 2))
        var socket: Float = 0
        for side: Float in [-1, 1] {
            socket += exp(-pow((p.y - 0.085) / 0.030, 2) - pow((p.z - side * 0.0505) / 0.031, 2))
        }
        p.x += ahead * (0.017 * brow + 0.013 * cheek - 0.017 * socket)
        // The loose throat feathers run into the cervical mantle. A
        // spherical chin leaves a hard circular mask above the breast.
        let throat = ease((-d.y - 0.28) / 0.66)
        p.y -= 0.018 * throat
        p.x -= 0.008 * throat * ahead
        return p
    }
    static func puffinSurface(_ d: V) -> V {
        var p = puffinCenter + d * puffinRadii
        // The feathered cheeks are part of the skull, never white globes
        // attached to its sides. The small orbital hollow holds the cornea.
        for side: Float in [-1, 1] {
            let eye = puffinEye(side), out = puffinOut(side)
            let h = exp(-pow((p.x - eye.x) / 0.023, 2) - pow((p.y - eye.y) / 0.019, 2)
                        - pow((p.z - eye.z) / 0.020, 2))
            p -= out * (0.0022 * h)
        }
        return p
    }
    static func owlHole(_ p: V) -> Bool {
        guard p.x > 0.090 else { return false }
        for side: Float in [-1, 1] {
            let e = owlEye(side)
            let q = UV((p.y - e.y) / 0.0235, (p.z - e.z) / 0.0265)
            if simd_length_squared(q) < 1 { return true }
        }
        return false
    }
    static func wrap(_ d: V) -> UV {
        UV((atan2(d.z, d.x) + .pi) / (2 * .pi), (Float.pi / 2 - asin(max(-1, min(1, d.y)))) / .pi)
    }
    static func owlUV(_ p: V) -> UV { wrap(simd_normalize((p - owlCenter) / owlRadii)) }

    private struct Study {
        let width, height: Int
        let rgba: [UInt8]
    }
    private static let study: Study? = {
        guard let image = Art.fieldPortraits(), image.width % 4 == 0, image.height % 3 == 0 else { return nil }
        let w = image.width, h = image.height
        var rgba = [UInt8](repeating: 0, count: w * h * 4)
        let okay = rgba.withUnsafeMutableBytes { buffer -> Bool in
            guard let c = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                    bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return okay ? Study(width: w, height: h, rgba: rgba) : nil
    }()

    private static func sample(_ cell: Int, _ uv: UV) -> V {
        guard let study else { return cell < 2 ? V(0.48, 0.39, 0.27) : V(0.20, 0.21, 0.21) }
        let cw = study.width / 4, ch = study.height / 3
        let x = min(Float(cw - 2), max(1, uv.x * Float(cw)))
        let y = min(Float(ch - 2), max(1, uv.y * Float(ch)))
        let ix = Int(x), iy = Int(y), tx = x - Float(ix), ty = y - Float(iy)
        func pixel(_ a: Int, _ b: Int) -> V {
            let i = ((ch * 2 + b) * study.width + cw * cell + a) * 4
            return V(Float(study.rgba[i]), Float(study.rgba[i + 1]), Float(study.rgba[i + 2])) / 255
        }
        return mix3(mix3(pixel(ix, iy), pixel(ix + 1, iy), tx),
                    mix3(pixel(ix, iy + 1), pixel(ix + 1, iy + 1), tx), ty)
    }

    private static func feather(_ bird: Bird, profile: Bool, uv source: UV) -> V {
        let cell = bird == .owl ? (profile ? 1 : 0) : (profile ? 3 : 2)
        var uv = source
        if bird == .owl {
            if uv.y < 0.17 { uv.y = 0.17 + (0.17 - uv.y) * 0.48 }
            uv.y = min(0.91, uv.y)
            // On the owl's side exposure the edge of the crown curves
            // away from the upper left corner of the photograph.
            let crown = 0.12 + 0.205 * (1 - ease((uv.y - 0.166) / 0.31))
            uv.x = min(profile ? 0.79 : 0.90, max(profile ? crown : 0.10, uv.x))
        } else {
            if uv.y < 0.12 { uv.y = 0.12 + (0.12 - uv.y) * 0.48 }
            uv.y = min(0.87, uv.y)
            let left = profile ? mixf(0.34, 0.035, ease((uv.y - 0.12) / 0.35)) : 0.20
            uv.x = min(profile ? 0.68 : 0.80, max(left, uv.x))
        }
        var color = sample(cell, uv)
        // Iris/pupil pixels never appear on the feather skin. The complete
        // cornea lives in the socket and can move or close independently.
        let eyes: [UV] = bird == .owl
            ? (profile ? [UV(0.562, 0.404)] : [UV(0.352, 0.409), UV(0.664, 0.407)])
            : (profile ? [UV(0.532, 0.309)] : [UV(0.320, 0.309), UV(0.686, 0.310)])
        for eye in eyes {
            let size = bird == .owl ? UV(0.064, 0.066) : UV(0.048, 0.054)
            let r = simd_length((uv - eye) / size)
            let erased = 1 - ease((r - 0.86) / 0.26)
            let rim = bird == .owl ? V(0.105, 0.091, 0.070) : V(0.22, 0.105, 0.072)
            color = mix3(color, rim, erased)
        }
        if bird == .owl {
            // The hooked bill has its own upper and lower meshes.
            let q = UV((uv.x - (profile ? 0.775 : 0.503)) / (profile ? 0.085 : 0.062),
                       (uv.y - 0.620) / 0.138)
            let mask = 1 - ease((simd_length(q) - 0.72) / 0.35)
            let cheek = sample(cell, UV(profile ? 0.640 : 0.600, uv.y))
            color = mix3(color, cheek, mask)
        } else {
            let beak = profile ? ease((uv.x - 0.61) / 0.055)
                : (1 - ease((abs(uv.x - 0.501) - 0.036) / 0.055)) * ease((uv.y - 0.26) / 0.06)
            color = mix3(color, sample(cell, UV(profile ? 0.45 : 0.38, uv.y)), beak)
        }
        return color
    }

    private static func image(width: Int, height: Int, pixel: (Float, Float) -> V) -> CGImage? {
        var data = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let c = simd_clamp(pixel(Float(x) / Float(width - 1), Float(y) / Float(height - 1)), .zero, V(repeating: 1))
                let i = (y * width + x) * 4
                data[i] = UInt8(c.x * 255); data[i + 1] = UInt8(c.y * 255); data[i + 2] = UInt8(c.z * 255)
            }
        }
        guard let provider = CGDataProvider(data: Data(data) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    private static func headPage(_ bird: Bird) -> CGImage? {
        image(width: 768, height: 384) { u, v in
            let lon = u * 2 * .pi - .pi, lat = (.pi / 2) - v * .pi
            let d = V(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
            let p = bird == .owl ? owlSurface(d) : puffinSurface(d)
            let front: UV, side: UV
            if bird == .owl {
                front = UV(0.508 - p.z / 0.326, 0.408 + (0.085 - p.y) / 0.312)
                side = UV(0.562 + (p.x - 0.138) * (p.x < 0.138 ? 2.30 : 3.35),
                          0.404 + (0.085 - p.y) / 0.312)
            } else {
                front = UV(0.503 - p.z / 0.340, 0.309 + (0.074 - p.y) / 0.300)
                side = UV(0.532 + (p.x - 0.051) * 3.30, 0.309 + (0.074 - p.y) / 0.285)
            }
            let blend = ease((abs(lon) - 0.62) / 0.75)
            var flank = feather(bird, profile: true, uv: side)
            if bird == .owl && d.x < -0.10 {
                // Continue the mottled nape across the rear hemisphere.
                // A side projection alone collapses into horizontal bands
                // at the back and can sample the studio backdrop.
                let nape = UV(0.318 + 0.98 * p.z, 0.51 - 1.53 * (p.y - owlCenter.y))
                let back = sample(1, nape) * 0.94
                flank = mix3(flank, back, ease((-d.x - 0.10) / 0.56))
            }
            var color = mix3(feather(bird, profile: false, uv: front), flank, blend)
            if bird == .owl {
                let lower = ease((0.025-p.y)/0.070)
                let cheeks = ease((abs(p.z)-0.022)/0.062)
                let frontRuff = ease((d.x-0.02)/0.65)
                let buff = mix3(sample(1,UV(0.43,0.68)),tint(0xBAAA8E),0.60)
                color = mix3(color,buff,lower*cheeks*frontRuff*0.82)
            } else {
                // The cap continues over the forehead. A bright scan from
                // the side study must not become a white brow headband.
                let brow = 0.40 + 0.30 * ease((d.x + 0.10) / 0.80)
                let cap = ease((d.y - brow) / 0.18)
                let crown = tint(0x282C2E) * (1 + 0.035 * sin(d.z * 119 + d.x * 71))
                let nape = ease((-d.x - 0.10) / 0.48)
                color = mix3(color, crown, max(cap, nape))
            }
            return color
        }
    }
    private static func irisPage(_ bird: Bird) -> CGImage? {
        image(width: 192, height: 192) { u, v in
            let q = UV((u - 0.5) * 2, (v - 0.5) * 2)
            if bird == .puffin { return sample(3, UV(0.532, 0.309) + q * UV(0.035, 0.038)) }
            let r = simd_length(q), direction = r > 0.0001 ? q / r : UV(1, 0)
            let sampleR = max(r, 0.47)
            var color = sample(0, UV(0.352, 0.409) + direction * sampleR * UV(0.086, 0.086))
            if min(color.x, min(color.y, color.z)) > 0.56 {
                color = sample(0, UV(0.352, 0.409) - direction * sampleR * UV(0.086, 0.086))
            }
            return color
        }
    }
    private static func lidPage(_ bird: Bird) -> CGImage? {
        image(width: 192, height: 128) { u, v in
            if bird == .owl {
                let plumage = sample(0, UV(0.29 + u * 0.14, 0.265 + v * 0.066))
                let line = v - (0.661 - 0.39 * (u - 0.5) * (u - 0.5))
                let lid = 1 - 0.67 * exp(-line * line * 1400)
                return plumage * lid
            }
            return sample(3, UV(0.45 + u * 0.095, 0.232 + v * 0.040))
        }
    }
    private static func profilePage(_ bird: Bird) -> CGImage? {
        image(width: 384, height: 384) { u, v in sample(bird == .owl ? 1 : 3, UV(u, v)) }
    }
    private static func frontPage(_ bird: Bird) -> CGImage? {
        image(width: 384, height: 384) { u, v in sample(bird == .owl ? 0 : 2, UV(u, v)) }
    }
    private static func tuftPage() -> CGImage? {
        image(width: 96, height: 256) { u, v in sample(1, UV(0.22 + v * 0.26 + (u - 0.5) * 0.065, 0.025 + v * 0.25)) }
    }
    private static let owlPages = [headPage(.owl), irisPage(.owl), lidPage(.owl), profilePage(.owl), tuftPage()].compactMap { $0 }
    private static let puffinPages = [headPage(.puffin), irisPage(.puffin), lidPage(.puffin), profilePage(.puffin), frontPage(.puffin)].compactMap { $0 }
    static func pages(_ bird: Bird) -> [CGImage] { bird == .owl ? owlPages : puffinPages }

    static func sculpt(_ mesh: inout Skin, _ bird: Bird, page: Int) {
        let rows = 60, sides = 120
        func surface(_ lon: Float, _ lat: Float) -> V {
            let d = V(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
            return bird == .owl ? owlSurface(d) : puffinSurface(d)
        }
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        for j in 0...rows {
            let lat = -.pi / 2 + Float(j) / Float(rows) * .pi
            for k in 0...sides {
                let lon = -.pi + Float(k) / Float(sides) * 2 * .pi, p = surface(lon, lat)
                let along = surface(lon + 0.004, lat) - surface(lon - 0.004, lat)
                let up = surface(lon, min(.pi / 2, lat + 0.004)) - surface(lon, max(-.pi / 2, lat - 0.004))
                var n = simd_cross(up, along)
                if simd_length_squared(n) < 1e-12 { n = V(0, lat > 0 ? 1 : -1, 0) }
                if simd_dot(n, p - (bird == .owl ? owlCenter : puffinCenter)) < 0 { n = -n }
                points.append((p, n, UV(Float(k) / Float(sides), 1 - Float(j) / Float(rows))))
            }
        }
        for j in 0..<rows {
            for k in 0..<sides {
                let a = UInt32(j * (sides + 1) + k), b = a + 1, n = UInt32(sides + 1)
                for tri in [[a, b, a + n], [b, b + n, a + n]] {
                    let center = tri.reduce(V.zero) { $0 + points[Int($1)].p } / 3
                    if bird == .owl && owlHole(center) { continue }
                    triangles += tri
                }
            }
        }
        mesh.add(.head, Paint(page, 0.5, 0.5).finished(.photograph), points: points, triangles: triangles)
    }

    static func owlRim(_ mesh: inout Skin, side: Float, page: Int) {
        let eye = owlEye(side), rows = 5, sides = 64
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        for j in 0...rows {
            let u = Float(j) / Float(rows)
            for k in 0...sides {
                let a = Float(k) * 2 * .pi / Float(sides), c = cos(a), s = sin(a)
                let dy = c * mixf(0.0233, 0.0355, u), dz = s * mixf(0.0262, 0.038, u)
                let y = eye.y + dy, z = eye.z + dz
                let qy = (y - owlCenter.y) / owlRadii.y, qz = z / owlRadii.z
                let surface = owlSurface(V(sqrt(max(0.001, 1 - qy * qy - qz * qz)), qy, qz))
                let sphere = eye.x + sqrt(max(0.00001, owlEyeR * owlEyeR - dy * dy - dz * dz)) + 0.0007
                let p = V(mixf(sphere, surface.x + 0.0004, ease(u)), y, z)
                points.append((p, V(1, c * 0.14, s * 0.14), owlUV(p)))
            }
        }
        for j in 0..<rows {
            for k in 0..<sides {
                let a = UInt32(j * (sides + 1) + k), n = UInt32(sides + 1)
                triangles += [a, a + 1, a + n, a + 1, a + n + 1, a + n]
            }
        }
        mesh.add(.head, Paint(page, 0.5, 0.5).finished(.photograph), points: points, triangles: triangles)
    }

    static func eyeCap(_ mesh: inout Skin, bone: Bone, page: Int, radius: Float) {
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        let rows = 8, sides = 40
        for j in 0...rows {
            let r = Float(j) / Float(rows)
            for k in 0...sides {
                let a = Float(k) * 2 * .pi / Float(sides), x = r * cos(a), y = r * sin(a)
                points.append((V(x * radius, y * radius, 0.002 - 0.0034 * r * r),
                               V(x * 0.32, y * 0.32, 1), UV(0.5 + x * 0.5, 0.5 - y * 0.5)))
            }
        }
        for j in 0..<rows {
            for k in 0..<sides {
                let a = UInt32(j * (sides + 1) + k), n = UInt32(sides + 1)
                triangles += [a, a + 1, a + n, a + 1, a + n + 1, a + n]
            }
        }
        mesh.add(bone, Paint(page, 0.5, 0.5, gloss: 0.82), points: points, triangles: triangles)
    }
    static func puffinLid(_ mesh: inout Skin, bone: Bone, page: Int) {
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        let rows = 10, sides = 40, radius: Float = 0.0138
        for j in 0...rows {
            let a = Float(j) / Float(rows) * 1.08
            for k in 0...sides {
                let b = Float(k) * 2 * .pi / Float(sides)
                let d = V(sin(a) * cos(b), sin(a) * sin(b), cos(a))
                points.append((d * radius, d, UV(0.5 + d.x * 0.45, 0.5 - d.y * 0.45)))
            }
        }
        for j in 0..<rows {
            for k in 0..<sides {
                let a = UInt32(j * (sides + 1) + k), n = UInt32(sides + 1)
                triangles += [a, a + 1, a + n, a + 1, a + n + 1, a + n]
            }
        }
        mesh.add(bone, Paint(page, 0.5, 0.5).finished(.photograph), points: points, triangles: triangles)
    }
}
