import CoreGraphics
import Foundation
import LoopCore
import simd

/// The rabbit: what it has besides the rig it shares, and how each of its
/// turns (LoopCore/Antics/Rabbit.swift) looks. See Cast.swift.
///
/// Its rig is `Quadruped`. The rig's ears, paws and tail are taken away and
/// made again here: ears in three parts that turn, fold and lie back, long
/// hind feet, a cotton tail. The face gets eyes with lids, a nose and
/// whiskers that work, and a mouth that opens for a yawn.
struct RabbitCast: CastMember {
    // MARK: Parts

    /// Which spare bone carries what.
    private enum Part {
        static let earMidL = Bone.prop0, earTipL = Bone.prop1, earMidR = Bone.prop2, earTipR = Bone.prop3
        static let lidL = Bone.prop4, lidR = Bone.prop21, nose = Bone.prop5, jaw = Bone.prop6, maw = Bone.prop7
        static let carrot: [Bone] = [.prop8, .prop9, .prop10, .prop11, .prop12]
        static let leaves = Bone.prop13
        static let clods: [Bone] = [.prop14, .prop15, .prop16, .prop17, .prop18, .prop19]
        static let ring = Bone.prop20
    }

    /// Measures of the made parts, in body heights.
    private enum Ear {
        static let length: Float = 0.228
        static let half: Float = 0.054
        /// Where the middle and the tip begin, along it.
        static let mid: Float = 0.34, tip: Float = 0.67
        /// How far round from straight ahead the opening faces.
        static let open: Float = 0.8
    }
    private enum Face {
        /// The middle of the near eyeball, most of which is inside the skull,
        /// and the way it looks out. The far one is its mirror image.
        static let eye = V(0.094, 0.073, 0.050)
        static let gaze = V(0.3, 0.38, 0.87)
        static let eyeRadius: Float = 0.0142
        /// Axes on an eye: z out of it, y up across it.
        static func socket(_ sign: Float) -> Rotation {
            let z = simd_normalize(gaze * V(1, 1, sign))
            let y = simd_normalize(up3 - simd_dot(up3, z) * z)
            return Rotation(columns: (simd_cross(y, z), y, z))
        }
        /// How far a lid is turned up off the eye: shut, open, and wide.
        static let shut: Float = 0.5, open: Float = 2.2
        static let nose = V(0.146, 0.026, 0)
        static let jaw = V(0.105, -0.012, 0)
        static let maw = V(0.133, -0.036, 0)
    }
    private enum Carrot {
        static let length: Float = 0.27
        static let part: Float = length / 5
        static func radius(_ y: Float) -> Float { 0.043 * (1 - 0.78 * pow(sat(y / length), 1.2)) }
    }
    /// The tail on the rump, in the frame of the last vertebra.
    private static let tailSeat = V(-0.300, 0.012, 0)

    // MARK: Paint

    /// One page, 256 square: fur top left, pale fur top right, the inside
    /// and the back of an ear bottom left, tail fluff and chest fur next to
    /// them, and flat colours in the bottom right corner.
    private struct Paints {
        let page: Int
        func flat(_ i: Int, gloss: Float = 0, glow: Float = 0, light: Float = 1) -> Paint {
            Paint(
                page, (136 + 16 * Float(i % 8)) / 256, (200 + 16 * Float(i / 8)) / 256, gloss: gloss, glow: glow,
                light: light)
        }
        func fur(light: Float = 1) -> Paint { Paint(page, 0.25, 0.25, light: light) }
        func cream(light: Float = 1) -> Paint { Paint(page, 0.75, 0.25, light: light) }
        func fluff(light: Float = 1) -> Paint { Paint(page, 0.625, 0.625, light: light) }
        func chest(light: Float = 1) -> Paint { Paint(page, 0.875, 0.625, light: light) }
    }
    private static let flats: [Int] = [
        0x241612, 0xC9B9A4, 0x8C6257, 0x4C3B35, 0x3B1719, 0xC9787A, 0xF3EEE2, 0xF1ECE4,
        0xE57A22, 0xF6A651, 0x56A03D, 0x3E7F2F, 0x65503F, 0xA99F92, 0x7A6A5C, 0xFFFFFF,
        0xC6601A,
    ]
    private enum Ink {
        static let eye = 0, eyeRing = 1, nose = 2, line = 3, maw = 4, tongue = 5, tooth = 6, whisker = 7
        static let carrot = 8, core = 9, leaf = 10, leafDark = 11, dirt = 12, dust = 13, groove = 14, glint = 15
        static let carrotDark = 16
    }

