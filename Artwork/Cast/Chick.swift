import CoreGraphics
import Foundation
import LoopCore
import simd

/// The chick: what it has besides the rig it shares, and how each of its
/// turns (LoopCore/Antics/Chick.swift) looks. See Cast.swift.
///
/// Its rig is `Avian`, which is kept for how it stands, walks, pecks and
/// flies. Everything that is drawn is made here: a round body and head of
/// down with a fringe of loose tufts, eyes with lids, a bill that opens,
/// two small wings, legs and toes. The rig's photographs showed one side
/// well and smeared across the front and the back.
struct ChickCast: CastMember {

    // MARK: Measures

    /// Where things are. The trunk's own axes begin at the hip and the
    /// head's at the base of the skull, which is where the rig puts them.
    private enum Form {
        static let body = V(0.028, 0.145, 0)
        static let girth = V(0.200, 0.183, 0.176)
        static let skull = V(0.012, 0.067, 0)
        static let crown = V(0.113, 0.108, 0.103)
        /// The near eye. The far one is at -z.
        static let eye = skull + simd_normalize(V(0.62, 0.10, 0.78)) * crown
        static let eyeSize: Float = 0.0165
        static let billRoot = V(0.102, 0.036, 0)
        static let gape = V(0.108, 0.024, 0)
        static let billTip = V(0.178, 0.014, 0)
        /// Where the near wing is hinged and where the tail sits, as
        /// directions from the middle of the body.
        static let wing = simd_normalize(V(0.34, 0.36, 0.87))
        static let tail = simd_normalize(V(-0.84, 0.50, 0))

        /// The body: nearly a ball, fuller at the breast and under the tail.
        static func torso(_ d: V) -> V {
            let breast = max(0, simd_dot(d, simd_normalize(V(0.82, 0.30, 0))))
            let rump = max(0, simd_dot(d, simd_normalize(V(-0.70, -0.50, 0))))
            let swell: Float = 1 + 0.06 * breast * breast + 0.07 * rump * rump
            return d * girth * swell
        }
        static func head(_ d: V) -> V {
            var p = d * crown
            for side: Float in [-1, 1] {
                let at = eye * V(1, 1, side) - skull
                let out = simd_normalize(at / (crown * crown))
                let q = (p - at) / V(0.023, 0.020, 0.023)
                p -= out * (0.0025 * exp(-simd_length_squared(q)))
            }
            return p
        }
        static func onBody(_ d: V, _ depth: Float = 1) -> V { body + torso(d) * depth }
    }

    /// How far above the eye its lid waits, in eyes.
    private static let lidTravel: Float = 1.08

    /// The spare bones and what each carries.
    private enum Spare {
        static let lids = Bone.prop0, glint = Bone.prop1, jaw = Bone.prop2, tail = Bone.prop3
        static let quills = Bone.prop4, crest = Bone.prop5
        static let crumbs: [Bone] = [.prop6, .prop7, .prop8, .prop9]
        static let feathers: [Bone] = [.prop10, .prop11, .prop12]
        static let marks: [Bone] = [.prop13, .prop14, .prop15]
        static let worm: [Bone] = [.prop16, .prop17, .prop18]
        static let mound = Bone.prop19, shell = Bone.prop20
        static let zeds: [Bone] = [.prop21, .prop22]
    }

    // MARK: Small sums

