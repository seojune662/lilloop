import Foundation
import simd

/// Measured face planes. The front and back of the skull narrow at
/// different heights. The jaw runs up towards the ear rather than tracing
/// the bottom of an ellipsoid around the whole neck.
struct HeadStudy {
    typealias Subject = PortraitMaterial.Subject
    let subject: Subject
    let crown, chin, size, offset, widthScale: Float

    init(_ subject: Subject) {
        self.subject = subject
        switch subject {
        case .soccer:
            (crown, chin, size, offset, widthScale) = (0.140, -0.006, 1, 0, 1)
        case .silk:
            (crown, chin, size, offset, widthScale) = (0.136, -0.006, 0.90, 0, 0.973)
        case .jet:
            (crown, chin, size, offset, widthScale) = (0.136, -0.006, 0.90, 0, 1.061)
        case .firefighter:
            (crown, chin, size, offset, widthScale) = (0.122, -0.020, 1, 0.011, 1.035)
        }
    }

    private static let front: [(Float, Float)] = [
        (0,0.016), (0.009,0.030), (0.04,0.045), (0.09,0.056), (0.18,0.065),
        (0.27,0.0715), (0.365,0.0738), (0.485,0.073),
        (0.56,0.0731), (0.675,0.0733), (0.808,0.0725), (0.905,0.0715),
        (0.952,0.070), (0.98,0.063), (1,0.043),
    ]
    private static let back: [(Float, Float)] = [
        (0,0.016), (0.009,0.003), (0.04,-0.011), (0.12,-0.024), (0.24,-0.034),
        (0.40,-0.039), (0.51,-0.0385), (0.635,-0.032), (0.74,-0.023),
        (0.84,-0.012), (0.94,0.013), (0.976,0.025), (1,0.043),
    ]
    private static let span: [(Float, Float)] = [
        (0,0.0001), (0.009,0.013), (0.04,0.025), (0.12,0.037), (0.215,0.042),
        (0.32,0.0438), (0.43,0.0435), (0.53,0.044), (0.59,0.0442),
        (0.72,0.0425), (0.81,0.0405), (0.89,0.034), (0.94,0.0265),
        (0.978,0.015), (0.997,0.006), (1,0.0002),
    ]
    private static let bridge: [(Float, Float)] = [
        (-0.205,0), (-0.145,0.0005), (-0.084,0.0038), (-0.029,0.009),
        (0.017,0.014), (0.035,0.0145), (0.057,0.0125), (0.079,0.004),
        (0.090,0.001), (0.109,0),
    ]

    private func bump(_ x: Float, _ w: Float) -> Float {
        let t = x / w
        return exp(-t*t)
    }

    func width(_ y: Float) -> Float {
        let v = sat((crown - y) / (crown - chin))
        let jaw: Float = subject == .silk ? -0.0035 : subject == .jet ? 0.0022 : 0
        return max(0.0001, AerialRig.profile(Self.span, v) * widthScale + jaw * bump(v - 0.83, 0.095))
    }

    func point(_ y: Float, _ angle: Float) -> V {
        let a = abs(angle), c = cos(angle), s = sin(angle)
        let v = sat((crown - y) / (crown - chin))
        let f = AerialRig.profile(Self.front, v), b = AerialRig.profile(Self.back, v)
        let eye = subject.landmarks.eyeFraction, nose = subject.landmarks.noseFraction
        let lip = subject.landmarks.lipFraction
        // Bring the cheeks forward and flatten the temples, leaving
        // the occiput rounded. Differences go to zero at both poles.
        let cheek = 0.0030 * bump(v - 0.575, 0.22) * bump(a - 0.74, 0.44)
        let z = width(y) * s
        var x = mixf(b, f, (1 + c) * 0.5) + cheek
        let eyeSocket = bump(a - 0.428, 0.245)
        x += (0.0022 * bump(v - eye + 0.072, 0.052) - 0.0035 * bump(v - eye, 0.059)) * eyeSocket
        x += 0.001 * bump(v - eye, 0.021) * bump(a - 0.43, 0.154)
        x -= 0.0008 * bump(v - 0.73, 0.094) * bump(a - 0.81, 0.30)
        let broad: Float = subject == .soccer ? 0.22 : 0.188
        let alar = bump(v - nose - 0.044, 0.035)
        let nasal = AerialRig.profile(Self.bridge, v - nose + 0.032) * (subject == .silk ? 0.91 : 1)
        x += max(0, nasal) * bump(a, broad + 0.032 * alar)
        x += 0.0043 * alar * bump(a - 0.193, 0.085)
        x -= 0.0014 * bump(v - nose - 0.07, 0.017) * bump(a - 0.125, 0.062)
        x += 0.0021 * bump(v - lip + 0.020, 0.022) * bump(a - 0.07, 0.19)
        x += 0.0022 * bump(v - lip - 0.021, 0.023) * bump(a, 0.29)
        x -= 0.0014 * bump(v - lip - 0.059, 0.025) * bump(a, 0.27)
        let lift = ease((v - 0.44) / 0.51) * ease((1 - v) / 0.21)
        let under = (0.006 * bump(a - 1.3, 0.72) + 0.010 * ease((a - 1.2) / 1.25)) * lift
        let jowl: Float = subject == .silk ? 0.0018 : 0.0033
        x += jowl * bump(v - 0.91, 0.046) * bump(a, 0.55)
        return V(x * size + offset, (y + under) * size, z * size)
    }