    private func individualityBasePages() -> [CGImage] {
        func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
            CGColor(
                srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: alpha)
        }
        var state: UInt64 = 0x2545_F491_4F6C_DD1D
        func chance() -> CGFloat {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return CGFloat((state >> 33) & 0xFFFFFF) / CGFloat(0x1000000)
        }
        let page = paintPage(width: 256, height: 256) { c in
            c.setLineCap(.round)
            /// Short hairs of a few colours over a ground, all lying about one way.
            func fur(_ rect: CGRect, ground: Int, hairs: [Int], count: Int, long: CGFloat, wide: CGFloat, lie: CGFloat) {
                c.saveGState()
                c.clip(to: rect)
                c.setFillColor(color(ground))
                c.fill(rect)
                for _ in 0..<count {
                    let x = rect.minX + chance() * rect.width, y = rect.minY + chance() * rect.height
                    let a = lie + (chance() - 0.5) * 1.1, l = long * (0.5 + chance())
                    c.setStrokeColor(color(hairs[Int(chance() * CGFloat(hairs.count)) % hairs.count], 0.5 + 0.4 * chance()))
                    c.setLineWidth(wide * (0.6 + 0.8 * chance()))
                    c.move(to: CGPoint(x: x, y: y))
                    c.addLine(to: CGPoint(x: x + cos(a) * l, y: y + sin(a) * l))
                    c.strokePath()
                }
                c.restoreGState()
            }
            func shade(_ rect: CGRect, _ stops: [(CGFloat, Int)]) {
                guard
                    let gradient = CGGradient(
                        colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: stops.map { color($0.1) } as CFArray,
                        locations: stops.map(\.0))
                else { return }
                c.saveGState()
                c.clip(to: rect)
                c.drawLinearGradient(
                    gradient, start: CGPoint(x: rect.midX, y: rect.maxY), end: CGPoint(x: rect.midX, y: rect.minY),
                    options: [])
                c.restoreGState()
            }
            // The coat: grey-brown, flecked dark and pale.
            fur(
                CGRect(x: 0, y: 0, width: 128, height: 128), ground: 0x85776B,
                hairs: [0x5F5248, 0x64574C, 0xAFA292, 0x9A8C7D, 0x74675B, 0xB5A896], count: 900, long: 8, wide: 2.2,
                lie: 0.5)
            // Feet, muzzle and belly: pale.
            fur(
                CGRect(x: 128, y: 0, width: 128, height: 128), ground: 0xBFB09D,
                hairs: [0xCDBFAD, 0xAE9F8C, 0xD6C9B8, 0xB5A593], count: 500, long: 9, wide: 2.4, lie: 0.2)
            // Inside an ear, from its base (bottom) to its tip.
            let inner = CGRect(x: 0, y: 128, width: 64, height: 128)
            shade(inner, [(0, 0x875F59), (0.3, 0xB88577), (0.7, 0xC49282), (1, 0xCBA391)])
            c.saveGState()
            c.clip(to: inner)
            // Pale fur along both rims, a vein up the middle and two off it.
            for side in [CGFloat(0), 1] {
                for _ in 0..<170 {
                    let y = inner.minY + chance() * inner.height
                    let x = side == 0 ? inner.minX + chance() * chance() * 15 : inner.maxX - chance() * chance() * 15
                    c.setStrokeColor(color([0xB9A794, 0xC7B8A6, 0xA89684][Int(chance() * 3) % 3], 0.75))
                    c.setLineWidth(1.6)
                    c.move(to: CGPoint(x: x, y: y))
                    c.addLine(to: CGPoint(x: x + (side == 0 ? 3 : -3), y: y - 5))
                    c.strokePath()
                }
            }
            c.setStrokeColor(color(0xA9796C, 0.7))
            c.setLineWidth(1.5)
            c.move(to: CGPoint(x: 32, y: 252))
            c.addCurve(to: CGPoint(x: 31, y: 150), control1: CGPoint(x: 34, y: 220), control2: CGPoint(x: 29, y: 180))
            c.move(to: CGPoint(x: 32, y: 225))
            c.addQuadCurve(to: CGPoint(x: 20, y: 172), control: CGPoint(x: 23, y: 205))
            c.move(to: CGPoint(x: 32, y: 212))
            c.addQuadCurve(to: CGPoint(x: 43, y: 165), control: CGPoint(x: 42, y: 195))
            c.strokePath()
            c.restoreGState()
            // The back of an ear: the colour of the nape, darker to the tip.
            let outer = CGRect(x: 64, y: 128, width: 64, height: 128)
            shade(outer, [(0, 0x988576), (0.55, 0x8B7A6C), (0.86, 0x74655A), (1, 0x51463F)])
            c.saveGState()
            c.clip(to: outer)
            for _ in 0..<260 {
                let x = outer.minX + chance() * outer.width, y = outer.minY + chance() * outer.height
                c.setStrokeColor(color([0x64574C, 0xA89A8A, 0x75685C][Int(chance() * 3) % 3], 0.55))
                c.setLineWidth(1.5)
                c.move(to: CGPoint(x: x, y: y))
                c.addLine(to: CGPoint(x: x + (chance() - 0.5) * 3, y: y - 4 - 4 * chance()))
                c.strokePath()
            }
            c.restoreGState()
            // The tail: white, with a little shadow in it.
            fur(
                CGRect(x: 128, y: 128, width: 64, height: 64), ground: 0xEDEBE8,
                hairs: [0xFBFAF8, 0xD9D6D2, 0xF4F2EE, 0xCFCBC6], count: 170, long: 7, wide: 2.2, lie: -1.2)
            // The chest: warmer and softer than the back.
            fur(
                CGRect(x: 192, y: 128, width: 64, height: 64), ground: 0xA18D79,
                hairs: [0x8B7968, 0xB5A28D, 0x978472, 0xC0AE9A], count: 200, long: 7, wide: 2.2, lie: 1.3)
            for (i, hex) in Self.flats.enumerated() {
                c.setFillColor(color(hex))
                c.fill(CGRect(x: 128 + 16 * (i % 8), y: 192 + 16 * (i / 8), width: 16, height: 16))
            }
        }
        // The front of the face, as the viewer meets it: brow above, the
        // pale of the muzzle and the cheeks below.
        let face = paintPage(width: 128, height: 128) { c in
            c.setLineCap(.round)
            c.setFillColor(color(0x8D7E72))
            c.fill(CGRect(x: 0, y: 0, width: 128, height: 128))
            if let pale = CGGradient(
                colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                colors: [color(0xBCAB97), color(0xB2A08B, 0.8), color(0x8D7E72, 0)] as CFArray, locations: [0, 0.55, 1])
            {
                c.saveGState()
                c.translateBy(x: 64, y: 80)
                c.scaleBy(x: 1.25, y: 1)
                c.drawRadialGradient(pale, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 40, options: [])
                c.restoreGState()
            }
            // Hairs lie away from the nose.
            for _ in 0..<520 {
                let x = chance() * 128, y = chance() * 128
                let away = atan2(y - 66, x - 64) + (chance() - 0.5) * 0.9
                let far = min(1, hypot(x - 64, y - 76) / 46)
                let hairs = far > 0.75 ? [0x66594E, 0xA39584, 0x796C60] : [0xC9BAA6, 0xA39380, 0xD2C5B3]
                c.setStrokeColor(color(hairs[Int(chance() * 3) % 3], 0.6))
                c.setLineWidth(1.5 + chance())
                c.move(to: CGPoint(x: x, y: y))
                c.addLine(to: CGPoint(x: x + cos(away) * 6, y: y + sin(away) * 6))
                c.strokePath()
            }
            // A darker line up the bridge of the nose.
            c.setStrokeColor(color(0x75675B, 0.5))
            c.setLineWidth(5)
            c.move(to: CGPoint(x: 64, y: 8))
            c.addLine(to: CGPoint(x: 64, y: 52))
            c.strokePath()
        }
        return [page, face].compactMap { $0 }
    }

    var grade: Grade {
        var g = Grade()
        g.rim = V4(0.085, 0.078, 0.066, 1)
        g.light = V4(1.7, 1.25, 1.5, 1.15)
        g.tone = V4(1.07, 1.1, 0.35, 1.02)
        return g
    }

    // MARK: Building

    func tune(_ study: inout Quadruped.Study) { QuadrupedFigure.tune(.rabbit, &study) }

    func build(_ mesh: inout Skin, paint: Int) {
        let p = Paints(page: paint)
        if let figure = QuadrupedFigure.loaded(.rabbit) {
            // The model is the whole rabbit, its scut in the rump; only the
            // things of its turns are made here (the carrot on paint + 4, as
            // without it).
            Self.things(&mesh, p)
            buildIndividuality(&mesh, page: paint + 2)
            QuadrupedFigure.bind(&mesh, figure, page: paint + 3)
            AnimalContact.record(mesh, actor: .rabbit, bones: Set(Self.figureBones))
            return
        }
        NaturalAnimalHead.rabbitSkull(&mesh, page: paint + 3)
        AnimalCoat.grow(&mesh, actor: .rabbit, bones: [.head], photographicOnly: false)
        mesh.remove([.earL, .earR, .tail0, .footL, .footR, .handL, .handR])
        Self.ear(&mesh, p, near: true, portrait: paint + 3)
        Self.ear(&mesh, p, near: false, portrait: paint + 3)
        AnimalCoat.grow(
            &mesh, actor: .rabbit, bones: [.earL, .earR, Part.earMidL, Part.earTipL, Part.earMidR, Part.earTipR],
            photographicOnly: false)
        Self.face(&mesh, p, portrait: paint + 3)
        AnimalPaws.build(&mesh, actor: .rabbit, paint: QuadrupedFinish.paw(paint + 5))
        Self.tail(&mesh, p)
        AnimalCoat.grow(&mesh, actor: .rabbit, bones: [.tail0], photographicOnly: false)
        Self.things(&mesh, p)

        buildIndividuality(&mesh, page: paint + 2)
        QuadrupedFinish.limbs(&mesh, actor: .rabbit, page: paint + 5)
        QuadrupedFinish.compact(&mesh)
    }

    /// One ear: a long leaf rolled into a tube at its base, fur behind and
    /// bare skin in the hollow. It is one skin over three bones.
    private static func ear(_ mesh: inout Skin, _ p: Paints, near: Bool, portrait: Int) {
        let sign: Float = near ? 1 : -1
        let open = V(cos(Ear.open), 0, sign * sin(Ear.open))
        let across = V(-sign * sin(Ear.open), 0, cos(Ear.open))
        let bones: [Bone] = near ? [.earL, Part.earMidL, Part.earTipL] : [.earR, Part.earMidR, Part.earTipR]
        let rows = 19, half = 7
        mesh.sheet(page: portrait, rows: rows, columns: 2 * half, round: true) { j, i in
            // From a little inside the skull to the tip.
            let t = -0.07 + 1.07 * Float(j) / Float(rows - 1)
            let u = sat(t)
            let wide = u < 0.5 ? 0.52 + 0.48 * sin(.pi * u) : pow(max(0, cos((u - 0.5) * .pi)), 0.62)
            let cup = mixf(0.024, 0.005, ease(u * 1.15))
            let thick = mixf(0.012, 0.0065, u) * (u > 0.97 ? 0.4 : 1)
            let outside = i < half
            let s = outside ? -1 + 2 * Float(i) / Float(half - 1) : 1 - 2 * Float(i - half) / Float(half - 1)
            let bowl = 1 - s * s
            var at = V(0, Ear.length * t, 0)
            if outside {
                at += across * (Ear.half * wide * s) - open * (cup * bowl + thick)
            } else {
                at += across * (Ear.half * wide * 0.92 * s) - open * (cup * bowl * 0.8)
            }
            let part = u > Ear.tip ? 2 : u > Ear.mid ? 1 : 0
            let rest = V(0, Ear.length * [0, Ear.mid, Ear.tip][part], 0)
            let across = near ? s : -s
            let center = 0.330 - 0.160 * u
            let half = 0.060 * pow(max(0, sin(.pi * (u * 0.87 + 0.09))), 0.8)
            let photoU = center + across * half
            // The back needs a two-dimensional fur patch, not a single
            // photographic scanline stretched across the whole pinna.
            let uv = outside
                ? UV(0.5 + (0.16 + 0.22 * (0.5 + 0.5 * across)) * 0.5, (0.44 + (1 - u) * 0.40) * 0.8)
                : UV(photoU * 0.5, (0.370 - u * 0.345) * 0.8)
            let light: Float = outside ? 1 : mixf(0.7, 1.04, ease(u * 2.4))
            return (bones[part], rest, at, uv, light)
        }
    }

    private static func face(_ mesh: inout Skin, _ p: Paints, portrait: Int) {
        for sign: Float in [1, -1] {
            // A shallow cornea is seated in the furred socket. The brown
            // iris surrounds a large dark pupil, with one small catchlight.
            let turn = Face.socket(sign)
            let at = Face.eye * V(1, 1, sign), r = Face.eyeRadius
            let start = mesh.vertices.count
            mesh.ball(.head, Paint(portrait, 0, 0), at: at,
                radii: V(r * 1.10, r * 1.01, r * 0.23), rot: turn, rings: 10, sides: 20)
            WildPortrait.project(&mesh, actor: .rabbit, page: portrait, from: start)
            mesh.ball(.head, WildPortrait.dark(portrait), at: at,
                radii: V(r, r * 0.88, r * 0.30), rot: turn, rings: 12, sides: 24)
            mesh.ball(.head, Paint(portrait, 0.91, 0.90, gloss: 0.34),
                at: at + turn * V(0, 0, r * 0.23),
                radii: V(r * 0.73, r * 0.68, r * 0.10), rot: turn,
                patch: UV(0.035, 0.045), rings: 10, sides: 24)
            mesh.ball(.head, p.flat(Ink.eye, gloss: 0.48), at: at + turn * V(0, 0, r * 0.32),
                radii: V(r * 0.43, r * 0.47, r * 0.045), rot: turn, rings: 10, sides: 20)
            mesh.ball(.head, p.flat(Ink.glint, light: 0.96),
                at: at + turn * V(-r * 0.22, r * 0.26, r * 0.35),
                radii: V(0.0013, 0.00095, 0.00030), rot: turn, rings: 6, sides: 10)
            // The lid is a cap over the ball that turns down from above,
            // with the dark line of the lashes along its lower edge.
            let lid: Bone = sign > 0 ? Part.lidL : Part.lidR
            let cap = r * 1.09
            let lidStart = mesh.vertices.count
            mesh.sheet(page: p.page, rows: 7, columns: 12, round: true) { j, i in
                let a = Float(j) / 6 * 1.54, b = Float(i) / 12 * 2 * Float.pi
                let unit = V(sin(a) * cos(b), sin(a) * sin(b), cos(a))
                return (lid, .zero, unit * cap, UV(0.25 + 0.05 * unit.x, 0.25 + 0.05 * unit.y), 1.02)
            }
            WildPortrait.project(&mesh, actor: .rabbit, page: portrait, from: lidStart,
                origin: at, axes: turn * rx(-Face.shut))
            let ink = p.flat(Ink.line)
            mesh.sheet(page: p.page, rows: 2, columns: 7, round: false) { j, i in
                let a: Float = j == 0 ? 1.17 : 1.4, b = -Float.pi / 2 + (Float(i) / 6 - 0.5) * 2.2
                let unit = V(sin(a) * cos(b), sin(a) * sin(b), cos(a))
                return (lid, .zero, unit * (cap + 0.0007), ink.at, 1)
            }
        }
        // The muzzle: two pads, the nose between them, the split lip below.
        for sign: Float in [1, -1] {
            let start = mesh.vertices.count
            mesh.ball(
                Part.nose, p.cream(light: 0.86), at: V(0.010, -0.010, sign * 0.019), radii: V(0.024, 0.020, 0.022),
                rot: ry(.pi / 2), patch: UV(0.07, 0.07), rings: 12, sides: 24)
            WildPortrait.project(&mesh, actor: .rabbit, page: portrait, from: start, origin: Face.nose)
            mesh.rod(
                Part.nose, p.flat(Ink.line), from: V(0.034, -0.016, 0), to: V(0.023, -0.024, sign * 0.013),
                radius: 0.0025, sides: 6)
            let root = V(0.012, -0.008, sign * 0.036)
            for tip in [V(-0.045, 0.022, 0.098), V(-0.05, -0.004, 0.106), V(-0.036, -0.03, 0.096)] {
                mesh.rod(
                    Part.nose, p.flat(Ink.whisker, light: 1.05), from: root, to: tip * V(1, 1, sign), radius: 0.00043,
                    end: 0.00010, sides: 5)
            }
        }
        mesh.ball(
            Part.nose, p.flat(Ink.nose, gloss: 0.4), at: V(0.030, 0.010, 0), radii: V(0.009, 0.010, 0.0145), rings: 6,
            sides: 10)
        mesh.rod(
            Part.nose, p.flat(Ink.line), from: V(0.0375, 0.002, 0), to: V(0.034, -0.016, 0), radius: 0.0025, sides: 6)
        // The mouth, for a yawn: the dark of it with the upper teeth, and
        // the lower jaw with the tongue and the lower teeth.
        mesh.ball(Part.maw, p.flat(Ink.maw), radii: V(0.025, 0.021, 0.02), rings: 8, sides: 12)
        for sign: Float in [1, -1] {
            mesh.box(
                Part.maw, p.flat(Ink.tooth, gloss: 0.3), at: V(0.024, 0.008, sign * 0.0055), size: V(0.006, 0.02, 0.009)
            )
        }
        let jawStart = mesh.vertices.count
        mesh.ball(
            Part.jaw, p.cream(light: 0.9), at: V(0.032, -0.008, 0), radii: V(0.038, 0.013, 0.023),
            patch: UV(0.06, 0.03), rings: 12, sides: 24)
        WildPortrait.project(&mesh, actor: .rabbit, page: portrait, from: jawStart, origin: Face.jaw)
        mesh.ball(
            Part.jaw, p.flat(Ink.tongue), at: V(0.03, 0.003, 0), radii: V(0.024, 0.006, 0.013), rings: 6, sides: 10)
        mesh.box(Part.jaw, p.flat(Ink.tooth, gloss: 0.3), at: V(0.06, 0.006, 0), size: V(0.005, 0.014, 0.012))
    }

    /// Long hind feet and small forepaws, each with three toes.
    private static func feet(_ mesh: inout Skin, _ p: Paints) {
        AnimalPaws.build(&mesh, actor: .rabbit, paint: p.cream())
    }

    /// A puff: one ball with smaller ones standing out of it all round.
    private static func tail(_ mesh: inout Skin, _ p: Paints) {
        mesh.ball(.tail0, p.fluff(), at: V(0, 0.004, 0), radii: V(0.054, 0.064, 0.054), patch: UV(0.1, 0.1))
        let tufts: [V] = [
            V(-0.8, 0.5, 0.3), V(-0.75, 0.45, -0.4), V(-0.95, -0.1, 0), V(-0.5, -0.7, 0.45), V(-0.5, -0.65, -0.45),
            V(-0.2, 0.95, 0), V(-0.45, 0.1, 0.9), V(-0.45, 0.1, -0.9), V(0.1, 0.75, 0.6), V(0.1, 0.75, -0.6),
            V(0.0, -0.8, 0.0),
        ]
        for (i, d) in tufts.enumerated() {
            let r: Float = 0.031 + 0.004 * Float(i % 3)
            let way = simd_normalize(d)
            mesh.ball(
                .tail0, p.fluff(light: 0.96 + 0.07 * max(0, way.y)), at: way * V(0.03, 0.039, 0.03) + V(0, 0.004, 0),
                radii: V(repeating: r), patch: UV(0.05, 0.05), rings: 6, sides: 9)
        }
    }

    /// What it handles: a carrot in five lengths with its leaves, clods of
    /// earth, and the ring a thumped foot sends along the ground.
    private static func things(_ mesh: inout Skin, _ p: Paints) {
        let plant = p.page + 4
        for (i, bone) in Part.carrot.enumerated() {
            WildProps.carrot(&mesh, bone: bone, page: plant, section: i, part: Carrot.part, length: Carrot.length)
        }
        WildProps.carrotLeaves(&mesh, bone: Part.leaves, page: plant)
        for (i, bone) in Part.clods.enumerated() {
            mesh.ball(
                bone, p.flat(Ink.dirt, light: i % 2 == 0 ? 1 : 1.25), radii: V(0.021, 0.016, 0.019),
                rot: rz(Float(i) * 0.9), rings: 5, sides: 8)
        }
        // Seen from the side it is a low bar along the ground.
        mesh.lathe(
            Part.ring, p.flat(Ink.dust),
            profile: [(0, 0.070), (0.032, 0.082), (0.040, 0.092), (0.02, 0.102), (0, 0.108)], sides: 24)
    }

    // MARK: Small life

    /// What the face, the ears and the tail are doing, turn or no turn.
    private struct Life {
        /// From open (0) to shut (1). Below 0 they are wide.
        var lids: Float = 0
        /// How hard the nose works.
        var sniff: Float = 0.35
        /// The mouth, from shut to as wide as a yawn.
        var mouth: Float = 0
        /// Each ear, near then far: laid back at the base (forward when
        /// negative), leaned out, turned about itself (the hollow to the
        /// side when positive), folded back along its length, drooped out.
        var back = SIMD2<Float>(0, 0), out = SIMD2<Float>(0, 0), twist = SIMD2<Float>(0, 0)
        var fold = SIMD2<Float>(0, 0), droop = SIMD2<Float>(0, 0)
        /// The tail, lifted.
        var tail: Float = 0

        /// Part of the way from this to another.
        func mixed(_ b: Life, _ w: Float) -> Life {
            var l = self
            l.lids += (b.lids - lids) * w
            l.sniff += (b.sniff - sniff) * w
            l.mouth += (b.mouth - mouth) * w
            l.back += (b.back - back) * w
            l.out += (b.out - out) * w
            l.twist += (b.twist - twist) * w
            l.fold += (b.fold - fold) * w
            l.droop += (b.droop - droop) * w
            l.tail += (b.tail - tail) * w
            return l
        }
    }

    private func idle(_ m: LiveMotion) -> Life {
        var life = Life()
        let t = Float(m.seconds.truncatingRemainder(dividingBy: 4096))
        // A blink every three or four seconds, and heavy lids when tired.
        let k = t * 0.29 + 0.13 * sin(t * 0.37)
        let f = k - floor(k)
        let blink = f < 0.05 ? sin(.pi * f / 0.05) : 0
        life.lids = max(blink, 0.42 * Float(m.tired))
        life.sniff = 0.3 + 0.7 * pow(0.5 + 0.5 * sin(t * 1.3 + 0.7), 3)
        // Now and then one ear turns to listen by itself.
        life.twist.x = 0.55 * pow(sat(0.5 + 0.5 * sin(t * 0.43 + 1.0)), 6)
        life.twist.y = 0.55 * pow(sat(0.5 + 0.5 * sin(t * 0.31 + 2.6)), 6)
        // The ends of the ears are late: behind in a run, down in a crouch,
        // streaming up in a fall.
        let drive = Float(m.pace) * (1 - Float(m.air)) * (1 - Float(m.grip))
        let phase = Float(m.stride.truncatingRemainder(dividingBy: 1024)) * 2 * .pi
        let rising = tanh(Float(m.vertical) * 0.34) * Float(m.air)
        let late =
            0.2 * drive * (0.7 + 0.5 * sin(phase - 2.0)) + 0.3 * max(0, Float(m.load)) + 0.3 * rising
            + 0.2 * Float(m.wobble)
        life.fold = SIMD2(late, late * 0.85)
        life.droop = SIMD2(repeating: 0.1 * Float(m.tired))
        life.tail = 0.5 * pow(sat(0.5 + 0.5 * sin(t * 0.83 + 0.4)), 14) * sin(t * 38) + 0.25 * drive * sin(phase)
        return life
    }

    /// Puts the made parts on the head and the rump, as `life` says.
    private func dress(_ sk: inout Skeleton, _ m: LiveMotion, _ life: Life) {
        let t = Float(m.seconds.truncatingRemainder(dividingBy: 4096))
        let skull = sk.turn(.head)
        for near in [true, false] {
            let sign: Float = near ? 1 : -1
            let i = near ? 0 : 1
            let ear: Bone = near ? .earL : .earR
            let mid = near ? Part.earMidL : Part.earMidR, tip = near ? Part.earTipL : Part.earTipR
            var axes = sk.turn(ear)
            axes = skull * rz(life.back[i]) * rx(sign * life.out[i]) * skull.transpose * axes * ry(-sign * life.twist[i])
            sk.put(ear, at: sk.origin(ear), rot: axes)
            let fold = life.fold[i], droop = sign * life.droop[i]
            sk.attach(mid, to: ear, at: V(0, Ear.length * Ear.mid, 0), rot: rz(fold * 0.45) * rx(droop * 0.45))
            sk.attach(tip, to: mid, at: V(0, Ear.length * (Ear.tip - Ear.mid), 0), rot: rz(fold * 0.55) * rx(droop * 0.55))
        }
        let up = mixf(Face.open, Face.shut, min(1, life.lids)) + 0.4 * max(0, -life.lids)
        for sign: Float in [1, -1] {
            sk.attach(sign > 0 ? Part.lidL : Part.lidR, to: .head, at: Face.eye * V(1, 1, sign), rot: Face.socket(sign) * rx(-up))
        }
        // The nose goes up and down a few times a second, whiskers and all.
        let twitch = sin(t * 43) * life.sniff
        sk.attach(
            Part.nose, to: .head, at: Face.nose + V(0, 0.0035 * twitch, 0), rot: rz(0.09 * twitch),
            scale: V(1, 1 + 0.07 * twitch, 1))
        let wide = sat(life.mouth)
        sk.attach(Part.maw, to: .head, at: Face.maw, scale: V(repeating: wide))
        sk.attach(Part.jaw, to: .head, at: Face.jaw, rot: rz(-0.85 * wide), scale: V(repeating: min(1, wide * 3)))
        sk.attach(.tail0, to: Bone.cloth[0], at: Self.tailSeat, rot: rz(-0.2 - life.tail))
    }

    // MARK: Turns

    /// What a turn has besides the body: things in the paws and on the
    /// ground, and where the whole figure goes when it leaves the ground.
    private struct Extras {
        /// The whole figure: moved by `hop`, turned about the upright by
        /// `yaw` and rolled about its length by `roll`, round `pivot`.
        var hop = V.zero
        var yaw: Float = 0, roll: Float = 0
        var pivot = V.zero
        var ring: (at: V, wide: Float, tall: Float)?
        /// The carrot: where its thick end is, which way it points, how
        /// much of it is left, how big it and its leaves are (0…1), and
        /// how far the leaves swing.
        var carrot: (end: V, turn: Rotation, long: Float, size: Float, leaves: Float, sway: Float)?
        var clods = [(at: V, size: Float, turn: Float)]()
    }

    func direct(_ m: inout LiveMotion) {
        guard let take = Take(m) else { return }
        let w = CGFloat(take.w)
        switch take.name {
        case "binky":
            let leap = Self.leap(take)
            m.air = max(m.air, w * CGFloat(leap.aloft))
            m.vertical += w * (CGFloat(leap.rate * leap.aloft) - m.vertical)
            m.load += w * CGFloat(leap.load)
        case "periscope":
            // It gathers itself before it goes up.
            m.load += w * 0.45 * CGFloat(take.span(0.02, 0.36, soft: 0.14))
        case "flop":
            // The legs give as it comes back onto them.
            let back = take.t - (take.length - 0.42)
            if back > 0 { m.load += w * 0.5 * CGFloat(sin(min(1, back / 0.07) * .pi / 2) * exp(-max(0, back - 0.07) / 0.1)) }
        default: break
        }
    }

    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        defer { finishIndividuality(&sk, m) }
        // Before the props of the turns are placed (the defer above runs last).
        defer {
            if QuadrupedFigure.loaded(.rabbit) != nil {
                settleFigureOnFloor(&sk, contact: 1 - sat(Float(m.air)), whole: m.act?.name == "flop")
            }
        }
        let calm = idle(m)
        guard let take = Take(m), take.w > 0.001 else {
            dress(&sk, m, calm)
            return
        }
        let rig = sk
        var life = calm
        var extras = Extras()
        // The side of the body the viewer sees.
        let side: Float = sk.toViewer.z >= 0 ? 1 : -1
        switch take.name {
        case "periscope": periscope(&sk, take, &life)
        case "binky": binky(&sk, take, &life, &extras, side: side)
        case "thump": thump(&sk, take, &life, &extras, side: side)
        case "wash": wash(&sk, take, &life, side: side)
        case "carrot": carrot(&sk, take, &life, &extras, side: side)
        case "yawn": yawn(&sk, take, &life)
        case "nudge": nudge(&sk, take, &life)
        case "flop": flop(&sk, take, &life, &extras, side: side)
        case "flick": flick(&sk, take, &life, &extras, heading: Float(m.heading))
        default: break
        }
        // Nothing is cut to: the body is only as far into the turn as the
        // turn has hold of it.
        sk.settle(Body.all, toward: rig, by: take.w)
        dress(&sk, m, calm.mixed(life, take.w))
        if let ring = extras.ring {
            sk.put(Part.ring, at: ring.at, scale: V(ring.wide, ring.tall, ring.wide) * take.w)
        }
        if let carrot = extras.carrot {
            for (i, bone) in Part.carrot.enumerated() {
                let left = sat((carrot.long - Float(i) * Carrot.part) / Carrot.part)
                let thick = sat(left * 6) * carrot.size * take.w
                sk.put(
                    bone, at: carrot.end + carrot.turn * V(0, Float(i) * Carrot.part * carrot.size, 0), rot: carrot.turn,
                    scale: V(thick, left * carrot.size * take.w, thick))
            }
            sk.put(Part.leaves, at: carrot.end, rot: carrot.turn * rz(carrot.sway), scale: carrot.leaves * take.w)
        }
        for (bone, clod) in zip(Part.clods, extras.clods) where clod.size > 0.001 {
            sk.put(bone, at: clod.at, rot: rz(clod.turn), scale: clod.size * take.w)
        }
        sk.moveAll(by: extras.hop * take.w, turn: ry(extras.yaw * take.w) * rx(extras.roll * take.w), about: extras.pivot)
        if take.name == "flop" { restFlopContact(&sk, contact: 1 - sat(Float(m.air))) }
    }

    /// Every bone a whole model (QuadrupedFigure) is bound to.
    private static let figureBones = Bone.allCases.filter { !Bone.prop.contains($0) }
    /// The model's trunk, head and ears: what must not go into the floor.
    private static let figureTrunk = Bone.cloth + [.neck, .head, .earL, .earR] + Bone.tail

    /// A model's belly and flank on the floor, not in it: the code rabbit's
    /// measures do not know how deep and wide the model is. Its legs are
    /// left to the turns, so a planted paw is not lifted for them, except
    /// in a flop, all the way to its feet again: the model's long hind legs,
    /// folded low under its hips, kneel into the floor as it gets up.
    private func settleFigureOnFloor(_ sk: inout Skeleton, contact: Float, whole: Bool) {
        guard contact > 0.001 else { return }
        let low = AnimalContact.minimum(sk, actor: .rabbit, bones: whole ? Self.figureBones : Self.figureTrunk)
        guard low.isFinite, low < 0 else { return }
        sk.moveAll(by: V(0, -low * contact, 0))
    }

    /// The belly takes the weight after the roll. Fold each lower leg back
    /// toward its hip or shoulder when the long, now sideways toes meet the
    /// floor; lifting the whole rabbit would leave the belly suspended.
    private func restFlopContact(_ sk: inout Skeleton, contact: Float) {
        guard contact > 0.001 else { return }
        for hind in [true, false] {
            for near in [true, false] {
                let upper: Bone = hind ? (near ? .thighL : .thighR) : (near ? .armL : .armR)
                let lower: Bone = hind ? (near ? .calfL : .calfR) : (near ? .elbowL : .elbowR)
                let last: Bone = hind ? (near ? .shinL : .shinR) : (near ? .wristL : .wristR)
                let paw: Bone = hind ? (near ? .footL : .footR) : (near ? .handL : .handR)
                let axes = sk.basis(paw), turn = sk.turn(paw)
                let scale = V(simd_length(axes.columns.0), simd_length(axes.columns.1), simd_length(axes.columns.2))
                func sole() -> Float {
                    let at = sk.origin(paw)
                    func ball(_ centre: V, _ radii: V) -> Float {
                        let support = V(axes.columns.0.y, axes.columns.1.y, axes.columns.2.y) * radii
                        return (at + axes * centre).y - simd_length(support)
                    }
                    var floor = ball(hind ? V(0.034, -0.0075, 0) : V(0.018, -0.008, 0),
                                     hind ? V(0.074, 0.034, 0.039) : V(0.05, 0.0335, 0.036))
                    let spread: Float = hind ? 0.024 : 0.021
                    for z in [-spread, 0, spread] {
                        floor = min(floor, ball(hind ? V(0.094, -0.021, z) : V(0.058, -0.02, z),
                                                hind ? V(0.024, 0.0195, 0.0145) : V(0.018, 0.017, 0.0125)))
                    }
                    return floor
                }
                let root = sk.origin(upper), knee = sk.origin(lower), ankle = sk.origin(last)
                let lengths = (simd_distance(root, knee), simd_distance(knee, ankle))
                // The underside hip and shoulder tuck into the body as it
                // rolls over them. Their thick fur must not become the new
                // lowest point after the toes have been folded clear.
                let tuck = max(0, (hind ? 0.13 : 0.103) - root.y) * contact
                let bentRoot = root + V(0, tuck, 0)
                var pole = knee - root
                pole.y = max(pole.y, 0.08 * sat(tuck / 0.05))
                // Retain the existing knee/elbow plane and the short hock
                // or wrist, so the correction is a bend rather than a slide.
                for pass in 0..<2 {
                    let lift = max(0, 0.001 - sole()) * contact
                    if lift < 0.0001, pass > 0 || tuck < 0.0001 { break }
                    let ankle = sk.origin(last)
                    let offset = sk.origin(paw) - ankle
                    let reach = sk.limb(upper, lower, from: bentRoot, to: ankle + V(0, lift, 0), pole: pole, lengths: lengths)
                    sk.lay(last, from: reach.end, to: reach.end + offset)
                    sk.put(paw, at: reach.end + offset, rot: turn, scale: scale)
                }
            }
        }
        // The cheek rests beside the belly. The lower ear bends along the
        // floor instead of being driven into it during the first soft thud.
        let headLift = max(0, 0.128 - sk.origin(.head).y) * contact
        sk.move(Body.skull + [Part.earMidL, Part.earMidR, Part.earTipL, Part.earTipR,
                              Part.lidL, Part.lidR, Part.nose, Part.jaw, Part.maw], by: V(0, headLift, 0))
        sk.lay(.neck, from: sk.origin(.neck), to: sk.origin(.head), stretched: true)
        for bones in [[Bone.earL, Part.earMidL, Part.earTipL], [.earR, Part.earMidR, Part.earTipR]] {
            var at = sk.origin(bones[0])
            for (i, bone) in bones.enumerated() {
                let turn = sk.turn(bone)
                let length = Ear.length * [Ear.mid, Ear.tip - Ear.mid, 1 - Ear.tip][i]
                let step = turn * V(0, length, 0)
                var delta = step
                let floor: Float = i == 2 ? 0.025 : 0.04
                let raise = max(0, floor - (at + step).y) * contact
                if raise > 0 {
                    delta.y += raise
                    let flat = V(step.x, 0, step.z)
                    let across = simd_length(flat) > 0.0001 ? simd_normalize(flat) : V(-1, 0, 0)
                    let span = sqrt(max(0, length * length - delta.y * delta.y))
                    delta.x = across.x * span; delta.z = across.z * span
                }
                sk.put(bone, at: at, rot: Skeleton.swing(from: turn * up3, to: delta) * turn)
                at += delta
            }
        }
    }

    /// Up on the haunches, `up` of the way: the hips come down over the
    /// hind feet, which lie flat, and the back rolls up to the chest.
    private func haunches(_ sk: inout Skeleton, up: Float, pelvis: Float, curl: Float, drop: V) {
        guard up > 0.0001 else { return }
        let toes = (sk.origin(.footL), sk.origin(.footR))
        sk.rear(pelvis: pelvis * up, curl: curl * up, shift: drop * up)
        let heel = mixf(Body.heel, 0.16, up)
        sk.hindLeg(true, toe: toes.0, heel: heel, pole: V(1, 0.35 * up, 0.3 * up))
        sk.hindLeg(false, toe: toes.1, heel: heel, pole: V(1, 0.35 * up, -0.3 * up))
    }

    /// Both forepaws held in front of the chest, hanging from the wrists.
    private func tuck(_ sk: inout Skeleton, _ amount: Float, reach: V = V(0.075, -0.15, 0.03)) {
        guard amount > 0.0001 else { return }
        for near in [true, false] {
            let sign: Float = near ? 1 : -1
            let paw = sk.origin(near ? .handL : .handR)
            let goal = sk.origin(near ? .armL : .armR) + reach * V(1, 1, -sign)
            let hand = Rotation(simd_slerp(simd_quatf(eye3), simd_quatf(rz(-1.0)), amount))
            sk.foreLeg(near, paw: mix3(paw, goal, amount), pole: V(-1, -0.4 * amount, 0.5 * sign * amount), hand: hand)
        }
    }

    // MARK: Standing tall

    private func periscope(_ sk: inout Skeleton, _ take: Take, _ life: inout Life) {
        let t = take.t
        let leave = ease((take.length - t - 0.2) / 0.55)
        let rise = take.rise(0.3, 0.85)
        // A little too far up before it settles.
        let up = (rise + 0.06 * sin(.pi * sat((t - 0.7) / 0.55))) * leave
        let skull = sk.turn(.head)
        haunches(&sk, up: up, pelvis: 0.85, curl: 0.62, drop: V(0.02, -0.095, 0))
        tuck(&sk, up)
        // The head stays level and looks about, a breath at a time.
        let scan = take.rise(1.0, 1.5) * leave
        let yaw = 0.62 * sin((t - 1.0) * 1.45) * scan
        let pitch = 0.1 + 0.07 * sin(t * 2.3) * scan
        sk.aimHead(rz(pitch) * ry(-yaw), from: skull, amount: sat(up), shift: V(-0.01, 0.025, 0) * up)
        // The ears stand straight and turn one at a time, like aerials.
        let beat = (t - 1.0) * 2.1
        let turn = SIMD2<Float>(pow(max(0, sin(beat)), 2), pow(max(0, -sin(beat)), 2)) * scan
        life.back = SIMD2(repeating: -0.14 * up)
        life.twist = turn * 1.5 - SIMD2(repeating: 0.25 * up)
        life.out = turn * 0.22
        life.fold = life.fold * (1 - up) - turn * 0.12
        life.lids = mixf(life.lids, -0.8, up)
        life.sniff = mixf(life.sniff, 1, up)
    }

    // MARK: A leap for joy

    /// Two leaps, in seconds: when it leaves the ground, how fast, how far
    /// along the ground it comes down, and how far it turns about in the air.
    private enum Leap {
        static let gravity: Float = 13.4
        static let all: [(at: Float, speed: Float, travel: Float, turns: Float)] = [
            (0.46, 2.95, 0.16, 0), (1.26, 4.05, -0.16, 1),
        ]
        static func flight(_ speed: Float) -> Float { 2 * speed / gravity }
    }

    /// Where the body is in its leaps: how high and how far along, how fast
    /// it is rising, how much of it is in the air, how far its legs have
    /// given, and which leap this is and how far through.
    private static func leap(_ take: Take) -> (
        height: Float, along: Float, rate: Float, aloft: Float, load: Float, index: Int, part: Float
    ) {
        let t = take.t
        var height: Float = 0, along: Float = 0, rate: Float = 0, aloft: Float = 0, load: Float = 0
        var index = -1, part: Float = 0
        for (i, leap) in Leap.all.enumerated() {
            let air = Leap.flight(leap.speed), tau = t - leap.at
            // The legs gather before it, let go at once, and give after it.
            load += (0.75 + 0.2 * Float(i)) * ease((tau + 0.34) / 0.26) * (1 - ease((tau + 0.035) / 0.05))
            let down = tau - air
            if down > 0 {
                load += (0.55 + 0.25 * Float(i)) * sin(min(1, down / 0.06) * .pi / 2) * exp(-max(0, down - 0.06) / 0.13)
                along += leap.travel
            } else if tau > 0 {
                height = leap.speed * tau - 0.5 * Leap.gravity * tau * tau
                rate = leap.speed - Leap.gravity * tau
                along += leap.travel * tau / air
                aloft = ease(tau / 0.06) * ease((air - tau) / 0.07)
                index = i
                part = tau / air
            }
        }
        return (height, along, rate, aloft, load, index, part)
    }

    private func binky(_ sk: inout Skeleton, _ take: Take, _ life: inout Life, _ extras: inout Extras, side: Float) {
        let leap = Self.leap(take)
        // One way round or the other, this time.
        let way: Float = take.seed < 0.5 ? 1 : -1
        extras.hop = V(leap.along, leap.height, 0)
        extras.pivot = V(0, 0.3, 0)
        let skull = sk.turn(.head)
        guard leap.index >= 0 else {
            // Back on the ground, it shakes its ears out.
            let after = take.t - Leap.all[1].at - Leap.flight(Leap.all[1].speed)
            if after > 0.12 {
                let shake = sin(after * 30) * exp(-after / 0.3) * ease((after - 0.12) / 0.1)
                sk.aimHead(skull * rx(0.3 * shake), from: skull, amount: 1)
                life.droop = SIMD2(0.5 * shake, -0.5 * shake)
            }
            return
        }
        let p = leap.part, arc = sin(.pi * p)
        let turns = Leap.all[leap.index].turns
        // The first is a twist out and back, the second goes right round.
        let yaw = turns > 0 ? 2 * .pi * turns * (0.85 * p + 0.15 * ease(p)) : 0.75 * arc
        let roll = (turns > 0 ? 0.35 : 0.5) * sin(2 * .pi * p)
        extras.yaw = way * yaw
        extras.roll = way * roll
        // The hind legs kick out behind at the top of it.
        let kick = ease((p - 0.2) / 0.22) * ease((0.86 - p) / 0.25)
        let hips = (sk.origin(.thighL) + sk.origin(.thighR)) * 0.5
        // A whole model's folded leg kicks out less far, so its skin
        // does not have to stretch from the haunch to the heel.
        let reach: Float = QuadrupedFigure.loaded(.rabbit) == nil ? 1 : 0.6
        for near in [true, false] {
            let sign: Float = near ? 1 : -1
            let foot: Bone = near ? .footL : .footR
            let out = hips + V(-0.29 * reach, 0.06 + 0.04 * sign * way, sign * 0.1 + way * 0.09)
            let turn = Rotation(simd_slerp(simd_quatf(sk.turn(foot)), simd_quatf(rz(-2.1)), kick))
            sk.hindLeg(near, toe: mix3(sk.origin(foot), out, kick), heel: mixf(Body.heel, 0.5, kick), pole: V(1, 0.4, 0), foot: turn, steady: kick)
        }
        // The head goes the other way from the hips.
        sk.aimHead(skull * rx(-way * 0.45 * sin(2 * .pi * p)) * rz(0.15 * arc), from: skull, amount: 1)
        life.lids = mixf(life.lids, -0.8, leap.aloft)
        life.droop = SIMD2(repeating: 0.45 * arc * (turns > 0 ? 1 : 0.5))
        life.out = SIMD2(repeating: 0.2 * arc)
        life.tail += 0.5 * arc
    }

    // MARK: Stamping a hind foot

    private func thump(_ sk: inout Skeleton, _ take: Take, _ life: inout Life, _ extras: inout Extras, side: Float) {
        let t = take.t
        let leave = ease((take.length - t - 0.15) / 0.45)
        let alarm = take.rise(0, 0.16) * leave
        // Three stamps of the foot the viewer can see.
        let beats: [Float] = [0.62, 1.04, 1.62 + 0.25 * take.seed]
        var lift: Float = 0, jolt: Float = 0, ring: Float = -1, struck = -1
        for (i, at) in beats.enumerated() {
            let tau = t - at
            let s = (tau + 0.26) / 0.26
            if s > 0 && s <= 1 { lift = max(lift, (1 - pow(s, 5)) * ease(s / 0.55)) }
            if tau >= 0 {
                jolt += exp(-tau / 0.09) * cos(tau * 34)
                ring = tau
                struck = i
            }
        }
        lift *= leave
        let near = side > 0
        let skull = sk.turn(.head)
        let toes = (sk.origin(.footL), sk.origin(.footR))
        let stamper = near ? toes.0 : toes.1
        // The rump comes up off the foot and is thrown up again by the blow.
        let shoulder = (sk.origin(.armL) + sk.origin(.armR)) * 0.5
        sk.move(Body.upper, turn: rz(-0.12 * lift - 0.06 * jolt * leave), about: V(shoulder.x, 0.1, 0))
        let raised = stamper + V(-0.06, 0.2, 0) * lift
        sk.hindLeg(near, toe: raised, heel: Body.heel - 0.55 * lift, pole: V(1, 0.3 * lift, 0), foot: rz(0.5 * lift))
        sk.hindLeg(!near, toe: near ? toes.1 : toes.0, heel: Body.heel, pole: V(1, 0, 0))
        // It looks straight at whoever did it.
        let glare = take.rise(0.2, 0.5) * leave
        sk.aimHead(skull * ry(-side * 0.8 * glare) * rz(0.16 * alarm + 0.05 * jolt), from: skull, amount: 1)
        life.back = SIMD2(repeating: -0.2 * alarm)
        life.twist = SIMD2(repeating: 0.2 * alarm)
        life.fold = life.fold * (1 - alarm) + SIMD2(repeating: 0.45 * jolt * leave)
        // Wide eyes at first, then narrowed ones.
        life.lids = mixf(life.lids, mixf(-1, 0.3, take.rise(0.35, 0.6)), alarm)
        life.sniff = mixf(life.sniff, 0.1, alarm)
        life.tail += 0.7 * jolt * leave + 0.3 * alarm
        guard struck >= 0 else { return }
        // The blow runs out along the ground, and throws up a little earth.
        let spread = sat(ring / 0.36)
        extras.ring = (V(stamper.x + 0.03, 0.002, stamper.z), 0.55 + 2.3 * (1 - pow(1 - spread, 2)), pow(1 - spread, 1.4))
        for k in 0..<2 {
            let dir: Float = k == 0 ? 1 : -1
            let speed = V(dir * (0.55 + 0.3 * Float(struck % 2)), 1.75 + 0.35 * Float(k), 0.2 * dir)
            let air = 2 * speed.y / Leap.gravity
            let tau = min(ring, air)
            let at = V(stamper.x + 0.03, 0.016, stamper.z) + speed * tau - V(0, 0.5 * Leap.gravity * tau * tau, 0)
            let size = ease(ring / 0.05) * (1 - ease((ring - air) / 0.14))
            extras.clods.append((at, size, ring * 14 * dir))
        }
    }

    // MARK: Washing

    private func wash(_ sk: inout Skeleton, _ take: Take, _ life: inout Life, side: Float) {
        let t = take.t, length = take.length
        let leave = ease((length - t - 0.15) / 0.5)
        let up = take.rise(0.05, 0.55) * leave
        // First the face with both paws, then the ear the viewer can see.
        let middle = 0.55 + 0.46 * (length - 1.7), release = length - 1.05
        let face = take.span(0.5, middle, soft: 0.22) * leave
        let onEar = take.span(middle + 0.05, release - 0.04, soft: 0.2)
        let bent = take.rise(middle + 0.05, middle + 0.42) * (1 - sat((t - release) / 0.07))
        let sprung = t > release ? exp(-(t - release) / 0.2) * sin((t - release) * 23) : 0
        let skull = sk.turn(.head)
        let rest = (sk.origin(.handL), sk.origin(.handR))
        haunches(&sk, up: up, pelvis: 0.72, curl: 0.38, drop: V(0.03, -0.1, 0))
        let stroke = (t - 0.5) * 2 * .pi / 0.4
        let pitch = -0.4 * up + 0.1 * cos(stroke) * face - 0.1 * onEar
        sk.aimHead(rz(pitch) * ry(-side * 0.3 * onEar) * rx(side * 0.3 * onEar), from: skull, amount: sat(up))
        // The ear comes forward and down over the face, and flies back.
        let which = side > 0 ? 0 : 1
        let lean = -0.75 * bent + 0.45 * sprung, hang = 1.75 * bent + 0.3 * sprung
        life.back[which] = lean
        life.out[which] = hang
        life.fold[which] = 0.3 * sprung
        life.droop[which] = 0.35 * bent
        life.twist[which] = -0.4 * bent
        life.back[1 - which] += 0.25 * onEar
        life.lids = mixf(life.lids, 0.85, max(face * (0.5 + 0.5 * cos(stroke)), onEar * 0.6))
        let head = sk.turn(.head), at = sk.origin(.head)
        let ear: Bone = side > 0 ? .earL : .earR
        let along = head * rz(lean) * rx(side * hang) * head.transpose * sk.turn(ear) * up3
        let slide = 0.45 + 0.4 * (0.5 - 0.5 * cos((t - middle) * 2 * .pi / 0.62))
        for near in [true, false] {
            let sign: Float = near ? 1 : -1
            let tucked = sk.origin(near ? .armL : .armR) + V(0.075, -0.15, -0.03 * sign)
            // Down the face from between the ears to the nose, and back clear of it.
            let a = stroke + (near ? 0 : 0.6)
            let clear = 0.014 + 0.024 * max(0, -sin(a))
            let onFace = V(0.119 - 0.047 * cos(a), 0.05 + 0.05 * cos(a), sign * 0.036) + V(0.73, 0.685, 0) * clear
            let onIt = sk.origin(ear) + along * (Ear.length * slide) + V(0.02 * sign, -0.005, side * 0.03)
            var goal = mix3(tucked, at + head * onFace, face)
            goal = mix3(goal, onIt, onEar)
            let busy = max(face, onEar)
            let hand = Rotation(simd_slerp(simd_quatf(eye3), simd_quatf(rz(mixf(-1.0, -2.6, busy))), up))
            sk.foreLeg(
                near, paw: mix3(near ? rest.0 : rest.1, goal, up), pole: V(-1, -0.4 * up, 0.5 * sign * up), hand: hand, steady: up)
        }
    }

    // MARK: A carrot

    private func carrot(_ sk: inout Skeleton, _ take: Take, _ life: inout Life, _ extras: inout Extras, side: Float) {
        let t = take.t, length = take.length
        let leave = ease((length - t - 0.15) / 0.5)
        let up = take.rise(0.05, 0.55) * leave
        let skull = sk.turn(.head)
        let rest = (sk.origin(.handL), sk.origin(.handR))
        haunches(&sk, up: up, pelvis: 0.78, curl: 0.46, drop: V(0.025, -0.1, 0))
        // It is eaten in three goes, with a pause to chew after each, and
        // then the stub and the leaves go in.
        let begin: Float = 1.1, end = length - 1.6
        let q = sat((t - begin) / (end - begin))
        let go = min(2, floor(q * 3)), part = q * 3 - go
        let eaten = q >= 1 ? 1 : (go + sat(part / 0.7)) / 3
        let busy = take.span(begin, end, soft: 0.1)
        let pause = ease((part - 0.7) / 0.07) * ease((1 - part) / 0.07)
        let nibble = busy * (1 - pause)
        let stub = take.rise(end + 0.1, end + 0.4)
        let greens = take.rise(end + 0.45, end + 1.0)
        let chew = max(busy * pause, take.span(end + 0.3, end + 1.25, soft: 0.15))
        let long = Carrot.length - (Carrot.length - Carrot.part) * eaten - Carrot.part * stub
        // The head works at it, and looks up at the viewer while it chews.
        let pitch = -0.2 * up + 0.035 * sin(t * 52) * nibble + 0.12 * chew + 0.03 * sin(t * 27) * chew
        sk.aimHead(rz(pitch) * ry(-side * 0.4 * chew), from: skull, amount: sat(up))
        life.mouth = max(0.14 * nibble * (0.5 + 0.5 * sin(t * 52)), 0.1 * chew * (0.5 + 0.5 * sin(t * 27)))
        life.sniff = mixf(life.sniff, 1, up)
        life.fold += SIMD2(repeating: 0.07 * sin(t * 27) * chew)
        life.lids = mixf(life.lids, 0.35, chew)
        // The carrot comes up from behind the body into both paws.
        let arrive = take.rise(0.5, 1.0)
        let hips = (sk.origin(.thighL) + sk.origin(.thighR)) * 0.5
        let mouth = sk.point(.head, V(0.180, 0.010, 0)) + V(0.03, -0.045, 0) * chew * (1 - stub)
        let bitten = mix3(hips + V(0.03, 0.12, -side * 0.15), mouth, arrive)
        let way = simd_normalize(V(-0.3 - 0.25 * (1 - arrive), 0.95, 0))
        let thick = bitten - way * long
        extras.carrot = (
            thick, Skeleton.swing(from: up3, to: way), long, ease(arrive * 1.6) * leave, ease(arrive * 1.6) * (1 - greens),
            0.22 * sin(t * 6) + 0.2 * sin(t * 27) * chew
        )
        let hold = take.rise(0.55, 1.0) * (1 - take.rise(end + 0.3, end + 0.65))
        let grip = bitten - way * min(max(0.02, long - 0.015), 0.12)
        for near in [true, false] {
            let sign: Float = near ? 1 : -1
            let tucked = sk.origin(near ? .armL : .armR) + V(0.075, -0.15, -0.03 * sign)
            let goal = mix3(tucked, grip + V(0, 0, sign * 0.037), hold)
            let hand = Rotation(simd_slerp(simd_quatf(eye3), simd_quatf(rz(mixf(-1.0, -2.2, hold))), up))
            sk.foreLeg(
                near, paw: mix3(near ? rest.0 : rest.1, goal, up), pole: V(-1, -0.4 * up, 0.5 * sign * up), hand: hand)
        }
    }

    // MARK: A yawn and a doze

    private func yawn(_ sk: inout Skeleton, _ take: Take, _ life: inout Life) {
        let t = take.t, length = take.length
        let leave = ease((length - t - 0.2) / 0.6)
        // A long stretch with the chest down, and the mouth as wide as it goes.
        let bow = take.span(0.15, 2.0, soft: 0.45)
        let wide = take.span(0.75, 1.8, soft: 0.3)
        // Then down into a loaf, where the head keeps dropping off.
        let down = take.rise(2.0, 2.9) * leave
        let cycle = max(0, t - 3.3) / 2.3
        let nod = cycle - floor(cycle)
        let drop = t > 3.3 ? ease(nod / 0.72) * (1 - ease((nod - 0.8) / 0.07)) * leave : 0
        let skull = sk.turn(.head)
        let paws = (sk.origin(.handL), sk.origin(.handR)), toes = (sk.origin(.footL), sk.origin(.footR))
        sk.rear(
            pelvis: -0.42 * bow + 0.2 * down, curl: 0.1 * bow - 0.36 * down,
            shift: V(-0.06 * bow, 0.035 * bow - 0.125 * down, 0))
        let heel = mixf(Body.heel, 0.16, down)
        sk.hindLeg(true, toe: toes.0, heel: heel, pole: V(1, 0.35 * down, 0.3 * down))
        sk.hindLeg(false, toe: toes.1, heel: heel, pole: V(1, 0.35 * down, -0.3 * down))
        sk.foreLeg(true, paw: paws.0, pole: V(-1, 0.5 * down, 0.3 * down))
        sk.foreLeg(false, paw: paws.1, pole: V(-1, 0.5 * down, -0.3 * down))
        let pitch = 0.75 * wide - 0.05 * bow - 0.08 * down - 0.34 * drop
        sk.aimHead(rz(pitch), from: skull, amount: max(bow, down), shift: V(-0.035, -0.015, 0) * down)
        life.mouth = wide
        life.lids = max(life.lids, wide, down * (0.55 + 0.45 * ease(drop * 1.6)))
        life.back = SIMD2(repeating: max(0.9 * wide, 1.25 * down) - 0.2 * drop * (1 - ease(nod / 0.72)))
        life.fold = SIMD2(repeating: 0.3 * wide + 0.2 * down)
        life.sniff = mixf(life.sniff, 0.12, down)
    }

    // MARK: Sniffing at whoever poked it

    private func nudge(_ sk: inout Skeleton, _ take: Take, _ life: inout Life) {
        let t = take.t
        let leave = ease((take.length - t - 0.15) / 0.45)
        let look = take.rise(0.25, 0.7) * leave
        let skull = sk.turn(.head)
        haunches(&sk, up: 0.5 * look, pelvis: 0.85, curl: 0.5, drop: V(0.02, -0.095, 0))
        tuck(&sk, look)
        // Its head goes over to one side and the other, and it bobs twice.
        let tilt = 0.42 * sin((t - 0.6) * 3.3) * take.rise(0.6, 0.9) * leave
        let bob = take.span(1.25, 1.5, soft: 0.11) + take.span(1.7, 1.95, soft: 0.11)
        sk.aimHead(rz(0.12 * look - 0.32 * bob) * rx(tilt), from: skull, amount: look, shift: V(0, 0.02, 0) * look)
        life.back = SIMD2(repeating: -0.2 * look)
        life.twist = SIMD2(repeating: -0.35 * look)
        life.droop = SIMD2(max(0, tilt), max(0, -tilt)) * 1.4
        life.fold += SIMD2(repeating: 0.25 * bob)
        life.lids = mixf(life.lids, -0.6, look)
        life.sniff = mixf(life.sniff, 1.3, look)
    }

    // MARK: Flopping over

    private func flop(_ sk: inout Skeleton, _ take: Take, _ life: inout Life, _ extras: inout Extras, side: Float) {
        let t = take.t, length = take.length
        // It leans the other way, throws itself over, and bounces once.
        let fall = sat((t - 0.42) / 0.3)
        let hit = t - 0.72
        let lean = -0.1 * take.span(0.08, 0.45, soft: 0.15)
        let thud = hit > 0 ? 0.2 * exp(-hit / 0.13) * sin(hit * 24) : 0
        // And rocks before it rolls back onto its feet.
        let rise = length - 1.05
        let rock = 0.14 * take.span(rise - 0.4, rise + 0.02, soft: 0.2)
        let back = sat((t - rise) / 0.6)
        let over: Float = 2.05
        let turned = (over * fall * fall + thud + rock) * (1 - back * back * (3 - 2 * back)) + lean
        let lying = sat(turned / over)
        // The legs fold out of the way as it goes, and lie out afterwards.
        let fold = ease(turned / 0.5)
        let loose = sat(hit / 0.45) * (1 - ease((t - rise + 0.15) / 0.4))
        let twitch = pow(max(0, sin((t - 1.4) * 4.4)), 12) * loose
        let hips = (sk.origin(.thighL) + sk.origin(.thighR)) * 0.5
        let shoulders = (sk.origin(.armL) + sk.origin(.armR)) * 0.5
        for near in [true, false] {
            let sign: Float = near ? 1 : -1
            let foot: Bone = near ? .footL : .footR, paw: Bone = near ? .handL : .handR
            // The legs on top hang a little apart from the ones underneath.
            let top: Float = sign * side > 0 ? 1 : 0
            var toe = mix3(V(0.06, -0.17, 0), V(-0.13 + 0.05 * top, -0.23, 0), loose)
            toe += V(-0.07, -0.03, 0) * twitch * top
            let turn = rz(mixf(-0.2, -0.9, loose) - 0.5 * twitch * top)
            sk.hindLeg(
                near, toe: mix3(sk.origin(foot), hips + toe + V(0, 0, sign * 0.08), fold), heel: mixf(Body.heel, 0.9, fold),
                pole: V(1, 0.2, 0), foot: Rotation(simd_slerp(simd_quatf(eye3), simd_quatf(turn), fold)))
            let reach = mix3(V(0.05, -0.17, 0), V(0.12 - 0.05 * top, -0.21, 0), loose)
            sk.foreLeg(
                near, paw: mix3(sk.origin(paw), shoulders + reach + V(0, 0, sign * 0.085), fold), pole: V(-1, 0, 0),
                hand: Rotation(simd_slerp(simd_quatf(eye3), simd_quatf(rz(-0.7 * loose)), fold)))
        }
        // Flat out, eyes shut, the ears along the ground.
        let skull = sk.turn(.head)
        sk.aimHead(rz(0.12 * loose) * rx(side * 0.25 * loose), from: skull, amount: sat(lying * 1.5))
        life.back = SIMD2(repeating: 1.15 * lying) + SIMD2(repeating: 0.6 * thud)
        life.fold = life.fold + SIMD2(repeating: 0.25 * lying + 0.8 * thud)
        life.lids = max(life.lids, loose * (1 - 0.6 * twitch))
        life.sniff = mixf(life.sniff, 0.2, loose)
        life.tail += 0.6 * twitch
        // The body lies as high as it is thick.
        let c = cos(turned), sn = sin(turned)
        let thick = sqrt(0.155 * 0.155 * c * c + 0.132 * 0.132 * sn * sn)
        extras.pivot = V(0, 0.3, 0)
        extras.roll = -side * turned
        extras.hop = V(0, (thick - 0.3) * ease(turned / 0.9) - 0.02 * max(0, -thud / 0.2) * 0, 0)
    }

    // MARK: Its back to the viewer

    private func flick(_ sk: inout Skeleton, _ take: Take, _ life: inout Life, _ extras: inout Extras, heading: Float) {
        let t = take.t
        // The simulation turns it to the viewer. Turned as far again it has
        // its back to them, and it comes round again before it leaves.
        let away = ease((take.length - t - 0.1) / 0.55)
        extras.yaw = 2 * heading * away
        extras.pivot = V(0, 0.3, 0)
        // Three kicks of both hind feet, back and up.
        let beats: [Float] = [0.85, 1.25, 1.65]
        var kick: Float = 0, thrown: Float = -1, which = -1
        for (i, at) in beats.enumerated() {
            let tau = t - at
            kick = max(kick, ease((tau + 0.1) / 0.1) * ease((0.24 - tau) / 0.2))
            if tau >= 0 { thrown = tau; which = i }
        }
        kick *= away
        let skull = sk.turn(.head)
        let toes = (sk.origin(.footL), sk.origin(.footR))
        let fore: [(upper: Bone, lower: Bone, wrist: Bone, paw: Bone)] = [
            (.armL, .elbowL, .wristL, .handL), (.armR, .elbowR, .wristR, .handR),
        ]
        let supports = fore.map { (paw: sk.origin($0.paw), wrist: sk.origin($0.wrist), turn: sk.turn($0.paw)) }
        let shoulder = (sk.origin(.armL) + sk.origin(.armR)) * 0.5
        // The weight goes onto the forepaws and the rump is thrown up.
        sk.move(Body.upper + [.thighL, .thighR], turn: rz(-0.32 * kick), about: V(shoulder.x, 0.1, 0))
        // Forepaws carry that weight. The shoulders rotate over them;
        // their pads and wrists keep the original ground anchors.
        for (leg, support) in zip(fore, supports) {
            let root = sk.origin(leg.upper)
            let reach = sk.limb(leg.upper, leg.lower, from: root, to: support.wrist, pole: V(-1, 0.2, 0))
            sk.lay(leg.upper, from: root, to: reach.joint, stretched: true)
            sk.lay(leg.lower, from: reach.joint, to: support.wrist, stretched: true)
            sk.lay(leg.wrist, from: support.wrist, to: support.paw, stretched: true)
            sk.put(leg.paw, at: support.paw, rot: support.turn)
        }
        let hips = (sk.origin(.thighL) + sk.origin(.thighR)) * 0.5
        for near in [true, false] {
            let sign: Float = near ? 1 : -1
            let out = hips + V(-0.26, 0.07, sign * 0.1)
            sk.hindLeg(
                near, toe: mix3(near ? toes.0 : toes.1, out, kick), heel: mixf(Body.heel, 0.5, kick), pole: V(1, 0.3 * kick, 0),
                foot: Rotation(simd_slerp(simd_quatf(eye3), simd_quatf(rz(-2.0)), kick)), steady: kick)
        }
        // Then a look back over its shoulder.
        let glance = take.span(2.0, take.length - 0.5, soft: 0.2)
        sk.aimHead(skull * ry(-1.35 * glance) * rx(0.25 * glance), from: skull, amount: 1)
        let cross = take.rise(0.2, 0.5) * away
        life.back = SIMD2(repeating: 0.75 * cross * (1 - glance)) + SIMD2(0, -0.3 * glance)
        life.fold = life.fold + SIMD2(repeating: 0.5 * kick)
        life.lids = mixf(life.lids, 0.4, cross)
        life.tail += 0.9 * kick + 0.4 * cross
        guard which >= 0 else { return }
        // Earth flies at the viewer, bigger as it comes.
        for k in 0..<4 {
            let n = Float(k)
            let spread = (n - 1.5) * 0.55 + 0.2 * Float(which % 2)
            let speed = V(-1.2, 2.5 + 0.35 * Float((k + which) % 3), spread)
            let air = 2 * speed.y / Leap.gravity
            let tau = min(thrown, air)
            let from = V((toes.0.x + toes.1.x) * 0.5 - 0.05, 0.02, (n - 1.5) * 0.05)
            let at = from + speed * tau - V(0, 0.5 * Leap.gravity * tau * tau, 0)
            let size = ease(thrown / 0.05) * (1 - ease((thrown - air + 0.04) / 0.1)) * (1 + 1.3 * tau / air) * away
            extras.clods.append((at, size, thrown * 11 * (n - 1.5)))
        }
    }
}