    private static func step(_ a: Float, _ b: Float, _ x: Float) -> Float {
        let t = sat((x - a) / (b - a))
        return t * t * (3 - 2 * t)
    }
    private static func unit(_ v: V, or other: V = V(0, 1, 0)) -> V {
        simd_length_squared(v) > 1e-12 ? simd_normalize(v) : other
    }
    /// A number from 0 up to 1 that is always the same for the same two.
    private static func chance(_ n: Int, _ salt: Int = 0) -> Float {
        var h = UInt32(truncatingIfNeeded: n) &* 0x9E37_79B1 ^ UInt32(truncatingIfNeeded: salt) &* 0x85EB_CA77
        h ^= h >> 15; h = h &* 0x2C1B_3C6D; h ^= h >> 12; h = h &* 0x297A_2D39; h ^= h >> 15
        return Float(h & 0xFF_FFFF) / 16_777_216
    }
    private static func lattice(_ x: Int32, _ y: Int32, _ z: Int32) -> Float {
        var h = UInt32(bitPattern: x) &* 0x8DA6_B343 ^ UInt32(bitPattern: y) &* 0xD816_3841
        h ^= UInt32(bitPattern: z) &* 0xCB1A_B31F
        h ^= h >> 13; h = h &* 0x5BD1_E995; h ^= h >> 15
        return Float(h & 0xFFFF) / 65535
    }
    /// Smooth noise from 0 to 1.
    private static func noise(_ x: Float, _ y: Float, _ z: Float) -> Float {
        let fx = floor(x), fy = floor(y), fz = floor(z)
        var tx = x - fx, ty = y - fy, tz = z - fz
        tx = tx * tx * (3 - 2 * tx); ty = ty * ty * (3 - 2 * ty); tz = tz * tz * (3 - 2 * tz)
        let ix = Int32(fx), iy = Int32(fy), iz = Int32(fz)
        let a = mixf(lattice(ix, iy, iz), lattice(ix + 1, iy, iz), tx)
        let b = mixf(lattice(ix, iy + 1, iz), lattice(ix + 1, iy + 1, iz), tx)
        let c = mixf(lattice(ix, iy, iz + 1), lattice(ix + 1, iy, iz + 1), tx)
        let d = mixf(lattice(ix, iy + 1, iz + 1), lattice(ix + 1, iy + 1, iz + 1), tx)
        return mixf(mixf(a, b, ty), mixf(c, d, ty), tz)
    }
    /// The direction at a longitude (0 ahead, a quarter turn at the near
    /// side) and a latitude.
    private static func aim(_ lon: Float, _ lat: Float) -> V {
        V(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
    }
    private static func normal(of shape: (V) -> V, _ lon: Float, _ lat: Float) -> V {
        let d = aim(lon, lat)
        guard abs(lat) < Float.pi / 2 - 0.06 else { return V(0, lat > 0 ? 1 : -1, 0) }
        let e: Float = 0.03
        let a = shape(aim(lon + e, lat)) - shape(aim(lon - e, lat))
        let b = shape(aim(lon, lat + e)) - shape(aim(lon, lat - e))
        var n = simd_cross(b, a)
        if simd_dot(n, d) < 0 { n = -n }
        return unit(n, or: d)
    }

    // MARK: Paint

    /// The down is one page: the body unrolled in its upper half and the
    /// head in its lower, each from the tail round to the tail and from the
    /// top down. A margin is painted on every side so that nothing shows
    /// where the two ends meet.
    private static func wrap(_ lon: Float, _ lat: Float, head: Bool) -> UV {
        let u = (8 + (lon + Float.pi) / (2 * Float.pi) * 496) / 512
        let v = ((head ? 262 : 6) + (Float.pi / 2 - lat) / Float.pi * 244) / 512
        return UV(u, v)
    }
    private static func wrap(_ d: V, head: Bool) -> UV {
        wrap(atan2(d.z, d.x), asin(max(-1, min(1, d.y))), head: head)
    }

    /// Strands of down lying along `flow`: fine light and dark streaks,
    /// and the clumps they gather into. About -1 to 1.
    private static func strands(_ d: V, flow: V, fine k: Float) -> Float {
        let e1 = simd_normalize(flow)
        let e2 = simd_normalize(simd_cross(e1, V(0.21, 0.35, 0.91)))
        let e3 = simd_cross(e1, e2)
        let a = simd_dot(d, e1), b = simd_dot(d, e2), c = simd_dot(d, e3)
        let coarse = noise(a * 5 * k, b * 21 * k + 3, c * 21 * k) - 0.5
        let thin = noise(a * 10 * k + 31, b * 46 * k, c * 46 * k + 9) - 0.5
        let clump = noise(d.x * 4.6 * k + 17, d.y * 4.6 * k, d.z * 4.6 * k + 5) - 0.5
        return 1.1 * coarse + 0.9 * thin + 0.7 * clump
    }
    private static let gold = tint(0xDFC079), butter = tint(0xEDDAA0), cream = tint(0xF5E9C2)
    /// Light strands go toward cream and dark ones toward ochre.
    private static func fluffed(_ c: V, _ g: Float) -> V {
        g > 0 ? mix3(c, V(1.0, 0.975, 0.83), min(1, 0.36 * g)) : c * (V(repeating: 1) + V(0.10, 0.17, 0.34) * g)
    }
    /// Shade on down is warm: it goes toward amber, not toward grey.
    private static func shaded(_ c: V, _ amount: Float) -> V {
        mix3(c, c * V(0.90, 0.74, 0.50), sat(amount))
    }
    private static func bodyTone(_ d: V) -> V {
        let top = step(-0.30, 0.85, d.y)
        let front = step(0.0, 0.9, d.x) * (1 - 0.6 * top)
        let under = step(-0.05, -0.9, d.y)
        var c = mix3(butter, gold, top)
        c = mix3(c, cream, 0.75 * front)
        c = mix3(c, cream, 0.4 * under)
        c = fluffed(c, strands(d, flow: V(-0.80, -0.58, 0), fine: 1))
        // Light falls from above; under the belly and where the legs and
        // the wings leave the body it is darker and warmer.
        var shade: Float = 0.62 * under
        for side: Float in [-1, 1] {
            let leg = simd_dot(d, simd_normalize(V(-0.12, -0.93, 0.26 * side)))
            shade += 0.5 * step(0.90, 0.99, leg)
            let pit = simd_dot(d, simd_normalize(V(-0.06, -0.10, side)))
            shade += 0.34 * step(0.86, 0.985, pit)
        }
        let throat = simd_dot(d, simd_normalize(V(0.74, 0.67, 0)))
        shade += 0.22 * step(0.72, 0.97, throat)
        return shaded(c, shade) * 1.02
    }
    private static func headTone(_ d: V) -> V {
        let top = step(-0.1, 0.8, d.y)
        let face = step(0.25, 0.95, d.x)
        let under = step(-0.15, -0.85, d.y)
        var c = mix3(butter, gold, 0.25 + 0.75 * top)
        c = mix3(c, butter, 0.5 * face)
        c = mix3(c, cream, 0.7 * under)
        c = fluffed(c, 0.8 * strands(d, flow: V(-0.95, -0.25, 0), fine: 0.62))
        var shade: Float = 0.18 * under
        let skull = Form.skull, crown = Form.crown
        for side: Float in [-1, 1] {
            let eye = simd_normalize((Form.eye * V(1, 1, side) - skull) / crown)
            shade += 0.20 * step(0.88, 0.975, simd_dot(d, eye))
        }
        let bill = simd_normalize((Form.gape - skull) / crown)
        shade += 0.14 * step(0.86, 0.985, simd_dot(d, bill))
        return BirdFaceStudy.chickFeather(Form.skull + Form.head(d), fallback: shaded(c, shade) * 1.02)
    }
    private static func down() -> CGImage? {
        let w = 512, h = 512
        var px = [UInt8](repeating: 255, count: w * h * 4)
        px.withUnsafeMutableBufferPointer { out in
            for y in 0..<h {
                let head = y >= 256
                let row = (Float(y) + 0.5 - (head ? 262 : 6)) / 244
                let lat = Float.pi / 2 - sat(row) * Float.pi
                for x in 0..<w {
                    let lon = (Float(x) + 0.5 - 8) / 496 * 2 * Float.pi - Float.pi
                    let d = aim(lon, lat)
                    let c = head ? headTone(d) : bodyTone(d)
                    let i = (y * w + x) * 4
                    out[i] = UInt8(sat(c.x) * 255)
                    out[i + 1] = UInt8(sat(c.y) * 255)
                    out[i + 2] = UInt8(sat(c.z) * 255)
                }
            }
        }
        guard let provider = CGDataProvider(data: Data(px) as CFData) else { return nil }
        return CGImage(
            width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider,
            decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Flat colours, by name.
    private enum Dye: Int, CaseIterable {
        case eye, glint, mouth, shank, horn, lid, fluff, soil
        case crumb, crust, shell, lining, worm, pebble, plume, ochre
        var hex: Int {
            switch self {
            case .eye: 0x140D0B
            case .glint: 0xFFFFFF
            case .mouth: 0x8A2A26
            case .shank: 0xEE9648
            case .horn: 0xF7DDB4
            case .lid: 0xEDC55A
            case .fluff: 0xF8E29A
            case .soil: 0x6E4B2C
            case .crumb: 0xE7BB6E
            case .crust: 0xC88D42
            case .shell: 0xF7EFDF
            case .lining: 0xE9DAC2
            case .worm: 0xE08A8A
            case .pebble: 0x9B968E
            case .plume: 0xFFF2BE
            case .ochre: 0xD9A83E
            }
        }
    }
    private static let swatches = Swatches(Dye.allCases.map(\.hex))
    private static func ink(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(
            srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }

    /// Where each picture is on the third page, in pixels of 256.
    private enum Plate {
        static let bill = CGRect(x: 0, y: 0, width: 16, height: 128)
        static let scute = CGRect(x: 16, y: 0, width: 16, height: 128)
        static let toe = CGRect(x: 32, y: 0, width: 16, height: 128)
        static let worm = CGRect(x: 48, y: 0, width: 16, height: 128)
        static let wing = CGRect(x: 112, y: 8, width: 128, height: 96)
        static let tick = CGRect(x: 8, y: 140, width: 32, height: 64)
        static let zed = CGRect(x: 56, y: 140, width: 64, height: 64)
        static let feather = CGRect(x: 128, y: 148, width: 112, height: 48)
        static func from(_ r: CGRect) -> UV { UV(Float(r.minX), Float(r.minY)) / 256 }
        static func to(_ r: CGRect) -> UV { UV(Float(r.maxX), Float(r.maxY)) / 256 }
        /// A column down the middle of a strip: its place across, and its ends.
        static func strip(_ r: CGRect) -> (u: Float, v0: Float, v1: Float) {
            (Float(r.midX) / 256, Float(r.minY + 3) / 256, Float(r.maxY - 3) / 256)
        }
    }

    private static func pictures() -> CGImage? {
        paintPage(width: 256, height: 256) { c in
            func strip(_ r: CGRect, _ top: Int, _ bottom: Int, rings: CGFloat = 0, ring: Int = 0, tip: Int? = nil) {
                let a = tint(top), b = tint(bottom)
                for y in 0..<Int(r.height) {
                    let t = Float(y) / Float(r.height - 1)
                    var k = mix3(a, b, t)
                    if rings > 0, CGFloat(y).truncatingRemainder(dividingBy: rings) < 1.6 { k = mix3(k, tint(ring), 0.7) }
                    if let tip, t > 0.84 { k = mix3(k, tint(tip), ease((t - 0.84) / 0.08)) }
                    c.setFillColor(
                        CGColor(srgbRed: CGFloat(k.x), green: CGFloat(k.y), blue: CGFloat(k.z), alpha: 1))
                    c.fill(CGRect(x: r.minX, y: r.minY + CGFloat(y), width: r.width, height: 1))
                }
            }
            strip(Plate.bill, 0xEE8E3C, 0xF9C27C)
            strip(Plate.scute, 0xF0A055, 0xEC9245, rings: 9, ring: 0xC87632)
            strip(Plate.toe, 0xEE9A4C, 0xEE9A4C, rings: 9, ring: 0xC87632, tip: 0xF9E3C0)
            strip(Plate.worm, 0xE39090, 0xD97F86, rings: 8, ring: 0xBF6670)
            c.setFillColor(ink(0xF3B3A6))
            c.fill(CGRect(x: Plate.worm.minX, y: Plate.worm.minY + 34, width: 16, height: 15))

            // The wing: a downy shoulder and a few short quills below and
            // behind it. Its root is at the right, its upper edge at the top.
            let w = Plate.wing
            c.saveGState()
            c.translateBy(x: w.minX, y: w.minY)
            let quills: [(angle: CGFloat, length: CGFloat)] = [
                (3.02, 50), (3.42, 47), (3.82, 42), (4.22, 35), (4.60, 27),
            ]
            for (i, q) in quills.enumerated() {
                c.saveGState()
                c.translateBy(x: 74, y: 44)
                // Angles here turn the other way: the page's y runs down.
                c.rotate(by: -q.angle + .pi)
                let blade = CGRect(x: -q.length, y: -8, width: q.length + 6, height: 16)
                c.setFillColor(ink(i % 2 == 0 ? 0xFBEDB4 : 0xF6E29C))
                c.fillEllipse(in: blade)
                c.setStrokeColor(ink(0xD2A94C))
                c.setLineWidth(1.6)
                c.strokeEllipse(in: blade.insetBy(dx: 0.8, dy: 0.8))
                c.setLineWidth(1)
                c.move(to: CGPoint(x: -q.length + 5, y: 0))
                c.addLine(to: CGPoint(x: 0, y: 0))
                c.strokePath()
                c.restoreGState()
            }
            c.setFillColor(ink(0xF5CF66))
            c.fillEllipse(in: CGRect(x: 50, y: 14, width: 70, height: 52))
            c.setFillColor(ink(0xF9DC84))
            c.fillEllipse(in: CGRect(x: 62, y: 17, width: 50, height: 30))
            c.setStrokeColor(ink(0xDDB452))
            c.setLineWidth(1.4)
            for k in 0..<7 {
                let x = 62 + CGFloat(k) * 8
                c.move(to: CGPoint(x: x, y: 30 + CGFloat(k % 3) * 5))
                c.addLine(to: CGPoint(x: x - 9, y: 42 + CGFloat(k % 3) * 5))
            }
            c.strokePath()
            c.restoreGState()

            // A mark for a sound: a short wedge, light with a dark edge so
            // that it shows on any desktop.
            let t = Plate.tick
            let wedge = CGMutablePath()
            wedge.move(to: CGPoint(x: t.midX, y: t.maxY - 8))
            wedge.addLine(to: CGPoint(x: t.midX - 7, y: t.minY + 12))
            wedge.addQuadCurve(to: CGPoint(x: t.midX + 7, y: t.minY + 12), control: CGPoint(x: t.midX, y: t.minY + 2))
            wedge.closeSubpath()
            c.setLineJoin(.round)
            c.addPath(wedge); c.setStrokeColor(ink(0x4A3210)); c.setLineWidth(8); c.strokePath()
            c.addPath(wedge); c.setFillColor(ink(0xFFF4C8)); c.fillPath()

            // The letter for sleep.
            let z = Plate.zed
            let letter = CGMutablePath()
            letter.move(to: CGPoint(x: z.minX + 16, y: z.minY + 16))
            letter.addLine(to: CGPoint(x: z.maxX - 16, y: z.minY + 16))
            letter.addLine(to: CGPoint(x: z.minX + 16, y: z.maxY - 16))
            letter.addLine(to: CGPoint(x: z.maxX - 16, y: z.maxY - 16))
            c.setLineCap(.round)
            c.addPath(letter); c.setStrokeColor(ink(0x4A3210)); c.setLineWidth(17); c.strokePath()
            c.addPath(letter); c.setStrokeColor(ink(0xFFF4C8)); c.setLineWidth(8); c.strokePath()

            // A loose feather of down.
            let f = Plate.feather
            c.saveGState()
            c.translateBy(x: f.minX, y: f.midY)
            let vane = CGMutablePath()
            vane.move(to: CGPoint(x: 6, y: 0))
            vane.addCurve(to: CGPoint(x: 104, y: -2), control1: CGPoint(x: 30, y: -26), control2: CGPoint(x: 84, y: -22))
            vane.addCurve(to: CGPoint(x: 6, y: 0), control1: CGPoint(x: 84, y: 20), control2: CGPoint(x: 30, y: 24))
            c.addPath(vane); c.setStrokeColor(ink(0xC99A38)); c.setLineWidth(5); c.strokePath()
            c.addPath(vane); c.setFillColor(ink(0xFFF2B4)); c.fillPath()
            c.setStrokeColor(ink(0xD9B050)); c.setLineWidth(2)
            c.move(to: CGPoint(x: 2, y: 0)); c.addLine(to: CGPoint(x: 98, y: -1)); c.strokePath()
            c.setLineWidth(1.2)
            for k in 0..<9 {
                let x = 18 + CGFloat(k) * 9
                c.move(to: CGPoint(x: x, y: 0)); c.addLine(to: CGPoint(x: x + 9, y: -11))
                c.move(to: CGPoint(x: x, y: 0)); c.addLine(to: CGPoint(x: x + 9, y: 10))
            }
            c.strokePath()
            c.restoreGState()
        }
    }

    private func individualityBasePages() -> [CGImage] {
        [Self.down(), Self.swatches.page(), Self.pictures()].compactMap { $0 }
    }

    // MARK: The body

    func build(_ mesh: inout Skin, paint: Int) {
        let down = paint, flat = paint + 1, art = paint + 2
        func dye(_ d: Dye, gloss: Float = 0, glow: Float = 0, light: Float = 1) -> Paint {
            Self.swatches.paint(d.rawValue, on: flat, gloss: gloss, glow: glow, light: light)
        }
        func strip(_ r: CGRect, gloss: Float = 0) -> (Paint, Float, Float) {
            let s = Plate.strip(r)
            return (Paint(art, s.u, s.v0, gloss: gloss), s.v0, s.v1)
        }
        // Tripo's chick brings its own body (BirdFigure): only the things
        // of its turns are made here.
        let model = BirdFigure.active(.chick)
        if !model {
        mesh.remove([.trunk, .neck, .head, .wingL, .wingR, .thighL, .thighR, .calfL, .calfR, .footL, .footR])

        // Body, throat and head: three round forms of down that run into
        // each other, and the loose down standing off them.
        mesh.chickBlob(.trunk, page: down, at: Form.body, rings: 22, sides: 30, shape: Form.torso) {
            Self.wrap($0, $1, head: false)
        }
        mesh.chickTufts(
            .trunk, page: down, at: Form.body, count: 2200, salt: 1, width: 0.0048, flow: V(-0.80, -0.58, 0), lift: 0.14,
            shape: Form.torso, wrap: { Self.wrap($0, head: false) }
        ) { d in
            // Longer under the tail and the belly, short where the head sits.
            let throat = Self.step(0.80, 0.97, simd_dot(d, simd_normalize(V(0.70, 0.71, 0))))
            let wing = Self.step(0.86, 0.95, simd_dot(V(d.x, d.y, abs(d.z)), simd_normalize(V(0.02, 0.17, 0.98))))
            return (0.010 + 0.004 * Self.step(0.2, -0.8, d.x) + 0.002 * Self.step(0, -0.9, d.y)) * (1 - throat)
                * (1 - 0.7 * wing)
        }
        Plumage.collar(&mesh,page:down,length:0.106,rootRadius:0.091,tipRadius:0.071) { lon,t in
            Self.wrap(lon,0.42-t*0.58,head:false)
        }
        Plumage.contour(&mesh,bones:[.neck],density:4700,length:0.010,width:0.0027,lift:0.0006,
                        flow:V(0,-1,0),salt:419) { _,_ in true }
        mesh.chickBlob(.head, page: down, at: Form.skull, rings: 32, sides: 48, shape: Form.head) {
            Self.wrap($0, $1, head: true)
        }
        mesh.chickTufts(
            .head, page: down, at: Form.skull, count: 1200, salt: 2, width: 0.0038, flow: V(-0.95, -0.22, 0), lift: 0.13,
            shape: Form.head, wrap: { Self.wrap($0, head: true) }
        ) { d in
            // None on the face, where the eyes and the bill are; a tuft on the crown.
            var face: Float = Self.step(0.80, 0.93, simd_dot(d, simd_normalize((Form.gape - Form.skull) / Form.crown)))
            for side: Float in [-1, 1] {
                let eye = simd_normalize((Form.eye * V(1, 1, side) - Form.skull) / Form.crown)
                face = max(face, Self.step(0.88, 0.96, simd_dot(d, eye)))
            }
            let top = Self.step(0.90, 0.99, simd_dot(d, simd_normalize(V(-0.10, 1, 0))))
            return (0.006 + 0.002 * Self.step(0.3, -0.7, d.x) + 0.004 * top) * (1 - face)
        }

        // A shallow cornea sits inside a feathered orbital hollow. The
        // brown iris and pupil read separately without a protruding marble.
        for side: Float in [-1, 1] {
            let at = Form.eye * V(1, 1, side)
            let out = simd_normalize((at - Form.skull) / (Form.crown * Form.crown))
            let frame = BirdFaceStudy.frame(out), r = Form.eyeSize
            mesh.ball(.head, Paint(paint + 4, 0.5, 0.5, gloss: 0.30), at: at - out * 0.002,
                      radii: V(r, r * 0.88, 0.004), rot: frame, patch: UV(0.49, 0.49), rings: 14, sides: 24)
            BirdFaceStudy.rim(&mesh, paint: dye(.lid), at: at, out: out, radius: r * 0.92, width: 0.0015)
            let feather = Self.wrap(Self.unit(at - Form.skull), head: true)
            mesh.ball(
                Spare.lids, Paint(down, feather.x, feather.y).finished(.photograph),
                at: V(at.x, -Self.lidTravel * r, at.z) + out * 0.0001,
                radii: V(r * 1.02, r * 0.92, 0.0025), rot: frame, patch: UV(0.020, 0.014), rings: 12, sides: 24)
        }

        // The bill: two small horn cones, the lower one hinged at the gape.
        let horn = strip(Plate.bill, gloss: 0.20)
        mesh.chickCone(
            .head, horn.0, v: (horn.1, horn.2), from: Form.billRoot, to: Form.billTip, radius: 0.024, wide: 1.2,
            bulge: 0.3)
        mesh.ball(.head, dye(.mouth), at: Form.gape + V(0.004, -0.002, 0), radii: V(0.016, 0.010, 0.015), rings: 6, sides: 10)
        let chin = V(-0.010, -0.006, 0)
        // Down under the mandible meets the throat, rather than leaving
        // the lower bill suspended in front of the photographed face.
        mesh.chickBlob(.head, page: down, at: V(0.074, 0.019, 0), rings: 12, sides: 24,
                       shape: { $0 * V(0.035, 0.026, 0.032) }) {
            Self.wrap($0, -0.72 + $1 * 0.20, head: true)
        }
        mesh.chickCone(
            Spare.jaw, horn.0, v: (horn.1, horn.2), from: chin, to: (Form.billTip - Form.gape) * 0.9 + V(0, -0.005, 0),
            radius: 0.017, wide: 1.45, bulge: 0.25)
        for side: Float in [-1, 1] {
            let face = BirdFaceStudy.frame(simd_normalize(V(0.12, 0.45, side)))
            mesh.ball(.head, dye(.eye), at: V(0.130, 0.040, side * 0.017),
                      radii: V(0.0031, 0.0015, 0.0007), rot: face, rings: 6, sides: 12)
        }

        // Emerging scapular coverts have a soft shoulder and short curved
        // pennaceous tips. They share the down's albedo and real lighting.
        for bone in [Bone.wingL, .wingR] {
            let shape:(V)->V = { $0 * V(0.102,0.054,0.028) }
            let root=V(-0.061,-0.014,bone == .wingL ? -0.012:0.012)
            mesh.chickBlob(bone,page:down,at:root,rings:18,sides:28,shape:shape) {
                Self.wrap($0,0.35+$1*0.35,head:false)
            }
            mesh.chickTufts(bone,page:down,at:root,count:360,salt:43,width:0.0026,
                            flow:V(-0.7,-0.5,0),lift:0.08,shape:shape,
                            wrap:{Self.wrap($0,head:false)}) { _ in 0.0055 }
            let feather = Self.wrap(V(0.2,0.1,0.97),head:false)
            for k in 0..<8 {
                let f=Float(k)/7
                Plumage.vane(&mesh,bone,Paint(down,feather.x,feather.y),
                             from:V(-0.060,-0.017+0.022*f,0.013),
                             to:V(-0.164+0.047*f,-0.050+0.076*f,0.004),
                             width:0.016,normal:front3,arch:0.002)
            }
        }

        // Legs: a feathered thigh that is mostly inside the down, a bare
        // shank with a knuckle at the hock, and four toes.
        let scute = strip(Plate.scute, gloss: 0.22), toe = strip(Plate.toe, gloss: 0.22)
        for near in [true, false] {
            let thigh: Bone = near ? .thighL : .thighR, calf: Bone = near ? .calfL : .calfR
            let foot: Bone = near ? .footL : .footR
            mesh.chickTube(
                thigh, dye(.lid, light: 0.86), through: [V(0, 0.01, 0), V(0, -0.040, 0), V(0, -0.0754, 0)],
                radii: [0.040, 0.031, 0.019], sides: 10)
            mesh.chickTube(
                calf, scute.0, v: (scute.1, scute.2), through: [V(0, 0.002, 0), V(0, -0.012, 0), V(0, -0.045, 0), V(0, -0.066, 0)],
                radii: [0.0175, 0.0150, 0.0128, 0.0138], sides: 9)
            // The foot's own origin is the ankle, a little above the sole.
            let sole: Float = -0.0105
            for (angle, length) in [(Float(0), Float(0.082)), (0.62, 0.066), (-0.62, 0.066), (Float.pi, 0.034)] {
                let out = V(cos(angle), 0, sin(angle))
                let back = angle > 3
                mesh.chickTube(
                    foot, toe.0, v: (toe.1, toe.2),
                    through: [
                        V(0, -0.002, 0), out * (length * 0.45) + V(0, back ? sole : -0.006, 0),
                        out * (length * 0.84) + V(0, sole, 0), out * length + V(0, sole - 0.002, 0),
                        out * (length + 0.013) + V(0, sole - 0.004, 0),
                    ], radii: [0.0105, 0.0090, 0.0078, 0.0058, 0.0016], sides: 7)
            }
            // Meet Avian's existing 0.019 sole clearance with opaque skin,
            // rather than leaving the ankle pad above its nominal floor.
            mesh.ball(foot, toe.0, at: V(0.004, -0.004, 0), radii: V(0.017, 0.015, 0.016), rings: 8, sides: 14)
        }

        // The tail: a stub of down that can wag.
        let stub: (V) -> V = { $0 * V(0.046, 0.036, 0.042) }
        mesh.chickBlob(Spare.tail, page: down, at: V(-0.012, 0.004, 0), rings: 8, sides: 12, shape: stub) { lon, lat in
            Self.wrap(lon * 0.3 + Float.pi * 0.9, 0.5 + 0.3 * lat, head: false)
        }
        mesh.chickTufts(
            Spare.tail, page: down, at: V(-0.012, 0.004, 0), count: 60, salt: 3, width: 0.008, flow: V(-0.8, 0.6, 0),
            lift: 0.15, shape: stub, wrap: { _ in Self.wrap(V(-0.8, 0.55, 0.1), head: false) }
        ) { d in 0.010 + 0.008 * Self.step(-0.2, 0.9, simd_dot(d, simd_normalize(V(-0.8, 0.6, 0)))) }

        }
        // Crumbs: a crust with a paler top.
        for (i, bone) in Spare.crumbs.enumerated() {
            let lean = rz(Float(i) * 0.9)
            mesh.ball(bone, dye(.crust), at: V(0, -0.003, 0), radii: V(0.026, 0.019, 0.024), rot: lean, rings: 6, sides: 9)
            mesh.ball(bone, dye(.crumb), at: V(0.003, 0.006, 0), radii: V(0.021, 0.016, 0.020), rot: lean, rings: 6, sides: 9)
        }
        // Loose feathers, marks for a sound and the letter for sleep: flat pictures.
        for bone in Spare.feathers {
            mesh.card(bone, page: art, from: Plate.from(Plate.feather), to: Plate.to(Plate.feather), size: UV(0.125, 0.054), glow: 1)
        }
        for bone in Spare.marks {
            mesh.card(
                bone, page: art, from: Plate.from(Plate.tick), to: Plate.to(Plate.tick), at: V(0, 0.045, 0),
                size: UV(0.045, 0.090), glow: 1)
        }
        for bone in Spare.zeds {
            mesh.card(bone, page: art, from: Plate.from(Plate.zed), to: Plate.to(Plate.zed), size: UV(0.10, 0.10), glow: 1)
        }

        // Feathers on end: long quills kept under the down until a fright.
        if !model {
            mesh.chickQuills(Spare.quills, page: down, count: 150, salt: 4, width: 0.016, shape: Form.torso, head: false)
            mesh.chickQuills(Spare.crest, page: down, count: 80, salt: 5, width: 0.011, shape: Form.head, head: true)
        }
    
        buildIndividuality(&mesh, page: paint + 3)
        buildMeadowPlay(&mesh, page: paint + 3)
        if !model { BirdSilhouette.shape(&mesh, actor: .chick) }
    }

    // MARK: Light

    var grade: Grade {
        Grade(rim: V4(0.12, 0.10, 0.06, 0.26), light: V4(1.3, 1.0, 0.8, 1.0), tone: V4(1.01, 1.0, 0.08, 1.0))
    }

    // MARK: Life

    /// What the face and the feathers are doing, over and above the pose.
    private struct Air {
        /// The lids, from open (0) to shut (1).
        var lid: Float = 0
        /// How far the lower half of the bill has dropped, in radians.
        var bill: Float = 0
        /// How far out each wing is (near, far) from folded (0) to spread (1),
        /// and how far above level it is held when spread, in radians.
        var wing = UV(0, 0)
        var beat = UV(0, 0)
        /// Feathers on end, from 0 to 1.
        var bristle: Float = 0
        /// The size of the trunk, for fluffing up and for a hard landing,
        /// and the place in it that stays where it is meanwhile.
        var swell = V(repeating: 1)
        var pivot = Form.body
        /// The tail: from side to side and cocked up, in radians.
        var wag: Float = 0
        var cock: Float = 0
    }

    /// A blink now and then: mostly one, sometimes two together.
    private static func blink(_ t: Float) -> Float {
        let every: Float = 3.7
        let n = Int(floor(t / every))
        let start = Float(n) * every + 0.3 + 2.6 * chance(n, 11)
        func one(_ from: Float) -> Float {
            let x = (t - from) / 0.17
            return x > 0 && x < 1 ? ease(1.6 * sin(x * Float.pi)) : 0
        }
        return max(one(start), chance(n, 12) > 0.66 ? one(start + 0.27) : 0)
    }

    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        var air = Air()
        // Tripo's chick (BirdFigure) opens its own wings as these would be.
        defer {
            BirdFigure.finish(&sk, m, actor: .chick, holds: (0..<2).map { side in
                let beat = side == 0 ? air.beat.x : air.beat.y
                return BirdFigure.WingHold(
                    open: sat(side == 0 ? air.wing.x : air.wing.y), raise: max(-1, min(1, (beat - 0.35) / 0.9)))
            })
        }
        defer { finishMeadowPlay(&sk, m) }
        defer { finishIndividuality(&sk, m) }
        let t = Float(m.seconds)
        let take = Take(m)
        let w = take?.w ?? 0
        let grounded = (1 - Float(m.air)) * (1 - Float(m.lift)) * (1 - Float(m.grip))
        let walking = Float(m.pace) * grounded
        let still = (1 - Float(m.pace)) * grounded

        // The wings come out to fly, to hold on, and a little to run.
        let aloft = sat(Float(m.lift) + Float(m.grip))
        let out = sat(aloft + 0.30 * walking * sat(Float(m.speed) / 1.54) + 0.3 * abs(Float(m.wobble)))
        let stroke = 0.35 - 0.9 * cos(Float(m.flutter) * 2 * Float.pi)
        air.wing = UV(repeating: out)
        air.beat = UV(repeating: mixf(-0.35, stroke, aloft))
        // Tired eyes are half shut. A blink is quick.
        let weary = 0.5 * Self.step(0.62, 0.92, Float(m.tired))
        air.lid = max(weary, Self.blink(t))
        // A wag of the tail every so often.
        let spell = Int(floor(t / 6.3))
        let since = t - (Float(spell) * 6.3 + 1 + 3.5 * Self.chance(spell, 31))
        if since > 0, since < 0.7 { air.wag = 0.55 * sin(since * 42) * sin(since / 0.7 * Float.pi) * (1 - w) }
        // A bird holds its head still and then moves it all at once.
        let quiet = still * (1 - w)
        if quiet > 0.001 {
            func cocked(_ every: Float, _ salt: Int, _ reach: Float) -> Float {
                let n = Int(floor(t / every))
                func held(_ k: Int) -> Float {
                    let c = Self.chance(k, salt)
                    return c < 0.4 ? 0 : (c - 0.7) / 0.3 * reach
                }
                return mixf(held(n - 1), held(n), ease((t - Float(n) * every) / 0.14))
            }
            let roll = cocked(2.3, 21, 0.34) * quiet, turn = cocked(3.1, 22, 0.30) * quiet
            sk.swivel(.head, rot(sk.turn(.head).columns.0, roll) * ry(turn))
        }

        var hop = V.zero
        if let take, w > 0.0005 {
            switch take.name {
            case "peck": peck(&sk, take, &air)
            case "flap": hop = flap(&sk, take, &air)
            case "cheep": cheep(&sk, take, &air)
            default: break
            }
        }
        dress(&sk, m, air)
        if hop != .zero { sk.moveAll(by: hop) }
        // What lies on the ground or floats in the air is put there last,
        // so that a hop does not carry it along.
        if let take, w > 0.0005 {
            switch take.name {
            case "peck": crumbs(&sk, take)
            case "flap":
                let flight = Flight(take)
                feathers(&sk, since: flight.since, from: sk.point(.trunk, Form.body), w: w, seed: take.seed)
            case "cheep": marks(&sk, take)
            default: break
            }
        }
    }

    // MARK: Turns

    private static func toward(_ v: inout CGFloat, _ target: Float, _ w: Float) {
        v += CGFloat(w) * (CGFloat(target) - v)
    }
    private static func pulse(_ x: Float) -> Float { sin(Float.pi * sat(x)) }
    private static let upper: [Bone] = [.trunk, .neck, .head]

    func direct(_ m: inout LiveMotion) {
        defer { directMeadowPlay(&m) }
        defer { directTouchAndRest(&m) }
        defer { directIndividuality(&m) }
        guard let take = Take(m), take.w > 0.0005 else { return }
        switch take.name {
        case "peck": directPeck(&m, take)
        case "flap":
            let flight = Flight(take)
            Self.toward(&m.gaze, flight.gaze, take.w)
            m.load += CGFloat(take.w * flight.crouch)
        case "cheep":
            let call = Call.now(take)
            Self.toward(&m.gaze, 0.5 + 0.5 * call.open, take.w)
            m.load -= CGFloat(take.w * 0.08 * call.open)
        default: break
        }
    }

    /// Both legs again, from the hips to where the feet are or should be.
    private func legs(_ sk: inout Skeleton, near: V? = nil, far: V? = nil, pole: V = V(-1, 0.15, 0), toes: Float = 0) {
        for side in [true, false] {
            let foot: Bone = side ? .footL : .footR
            let hip = sk.point(.trunk, V(0, 0, side ? 0.044 : -0.044))
            let reach = sk.limb(
                side ? .thighL : .thighR, side ? .calfL : .calfR, from: hip, to: (side ? near : far) ?? sk.origin(foot),
                pole: pole)
            sk.put(foot, at: reach.end, rot: sk.turn(foot) * rz(toes))
        }
    }

    /// Loose feathers that come away from `from` and float down, rocking.
    private func feathers(_ sk: inout Skeleton, since: Float, from: V, w: Float, seed: Float, count: Int = 3) {
        guard since > 0 else { return }
        let salt = Int(seed * 977)
        for (i, bone) in Spare.feathers.enumerated() where i < count {
            let tau = since - 0.04 * Float(i)
            guard tau > 0, tau < 1.5 else { continue }
            let luck = Self.chance(i, salt)
            let way: Float = i % 2 == 0 ? 1 : -1
            let burst = 1 - exp(-5.5 * tau)
            let rock = sin(5.2 * tau + Float(i) * 2.1)
            let x = way * (0.11 + 0.09 * luck) * burst + 0.035 * rock
            let y = (0.16 + 0.10 * luck) * burst - 0.26 * max(0, tau - 0.18)
            let size = ease(tau / 0.09) * (1 - ease((tau - 1.05) / 0.4)) * w
            let at = from + sk.toScreenRight * x + V(0, y, 0) + sk.toViewer * 0.22
            sk.put(bone, at: at, rot: sk.facingViewer * rz(0.4 * way + 0.6 * rock), scale: size)
        }
    }

    // MARK: Pecking up crumbs, one at a time

    private enum Crumbs {
        /// The crumbs come down and lie still; then one is eaten every so often.
        static let intro: Float = 1.0, every: Float = 0.92
        /// Where each comes to rest, ahead of the soles and to the side.
        static let spots: [V] = [V(0.262, 0, 0.012), V(0.300, 0, -0.020), V(0.236, 0, 0.024), V(0.280, 0, -0.004)]
        /// What the rig is asked to reach for, so that the bill made here
        /// arrives at a crumb: ahead of it, and above the ground.
        static let aim = UV(-0.012, 0.034)
        static func count(_ take: Take) -> Int { max(2, min(4, Int((take.length - intro - 0.55) / every))) }
        /// Which crumb it is at and how many seconds into it.
        static func now(_ take: Take) -> (index: Int, part: Float)? {
            let x = (take.t - intro) / every
            guard x >= 0, Int(x) < count(take) else { return nil }
            return (Int(x), (x - floor(x)) * every)
        }
        /// The bill goes down fast and comes up with the crumb.
        static func strike(_ part: Float) -> Float { ease((part - 0.20) / 0.10) * (1 - ease((part - 0.38) / 0.16)) }
        /// How high a crumb is, so long after it was dropped: it falls,
        /// bounces twice and lies still.
        static func fall(_ t: Float) -> Float {
            let g: Float = 13.4, from: Float = 0.5
            if t < 0 { return from }
            let down = sqrt(2 * from / g)
            if t < down { return from - 0.5 * g * t * t }
            var v = g * down, rest = t - down
            for _ in 0..<3 {
                v *= 0.38
                let hop = 2 * v / g
                if rest < hop { return v * rest - 0.5 * g * rest * rest }
                rest -= hop
            }
            return 0
        }
    }

    private func directPeck(_ m: inout LiveMotion, _ take: Take) {
        let w = take.w
        var gaze: Float = 0.2
        if let now = Crumbs.now(take) {
            let spot = Crumbs.spots[now.index]
            let side: Float = m.facesRight ? 1 : -1
            let k = CGFloat(w)
            m.touchAt.x += k * (CGFloat(side * (spot.x + Crumbs.aim.x)) - m.touchAt.x)
            m.touchAt.y += k * (CGFloat(Crumbs.aim.y) - m.touchAt.y)
            m.touch = max(m.touch, CGFloat(w * Crumbs.strike(now.part)))
            // It eyes the crumb, takes it, and puts its head up to swallow.
            let look = ease(now.part / 0.14) * (1 - ease((now.part - 0.18) / 0.10))
            gaze = -0.55 * look + 0.85 * Self.pulse((now.part - 0.52) / 0.34)
        } else if take.t < Crumbs.intro {
            // Up at what is coming down, and down after it.
            let up = ease(take.t / 0.16) * (1 - ease((take.t - 0.32) / 0.30))
            gaze = 0.9 * up - 0.5 * ease((take.t - 0.6) / 0.3)
        }
        Self.toward(&m.gaze, gaze, w)
    }

    private func peck(_ sk: inout Skeleton, _ take: Take, _ air: inout Air) {
        let w = take.w
        if let now = Crumbs.now(take) {
            let strike = Crumbs.strike(now.part)
            let gulp = Self.pulse((now.part - 0.50) / 0.36)
            air.bill += w * (0.32 * strike + 0.30 * gulp * abs(sin(now.part * 34)))
            // One eye on it first, head on one side.
            let eyeing = ease(now.part / 0.12) * (1 - ease((now.part - 0.17) / 0.08))
            let way: Float = now.index % 2 == 0 ? 1 : -1
            sk.swivel(.head, rot(sk.turn(.head).columns.0, 0.5 * way * eyeing * w))
            air.cock += w * 0.5 * strike
        } else if take.t >= Crumbs.intro {
            // No more? A look on both sides and a wag of the tail.
            let after = take.t - Crumbs.intro - Float(Crumbs.count(take)) * Crumbs.every
            air.wag += w * 0.6 * sin(after * 38) * Self.pulse(after / 0.5)
            let look = ease(after / 0.12) - 2 * ease((after - 0.22) / 0.12) + ease((after - 0.44) / 0.12)
            sk.swivel(.head, ry(0.5 * look * w))
        }
    }

    private func crumbs(_ sk: inout Skeleton, _ take: Take) {
        let count = Crumbs.count(take)
        let now = Crumbs.now(take)
        let done = take.t >= Crumbs.intro && now == nil
        for (j, bone) in Spare.crumbs.enumerated() where j < count {
            if done { continue }
            if let now, j < now.index { continue }
            let spot = Crumbs.spots[j]
            let since = take.t - (0.08 + 0.085 * Float(j))
            let roll = 1 - sat(since / 0.6)
            var at = V(spot.x - 0.07 * roll * roll, 0.018 + Crumbs.fall(since), spot.z)
            var size = ease((since + 0.02) / 0.10)
            if let now, j == now.index {
                let taken = ease((now.part - 0.295) / 0.05)
                at = mix3(at, sk.point(.head, Form.billTip + V(-0.004, -0.012, 0)), taken)
                size *= 1 - ease((now.part - 0.50) / 0.12)
            }
            sk.put(bone, at: at, rot: rz(-7 * min(max(since, 0), 0.6) - Float(j) * 1.3), scale: size * take.w)
        }
    }

    // MARK: Trying to fly

    /// It crouches, whirrs, gets a hand's breadth off the ground, keeps
    /// itself there for as long as it can, and comes down on its bottom.
    private struct Flight {
        static let windup: Float = 0.60, spinUp: Float = 0.30, top: Float = 0.21, gravity: Float = 13.4
        /// The soles above the ground.
        var height: Float = 0
        var crouch: Float = 0, gaze: Float = 0
        var out: Float = 0, beat: Float = 0
        /// Nose up in the air, legs going, and how hard it is trying.
        var pitch: Float = 0, paddle: Float = 0, strain: Float = 0
        /// Seconds since it landed (negative before), how flat that made
        /// it, and how far it is sitting on its bottom.
        var since: Float = -1, squash: Float = 0, seat: Float = 0
        var lid: Float = 0, bill: Float = 0

        init(_ take: Take) {
            let t = take.t
            let takeoff = Self.windup + Self.spinUp
            let fail = max(takeoff + 0.9, take.length - 1.7)
            let waves = max(1, ((fail - takeoff) / 0.8).rounded())
            let period = (fail - takeoff) / waves
            let flying = t > takeoff && t < fail
            let sink: Float = flying ? 0.5 - 0.5 * cos(2 * Float.pi * (t - takeoff) / period) : 0
            let peak = Self.top * (1 - exp(-(fail - takeoff) / 0.20))
            let drop = fail + 0.07
            let land = drop + sqrt(2 * peak / Self.gravity)
            // The wings: up while it crouches, then faster and faster.
            let tau = t - Self.windup
            var cycles: Float = 0
            if tau > 0 { cycles = 4 * tau + 7 * (tau < Self.spinUp ? tau * tau / (2 * Self.spinUp) : tau - Self.spinUp / 2) }
            let power = 1 - ease((t - fail) / 0.10)
            if t < takeoff {
                height = 0
            } else if t < drop {
                let risen = 1 - exp(-(t - takeoff) / 0.20)
                height = Self.top * risen * (1 - 0.32 * sink) + 0.008 * sin(2 * Float.pi * cycles) * risen * power
            } else if t < land {
                height = peak - 0.5 * Self.gravity * (t - drop) * (t - drop)
            } else {
                since = t - land
            }
            let landed = max(0, since)
            let up = ease((t - takeoff) / 0.25) * (1 - ease((t - fail) / 0.12))
            seat = since < 0 ? 0 : ease(landed / 0.09) * (1 - ease((landed - 0.80) / 0.38))
            squash = since < 0 ? 0 : exp(-6.5 * landed) * cos(21 * landed)
            crouch = 0.85 * ease(t / 0.42) * (1 - ease((t - takeoff + 0.10) / 0.10))
            if since >= 0 { crouch += 0.8 * ease(landed / 0.07) * (1 - ease((landed - 0.78) / 0.4)) }
            pitch = 0.32 * up + 0.20 * seat
            paddle = ease((t - takeoff) / 0.15) * (since < 0 ? 1 : 0)
            strain = sink * up
            out = ease((t - 0.12) / 0.30) * (1 - ease((landed - 0.55) / 0.45))
            let limp: Float = since < 0 ? 1.25 : -0.35 + 1.6 * exp(-10 * landed) * cos(16 * landed)
            beat = power * (0.35 + 0.95 * cos(2 * Float.pi * cycles)) + (1 - power) * limp
            // Up at the sky; down at the ground once the wings give out.
            let dismay = ease((t - fail) / 0.10) * (since < 0 ? 1 : 1 - ease(landed / 0.2))
            gaze = 0.9 * ease(t / 0.3) * (1 - 0.45 * sink) * (1 - ease((t - fail) / 0.1)) - 0.9 * dismay
            gaze += since < 0 ? 0 : 0.25 * seat
            let dazed = since < 0 ? 0 : ease(landed / 0.08) * (1 - ease((landed - 0.72) / 0.2))
            lid = max(0.85 * strain, dazed * (0.35 + 0.65 * pow(abs(sin(landed * 8)), 6)))
            bill = 0.28 * up + 0.2 * strain + 0.65 * dismay
        }
    }

    private func flap(_ sk: inout Skeleton, _ take: Take, _ air: inout Air) -> V {
        let f = Flight(take), w = take.w
        air.wing += (UV(repeating: f.out) - air.wing) * w
        air.beat += (UV(repeating: f.beat) - air.beat) * w
        air.lid = max(air.lid * (1 - w), f.lid * w)
        air.bill += f.bill * w
        air.cock += 0.6 * f.strain * w
        // Flat for a moment where it lands, wide and low.
        let flat = f.squash * w
        air.swell = V(1 + 0.20 * flat, 1 - 0.30 * flat, 1 + 0.20 * flat)
        air.pivot = Form.body - V(0, Form.girth.y, 0)
        let centre = sk.point(.trunk, Form.body)
        if f.pitch > 0.0001, f.since < 0 { sk.moveAll(turn: rz(f.pitch * w), about: centre) }
        if f.paddle > 0.001 {
            // The legs go on running on nothing.
            let k = f.paddle * w, phase = 2 * Float.pi * 3.4 * take.t
            func kick(_ a: Float) -> V { V(0.045 * sin(a), 0.022 * (0.5 + 0.5 * cos(a)), 0) * k }
            legs(
                &sk, near: sk.origin(.footL) + kick(phase), far: sk.origin(.footR) + kick(phase + Float.pi),
                toes: -0.5 * k)
        }
        if f.seat > 0.001 {
            // On its bottom, leaning back, both feet out in front.
            let k = f.seat * w
            let bottom = sk.point(.trunk, Form.body - V(0, Form.girth.y, 0))
            sk.move(Self.upper, by: V(-0.02, -0.062, 0) * k, turn: rz(0.20 * k), about: bottom)
            let ahead = V(0.085, 0.012, 0) * k
            legs(&sk, near: sk.origin(.footL) + ahead, far: sk.origin(.footR) + ahead, pole: V(0.2, 1, 0), toes: 0.9 * k)
            // The head goes round a little.
            sk.swivel(.head, rx(0.16 * k * sin(f.since * 7)) * ry(0.2 * k * cos(f.since * 7)))
        }
        return V(0, f.height * w, 0)
    }

    // MARK: Cheeping

    private enum Call {
        static let first: [Float] = [0.55, 1.00, 1.80, 2.08, 2.36, 3.15]
        static let second: [Float] = [0.55, 0.83, 1.11, 1.95, 2.40, 3.15]
        /// How far open the bill is, which cheep this is or was last, how
        /// long ago it began and how long until the next.
        static func now(_ take: Take) -> (open: Float, index: Int, since: Float, until: Float) {
            let times = take.seed < 0.5 ? first : second
            var index = -1
            var since: Float = 100, until: Float = 100
            for (i, at) in times.enumerated() where at < take.length - 0.6 {
                if take.t >= at { index = i; since = take.t - at } else { until = min(until, at - take.t) }
            }
            let open = index < 0 ? 0 : ease(since / 0.05) * (1 - ease((since - 0.13) / 0.11))
            return (open, index, since, until)
        }
        /// The head goes to one side for the first calls, to the other for
        /// the next, and straight for the last.
        static func aside(_ take: Take) -> Float {
            let turnOne: Float = take.seed < 0.5 ? 1.40 : 1.53, turnTwo: Float = 2.75
            let t = take.t
            let a = ease((t - 0.22) / 0.2), b = ease((t - turnOne + 0.11) / 0.22), c = ease((t - turnTwo + 0.11) / 0.22)
            return (take.seed < 0.25 || take.seed > 0.75 ? 1 : -1) * (a - 2 * b + c)
        }
    }

    private func cheep(_ sk: inout Skeleton, _ take: Take, _ air: inout Air) {
        let call = Call.now(take), w = take.w
        let open = call.open * w
        air.bill += 0.9 * open
        // The whole body goes into it: up on its toes, long and thin.
        air.swell = V(1 - 0.06 * open, 1 + 0.10 * open, 1 - 0.06 * open)
        air.wing += UV(repeating: 0.25 * open)
        air.cock += 0.7 * open
        sk.move(Self.upper, by: V(0, 0.016 * open, 0))
        sk.swivel(.head, ry(0.6 * Call.aside(take) * w))
    }

    private func marks(_ sk: inout Skeleton, _ take: Take) {
        let call = Call.now(take)
        guard call.index >= 0, call.since < 0.42 else { return }
        let tip = sk.point(.head, Form.billTip)
        // The way the bill points, as the viewer sees it.
        let ahead = sk.turn(.head).columns.0
        let across = simd_dot(ahead, sk.toScreenRight), rise = ahead.y + 0.55
        let middle = atan2(across, rise)
        let travel = 1 - (1 - sat(call.since / 0.36)) * (1 - sat(call.since / 0.36))
        let size = ease(call.since / 0.06) * (1 - ease((call.since - 0.20) / 0.18)) * take.w
        for (i, bone) in Spare.marks.enumerated() {
            let angle = middle + (Float(i) - 1) * 0.62
            let way = sk.toScreenRight * sin(angle) + V(0, cos(angle), 0)
            let at = tip + way * (0.05 + 0.10 * travel) + sk.toViewer * 0.2
            sk.put(bone, at: at, rot: sk.facingViewer * rz(-angle), scale: size * (i == 1 ? 1.15 : 0.9))
        }
    }

    /// How a wing is turned: folded along the body, or held out from it,
    /// swept back a little, `beat` radians above level. The far wing is the
    /// near one in a mirror.
    private static func wingTurn(out: Float, beat: Float, near: Bool) -> Rotation {
        let folded = simd_quatf(ry(0.10) * rz(0.38))
        let sweep: Float = 0.35
        let x = -V(-sin(sweep) * cos(beat), sin(beat), cos(sweep) * cos(beat))
        var y = V(1, 0.25, 0)
        y = simd_normalize(y - x * simd_dot(y, x))
        let spread = simd_quatf(Rotation(columns: (x, y, simd_cross(x, y))))
        let r = Rotation(simd_slerp(folded, spread, out))
        if near { return r }
        let a = r.columns.0, b = r.columns.1, c = r.columns.2
        return Rotation(columns: (V(a.x, a.y, -a.z), V(b.x, b.y, -b.z), V(-c.x, -c.y, c.z)))
    }

    /// Puts on everything the rig knows nothing about: the wings, which it
    /// would have shrunk away, the lids, the light in the eyes, the lower
    /// half of the bill, the tail and the quills.
    private func dress(_ sk: inout Skeleton, _ m: LiveMotion, _ air: Air) {
        let turn = sk.turn(.trunk)
        let hip = sk.origin(.trunk) + turn * (air.pivot - air.pivot * air.swell)
        sk.put(.trunk, at: hip, rot: turn, scale: air.swell)
        func onBody(_ local: V) -> V { hip + turn * (local * air.swell) }
        for near in [true, false] {
            let sign: Float = near ? 1 : -1
            let out = sat(near ? air.wing.x : air.wing.y), beat = near ? air.beat.x : air.beat.y
            let root = Form.onBody(Form.wing * V(1, 1, sign), 1.05)
            sk.set(
                near ? .wingL : .wingR, onBody(root), rot: turn * Self.wingTurn(out: out, beat: beat, near: near),
                scale: V(repeating: 1 + 0.3 * out), gain: 1)
        }
        let lid = sat(air.lid)
        sk.attach(
            Spare.lids, to: .head, at: V(0, Form.eye.y + Self.lidTravel * Form.eyeSize, 0),
            scale: V(1, max(0.001, lid), 1))
        let shine = Self.unit(sk.toViewer * 0.80 - sk.toScreenRight * 0.33 + V(0, 0.50, 0))
        sk.put(
            Spare.glint, at: sk.origin(.head) + shine * (Form.eyeSize * 0.90), rot: sk.turn(.head),
            scale: 1 - Self.step(0.25, 0.7, lid))
        sk.attach(Spare.jaw, to: .head, at: Form.gape, rot: rz(-air.bill))
        sk.put(Spare.tail, at: onBody(Form.onBody(Form.tail, 0.92)), rot: turn * ry(air.wag) * rz(air.cock))
        let quill = 0.90 + 0.48 * sat(air.bristle)
        sk.put(Spare.quills, at: onBody(Form.body), rot: turn, scale: air.swell * quill)
        sk.attach(Spare.crest, to: .head, at: Form.skull, scale: V(repeating: quill))
    }
}

// MARK: Making the parts

extension Skin {
    /// A closed round form. `shape` gives the surface for each direction
    /// from `centre`, and `wrap` its place on the page for a longitude and
    /// a latitude.
    fileprivate mutating func chickBlob(
        _ bone: Bone, page: Int, at centre: V, rings: Int, sides: Int, light: Float = 1, shape: (V) -> V,
        wrap: (Float, Float) -> UV
    ) {
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        for j in 0...rings {
            let lat = Float.pi / 2 - Float.pi * Float(j) / Float(rings)
            for i in 0...sides {
                let lon = -Float.pi + 2 * Float.pi * Float(i) / Float(sides)
                let d = V(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
                points.append((centre + shape(d), chickNormal(shape, lon, lat), wrap(lon, lat)))
                if j < rings, i < sides {
                    let a = UInt32(j * (sides + 1) + i), n = UInt32(sides + 1)
                    triangles += [a, a + 1, a + n, a + 1, a + 1 + n, a + n]
                }
            }
        }
        add(bone, Paint(page, 0.5, 0.5, light: light), points: points, triangles: triangles)
    }

    fileprivate func chickNormal(_ shape: (V) -> V, _ lon: Float, _ lat: Float) -> V {
        func aim(_ lon: Float, _ lat: Float) -> V { V(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon)) }
        let d = aim(lon, lat)
        guard abs(lat) < Float.pi / 2 - 0.06 else { return V(0, lat > 0 ? 1 : -1, 0) }
        let e: Float = 0.03
        let a = shape(aim(lon + e, lat)) - shape(aim(lon - e, lat))
        let b = shape(aim(lon, lat + e)) - shape(aim(lon, lat - e))
        var n = simd_cross(b, a)
        if simd_dot(n, d) < 0 { n = -n }
        return simd_length_squared(n) > 1e-14 ? simd_normalize(n) : d
    }

    private func chickChance(_ n: Int, _ salt: Int) -> Float {
        var h = UInt32(truncatingIfNeeded: n) &* 0x9E37_79B1 ^ UInt32(truncatingIfNeeded: salt) &* 0x85EB_CA77
        h ^= h >> 15; h = h &* 0x2C1B_3C6D; h ^= h >> 12; h = h &* 0x297A_2D39; h ^= h >> 15
        return Float(h & 0xFF_FFFF) / 16_777_216
    }

    /// Loose down standing off a round form: small soft blades rooted in
    /// it that break up its edge. They carry the colour of the down under
    /// them and take no light of their own, since they are seen from both
    /// sides; they are made lighter above and darker below instead, as the
    /// form they stand on is. `length` says how long they are in each
    /// direction; none where it is 0.
    fileprivate mutating func chickTufts(
        _ bone: Bone, page: Int, at centre: V, count: Int, salt: Int, width: Float, flow: V, lift: Float,
        shape: (V) -> V, wrap: (V) -> UV, length: (V) -> Float
    ) {
        let bands = 5
        var points = [[(p: V, n: V, uv: UV?)]](repeating: [], count: bands * 2)
        var triangles = [[UInt32]](repeating: [], count: bands * 2)
        for k in 0..<count {
            let y = 1 - 2 * (Float(k) + 0.5) / Float(count)
            let ring = sqrt(max(0, 1 - y * y)), turn = Float(k) * 2.399963
            let d = V(ring * cos(turn), y, ring * sin(turn))
            let long = length(d) * (0.7 + 0.6 * chickChance(k, salt))
            guard long > 0.004 else { continue }
            let n = chickNormal(shape, atan2(d.z, d.x), asin(y))
            let root = centre + shape(d) - n * 0.0012
            var along = flow - n * simd_dot(flow, n)
            along = simd_length_squared(along) > 1e-6 ? simd_normalize(along) : V(0, 0, 1)
            let stray = V(chickChance(k, salt + 7), chickChance(k, salt + 8), chickChance(k, salt + 9)) - V(repeating: 0.5)
            let axis = simd_normalize(n * lift + along * (1 - lift) + stray * 0.5)
            var across = simd_cross(axis, V(chickChance(k, salt + 10) - 0.5, chickChance(k, salt + 11) - 0.5, chickChance(k, salt + 12) - 0.5))
            across = simd_length_squared(across) > 1e-8 ? simd_normalize(across) : V(1, 0, 0)
            let wide = width * (0.75 + 0.5 * chickChance(k, salt + 13))
            let uv = wrap(d)
            let band = min(bands - 1, Int((n.y + 1) / 2 * Float(bands)))
            let batch = band * 2 + (k & 1)
            let first = UInt32(points[batch].count)
            // The tip droops the way the down lies.
            let middle = root + axis * (long * 0.55), tip = root + axis * long + along * (long * 0.18)
            let left = simd_normalize(n - across * 0.3), right = simd_normalize(n + across * 0.3)
            points[batch].append((root - across * (wide * 0.18), left, uv))
            points[batch].append((root + across * (wide * 0.18), right, uv))
            points[batch].append((middle - across * (wide * 0.40), left, uv))
            points[batch].append((middle + n * 0.0012, n, uv))
            points[batch].append((middle + across * (wide * 0.40), right, uv))
            points[batch].append((tip, n, uv))
            triangles[batch] += [first, first + 1, first + 3, first, first + 3, first + 2,
                                 first + 1, first + 4, first + 3, first + 2, first + 3, first + 5,
                                 first + 3, first + 4, first + 5]
        }
        for batch in 0..<(bands * 2) where !points[batch].isEmpty {
            let up = (Float(batch / 2) + 0.5) / Float(bands) * 2 - 1
            let light = (up >= 0 ? 1.0 + 0.09 * up : 1.0 + 0.13 * up) + (batch & 1 == 0 ? -0.035 : 0.035)
            add(bone, Paint(page, 0.5, 0.5, light: light).finished(.photograph), points: points[batch], triangles: triangles[batch])
        }
    }

    /// Quills that lie inside a round form until their bone is made
    /// larger, when they stand out of it all over. The bone's origin is
    /// the middle of the form.
    fileprivate mutating func chickQuills(_ bone: Bone, page: Int, count: Int, salt: Int, width: Float, shape: (V) -> V, head: Bool) {
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        for k in 0..<count {
            let y = 1 - 2 * (Float(k) + 0.5) / Float(count)
            let ring = sqrt(max(0, 1 - y * y)), turn = Float(k) * 2.399963 + 1
            var d = V(ring * cos(turn), y, ring * sin(turn))
            // Not through the face, and not out of the soles.
            if head, d.x > 0.45 { continue }
            if !head, d.y < -0.75 { continue }
            let stray = V(chickChance(k, salt + 1), chickChance(k, salt + 2), chickChance(k, salt + 3)) - V(repeating: 0.5)
            d = simd_normalize(d + stray * 0.22)
            let lon = atan2(d.z, d.x), lat = asin(max(-1, min(1, d.y)))
            let reach = 0.985 - 0.05 * chickChance(k, salt + 4)
            let n = chickNormal(shape, lon, lat)
            var across = simd_cross(d, V(chickChance(k, salt + 5) - 0.5, 0.6, chickChance(k, salt + 6) - 0.5))
            across = simd_length_squared(across) > 1e-8 ? simd_normalize(across) : V(1, 0, 0)
            let u = (8 + (lon + Float.pi) / (2 * Float.pi) * 496) / 512
            let v = ((head ? 262 : 6) + (Float.pi / 2 - lat) / Float.pi * 244) / 512
            let foot = shape(d) * 0.62, tip = shape(d) * reach
            for blade in [across, simd_cross(d, across)] {
                let first = UInt32(points.count)
                points.append((foot - blade * (width / 2), n, UV(u, v)))
                points.append((foot + blade * (width / 2), n, UV(u, v)))
                points.append((tip, n, UV(u, v)))
                triangles += [first, first + 1, first + 2]
            }
        }
        add(bone, Paint(page, 0.5, 0.5, glow: 1, light: 1.04), points: points, triangles: triangles)
    }

    /// A tube through several points, rounded off at both ends. With `v`
    /// it takes its colour from a column of the paint's page, from one
    /// height at its first point to another at its last.
    fileprivate mutating func chickTube(
        _ bone: Bone, _ paint: Paint, v: (Float, Float)? = nil, through path: [V], radii: [Float], sides: Int = 8
    ) {
        guard path.count >= 2, radii.count == path.count else { return }
        let last = path.count - 1
        func tangent(_ k: Int) -> V { simd_normalize(path[min(last, k + 1)] - path[max(0, k - 1)]) }
        // Rings: where, how wide, which way is along, and how far the
        // surface leans along it (for the caps).
        var rings = [(at: V, r: Float, along: V, lean: Float, part: Float)]()
        for angle: Float in [1.5708, 1.05, 0.52] {
            rings.append((path[0] - tangent(0) * (radii[0] * sin(angle)), max(0.00002, radii[0] * cos(angle)), tangent(0), -sin(angle), 0))
        }
        for k in 0...last { rings.append((path[k], radii[k], tangent(k), 0, Float(k) / Float(last))) }
        for angle: Float in [0.52, 1.05, 1.5708] {
            rings.append(
                (path[last] + tangent(last) * (radii[last] * sin(angle)), max(0.00002, radii[last] * cos(angle)), tangent(last), sin(angle), 1))
        }
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        var side = simd_cross(rings[0].along, abs(rings[0].along.z) < 0.9 ? V(0, 0, 1) : V(1, 0, 0))
        for (j, ring) in rings.enumerated() {
            // Carry the same side along the tube, so that it does not twist.
            side = side - ring.along * simd_dot(side, ring.along)
            side = simd_length_squared(side) > 1e-10 ? simd_normalize(side) : V(0, 0, 1)
            let other = simd_cross(ring.along, side)
            let uv: UV? = v.map { UV(paint.at.x, mixf($0.0, $0.1, ring.part)) }
            for i in 0..<sides {
                let a = Float(i) / Float(sides) * 2 * Float.pi
                let outward = side * cos(a) + other * sin(a)
                let n = simd_normalize(outward * cos(asin(max(-1, min(1, ring.lean)))) + ring.along * ring.lean)
                points.append((ring.at + outward * ring.r, n, uv))
                if j < rings.count - 1 {
                    let p = UInt32(j * sides + i), q = UInt32(j * sides + (i + 1) % sides), n = UInt32(sides)
                    triangles += [p, q, p + n, q, q + n, p + n]
                }
            }
        }
        add(bone, paint, points: points, triangles: triangles)
    }

    /// Half a bill: a cone from its root to its tip, wider than it is deep,
    /// with a curve to its ridge.
    fileprivate mutating func chickCone(
        _ bone: Bone, _ paint: Paint, v: (Float, Float), from a: V, to b: V, radius: Float, wide: Float, bulge: Float
    ) {
        let axis = b - a, length = simd_length(axis), along = axis / length
        let side = V(0, 0, 1), up = simd_cross(side, along)
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        let steps = 8, sides = 12
        for j in 0...steps {
            let t = Float(j) / Float(steps)
            // Full at the root, then drawn in to a blunt point.
            let r = radius * (1 - t) * (1 + bulge * 4 * t * (1 - t)) + 0.0012 * (1 - t * t)
            let slope = radius / length
            for i in 0..<sides {
                let angle = Float(i) / Float(sides) * 2 * Float.pi
                let outward = up * cos(angle) + side * (sin(angle) * wide)
                let n = simd_normalize(up * cos(angle) + side * (sin(angle) / wide) + along * slope)
                points.append((a + along * (length * t) + outward * r, n, UV(paint.at.x, mixf(v.0, v.1, t))))
                if j < steps {
                    let p = UInt32(j * sides + i), q = UInt32(j * sides + (i + 1) % sides), n = UInt32(sides)
                    triangles += [p, q, p + n, q, q + n, p + n]
                }
            }
        }
        add(bone, paint, points: points, triangles: triangles)
    }
}

// MARK: - Personal prop work
extension ChickCast {
    private static let individualityColors = Swatches([
        0xE6C992, 0x426B73, 0x70AEB3, 0x628A41, 0xAC753E, 0xF3EFE0, 0x4D392C, 0xCF7861,
    ])
    func pages() -> [CGImage] { individualityBasePages() + [Self.individualityColors.page()].compactMap { $0 } + BirdFaceStudy.pages(.chick) + BirdProps.pages() }
    /// Keep the face details together, including the lids and whiskers already fitted.
    private func individualityLook(_ sk: inout Skeleton, pitch: Float, yaw: Float = 0, w: Float) {
        sk.move(
            [.head, .earL, .earR, .nose, .prop0, .prop1, .prop2, .prop5], turn: ry(yaw * w) * rz(pitch * w),
            about: sk.origin(.head))
    }
    private func buildIndividuality(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(n, on: page, gloss: gloss) }

        // Three soft links let the worm stretch, wriggle and slip back into its little mound.
        for bone in Spare.worm {
            mesh.rod(bone, ink(7), from: .zero, to: V(0, -0.065, 0), radius: 0.012, end: 0.009, sides: 9)
            for y: Float in [-0.015, -0.033, -0.050] {
                mesh.lathe(bone, ink(4), at: V(0, y, 0), profile: [(-0.001, 0.012), (0.001, 0.012)], sides: 9)
            }
        }
        mesh.ball(Spare.mound, ink(4), radii: V(0.08, 0.015, 0.06))
        mesh.ball(Spare.mound, ink(6), at: V(0, 0.014, 0), radii: V(0.022, 0.002, 0.017))
        BirdProps.shell(&mesh, Spare.shell)

    }
    private func finishIndividuality(_ sk: inout Skeleton, _ m: LiveMotion) {
        defer { finishTouchAndRest(&sk, m) }
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        guard a.name == "wormTug" || a.name == "eggshell" else { return }
        let work = a.during(0.04, 0.95, soft: 0.09)
        if a.name == "wormTug" {
            let hole = V(0.38, 0.012, side * 0.025)
            let pull = a.ramp(0.22, 0.49) * (1 - a.ramp(0.61, 0.69))
            let recoil = a.during(0.63, 0.76)
            individualityLook(&sk, pitch: 0.16 * pull + 0.22 * recoil, yaw: 0.10 * sin(a.t * 3) * work, w: w)
            let mouth = sk.point(.head, Form.billTip)
            let tip = mix3(hole + V(0, 0.02, 0), mouth, pull)
            sk.put(Spare.mound, at: hole, scale: work * w)
            for (i, bone) in Spare.worm.enumerated() {
                func point(_ f: Float) -> V {
                    let p = mix3(hole, tip, f)
                    return p
                        + V(
                            0.016 * sin(a.t * 17 + f * 8) * sin(.pi * f) * pull, 0, side * 0.008 * sin(a.t * 11 + f * 6)
                        )
                }
                let p = point(Float(i) / 3), q = point(Float(i + 1) / 3)
                sk.put(
                    bone, at: p, rot: Skeleton.swing(from: V(0, -1, 0), to: q - p),
                    scale: V(1, max(0.05, simd_length(q - p) / 0.065), 1) * (work * w * (0.4 + 0.6 * pull)))
            }
            sk.swivel(near ? .wingL : .wingR, rx(side * 0.3 * recoil * w))
        } else {
            let rock = a.during(0.20, 0.72) * sin(a.t * 9) * 0.22
            let shell = V(0.27, 0.002, side * 0.045)
            var supported = shell
            supported.y = max(supported.y, 0.002 - BirdProps.shellLow(rz(rock)) * work * w)
            sk.put(Spare.shell, at: supported, rot: rz(rock), scale: work * w)
            let investigate = a.during(0.15, 0.65)
            individualityLook(&sk, pitch: -0.25 * investigate, yaw: 0.14 * sin(a.t * 3) * investigate, w: w)
            let foot: Bone = near ? .footL : .footR
            let thigh: Bone = near ? .thighL : .thighR, calf: Bone = near ? .calfL : .calfR
            let tap = a.during(0.30, 0.61) * (0.5 + 0.5 * sin(a.t * 8))
            let target = mix3(sk.origin(foot), shell + V(-0.05, 0.09, side * 0.025), tap * w)
            let reached = sk.limb(thigh, calf, from: sk.origin(thigh), to: target, pole: V(-1, 0, 0))
            sk.put(foot, at: reached.end, rot: rz(-0.2 * tap * w))
            sk.swivel(.wingL, rx(0.18 * tap * w)); sk.swivel(.wingR, rx(-0.18 * tap * w))
        }

    }
    private func directIndividuality(_ m: inout LiveMotion) {
        guard let a = Take(m) else { return }

        guard a.name == "wormTug" else { return }
        let dip = a.during(0.12, 0.33, soft: 0.06) * a.w
        m.touch = max(m.touch, CGFloat(dip))
        m.touchAt = CGPoint(x: cos(m.heading) * 0.38, y: 0.025)

    }
}

// MARK: - Touch responses and quiet moments
extension ChickCast {
    private func finishTouchAndRest(_ sk: inout Skeleton, _ m: LiveMotion) {
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        guard a.name == "shellHelmet" else { return }
        let work = a.during(0.04, 0.95, soft: 0.09)
        let wear = a.ramp(0.18, 0.36) * (1 - a.ramp(0.77, 0.91))
        let peek = a.during(0.48, 0.73)
        let flutter = a.during(0.10, 0.38) * sin(a.t * 19)
        individualityLook(&sk, pitch: -0.14 * wear + 0.15 * peek, yaw: side * 0.22 * sin(a.t * 4) * peek, w: w)
        // On Tripo's chick (BirdFigure), on its own crown.
        let cap = sk.point(.head, BirdFigure.crown(.chick).map { $0 + V(0, 0.032, 0) } ?? Form.skull + V(0, 0.14, 0))
        let floor = V(0.27, 0.002, side * 0.055)
        var at = mix3(floor, cap, wear) + V(0, 0.08 * sin(.pi * wear), 0)
        let turn = rz(-0.16 * peek + 0.025 * flutter) * rx(.pi * wear)
        at.y = max(at.y, 0.002 - BirdProps.shellLow(turn) * (1 + 0.40 * wear) * work * w)
        sk.put(Spare.shell, at: at, rot: turn, scale: (1 + 0.40 * wear) * work * w)
        for (wing, z) in [(Bone.wingL, Float(1)), (.wingR, Float(-1))] {
            sk.swivel(wing, rx(z * (0.35 * wear + 0.12 * flutter) * w) * rz(0.14 * wear * w))
        }
        // Looking through the lifted rim changes the eyes as well as the head.
        let blink = max(simd_length(sk.basis(Spare.lids).columns.1), a.during(0.33, 0.47) * w)
        sk.attach(Spare.lids, to: .head, at: V(0, Form.eye.y + Self.lidTravel * Form.eyeSize, 0),
                  scale: V(1, max(0.001, blink), 1))
        sk.attach(Spare.jaw, to: .head, at: Form.gape, rot: rz(-0.08 * peek * w))

    }
    private func directTouchAndRest(_ m: inout LiveMotion) {

        guard let a = Take(m), a.name == "shellHelmet" else { return }
        m.load += CGFloat(0.20 * a.during(0.15, 0.42) * a.w)

    }
}

// MARK: - Meadow discoveries and a leaf blanket
extension ChickCast {
    private static let meadowSeeds: [Bone] = [.cloth0, .cloth1, .cloth2, .cloth3]
    private static let meadowLeaves = Bone.cloth4

    private func buildMeadowPlay(_ mesh: inout Skin, page: Int) {
        func ink(_ i: Int) -> Paint { Self.individualityColors.paint(i, on: page) }
        mesh.rod(.prop23, ink(3), from: .zero, to: V(0, 0.25, 0), radius: 0.004, end: 0.003, sides: 7)
        mesh.ball(.prop23, ink(0), at: V(0, 0.25, 0), radii: V(repeating: 0.018), rings: 7, sides: 12)
        mesh.ball(.prop23, ink(3), at: V(0.025, 0.075, 0), radii: V(0.045, 0.008, 0.016), rot: rz(0.4), rings: 6, sides: 10)
        for bone in Self.meadowSeeds {
            mesh.ball(bone, ink(4), radii: V(0.004, 0.008, 0.004), rings: 5, sides: 7)
            mesh.rod(bone, ink(5), from: .zero, to: V(0, 0.034, 0), radius: 0.001, sides: 5)
            for i in 0..<8 {
                let a = Float(i) * .pi / 4
                mesh.rod(bone, ink(5), from: V(0, 0.029, 0), to: V(0.024 * cos(a), 0.039, 0.024 * sin(a)),
                         radius: 0.0013, end: 0.0006, sides: 5)
            }
        }
        for i in 0..<7 {
            let a = Float(i) * 2.4
            mesh.ball(Self.meadowLeaves, ink(i % 2 == 0 ? 0 : 3), at: V(0.05 * cos(a), 0.004 * Float(i % 3), 0.06 * sin(a)),
                      radii: V(0.13, 0.005, 0.048), rot: ry(a) * rz(0.04 * sin(a)), rings: 6, sides: 12)
            mesh.rod(Self.meadowLeaves, ink(4), from: V(-0.08 * cos(a), 0.008, -0.08 * sin(a)),
                     to: V(0.12 * cos(a), 0.012, 0.12 * sin(a)), radius: 0.0016, sides: 5)
        }
    }

    private func directMeadowPlay(_ m: inout LiveMotion) {
        guard let a = Take(m) else { return }
        if a.name == "dandelion" {
            let active = a.during(0.17, 0.68, soft: 0.12) * a.w
            m.touch = max(m.touch, CGFloat(active))
            m.touchAt = CGPoint(x: cos(m.heading) * 0.32, y: 0.29)
        } else if a.name == "leafNest" {
            let rest = a.during(0.15, 0.88, soft: 0.15) * a.w
            m.load += CGFloat(0.32 * rest); m.gaze -= CGFloat(0.12 * rest)
        }
    }

    private func finishMeadowPlay(_ sk: inout Skeleton, _ m: LiveMotion) {
        for bone in Self.meadowSeeds + [Self.meadowLeaves] { sk.hide(bone) }
        guard let a = Take(m) else { return }
        let work = a.during(0.05, 0.95, soft: 0.12), w = a.w
        let side: Float = sk.toViewer.z >= 0 ? 1 : -1
        switch a.name {
        case "dandelion":
            let flower = V(0.32, 0.012, side * 0.04)
            sk.put(.prop23, at: flower, rot: rz(0.03 * sin(a.t * 6)), scale: work * w)
            let blow = a.during(0.34, 0.64, soft: 0.06)
            individualityLook(&sk, pitch: 0.035 * blow, yaw: side * 0.10 * a.during(0.68, 0.88), w: w)
            sk.attach(Spare.jaw, to: .head, at: Form.gape, rot: rz(-0.12 * blow * w))
            for (i, bone) in Self.meadowSeeds.enumerated() {
                let f = Float(i), age = max(0, a.t - 1.8 - f * 0.20)
                let launch = ease(age / 0.16), drift = min(age, 1.8)
                let start = flower + V(0.012 * cos(f * 2.4), 0.25, 0.012 * sin(f * 2.4))
                let at = start + V((0.20 + f * 0.018) * drift, 0.09 * drift - 0.022 * drift * drift,
                                   side * 0.04 * sin(drift * 3 + f) * launch)
                let size = work * w * (1 - ease((age - 1.4) / 0.5))
                sk.put(bone, at: at, rot: rz(0.22 * sin(age * 4 + f) * launch), scale: size)
            }
            sk.swivel(.wingL, rx(0.13 * blow * w)); sk.swivel(.wingR, rx(-0.13 * blow * w))
        case "leafNest":
            let rest = a.during(0.18, 0.86, soft: 0.16), shut = rest * w
            sk.put(Self.meadowLeaves, at: V(-0.035, 0.014, 0), scale: work * w)
            individualityLook(&sk, pitch: -0.13 * rest, yaw: -side * 0.65 * rest, w: w)
            sk.move([.head, .prop0, .prop1, .prop2, .prop5], by: V(-0.012, -0.018, side * 0.012) * shut)
            sk.lay(.neck, from: sk.origin(.neck), to: sk.origin(.head), stretched: true)
            sk.attach(Spare.lids, to: .head, at: V(0, -Self.lidTravel * Form.eyeSize * shut, 0))
            sk.attach(Spare.glint, to: .head, scale: V(repeating: 1 - shut))
            sk.swivel(.wingL, rx(-0.12 * shut)); sk.swivel(.wingR, rx(0.12 * shut))
        default: break
        }
    }
}