    /// The root of the helix grows out of the temple. Vary the depth of
    /// the concha independently of its rim and of the soft lower lobe.
    func ear(_ mesh: inout Skin, side: Float, skin: Paint) {
        let earY = crown - (crown - chin) * (subject.landmarks.eyeFraction + 0.101)
        let center = V(0.005 * size + offset, size * earY, side * (width(earY) - 0.0029) * size)
        func vertex(_ t: Float, _ a: Float) -> V {
            let y = t * sin(a), u = t * cos(a)
            let x = 0.0103 * u * (1 + 0.19 * y) - 0.0029 * y
            let helix = 0.0029 * bump(t - 0.828, 0.113)
            let inside = 0.0018 * bump(t - 0.49, 0.129) * ease((y + 0.44) / 0.38)
            let lobe = 0.0015 * bump(y + 0.68, 0.29)
            let recess = 0.0022 * bump(t, 0.36)
            let rim = 0.0058 + helix + inside + lobe - recess - 0.0010 * u + 0.0026 * y
            let z = rim - 0.0082 * ease((t - 0.86) / 0.14) - 0.0027 * y * y
            return center + V(x, 0.0165 * y, side * z) * size
        }
        AerialRig.surface(&mesh, .head, skin, rows: 19, sides: 28, textured: false) { t, u in
            vertex(t, u * 2 * .pi)
        }
        let pocket = center + V(0.0018, -0.0017, side * 0.0033) * size
        var inner = skin
        inner.light *= 0.68
        mesh.ball(.head, inner, at: pocket, radii: V(0.0028, 0.0048, 0.0009) * size, rings: 8, sides: 12)
        mesh.ball(.head, skin, at: pocket + V(0.0027, -0.001, side * 0.0022),
                  radii: V(0.0022, 0.0031, 0.0016) * size, rings: 8, sides: 12)
    }
}

extension HeadStudy {
    enum Cut: Int { case crop, curls, tied, stubble, swept, underCap }

    // The hairline climbs away from the brow, dips at the sideburn and
    // rises again to expose the pinna before descending to the nape.
    private static let hairline: [(Float, Float)] = [
        (0, 0.174), (0.31, 0.168), (0.69, 0.185), (0.86, 0.222), (1.02, 0.326),
        (1.19, 0.394), (1.34, 0.489), (1.425, 0.501), (1.49, 0.488), (1.62, 0.454),
        (1.77, 0.445), (1.94, 0.49), (2.12, 0.622), (2.30, 0.713), (2.74, 0.759), (.pi, 0.76),
    ]