/// The bones of the body by where they are, and the measures of the rig
/// that the turns go by.
private enum Body {
    static let hind: [Bone] = [.thighL, .thighR, .calfL, .calfR, .shinL, .shinR, .footL, .footR]
    static let fore: [Bone] = [.armL, .armR, .elbowL, .elbowR, .wristL, .wristR, .handL, .handR]
    static let skull: [Bone] = [.head, .earL, .earR]
    static let front: [Bone] = [.neck] + skull + fore
    static let upper: [Bone] = Bone.cloth + front
    static let all: [Bone] = upper + hind
    /// How far the hock stands above the ground behind the toes, as the
    /// rig stands it.
    static let heel: Float = .pi / 2 - 0.26
    /// Where each vertebra is along the back, from its middle, as
    /// `Quadruped` places them for the rabbit.
    static let vertebrae: [Float] = {
        let start: Float = 0.075, end: Float = 0.815, middle: Float = 0.4405, unit: Float = 1.202 * 0.675
        let rings = 73, count = Bone.cloth.count
        var sum = [Float](repeating: 0, count: count), n = sum
        for ring in 0...rings {
            let k = min(count - 1, ring * count / (rings + 1))
            sum[k] += (mixf(start, end, Float(ring) / Float(rings)) - middle) * unit
            n[k] += 1
        }
        return zip(sum, n).map { $0 / max(1, $1) }
    }()
    /// The vertebrae between hip and shoulder, and all that each carries.
    static let loin = 4...12
    static let carried: [[Bone]] = Bone.cloth.indices.map { Array(Bone.cloth[$0...]) + front }
}

extension Skeleton {
    /// Part of the way back to what the rig made of these bones.
    fileprivate mutating func settle(_ bones: [Bone], toward rig: Skeleton, by w: Float) {
        guard w < 0.9995 else { return }
        func parts(_ j: JointTransform) -> (turn: simd_quatf, size: V)? {
            let x = V(j.x.x, j.x.y, j.x.z), y = V(j.y.x, j.y.y, j.y.z), z = V(j.z.x, j.z.y, j.z.z)
            let size = V(simd_length(x), simd_length(y), simd_length(z))
            guard size.x > 1e-6, size.y > 1e-6, size.z > 1e-6 else { return nil }
            return (simd_quatf(Rotation(columns: (x / size.x, y / size.y, z / size.z))), size)
        }
        for bone in bones {
            let a = rig.joints[bone.rawValue], b = joints[bone.rawValue]
            guard let from = parts(a), let to = parts(b) else { continue }
            let r = Rotation(simd_slerp(from.turn, to.turn, w))
            let size = from.size + (to.size - from.size) * w
            var j = b
            j.x = V4(r.columns.0 * size.x, 0)
            j.y = V4(r.columns.1 * size.y, 0)
            j.z = V4(r.columns.2 * size.z, 0)
            j.origin = V4(a.position + (b.position - a.position) * w, a.origin.w + (b.origin.w - a.origin.w) * w)
            joints[bone.rawValue] = j
        }
    }