    private func scalp(_ cut: Cut, _ v: Float, _ a: Float, lift: Float = 0) -> V {
        let spec = cut == .swept || cut == .tied
        let side = abs(a)
        var line = AerialRig.profile(Self.hairline, side)
        if spec {
            line -= 0.026 * bump(side - 0.52, 0.41) + 0.048 * bump(side - 1.43, 0.15)
        }
        line += 0.004 * sin(a * 9) + 0.003 * cos(a * 17) + 0.0025 * sin(a * 31)
        let progress = v * (2 - v)
        let depth = line * (1 - progress)
        let y = mixf(crown, chin, depth)
        let cap = ease((0.25 - depth) / 0.20)
        let crest = sin(.pi * v)
        let current = a + crest * (spec ? 0.42 * sin(a) : 0.18 * cos(a))
        let wave = sin(a * 37 + v * 9) + 0.64 * sin(a * 73 - v * 18)
        let thickness: Float
        switch cut {
        case .stubble: thickness = 0.00074
        case .underCap: thickness = 0.0018 + wave * 0.00036 * crest
        case .crop:
            let whorl = 0.0025 * bump(a - 0.30, 0.86) * crest
            thickness = 0.0017 + cap * 0.0053 + (0.0007 * wave * crest + whorl)
        case .curls:
            let s = sin(22 * a + 2.25 * sin(v * 19)) * sin(24 * v + 1.31 * cos(17 * a))
            thickness = 0.0025 + cap * 0.0118 + crest * (0.004 * s + 0.0009 * wave)
        case .tied, .swept:
            thickness = 0.0021 + cap * 0.0033 + crest * (0.0013 + wave * 0.00050)
        }
        let rim = mixf(cut == .stubble ? 0.00012 : 0.00052, max(cut == .stubble ? 0.0007 : 0.0013, thickness), ease(v / 0.14)) + lift
        let rise = min(1, 0.09 + cap * 0.53 + v * 0.55)
        let spread = sqrt(max(0, 1 - rise * rise))
        let direction = V(cos(current) * spread, rise, sin(current) * spread)
        if v >= 1 { return V(offset + 0.016 * size, crown * size + thickness, 0) }
        return point(y, current) + direction * rim
    }

    /// Rooted wisps break up the outline. Narrow tapered ribbons have a
    /// smooth change of outward normal along each strand and remain part of
    /// the head mesh, including on a fast turn or an upside-down swing.
    func hair(_ mesh: inout Skin, cut: Cut, paint: Paint) {
        let curly = cut == .curls, cropped = cut == .crop
        let base = paint.finished(cut == .stubble ? .skin : .hair)
        AerialRig.surface(&mesh, .head, base, rows: curly ? 47 : 32, sides: curly ? 140 : 104) { v, u in
            scalp(cut, v, (u - 0.5) * 2 * .pi)
        }
        if cut == .stubble { return }
        let count = curly ? 430 : cut == .underCap ? 130 : 240
        let steps = curly ? 13 : 7
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        points.reserveCapacity(count * (steps + 1) * 2)
        triangles.reserveCapacity(count * steps * 6)
        func noise(_ i: Int) -> Float {
            var h = UInt32(truncatingIfNeeded: i &* 9781 &+ 314159)
            h ^= h >> 16; h = h &* 2_246_822_519; h ^= h >> 13
            return Float(h & 0xffff) / 65_535
        }
        for i in 0..<count {
            let u = (Float(i) + noise(i + 72)) / Float(count)
            let a = (u - 0.5) * 2 * Float.pi
            let edge = i % 3 == 0
            let start = edge ? 0 : (curly ? 0.13 : 0.028) + noise(i + 121) * (curly ? 0.61 : 0.48)
            let length: Float = (curly ? 0.158 : cropped ? 0.176 : 0.28) * (0.75 + 0.46 * noise(i + 111))
            let girth: Float = (curly ? 0.00093 : 0.00034) * (0.7 + 0.54 * noise(i + 270))
            let phase = 2 * Float.pi * noise(i + 17)
            let edgeY = edge ? -0.0029 * noise(i + 571) : 0
            let arch: Float = (curly ? 0.0037 : cropped ? 0.0017 : 0.001) * (0.67 + 0.5 * noise(i + 110))
            for k in 0...steps {
                let f = Float(k) / Float(steps), curve = sin(.pi * f)
                let t = min(0.993, start + length * f)
                let curl = phase + f * 6.9
                let sweep = curly ? 0.116 * sin(curl) : (0.102 + 0.043 * sin(phase)) * f
                let angle = a + sweep
                let h = arch * curve * (curly ? 1.01 + 0.77 * cos(curl) : 1)
                let root = scalp(cut, t, angle, lift: h + 0.00017)
                let position = root + V(0, edgeY * (1 - f), 0)
                let across = V(-sin(angle), 0, cos(angle))
                let spread = girth * (0.05 + 0.95 * pow(max(0, curve), 0.52))
                let normal = simd_normalize(position - V(0.017 * size + offset, 0.075 * size, 0))
                let index = UInt32(points.count)
                for side: Float in [-1, 1] {
                    let uv = UV(u, max(0.13, t))
                    points.append((position + across * side * spread, normal + across * side * 0.34, uv))
                }
                if k < steps { triangles += [index, index + 1, index + 2, index + 1, index + 3, index + 2] }
            }
        }
        mesh.add(.head, base, points: points, triangles: triangles)
    }
}