    /// Tilts everything ahead of the hips up by `pelvis`, rolls the back up
    /// by `curl` more between hip and shoulder, and moves the lot by
    /// `shift`. The hind legs are left where they were.
    fileprivate mutating func rear(pelvis: Float, curl: Float, shift: V = .zero) {
        let hips = (origin(.thighL) + origin(.thighR)) * 0.5
        move(Body.upper, turn: rz(pelvis), about: hips)
        if abs(curl) > 0.0001 {
            let step = rz(curl / Float(Body.loin.count))
            for k in Body.loin {
                move(Body.carried[k], turn: step, about: point(Bone.cloth[k], V(Body.vertebrae[k], 0, 0)))
            }
        }
        move(Body.upper + [.thighL, .thighR], by: shift)
    }

    /// A hind leg from its hip to toes at `toe`. `heel` is how far the hock
    /// stands up behind them, from flat on the ground (0) to upright.
    fileprivate mutating func hindLeg(_ near: Bool, toe: V, heel: Float, pole: V, foot: Rotation = eye3, steady: Float = 0) {
        let thigh: Bone = near ? .thighL : .thighR, calf: Bone = near ? .calfL : .calfR
        let shin: Bone = near ? .shinL : .shinR, paw: Bone = near ? .footL : .footR
        let ankle = toe + foot * V(-cos(heel), sin(heel), 0) * rests[shin.rawValue]
        let bend = steady > 0 ? rabbitBend(pole, from: origin(thigh), to: ankle, restEnd: origin(shin), restJoint: origin(calf), amount: steady) : pole
        let reach = limb(thigh, calf, from: origin(thigh), to: ankle, pole: bend)
        let end = reach.end + (toe - ankle)
        lay(shin, from: reach.end, to: end)
        put(paw, at: end, rot: foot)
    }

    /// A foreleg from its shoulder to a paw at `paw`, turned as `hand`.
    fileprivate mutating func foreLeg(_ near: Bool, paw: V, pole: V, hand: Rotation = eye3, steady: Float = 0) {
        let arm: Bone = near ? .armL : .armR, elbow: Bone = near ? .elbowL : .elbowR
        let wrist: Bone = near ? .wristL : .wristR, pad: Bone = near ? .handL : .handR
        let joint = paw + hand * V(-0.072, 0.997, 0) * rests[wrist.rawValue]
        let bend = steady > 0 ? rabbitBend(pole, from: origin(arm), to: joint, restEnd: origin(wrist), restJoint: origin(elbow), amount: steady) : pole
        let reach = limb(arm, elbow, from: origin(arm), to: joint, pole: bend)
        let end = reach.end + (paw - joint)
        lay(wrist, from: reach.end, to: end)
        put(pad, at: end, rot: hand)
    }

    /// Carry the resting knee/elbow plane through the changing reach with
    /// the shortest rotation. Projecting a fixed pole through the same path
    /// instead crosses a singularity and swaps branches. Endpoints and the
    /// segment lengths stay exact; only the folding plane is transported.
    private func rabbitBend(_ pole: V, from a: V, to b: V, restEnd: V, restJoint: V, amount: Float) -> V {
        let source = restEnd - a, target = b - a
        guard simd_length_squared(source) > 1e-10, simd_length_squared(target) > 1e-10 else { return pole }
        let from = simd_normalize(source), to = simd_normalize(target)
        let bend = restJoint - (a + restEnd) * 0.5
        let across = bend - from * simd_dot(bend, from)
        guard simd_length_squared(across) > 1e-10 else { return pole }
        let carried = Self.swing(from: from, to: to) * simd_normalize(across)
        return mix3(simd_normalize(pole), carried, ease(amount / 0.20))
    }

    /// Turns the skull, ears and all, `amount` of the way from `rest` to
    /// `target`, both in the body's axes, moves it by `shift`, and brings
    /// the neck after it.
    fileprivate mutating func aimHead(_ target: Rotation, from rest: Rotation, amount: Float, shift: V = .zero) {
        let wanted = Rotation(simd_slerp(simd_quatf(rest), simd_quatf(target), sat(amount)))
        move(Body.skull, by: shift, turn: wanted * turn(.head).transpose, about: origin(.head))
        lay(.neck, from: origin(.neck), to: origin(.head), stretched: true)
    }
}

// MARK: - A skin over several bones

extension Skin {
    /// A sheet of points, `rows` by `columns`, closed round its columns when
    /// `round`. Each point says which bone it is on, where that bone is in
    /// the space the points are given in, its place on `page` and a gain on
    /// its colour. Neighbours on different bones are still joined, so the
    /// sheet bends where the bones do.
    fileprivate mutating func sheet(
        page: Int, rows: Int, columns: Int, round: Bool, finish: Float = 0,
        _ at: (Int, Int) -> (bone: Bone, rest: V, p: V, uv: UV, light: Float)
    ) {
        let swatch = self[page]
        var grid = [(bone: Bone, rest: V, p: V, uv: UV, light: Float)]()
        grid.reserveCapacity(rows * columns)
        for j in 0..<rows {
            for i in 0..<columns { grid.append(at(j, i)) }
        }
        func point(_ j: Int, _ i: Int) -> V {
            let row = min(rows - 1, max(0, j))
            let column = round ? (i + columns) % columns : min(columns - 1, max(0, i))
            return grid[row * columns + column].p
        }
        let base = UInt32(vertices.count)
        for j in 0..<rows {
            for i in 0..<columns {
                let s = grid[j * columns + i]
                let along = point(j + 1, i) - point(j - 1, i)
                var n = simd_cross(point(j, i + 1) - point(j, i - 1), along)
                if simd_length_squared(n) < 1e-14 { n = along }
                if simd_length_squared(n) < 1e-14 { n = front3 }
                let local = s.p - s.rest
                regions[s.bone.rawValue].add(local)
                let uv = swatch.tex(s.uv)
                vertices.append(
                    MeshPoint(
                        point: V4(local, Float(s.bone.rawValue)), normal: V4(simd_normalize(n), s.light),
                        uv: V4(uv.x, uv.y, -1, finish)))
            }
        }
        let n = UInt32(columns)
        for j in 0..<(rows - 1) {
            for i in 0..<(round ? columns : columns - 1) {
                let a = base + UInt32(j * columns + i), b = base + UInt32(j * columns + (i + 1) % columns)
                indices.append(contentsOf: [a, b, a + n, b, b + n, a + n])
            }
        }
    }
}

// MARK: - Personal prop work
extension RabbitCast {
    private static let individualityColors = Swatches([
        0xE6C992, 0x426B73, 0x70AEB3, 0x628A41, 0xAC753E, 0xF3EFE0, 0x4D392C, 0xCF7861,
    ])
    func pages() -> [CGImage] {
        if let figure = QuadrupedFigure.loaded(.rabbit) {
            return individualityBasePages() + [Self.individualityColors.page(), figure.page, WildProps.page()].compactMap { $0 }
        }
        return individualityBasePages() + [Self.individualityColors.page(), WildPortrait.page(.rabbit), WildProps.page()].compactMap { $0 } + QuadrupedFinish.pages(.rabbit)
    }
    /// Keep the face details together, including the lids and whiskers already fitted.
    private func individualityLook(_ sk: inout Skeleton, pitch: Float, yaw: Float = 0, w: Float) {
        sk.move(
            [.head, .earL, .earR, .prop0, .prop1, .prop2, .prop3, .prop4, .prop5, .prop6, .prop7, .prop21],
            turn: ry(yaw * w) * rz(pitch * w), about: sk.origin(.head))
    }

    /// Solve the reach with the rig's actual segment lengths.
    @discardableResult private func individualityHand(
        _ sk: inout Skeleton, near: Bool, to target: V, w: Float, angle: Float = 0
    ) -> V {
        let upper: Bone = near ? .armL : .armR, lower: Bone = near ? .elbowL : .elbowR
        let hand: Bone = near ? .handL : .handR
        let old = sk.origin(hand), oldTurn = sk.turn(hand)
        let wrist: Bone = near ? .wristL : .wristR
        let offset = old - sk.origin(wrist)
        let goal = mix3(old, target, sat(w)) - offset
        let shoulder = sk.origin(upper)
        let bend = sk.origin(lower) - (shoulder + old) * 0.5
        let pole = simd_length_squared(bend) > 1e-8 ? simd_normalize(bend) : V(-1, 0, near ? 0.2 : -0.2)
        let reach = sk.limb(upper, lower, from: shoulder, to: goal, pole: pole)
        let end = reach.end + offset
        sk.lay(wrist, from: reach.end, to: end, stretched: true)
        sk.put(hand, at: end, rot: rz(angle * w) * oldTurn)
        return end
    }

    private func buildIndividuality(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(n, on: page, gloss: gloss) }

        // Nested, crossing grass fibres leave a little hollow visible in profile.
        for row in 0..<3 {
            for k in 0..<18 {
                let a = Float(k) * 2 * .pi / 18, b = Float(k + 1) * 2 * .pi / 18
                let r: Float = 0.10 + Float(row) * 0.012, y = 0.008 + Float(row) * 0.014
                mesh.rod(
                    .prop22, ink(k % 2 == 0 ? 0 : 3), from: V(r * cos(a), y, r * 0.7 * sin(a)),
                    to: V(r * cos(b), y, r * 0.7 * sin(b)), radius: 0.0035, sides: 5)
            }
        }
        for k in 0..<5 {
            let f = Float(k)
            mesh.rod(
                .prop23, ink(k % 2 == 0 ? 3 : 0), from: V(-0.08, 0, f * 0.007),
                to: V(0.08, 0.015 * sin(f), f * 0.007), radius: 0.0025, end: 0.0008, sides: 5)
        }

    }
    private func finishIndividuality(_ sk: inout Skeleton, _ m: LiveMotion) {
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        guard a.name == "grassNest" else { return }
        let work = a.during(0.05, 0.94, soft: 0.10)
        let nest = V(0.39, 0.006, -side * 0.025)
        let beat = a.beat(1.45, from: 0.45)
        let phase = beat.part
        let pick = ease(sat(phase / 0.23)), drop = ease(sat((phase - 0.47) / 0.25))
        let bow = sin(.pi * sat(phase / 0.78)) * a.during(0.12, 0.82)
        individualityLook(&sk, pitch: -0.52 * bow, w: w)
        let mouth = sk.point(.head, (QuadrupedFigure.lips(.rabbit) ?? V(0.13, -0.045, 0)) + V(0, 0, side * 0.02))
        let loose = V(0.28, 0.012, side * 0.13)
        let straw = mix3(mix3(loose, mouth, pick), nest + V(0, 0.04, 0), drop)
        sk.put(.prop22, at: nest, scale: V(1, 0.4 + 0.6 * a.ramp(0.12, 0.82), 1) * (work * w))
        sk.put(.prop23, at: straw, rot: ry(0.25 * sin(a.t * 3)), scale: work * w * a.during(0.08, 0.84))
        // Release the placed grass and return before the next pick-up beat.
        // A latched drop weight otherwise jumps straight from one to zero.
        let returnPaw = 1 - ease((phase - 0.76) / 0.22)
        individualityHand(&sk, near: near, to: nest + V(-0.03, 0.035, side * 0.035), w: work * w * drop * returnPaw)
        // The long ears follow the pull with a small, delayed spring.
        sk.swivel(.earL, rz(0.06 * sin(a.t * 6 - 0.3) * bow * w))
        sk.swivel(.earR, rz(0.04 * sin(a.t * 6 - 0.6) * bow * w))

    }
}
