import CoreGraphics
import Foundation
import LoopCore
import simd

/// The fox: what it has besides the rig it shares, and how each of its
/// turns (LoopCore/Antics/Fox.swift) looks. See Cast.swift.
///
/// Its rig is `Quadruped`. The head the rig lofts from two photographs is
/// taken away and made again here as a solid: a skull that narrows to a
/// muzzle, a lower jaw that opens, ears that are cups, eyes with lids. The
/// spare bones carry the jaw, the tongue, the eyes and their lids, and the
/// things its turns need: a toy mouse, clods of earth, a puff of breath.
struct FoxCast: CastMember {
    // MARK: Spare bones

    private static let jaw = Bone.prop0, tongue = Bone.prop1
    /// Near side first (the side at +z), then far.
    private static let eyes: [Bone] = [.prop2, .prop3]
    private static let upperLids: [Bone] = [.prop4, .prop5], lowerLids: [Bone] = [.prop6, .prop7]
    private static let toy = Bone.prop8
    private static let clods: [Bone] = [.prop9, .prop10, .prop11, .prop12, .prop13, .prop14, .prop15, .prop16]
    private static let drops: [Bone] = [.prop17, .prop18, .prop19, .prop20]

    // MARK: The shape of the head

    /// One cross section of the head, in the head's own axes: how far along
    /// the muzzle it is, how high and how low it reaches, how wide it is,
    /// and at what height it is widest.
    private struct Ring {
        var x: Float
        /// Top, bottom, half the width, the height of the widest place.
        var m: V4
        init(_ x: Float, _ top: Float, _ bottom: Float, _ wide: Float, _ mid: Float) {
            self.x = x; m = V4(top, bottom, wide, mid)
        }
        /// A point of its outline: 0 is the top, a quarter turn the near
        /// side, half a turn the underside.
        func at(_ angle: Float) -> V {
            let c = cos(angle), s = sin(angle)
            // Squarer than an ellipse: a broad brow and flat cheeks.
            let rise = c < 0 ? -pow(-c, 0.90) : pow(c, 0.84)
            let y = m.w + (c >= 0 ? m.x - m.w : m.w - m.y) * rise
            // Below its widest place it narrows quickly, to a V.
            let flat = pow(abs(s), c < 0 ? 1.45 : 0.88) * (s < 0 ? -1 : 1)
            return V(x, y, max(0.0004, m.z) * flat)
        }
    }

    /// From the back of the skull, inside the neck, to under the nose.
    private static let skull: [Ring] = [
        Ring(-0.098, 0.044, -0.014, 0.010, 0.015), Ring(-0.078, 0.073, -0.040, 0.064, 0.016),
        Ring(-0.042, 0.094, -0.056, 0.088, 0.018), Ring(-0.005, 0.108, -0.064, 0.098, 0.020),
        Ring(0.035, 0.119, -0.066, 0.106, 0.020), Ring(0.075, 0.120, -0.060, 0.103, 0.018),
        Ring(0.110, 0.110, -0.050, 0.091, 0.013), Ring(0.135, 0.095, -0.035, 0.077, 0.008),
        Ring(0.158, 0.071, -0.021, 0.059, 0.011),
        Ring(0.180, 0.055, -0.022, 0.052, 0.010), Ring(0.203, 0.043, -0.025, 0.044, 0.005),
        Ring(0.226, 0.028, -0.025, 0.036, -0.001), Ring(0.244, 0.015, -0.022, 0.028, -0.005),
        Ring(0.255, -0.001, -0.013, 0.008, -0.007),
    ]
    /// The lower jaw, closed, in the same axes.
    private static let mandible: [Ring] = [
        Ring(0.086, -0.022, -0.040, 0.012, -0.031), Ring(0.108, -0.015, -0.047, 0.049, -0.027),
        Ring(0.140, -0.012, -0.044, 0.046, -0.024), Ring(0.165, -0.011, -0.041, 0.038, -0.023),
        Ring(0.190, -0.011, -0.038, 0.031, -0.023), Ring(0.212, -0.012, -0.033, 0.025, -0.022),
        Ring(0.229, -0.014, -0.028, 0.018, -0.022), Ring(0.238, -0.018, -0.024, 0.005, -0.022),
    ]
    /// Where the jaw turns, and the tip of the nose.
    private static let hinge = V(0.104, -0.020, 0), noseTip = V(0.258, -0.004, 0)

    private static func ring(_ table: [Ring], at x: Float) -> Ring {
        let first = table[0], last = table[table.count - 1]
        if x <= first.x { return first }
        if x >= last.x { return last }
        var i = 0
        while i < table.count - 2 && table[i + 1].x < x { i += 1 }
        let a = table[i], b = table[i + 1]
        let before = table[max(0, i - 1)], after = table[min(table.count - 1, i + 2)]
        let h = b.x - a.x
        let ma = (b.m - before.m) / (b.x - before.x) * h, mb = (after.m - a.m) / (after.x - a.x) * h
        let t = (x - a.x) / h, t2 = t * t, t3 = t2 * t
        let p0 = a.m * (2 * t3 - 3 * t2 + 1) + ma * (t3 - 2 * t2 + t)
        let p1 = b.m * (3 * t2 - 2 * t3) + mb * (t3 - t2)
        var out = Ring(x, 0, 0, 0, 0)
        out.m = p0 + p1
        return out
    }

    /// A smooth line through a few values.
    private static func line(_ knots: [(Float, Float)], _ x: Float) -> Float {
        guard let first = knots.first, let last = knots.last else { return 0 }
        if x <= first.0 { return first.1 }
        if x >= last.0 { return last.1 }
        var i = 0
        while i < knots.count - 2 && knots[i + 1].0 < x { i += 1 }
        let a = knots[i], b = knots[i + 1]
        return mixf(a.1, b.1, ease((x - a.0) / (b.0 - a.0)))
    }

    /// The eye on the near side: where the middle of the ball is, and its
    /// axes (across from the inner corner to the outer, up, and out along
    /// the line of sight). The far one is its mirror image.
    private static let eyeRadius: Float = 0.0175, headSize: Float = 1.12
    /// The head as it is drawn: the model's at its own size.
    private static var drawnHead: Float { QuadrupedFigure.loaded(.fox) == nil ? headSize : 1 }
    private static let socket: (at: V, axes: Rotation) = {
        let x: Float = 0.151, angle: Float = 0.98
        let surface = ring(skull, at: x).at(angle)
        let out = simd_normalize(V(0.63, 0.20, 0.75))
        // Slanted: the outer corner sits higher than the inner one.
        var across = simd_normalize(simd_cross(up3, out))
        across = rot(out, -0.34) * across
        let up = simd_cross(out, across)
        return (surface + out * 0.0012, Rotation(columns: (across, up, out)))
    }()
    private static func mirrored(_ p: V) -> V { V(p.x, p.y, -p.z) }
    private static func mirrored(_ r: Rotation) -> Rotation {
        Rotation(columns: (-mirrored(r.columns.0), mirrored(r.columns.1), mirrored(r.columns.2)))
    }

    // MARK: Paint

    /// Places on the one painted page, in pixels of 512.
    private enum Sheet {
        static let size: CGFloat = 512
        static let head = CGRect(x: 8, y: 8, width: 384, height: 256)
        static let jaw = CGRect(x: 8, y: 288, width: 192, height: 96)
        static let earBack = CGRect(x: 404, y: 8, width: 44, height: 160)
        static let earInside = CGRect(x: 460, y: 8, width: 44, height: 160)
        static let eye = CGRect(x: 408, y: 184, width: 64, height: 64)
        static let lid = CGRect(x: 484, y: 184, width: 16, height: 64)
        /// Flat colours, in cells of 32 from here.
        static let flat = CGPoint(x: 216, y: 288)
        static let colors: [Int] = [
            0x17100E, 0x2A1E1B, 0xE98A93, 0x3E1418, 0xF4EEE2, 0xDDD5C9, 0xC07C3D, 0x6C93B5,
            0xE7A3A8, 0x5B4334, 0x7A5A41, 0xD6E6F2, 0x3A2A22, 0x9C6A3A, 0x4F7090, 0xFFFFFF,
        ]
        static func uv(_ rect: CGRect, _ u: Float, _ v: Float) -> UV {
            UV(Float(rect.minX) + u * Float(rect.width), Float(rect.minY) + v * Float(rect.height)) / Float(size)
        }
    }
    /// The flat colours by name.
    private enum Ink: Int {
        case nose, lip, tongue, gullet, tooth, ruff, fur, toy, toyPink, earth, clay, breath, whisker, bark, toyDark, white
    }
    private static func ink(_ ink: Ink, on page: Int, gloss: Float = 0, glow: Float = 0, light: Float = 1) -> Paint {
        let i = ink.rawValue
        let x = Float(Sheet.flat.x) + (Float(i % 8) + 0.5) * 32, y = Float(Sheet.flat.y) + (Float(i / 8) + 0.5) * 32
        return Paint(page, x / Float(Sheet.size), y / Float(Sheet.size), gloss: gloss, glow: glow, light: light)
    }

    private struct Dice {
        var state: UInt64
        mutating func roll() -> CGFloat {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return CGFloat((state >> 33) & 0xFFFFFF) / CGFloat(0x1000000)
        }
    }
    private static func color(_ hex: Int, gain: CGFloat = 1, alpha: CGFloat = 1) -> CGColor {
        CGColor(
            srgbRed: min(1, CGFloat(hex >> 16 & 255) / 255 * gain), green: min(1, CGFloat(hex >> 8 & 255) / 255 * gain),
            blue: min(1, CGFloat(hex & 255) / 255 * gain), alpha: alpha)
    }
    private static func mixed(_ a: Int, _ b: Int, _ t: CGFloat) -> Int {
        let k = min(1, max(0, t))
        func part(_ shift: Int) -> Int {
            let x = CGFloat(a >> shift & 255), y = CGFloat(b >> shift & 255)
            return Int((x + (y - x) * k).rounded()) << shift
        }
        return part(16) | part(8) | part(0)
    }

    /// Where the white of the cheeks and the muzzle begins, as a part of
    /// the way round from the top of the head to its underside.
    private static func whiteFrom(_ x: Float) -> Float {
        line(
            [
                (-0.05, 0.70), (0.0, 0.68), (0.05, 0.62), (0.09, 0.60), (0.13, 0.61), (0.155, 0.60), (0.18, 0.55),
                (0.21, 0.46), (0.235, 0.37), (0.252, 0.27),
            ], x)
    }

    private func individualityBasePages() -> [CGImage] {
        let page = paintPage(width: Int(Sheet.size), height: Int(Sheet.size)) { c in
            var dice = Dice(state: 0x5EED_F0C5)
            c.setLineCap(.round)
            Self.paintHead(c, &dice)
            Self.paintJaw(c, &dice)
            Self.paintEars(c, &dice)
            Self.paintEye(c)
            // The lid: dark along its edge, fur behind it.
            let lid = Sheet.lid
            for row in 0..<Int(lid.height) {
                let t = CGFloat(row) / lid.height
                let tone = Self.mixed(0x21140F, 0xBD7B40, (t - 0.10) / 0.22)
                c.setFillColor(Self.color(tone))
                c.fill(CGRect(x: lid.minX - 6, y: lid.minY + CGFloat(row), width: lid.width + 12, height: 1.5))
            }
            for (i, hex) in Sheet.colors.enumerated() {
                c.setFillColor(Self.color(hex))
                c.fill(
                    CGRect(
                        x: Sheet.flat.x + CGFloat(i % 8) * 32, y: Sheet.flat.y + CGFloat(i / 8) * 32, width: 32,
                        height: 32))
            }
        }
        return page.map { [$0] } ?? []
    }

    /// The coat of the head, unrolled: along the page from the back of the
    /// skull to the nose, down the page from the top of the head round one
    /// side to the underside. Both sides wear the same picture.
    private static func paintHead(_ c: CGContext, _ dice: inout Dice) {
        let r = Sheet.head, bleed: CGFloat = 7
        let x0 = skull[0].x, x1 = skull[skull.count - 1].x
        c.saveGState()
        c.clip(to: r.insetBy(dx: -bleed, dy: -bleed))
        c.setFillColor(color(0xB07238))
        c.fill(r.insetBy(dx: -bleed, dy: -bleed))
        func coat(_ x: Float, _ v: Float, _ noise: Float) -> Int {
            let edge = whiteFrom(x)
            if v > edge + noise * 0.07 {
                // Greyer under the chin and the throat, out of the light.
                return mixed(0xECE6DC, 0xCFC6BA, CGFloat((v - 0.78) / 0.2))
            }
            var tone = mixed(0xA4622E, 0xBC7E46, CGFloat((v - 0.04) / 0.42))
            // Paler where the orange runs out into the white.
            tone = mixed(tone, 0xCFA070, CGFloat((v - edge + 0.16) / 0.2))
            // The top of the muzzle goes brown toward the nose.
            let bridge = CGFloat(ease((x - 0.175) / 0.07) * ease((0.5 - v) / 0.3))
            tone = mixed(tone, 0x8E5630, bridge * 0.7)
            // And the nape matches the neck it grows out of.
            return mixed(tone, 0x9C5F2C, CGFloat(ease((0.03 - x) / 0.07)) * 0.75)
        }
        for _ in 0..<5200 {
            let px = r.minX - bleed + dice.roll() * (r.width + 2 * bleed)
            let py = r.minY - bleed + dice.roll() * (r.height + 2 * bleed)
            let x = x0 + Float((px - r.minX) / r.width) * (x1 - x0)
            let v = Float((py - r.minY) / r.height)
            let tone = coat(x, v, Float(dice.roll() * 2 - 1))
            let length = 7 + 12 * dice.roll()
            let slope = 0.35 * CGFloat(v - 0.35) + 0.5 * (dice.roll() - 0.5)
            c.setStrokeColor(color(tone, gain: 0.82 + 0.34 * dice.roll(), alpha: 0.9))
            c.setLineWidth(2.0 + 2.2 * dice.roll())
            c.move(to: CGPoint(x: px, y: py))
            c.addLine(to: CGPoint(x: px - length, y: py + length * slope))
            c.strokePath()
        }
        func spot(_ x: Float, _ v: Float) -> CGPoint {
            CGPoint(x: r.minX + CGFloat((x - x0) / (x1 - x0)) * r.width, y: r.minY + CGFloat(v) * r.height)
        }
        // The roof of the mouth and the black lip along it.
        let lips = CGMutablePath()
        lips.move(to: spot(0.128, 1.05))
        lips.addLine(to: spot(0.140, 0.93))
        lips.addLine(to: spot(0.152, 0.87))
        lips.addLine(to: spot(0.235, 0.86))
        lips.addLine(to: spot(0.262, 0.90))
        lips.addLine(to: spot(0.262, 1.05))
        lips.closeSubpath()
        c.addPath(lips)
        c.setFillColor(color(0x231614))
        c.fillPath()
        let roof = CGMutablePath()
        roof.move(to: spot(0.150, 1.05))
        roof.addLine(to: spot(0.160, 0.94))
        roof.addLine(to: spot(0.240, 0.94))
        roof.addLine(to: spot(0.250, 1.05))
        roof.closeSubpath()
        c.addPath(roof)
        c.setFillColor(color(0x6B2C30))
        c.fillPath()
        // Dark round the eye, drawn out at both corners: toward the nose
        // and up toward the ear.
        let eye = spot(0.151, 0.98 / .pi)
        c.saveGState()
        c.translateBy(x: eye.x, y: eye.y)
        c.rotate(by: -0.42)
        c.setFillColor(color(0x24160F, alpha: 0.92))
        c.fillEllipse(in: CGRect(x: -31, y: -15, width: 62, height: 30))
        c.restoreGState()
        c.setStrokeColor(color(0x4A2C18, alpha: 0.55))
        c.setLineWidth(5)
        c.move(to: CGPoint(x: eye.x + 22, y: eye.y + 9))
        c.addQuadCurve(to: spot(0.222, 0.47), control: spot(0.19, 0.44))
        c.strokePath()
        c.setStrokeColor(color(0x4A2C18, alpha: 0.5))
        c.setLineWidth(4)
        c.move(to: CGPoint(x: eye.x - 24, y: eye.y - 10))
        c.addLine(to: CGPoint(x: eye.x - 44, y: eye.y - 20))
        c.strokePath()
        // Where the whiskers grow.
        c.setFillColor(color(0x5A4A42, alpha: 0.8))
        for (x, v) in [(0.214, 0.56), (0.226, 0.53), (0.238, 0.50), (0.220, 0.64), (0.232, 0.61)] as [(Float, Float)] {
            let p = spot(x, v)
            c.fillEllipse(in: CGRect(x: p.x - 2, y: p.y - 2, width: 4, height: 4))
        }
        c.restoreGState()
    }

    /// The lower jaw, unrolled the same way: the floor of the mouth, the
    /// lip, then the white of the chin.
    private static func paintJaw(_ c: CGContext, _ dice: inout Dice) {
        let r = Sheet.jaw, bleed: CGFloat = 7
        c.saveGState()
        c.clip(to: r.insetBy(dx: -bleed, dy: -bleed))
        c.setFillColor(color(0xE2DBD0))
        c.fill(r.insetBy(dx: -bleed, dy: -bleed))
        for _ in 0..<900 {
            let px = r.minX - bleed + dice.roll() * (r.width + 2 * bleed)
            let py = r.minY + r.height * 0.4 + dice.roll() * (r.height * 0.6 + bleed)
            let v = (py - r.minY) / r.height
            let tone = mixed(0xEAE4DA, 0xC9C0B4, (v - 0.7) / 0.3)
            let length = 6 + 9 * dice.roll()
            c.setStrokeColor(color(tone, gain: 0.92 + 0.16 * dice.roll(), alpha: 0.9))
            c.setLineWidth(2 + 2 * dice.roll())
            c.move(to: CGPoint(x: px, y: py))
            c.addLine(to: CGPoint(x: px - length, y: py + length * 0.3 * (dice.roll() - 0.3)))
            c.strokePath()
        }
        c.setFillColor(color(0x231614))
        c.fill(CGRect(x: r.minX - bleed, y: r.minY - bleed, width: r.width + 2 * bleed, height: r.height * 0.44 + bleed))
        c.setFillColor(color(0x5E262B))
        c.fill(CGRect(x: r.minX - bleed, y: r.minY - bleed, width: r.width + 2 * bleed, height: r.height * 0.30 + bleed))
        c.restoreGState()
    }

    /// The back of an ear, rust at its root and black above, and its
    /// inside, pale and furred, darker down in the cup.
    private static func paintEars(_ c: CGContext, _ dice: inout Dice) {
        let bleed: CGFloat = 5
        let back = Sheet.earBack
        c.saveGState()
        c.clip(to: back.insetBy(dx: -bleed, dy: -bleed))
        for row in stride(from: -bleed, to: back.height + bleed, by: 1) {
            // The page runs down from the tip to the root.
            let h = 1 - row / back.height
            let tone = mixed(0xB06A2F, 0x1F1613, (h - 0.2) / 0.3)
            c.setFillColor(color(tone))
            c.fill(CGRect(x: back.minX - bleed, y: back.minY + row, width: back.width + 2 * bleed, height: 1.5))
        }
        for _ in 0..<420 {
            let px = back.minX - bleed + dice.roll() * (back.width + 2 * bleed)
            let py = back.minY - bleed + dice.roll() * (back.height + 2 * bleed)
            let h = 1 - (py - back.minY) / back.height
            let tone = mixed(0xB8733A, 0x2A1D18, (h - 0.2 + 0.1 * (dice.roll() - 0.5)) / 0.3)
            c.setStrokeColor(color(tone, gain: 0.85 + 0.3 * dice.roll(), alpha: 0.8))
            c.setLineWidth(1.5 + 1.5 * dice.roll())
            c.move(to: CGPoint(x: px, y: py))
            c.addLine(to: CGPoint(x: px + 3 * (dice.roll() - 0.5), y: py - 5 - 6 * dice.roll()))
            c.strokePath()
        }
        c.restoreGState()
        let inside = Sheet.earInside
        c.saveGState()
        c.clip(to: inside.insetBy(dx: -bleed, dy: -bleed))
        c.setFillColor(color(0xE9DFCC))
        c.fill(inside.insetBy(dx: -bleed, dy: -bleed))
        // The shadow down in the cup.
        for step in 0..<10 {
            let k = CGFloat(step) / 9
            c.setFillColor(color(mixed(0xC9B49C, 0x4A3830, k), alpha: 0.55))
            let w = inside.width * (0.62 - 0.4 * k), top = inside.minY + inside.height * (0.30 + 0.12 * k)
            c.fillEllipse(
                in: CGRect(x: inside.midX - w / 2, y: top, width: w, height: inside.maxY + 12 - top))
        }
        for _ in 0..<360 {
            let px = inside.minX - bleed + dice.roll() * (inside.width + 2 * bleed)
            let py = inside.minY - bleed + dice.roll() * (inside.height + 2 * bleed)
            let side = (px - inside.midX) / (inside.width / 2)
            // Long pale hairs grow in from both edges.
            guard abs(side) > 0.25 + 0.5 * dice.roll() else { continue }
            c.setStrokeColor(color(0xF6F0E2, gain: 0.9 + 0.1 * dice.roll(), alpha: 0.85))
            c.setLineWidth(1.4 + 1.4 * dice.roll())
            c.move(to: CGPoint(x: px, y: py))
            c.addLine(to: CGPoint(x: px - side * (5 + 7 * dice.roll()), y: py - 6 - 8 * dice.roll()))
            c.strokePath()
        }
        c.restoreGState()
    }

    /// An amber eye with an upright pupil, and no white to it.
    private static func paintEye(_ c: CGContext) {
        let r = Sheet.eye
        c.saveGState()
        c.clip(to: r.insetBy(dx: -6, dy: -6))
        c.setFillColor(color(0x1B110D))
        c.fill(r.insetBy(dx: -6, dy: -6))
        let middle = CGPoint(x: r.midX, y: r.midY)
        for step in 0..<12 {
            let k = CGFloat(step) / 11
            let radius = 21.5 * (1 - 0.74 * k)
            c.setFillColor(color(mixed(mixed(0x7A430E, 0xD98A1C, k * 2.2), 0xF7C24A, (k - 0.45) * 1.8)))
            c.fillEllipse(in: CGRect(x: middle.x - radius, y: middle.y - radius, width: 2 * radius, height: 2 * radius))
        }
        c.setFillColor(color(0x0B0706))
        c.fillEllipse(in: CGRect(x: middle.x - 4.6, y: middle.y - 11.5, width: 9.2, height: 23))
        c.setFillColor(color(0xFFFFFF, alpha: 0.95))
        c.fillEllipse(in: CGRect(x: middle.x - 12, y: middle.y - 13, width: 7, height: 7))
        c.restoreGState()
    }

    // MARK: Building

    /// A skin over a grid of points, closed around when the first column
    /// follows the last. The shader turns every normal to the viewer, so a
    /// sheet made this way can be seen from both of its sides.
    private static func skin(
        _ mesh: inout Skin, _ bone: Bone, _ paint: Paint, rows: Int, columns: Int, around: Bool,
        point: (Int, Int) -> V, uv: (Int, Int) -> UV?
    ) {
        var grid = [V]()
        grid.reserveCapacity((rows + 1) * columns)
        for j in 0...rows { for i in 0..<columns { grid.append(point(j, i)) } }
        func at(_ j: Int, _ i: Int) -> V {
            let row = min(rows, max(0, j))
            let column = around ? (i + columns) % columns : min(columns - 1, max(0, i))
            return grid[row * columns + column]
        }
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        for j in 0...rows {
            var middle = V.zero
            for i in 0..<columns { middle += at(j, i) }
            middle /= Float(columns)
            for i in 0..<columns {
                let p = at(j, i)
                var n = simd_cross(at(j, i + 1) - at(j, i - 1), at(j + 1, i) - at(j - 1, i))
                if simd_length_squared(n) < 1e-14 { n = p - middle }
                if simd_length_squared(n) < 1e-14 { n = j == 0 ? -right3 : right3 }
                points.append((p, simd_normalize(n), uv(j, i)))
                guard j < rows, around || i < columns - 1 else { continue }
                let a = UInt32(j * columns + i), b = UInt32(j * columns + (i + 1) % columns), n2 = UInt32(columns)
                triangles += [a, b, a + n2, b, b + n2, a + n2]
            }
        }
        mesh.add(bone, paint, points: points, triangles: triangles)
    }

    /// A solid lofted through cross sections, wearing a picture unrolled
    /// along and around it.
    private static func loft(
        _ mesh: inout Skin, _ bone: Bone, page: Int, _ table: [Ring], picture: CGRect, origin: V = .zero, rows: Int,
        sides: Int
    ) {
        let x0 = table[0].x, x1 = table[table.count - 1].x
        func along(_ j: Int) -> Float {
            let t = Float(j) / Float(rows)
            return mixf(t, 0.5 - 0.5 * cos(.pi * t), 0.45)
        }
        skin(
            &mesh, bone, Paint(page, 0, 0), rows: rows, columns: sides, around: true,
            point: { j, i in
                var p = ring(table, at: mixf(x0, x1, along(j))).at(Float(i) / Float(sides) * 2 * .pi) - origin
                // Grow the cheek ruff out of the same surface, so the
                // muzzle tapers smoothly even when seen from below.
                if bone == .head {
                    let distance = UV((p.x - 0.036) / 0.066, (p.y + 0.012) / 0.032)
                    let tuft = exp(-simd_length_squared(distance)) * ease((abs(p.z) - 0.042) / 0.04)
                    p.z *= 1 + 0.19 * tuft
                    p.y -= 0.005 * tuft
                }
                return p
            },
            uv: { j, i in
                let turn = Float(i) / Float(sides)
                let v = turn <= 0.5 ? turn * 2 : (1 - turn) * 2
                return Sheet.uv(picture, 0.004 + 0.992 * along(j), 0.004 + 0.992 * v)
            })
    }

    /// One ear, as a cup on its own bone: a dark back and a pale inside a
    /// hair's breadth in front of it, so that a dark rim shows all round.
    private static func ear(_ mesh: inout Skin, _ bone: Bone, page: Int, side: Float) {
        // How the rig holds the bone on the skull at rest, to face the cup
        // forward and a little outward whichever side it is on.
        let held = rz(0.068 * side) * rx(side * 0.26) * ry(-0.23 * side)
        let facing = held.transpose * simd_normalize(V(0.62, 0, 0.78 * side))
        let ahead = simd_normalize(V(facing.x, 0, facing.z))
        let across = simd_cross(ahead, up3) * side
        let root = V(-0.012, 0.010, 0.004 * side)
        let height: Float = 0.150, wide: Float = 0.052
        func outline(_ h: Float) -> Float {
            line([(0, 0.74), (0.14, 0.95), (0.30, 1), (0.52, 0.80), (0.74, 0.48), (0.90, 0.22), (1, 0.02)], h)
        }
        func place(_ h: Float, _ s: Float, inner: Bool) -> V {
            let cup = 0.039 * (1 - 0.72 * h) * (inner ? 0.86 : 1)
            let x = -cup * (1 - s * s) + 0.016 * h * h + (inner ? 0.007 : 0)
            let z = wide * outline(h) * s * (inner ? 0.80 : 1)
            return root + ahead * x + up3 * (height * h) + across * z
        }
        for inner in [false, true] {
            let picture = inner ? Sheet.earInside : Sheet.earBack
            let rows = 20, columns = 20
            skin(
                &mesh, bone, Paint(inner ? page + 2 : page, 0, 0), rows: rows, columns: columns, around: false,
                point: { j, i in
                    let h = Float(j) / Float(rows) * (inner ? 0.90 : 1)
                    return place(h, Float(i) / Float(columns - 1) * 2 - 1, inner: inner)
                },
                uv: { j, i in
                    if inner {
                        let h = Float(j) / Float(rows) * 0.9, u = Float(i) / Float(columns - 1) * 2 - 1
                        return UV((side > 0 ? 0.22 : 0.79) + u * 0.14 * (1 - h), 0.41 - 0.38 * h)
                    }
                    return Sheet.uv(
                        picture, 0.06 + 0.88 * Float(i) / Float(columns - 1), 0.97 - 0.94 * Float(j) / Float(rows))
                })
        }
        // A rolled fur rim joins the deep inner cup to the back shell.
        for sign: Float in [-1, 1] {
            for i in 0..<22 {
                let a = Float(i) / 22, b = Float(i + 1) / 22
                let uv = Sheet.uv(Sheet.earBack, 0.5, 0.2 + 0.7 * a)
                mesh.rod(bone, Paint(page, uv.x, uv.y), from: place(a, sign, inner: false), to: place(b, sign, inner: false),
                         radius: 0.0025 * (1 - 0.55 * a), end: 0.0025 * (1 - 0.55 * b), sides: 8)
            }
        }
    }

    func tune(_ study: inout Quadruped.Study) { QuadrupedFigure.tune(.fox, &study) }

    func build(_ mesh: inout Skin, paint: Int) {
        if let figure = QuadrupedFigure.loaded(.fox) {
            // The model is the whole fox; only the things of its turns are made here.
            buildToys(&mesh, paint: paint)
            buildIndividuality(&mesh, page: paint + 1)
            QuadrupedFigure.bind(&mesh, figure, page: paint + 2)
            AnimalKeepsakes.recordPaws(mesh, actor: .fox)
            AnimalContact.record(mesh, actor: .fox, bones: Set(Bone.cloth + Bone.tail))
            return
        }
        mesh.remove([.head, .earL, .earR])
        Self.loft(&mesh, .head, page: paint, Self.skull, picture: Sheet.head, rows: 52, sides: 56)
        FelinePortrait.fur(&mesh, actor: .fox, page: paint + 2)
        for side: Float in [1, -1] {
            if !FelinePortrait.pinna(&mesh, actor: .fox, page: paint + 2, side: side) {
                Self.ear(&mesh, side > 0 ? .earL : .earR, page: paint, side: side)
            }
        }
        // The leather of the nose, wet.
        mesh.ball(
            .head, Self.ink(.nose, on: paint, gloss: 0.85), at: Self.noseTip - V(0.006, 0, 0),
            radii: V(0.0135, 0.0115, 0.0150), rings: 12, sides: 24)
        // The dark at the back of the mouth, seen when the jaw drops.
        mesh.ball(
            .head, Self.ink(.gullet, on: paint), at: V(0.142, -0.014, 0), radii: V(0.040, 0.016, 0.034), rings: 6,
            sides: 10)
        for side: Float in [1, -1] {
            // Whiskers.
            for (k, lift) in ([-0.22, 0.0, 0.20] as [Float]).enumerated() {
                let from = V(0.222 - 0.007 * Float(k), 0.001 - 0.002 * Float(k), 0.030 * side)
                let to = from + simd_normalize(V(-0.50, lift, 0.86 * side)) * (0.082 - 0.008 * Float(k))
                mesh.rod(
                    .head, Self.ink(.whisker, on: paint), from: from, to: to, radius: 0.00038, end: 0.00009, sides: 5)
            }
            // The upper canines, hidden behind the lip until it yawns.
            mesh.lathe(
                .head, Self.ink(.tooth, on: paint, gloss: 0.4), at: V(0.219, -0.011, 0.0135 * side), rot: rz(.pi),
                profile: [(0, 0.0034), (0.011, 0.0001)], sides: 9)
            mesh.lathe(
                Self.jaw, Self.ink(.tooth, on: paint, gloss: 0.4), at: V(0.214, -0.019, 0.0105 * side) - Self.hinge,
                profile: [(0, 0.0030), (0.011, 0.0001)], sides: 6)
        }
        Self.loft(&mesh, Self.jaw, page: paint, Self.mandible, picture: Sheet.jaw, origin: Self.hinge, rows: 16, sides: 18)
        // The tongue lies on the floor of the mouth, its root at the bone.
        mesh.ball(
            Self.tongue, Self.ink(.tongue, on: paint, gloss: 0.35), at: V(0.046, 0, 0), radii: V(0.050, 0.0050, 0.0140),
            rings: 6, sides: 10)
        buildToys(&mesh, paint: paint)
        // Eyes, and a lid above and below each: half a shell a little
        // larger than the ball, turning about the line from corner to corner.
        for k in 0..<2 {
            let side: Float = k == 0 ? 1 : -1
            FelinePortrait.eye(&mesh, actor: .fox, page: paint + 2, side: side,
                               bone: Self.eyes[k], radii: UV(0.017, 0.0095))
            FelinePortrait.pupil(&mesh, Self.eyes[k], paint: Self.ink(.nose, on: paint), radii: UV(0.0038, 0.0078))
            FelinePortrait.lid(&mesh, actor: .fox, page: paint + 2, bone: Self.upperLids[k], side: side, radii: UV(0.017, 0.0095))
            FelinePortrait.lid(&mesh, actor: .fox, page: paint + 2, bone: Self.lowerLids[k], side: side, radii: UV(0.017, 0.0095))
        }
    
        AnimalCoat.grow(&mesh, actor: .fox, bones: [.head, .earL, .earR])
        // Round the long muzzle in profile without moving its hinge,
        // eye/lid joints, neck pivot or any surface used for contact.
        for i in mesh.vertices.indices {
            let bone = Int(mesh.vertices[i].point.w)
            guard bone == Bone.head.rawValue || bone == Self.jaw.rawValue else { continue }
            let offset: Float = bone == Self.jaw.rawValue ? Self.hinge.x : 0
            let x = mesh.vertices[i].point.x + offset
            if x > 0.16 {
                mesh.vertices[i].point.x = 0.16 + (x - 0.16) * 0.85 - offset
                mesh.vertices[i].normal.x /= 0.85
            }
        }
        AnimalPaws.build(&mesh, actor: .fox, paint: QuadrupedFinish.paw(paint + 5))
        buildIndividuality(&mesh, page: paint + 1)
        QuadrupedFinish.limbs(&mesh, actor: .fox, page: paint + 5)
        QuadrupedFinish.compact(&mesh)
        AnimalKeepsakes.recordPaws(mesh, actor: .fox)
        AnimalContact.record(mesh, actor: .fox, bones: Set(Bone.cloth + Bone.tail))
    }

    /// The felt mouse, the clods it digs up and the spray of a sneeze.
    private func buildToys(_ mesh: inout Skin, paint: Int) {
        // A toy mouse of blue felt, its nose along x.
        let felt = Self.ink(.toy, on: paint), pink = Self.ink(.toyPink, on: paint)
        mesh.ball(Self.toy, felt, radii: V(0.058, 0.037, 0.037), rings: 8, sides: 12)
        mesh.ball(Self.toy, pink, at: V(0.056, 0.002, 0), radii: V(0.011, 0.010, 0.010), rings: 5, sides: 8)
        for side: Float in [1, -1] {
            mesh.ball(
                Self.toy, pink, at: V(0.022, 0.032, 0.022 * side), radii: V(0.008, 0.019, 0.017), rings: 5, sides: 8)
            mesh.ball(
                Self.toy, Self.ink(.nose, on: paint, gloss: 0.7), at: V(0.040, 0.014, 0.022 * side),
                radii: V(repeating: 0.006), rings: 4, sides: 6)
        }
        mesh.rod(
            Self.toy, Self.ink(.toyDark, on: paint), from: V(-0.05, 0, 0), to: V(-0.135, 0.018, 0), radius: 0.007,
            end: 0.003, sides: 6)
        // Clods of earth, and the spray of a sneeze.
        for (i, bone) in Self.clods.enumerated() {
            let k = Float(i)
            mesh.ball(
                bone, Self.ink(i % 2 == 0 ? .earth : .clay, on: paint),
                radii: V(0.036 + 0.004 * sin(k), 0.027 + 0.003 * cos(2 * k), 0.031) * 0.72, rot: rz(k), rings: 5, sides: 7)
        }
        for bone in Self.drops {
            mesh.ball(bone, Self.ink(.breath, on: paint, light: 1.1), radii: V(repeating: 0.017), rings: 4, sides: 6)
        }
    }

    var grade: Grade {
        var g = Grade()
        // A warm light along the far edge of the coat, and a little more
        // colour than the photographs kept.
        g.rim = V4(0.105, 0.082, 0.052, 1)
        g.light = V4(1.12, 1.05, 1.1, 1)
        g.tone = V4(1.05, 1.14, 0.35, 1.03)
        return g
    }

    // MARK: The face

    /// What the face is doing, over and above the life it always has.
    private struct Face {
        /// How far the jaw has dropped, in radians.
        var jaw: Float = 0
        /// From open (0) to shut (1), and how far the lower lids have come
        /// up, which narrows the eyes without closing them.
        var shut: Float = 0, narrow: Float = 0, wide: Float = 0
        /// Where the eyes are turned, in radians: toward the nose and up.
        var look = UV(0, 0)
        /// How far the tongue is out, in head lengths, and how far it is raised.
        var tongue: Float = 0, lick: Float = 0
        func faded(_ w: Float) -> Face {
            var f = self
            f.jaw *= w; f.shut *= w; f.narrow *= w; f.wide *= w; f.look *= w; f.tongue *= w; f.lick *= w
            return f
        }
    }

    /// 0…1, the same for the same whole number: something to time small
    /// habits by without remembering anything.
    private static func chance(_ n: Float, _ salt: Float) -> Float {
        let x = sin(n * 127.1 + salt * 311.7) * 43758.547
        return x - floor(x)
    }

    private func express(_ sk: inout Skeleton, _ m: LiveMotion, _ face: Face) {
        let t = Float(m.seconds)
        // It blinks every few seconds, now and then twice.
        let every: Float = 3.4
        let n = floor(t / every)
        let since = t - n * every - (0.4 + 2.2 * Self.chance(n, 1))
        var blink = ease(1 - abs(since - 0.07) / 0.07)
        if Self.chance(n, 2) > 0.7 { blink = max(blink, ease(1 - abs(since - 0.30) / 0.07)) }
        // Tired eyes hang half shut, alert ones open wide.
        let tired = Float(m.tired), alert = Float(m.alert)
        let rest = 0.14 + 0.30 * ease((tired - 0.55) / 0.4) - 0.10 * alert
        let shut = max(face.shut, blink, 0)
        let narrow = max(face.narrow, rest * (1 - face.wide)) - 0.45 * face.wide
        // And the eyes wander a little, in small quick moves.
        let glance = floor(t / 1.9)
        let dart = ease((t - glance * 1.9) / 0.12)
        let wander = mix2(
            UV(Self.chance(glance - 1, 3) - 0.5, Self.chance(glance - 1, 4) - 0.5),
            UV(Self.chance(glance, 3) - 0.5, Self.chance(glance, 4) - 0.5), dart)
        let look = face.look + wander * UV(0.30, 0.16)
        // The head is a little larger than the rig hangs on its neck.
        let size = Self.drawnHead, whole = V(repeating: size)
        let pivot = sk.origin(.head)
        sk.put(.head, at: pivot, rot: sk.turn(.head), scale: size)
        for ear in [Bone.earL, .earR] {
            sk.put(ear, at: pivot + (sk.origin(ear) - pivot) * size, rot: sk.turn(ear), scale: size)
        }
        for k in 0..<2 {
            let side: Float = k == 0 ? 1 : -1
            let at = (k == 0 ? Self.socket.at : Self.mirrored(Self.socket.at)) * size
            let axes = k == 0 ? Self.socket.axes : Self.mirrored(Self.socket.axes)
            // Toward the nose is the other way round on the far side.
            let turn = ry(look.x * side) * rx(-look.y)
            sk.attach(Self.eyes[k], to: .head, at: at, rot: axes * turn, scale: whole)
            FelinePortrait.poseLid(&sk, Self.upperLids[k], at: at, axes: axes,
                                    amount: max(shut, 0.26 * narrow), height: 0.0095 * size, scale: size)
            FelinePortrait.poseLid(&sk, Self.lowerLids[k], at: at, axes: axes,
                                    amount: 0.35 * max(shut, narrow), height: 0.0095 * size, lower: true, scale: size)
        }
        let open = max(0, face.jaw)
        let closed = 1 - ease(open / 0.17)
        let jawBase = Self.hinge + V(-0.005, 0.011, 0) * closed
        sk.attach(Self.jaw, to: .head, at: jawBase * size, rot: rz(-open), scale: whole)
        // The tongue rides on the jaw until it is put out.
        let hinge = rz(-open * (1 - face.lick))
        let retract = closed * (1 - sat(max(face.lick, face.tongue * 32)))
        let tongueLift = -0.0060 + 0.0065 * sat(open * 4 + face.tongue * 30)
        let root = Self.hinge + hinge * V(0.020 + face.tongue - 0.015 * retract, tongueLift + 0.013 * retract, 0)
        sk.attach(
            Self.tongue, to: .head, at: root * size, rot: hinge * rz(0.9 * face.lick),
            scale: V(1, 1 + 0.6 * sat(open * 2), 1) * size)
    }

    /// Small life that is always there: now and then one ear turns to
    /// a sound of its own.
    private func listen(_ sk: inout Skeleton, _ m: LiveMotion) {
        let t = Float(m.seconds), every: Float = 4.7
        let n = floor(t / every)
        let since = t - n * every - 3.4 * Self.chance(n, 7)
        let turn = ease(since / 0.10) * ease((0.85 - since) / 0.22)
        guard turn > 0.001 else { return }
        sk.ear(Self.chance(n, 8) > 0.5 ? .earL : .earR, back: 0.12 * turn, twist: 0.75 * turn)
    }

    // MARK: Turns

    private static let gravity: Float = 13.4

    /// What a turn asks of the rig before it poses the body.
    private struct Cue {
        var load, sit, gaze, yaw, air, vertical, alert, lean: Float?
    }

    func direct(_ m: inout LiveMotion) {
        defer { directHabits(&m) }
        guard let take = Take(m), take.w > 0 else { return }
        var cue = Cue()
        switch take.name {
        case "sneeze":
            let b = Sneeze(take)
            cue.load = -0.10 * b.hitch + 0.55 * max(0, b.snap) - 0.05 * b.up
            cue.gaze = 0; cue.yaw = 0; cue.alert = 1
        case "startle":
            let b = Startle(take)
            cue.load = 0.85 * b.crouch + 0.9 * b.land + 0.4 * b.aloft
            cue.air = b.aloft; cue.vertical = 0.4 * b.vy
            cue.gaze = 0; cue.yaw = 0; cue.alert = 1
        case "grin":
            let b = Grin(take)
            cue.sit = b.sit; cue.load = 0.04 * b.laugh * b.beat
            cue.gaze = 0.2 * b.on; cue.yaw = 0; cue.alert = 1
        case "scratch":
            let b = Scratch(take)
            cue.sit = b.sit; cue.load = 0.10 * b.lift + 0.035 * b.rub * b.stroke
            cue.gaze = 0; cue.yaw = 0; cue.alert = 0.4
        case "dig":
            let b = Dig(take)
            cue.load = 0.22 * b.down + 0.03 * b.digging * sin(b.phase * 4 * .pi)
            cue.gaze = -0.6 * b.down; cue.yaw = 0; cue.alert = 1
        default: return
        }
        let w = CGFloat(take.w)
        func set(_ value: inout CGFloat, _ to: Float?) { if let to { value += w * (CGFloat(to) - value) } }
        set(&m.load, cue.load); set(&m.sit, cue.sit); set(&m.gaze, cue.gaze); set(&m.headLead, cue.yaw)
        set(&m.air, cue.air); set(&m.vertical, cue.vertical); set(&m.alert, cue.alert); set(&m.lean, cue.lean)
    }

    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        defer {
            finishIndividuality(&sk, m)
            switch m.act?.name {
            case "scratch", "grin":
                // The haunch fur yields locally while the paws keep their
                // planted positions and the brush keeps its root.
                for band in Bone.cloth {
                    let low = AnimalContact.minimum(sk, actor: .fox, bones: [band])
                    if low < 0.002 { sk.move([band], by: V(0, 0.002 - low, 0)) }
                }
                settleRestingBrush(&sk)
            case "cache": settleRestingBrush(&sk)
            default: break
            }
        }
        var face = Face()
        if let take = Take(m), take.w > 0.0005 {
            let rig = sk
            switch take.name {
            case "sneeze": face = sneeze(&sk, take)
            case "startle": face = startle(&sk, take)
            case "grin": face = grin(&sk, take)
            case "scratch": face = scratch(&sk, take)
            case "dig": face = dig(&sk, take)
            default: break
            }
            sk.blend(from: rig, take.w)
            face = face.faded(take.w)
        } else {
            listen(&sk, m)
        }
        express(&sk, m, face)
        switch m.act?.name {
        case "sneeze": settleGroundMuzzle(&sk, floor: 0.012)
        case "dig":
            settleGroundMuzzle(&sk, floor: -0.006)
            settleRestingBrush(&sk)
        default: break
        }
    }

    private static func nose(_ sk: Skeleton) -> V { sk.point(.head, QuadrupedFigure.nose(.fox) ?? noseTip * headSize) }
    private static func mouth(_ sk: Skeleton) -> V { sk.point(.head, QuadrupedFigure.lips(.fox) ?? V(0.232, -0.024, 0) * headSize) }

    // MARK: Sniffing the air, and a sneeze

    private struct Sneeze {
        static let at: Float = 2.60
        var up, sniff, sway, hitch, snap, shake, lick, spray: Float
        init(_ take: Take) {
            let t = take.t
            let before = 1 - ease((t - Self.at + 0.03) / 0.06)
            up = take.rise(0.15, 0.7) * before
            let bursts = take.span(0.75, 1.07, soft: 0.07) + take.span(1.25, 1.57, soft: 0.07) + take.span(1.75, 2.07, soft: 0.07)
            sniff = bursts * sin(t * 2 * .pi * 10)
            sway = sin((t - 0.5) * 2.3) * take.span(0.5, 2.25, soft: 0.3)
            // Three hitches of breath, each higher than the last.
            hitch = (ease((t - 2.14) / 0.07) + ease((t - 2.29) / 0.07) + ease((t - 2.43) / 0.07)) / 3 * before
            // Down in seven hundredths of a second, and back with a bounce.
            let s = t - Self.at
            snap = s < 0 ? 0 : (s < 0.07 ? ease(s / 0.07) : exp(-(s - 0.07) * 5) * cos((s - 0.07) * 8.5))
            let after = t - 3.15
            shake = after > 0 ? sin(after * 2 * .pi * 5.5) * exp(-after * 3) * ease(after / 0.1) : 0
            lick = take.span(3.75, 4.1, soft: 0.1)
            spray = s - 0.05
        }
    }

    private func sneeze(_ sk: inout Skeleton, _ take: Take) -> Face {
        let b = Sneeze(take)
        let side: Float = sk.toViewer.z >= 0 ? 1 : -1
        let pitch = 0.62 * b.up + 0.05 * b.sniff + 0.24 * b.hitch - 1.2 * b.snap
        let shift = V(0.02 * b.up - 0.045 * b.hitch + 0.10 * b.snap, 0.05 * b.up + 0.03 * b.hitch - 0.15 * b.snap, 0)
        sk.nod(shift: shift, yaw: 0.4 * side * b.sway * b.up, pitch: pitch, roll: 0.6 * b.shake)
        // Ears go back as it comes on, flat for the sneeze, and flap after.
        let back = 0.55 * b.hitch + 0.95 * max(0, b.snap) - 0.12 * b.up
        sk.ear(.earL, back: back, out: 0.5 * max(0, b.snap) + 0.45 * b.shake)
        sk.ear(.earR, back: back, out: 0.5 * max(0, b.snap) - 0.45 * b.shake)
        // The brush is thrown up by it.
        let flick = max(0, b.snap)
        sk.brush(0.8 * flick) { t in V(-0.8, 0.5 + 0.6 * t, 0) }
        if b.spray > 0, b.spray < 0.6 {
            let from = Self.nose(sk)
            for (i, bone) in Self.drops.enumerated() {
                let k = Float(i)
                let way = simd_normalize(V(0.85, -0.50 + 0.22 * k, 0.5 * (k - 1.5) * 0.4))
                let far = (0.30 + 0.05 * k) * (1 - exp(-b.spray * 8))
                let size = ease(b.spray / 0.03) * (1 - ease((b.spray - 0.16) / 0.3)) * (1 - 0.12 * k)
                // The spray meets the same floor as the paws; a spent droplet never extends the bounds underground.
                let raw = from + way * far + V(0, -1.6 * b.spray * b.spray, 0)
                let landed = ease((0.018 - raw.y) / 0.025)
                if size > 0.0001 {
                    sk.put(bone, at: V(raw.x, max(0.018, raw.y), raw.z),
                        scale: V(1 + 0.5 * landed, 1 - 0.70 * landed, 1 + 0.5 * landed) * size)
                }
            }
        }
        var face = Face()
        face.shut = max(0.8 * b.hitch, ease(b.snap * 4), abs(b.shake) > 0.2 ? 0.7 : abs(b.shake) * 3.5)
        face.narrow = 0.5 * b.up
        face.jaw = 0.22 * b.hitch + 0.5 * ease(max(0, b.snap) * 2) * (b.spray < 0.25 ? 1 : 0.3)
        face.tongue = 0.022 * b.lick; face.lick = b.lick
        face.look = UV(0, 0.3 * b.up)
        return face
    }

    // MARK: Startled: straight up with all four feet off the ground

    private struct Startle {
        static let off: Float = 0.22, height: Float = 0.44
        static let speed = sqrt(2 * FoxCast.gravity * height), flight = 2 * speed / FoxCast.gravity
        var crouch, aloft, y, vy, land, puff, stare: Float
        init(_ take: Take) {
            let t = take.t, s = t - Self.off, e = s - Self.flight
            crouch = ease(t / 0.17) * (1 - ease((t - 0.18) / 0.06))
            let flying = s > 0 && e < 0
            y = flying ? Self.speed * s - 0.5 * FoxCast.gravity * s * s : 0
            vy = flying ? Self.speed - FoxCast.gravity * s : 0
            aloft = ease(s / 0.06) * ease(-e / 0.06)
            land = e > 0 ? exp(-7 * e) * sin(13 * e) : 0
            puff = ease(t / 0.15) * (1 - ease((t - 1.3) / 0.55))
            stare = ease(e / 0.22) * (1 - ease((t - take.length + 0.7) / 0.4))
        }
    }

    private func startle(_ sk: inout Skeleton, _ take: Take) -> Face {
        let b = Startle(take)
        let side: Float = sk.toViewer.z >= 0 ? 1 : -1
        // Legs stiff and spread, toes hanging.
        let before = sk
        for leg in Leg.all {
            let hip = sk.origin(leg.upper)
            sk.reach(leg, toe: hip + V(leg.front ? 0.11 : -0.12, -0.30, 0), foot: rz(-0.6))
        }
        sk.blend(from: before, b.aloft)
        // The brush stands straight up, twice its size.
        sk.brush(b.puff, girth: 1 + 0.55 * b.puff) { t in V(-0.30 - 0.25 * t, 1, 0) }
        sk.moveAll(by: V(0, b.y, 0), turn: ry(-0.5 * side * b.aloft) * rz(0.12 * b.aloft), about: sk.origin(.trunk))
        sk.nod(yaw: 1.05 * side * b.stare, pitch: 0.12 * b.stare - 0.2 * b.crouch)
        let flat = max(b.crouch, b.aloft)
        for ear in [Bone.earL, .earR] { sk.ear(ear, back: 0.95 * flat - 0.14 * b.stare, out: 0.5 * flat) }
        var face = Face()
        face.wide = max(flat, b.puff)
        face.jaw = 0.3 * b.aloft
        return face
    }

    // MARK: A grin for whoever poked it, the brush sweeping the floor

    private struct Grin {
        var on, sit, laugh, beat, sweep: Float
        init(_ take: Take) {
            let t = take.t
            let out = 1 - ease((t - take.length + 0.8) / 0.45)
            sit = take.rise(0.2, 0.75) * out
            on = take.rise(0.35, 0.8) * out
            laugh = take.span(1.55, 2.55, soft: 0.15)
            beat = sin(t * 2 * .pi * 8.5)
            sweep = t * 5.6
        }
    }

    private func grin(_ sk: inout Skeleton, _ take: Take) -> Face {
        let b = Grin(take)
        // Along the ground and round, the end of it late and curling up.
        sk.brush(b.on) { u in
            let swing = 1.3 * sin(b.sweep - 1.8 * u)
            return V(-cos(swing), 0.38 * u * u - 0.28 * (1 - u) * (1 - u), sin(swing))
        }
        let tilt = 0.22 * sin(b.sweep * 0.5) * (1 - b.laugh)
        sk.nod(
            shift: V(0, 0.012 * b.laugh * b.beat, 0), pitch: 0.10 * b.on + 0.24 * b.laugh, roll: tilt * b.on)
        for ear in [Bone.earL, .earR] { sk.ear(ear, back: 0.35 * b.laugh - 0.08 * b.on, out: 0.25 * b.laugh) }
        var face = Face()
        face.jaw = 0.30 * b.on + b.laugh * (0.10 + 0.17 * b.beat)
        face.narrow = 0.9 * b.on
        face.shut = 0.6 * b.laugh
        face.tongue = 0.014 * b.on
        return face
    }

    // MARK: Scratching an ear with a hind paw

    private struct Scratch {
        var sit, lift, rub, stroke, shake: Float
        init(_ take: Take) {
            let t = take.t, end = take.length
            sit = take.rise(0.2, 0.75) * (1 - ease((t - end + 1.0) / 0.5))
            lift = take.rise(0.7, 1.05) * (1 - ease((t - end + 1.75) / 0.3))
            rub = take.rise(1.0, 1.12) * (1 - ease((t - end + 1.85) / 0.12))
            stroke = sin(t * 2 * .pi * 10.5)
            let after = t - (end - 1.4)
            shake = after > 0 ? sin(after * 2 * .pi * 6) * exp(-after * 3.5) * ease(after / 0.08) : 0
        }
    }

    private func scratch(_ sk: inout Skeleton, _ take: Take) -> Face {
        let b = Scratch(take)
        // The ear and the leg on the side the viewer sees.
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1
        let leg = near ? Leg.hindNear : Leg.hindFar
        let down = sk.origin(leg.foot)
        // The head comes down and round to meet the paw, and leans into it.
        sk.nod(
            shift: V(-0.085, -0.115, 0.03 * side) * b.lift + V(0, 0.007 * b.rub * b.stroke, 0),
            yaw: 0.5 * side * b.lift, pitch: 0.42 * b.lift, roll: 0.5 * side * b.lift + 0.5 * b.shake)
        let spot = sk.point(.head, V(-0.005, 0.035, 0.092 * side) * Self.headSize)
        let rake = simd_normalize(V(0.45, 0.9, 0))
        var toe = mix3(down, spot + rake * (0.028 * b.rub * b.stroke), b.lift)
        // Out and round the ribs on the way up, not through them.
        let arc = sin(.pi * b.lift)
        toe += V(0.02, 0.03, 0.07 * side) * arc
        let before = sk
        sk.reach(
            leg, toe: toe, shank: mix3(V(-0.26, 0.97, 0), V(-0.45, -0.9, 0.1 * side), b.lift),
            pole: V(1, 0.3 - 0.7 * b.lift, 0.6 * side * b.lift), foot: rz(1.5 * b.lift))
        sk.blend(from: before, sat(b.lift * 5))
        // The ear it is working on folds under the paw.
        let ear: Bone = near ? .earL : .earR, other: Bone = near ? .earR : .earL
        sk.ear(ear, back: 0.45 * b.lift + 0.2 * b.rub * b.stroke, out: 0.5 * b.lift + 0.4 * b.shake * side)
        sk.ear(other, back: 0.15 * b.lift, out: -0.4 * b.shake * side)
        // The brush lies along the ground and thumps.
        let thump = b.rub * (0.5 + 0.5 * sin(take.t * 2 * .pi * 5.25))
        sk.brush(b.sit) { u in V(-1, -0.25 * (1 - u) + 0.5 * u * thump, 0.25 * side * u) }
        var face = Face()
        face.shut = max(0.92 * b.lift, abs(b.shake) * 2)
        face.jaw = 0.14 * b.rub
        return face
    }

    // MARK: Digging, the earth flying out behind

    private struct Dig {
        static let begin: Float = 0.8, period: Float = 0.27
        var down, digging, phase, end: Float
        init(_ take: Take) {
            let t = take.t
            end = take.length - 1.3
            down = take.rise(0.2, 0.75) * (1 - ease((t - end - 0.25) / 0.5))
            digging = ease((t - Self.begin) / 0.15) * (1 - ease((t - end + 0.12) / 0.12))
            phase = (t - Self.begin) / Self.period
        }
        /// Where a forepaw is in its stroke: ahead of where it stands, and
        /// above the ground. It rakes back fast and comes forward in the air.
        static func stroke(_ phase: Float) -> UV {
            let u = phase - floor(phase)
            if u < 0.42 {
                let k = u / 0.42
                return UV(0.17 - 0.25 * k * k, 0.012 * sin(.pi * k))
            }
            let k = (u - 0.42) / 0.58
            return UV(-0.08 + 0.25 * ease(k), 0.085 * sin(.pi * k))
        }
    }

    private func dig(_ sk: inout Skeleton, _ take: Take) -> Face {
        let b = Dig(take), t = take.t
        let toes = Leg.all.map { sk.origin($0.foot) }
        // Forehand down, rump up: the body tips about its hips.
        let hips = (sk.origin(.thighL) + sk.origin(.thighR)) * 0.5
        let heave = 0.025 * b.digging * sin(b.phase * 4 * .pi)
        sk.moveAll(turn: rz(-0.30 * b.down + heave), about: hips)
        for (i, leg) in Leg.all.enumerated() {
            var toe = toes[i]
            if leg.front {
                let at = Dig.stroke(b.phase + (i == 0 ? 0 : 0.5))
                toe += V(at.x, at.y, 0) * b.digging
            }
            sk.reach(leg, toe: toe)
        }
        // The nose down by the hole, bobbing with the work.
        sk.nod(shift: V(-0.05, -0.07, 0) * b.down, pitch: -0.42 * b.down + 2 * heave)
        for ear in [Bone.earL, .earR] { sk.ear(ear, back: -0.12 * b.down + 4 * heave) }
        // The brush up and waving.
        sk.brush(b.down) { u in V(-0.5 + 0.2 * u, 1, 0.55 * sin(t * 8 - 2.4 * u)) }
        // Earth: each stroke throws a clod back between the hind legs.
        let half = Dig.period / 2
        for (i, bone) in Self.clods.enumerated() {
            var n = floor(((t - Dig.begin) / half - Float(i) - 0.84) / 8)
            while n >= 0, Dig.begin + (Float(i) + 8 * n + 0.84) * half > b.end { n -= 1 }
            guard n >= 0 else { continue }
            let k = Float(i) + 8 * n
            let age = t - (Dig.begin + (k + 0.84) * half)
            let paw = toes[Int(k) % 2 == 0 ? 0 : 1]
            var at = V(paw.x - 0.07, 0.06, paw.z * 0.7)
            var v = V(
                -1.6 - 1.1 * Self.chance(k, 11), 1.5 + 1.3 * Self.chance(k, 12), 0.8 * (Self.chance(k, 13) - 0.5))
            // To the ground, one low bounce, and still.
            let floor: Float = 0.03
            var left = age
            for hop in 0..<3 {
                let fall = (v.y + sqrt(v.y * v.y + 2 * Self.gravity * (at.y - floor))) / Self.gravity
                if left < fall || hop == 2 {
                    let s = min(left, fall)
                    at += v * s + V(0, -0.5 * Self.gravity * s * s, 0)
                    break
                }
                at += v * fall + V(0, -0.5 * Self.gravity * fall * fall, 0)
                v = V(v.x * 0.4, 0.3 * (Self.gravity * fall - v.y), v.z * 0.4)
                left -= fall
            }
            let size = ease(age / 0.05) * (1 - ease((age - 0.72) / 0.28))
            sk.put(bone, at: at, rot: rz(-age * 11), scale: size * (0.8 + 0.4 * Self.chance(k, 14)))
        }
        var face = Face()
        face.narrow = 0.5 * b.digging
        face.look = UV(0, -0.3 * b.down)
        return face
    }
}

// MARK: Posing

/// One leg of four: the bones of its three segments and its paw.
private struct Leg {
    let upper, lower, end, foot: Bone
    let front: Bool
    static let frontNear = Leg(upper: .armL, lower: .elbowL, end: .wristL, foot: .handL, front: true)
    static let frontFar = Leg(upper: .armR, lower: .elbowR, end: .wristR, foot: .handR, front: true)
    static let hindNear = Leg(upper: .thighL, lower: .calfL, end: .shinL, foot: .footL, front: false)
    static let hindFar = Leg(upper: .thighR, lower: .calfR, end: .shinR, foot: .footR, front: false)
    static let all = [frontNear, frontFar, hindNear, hindFar]
}

extension Skeleton {
    /// Everything part of the way between two poses: from `other` (at 0)
    /// to this one (at 1).
    fileprivate mutating func blend(from other: Skeleton, _ w: Float) {
        guard w < 0.9995 else { return }
        for i in joints.indices { joints[i] = Self.between(other.joints[i], joints[i], w) }
    }

    private static func between(_ a: JointTransform, _ b: JointTransform, _ t: Float) -> JointTransform {
        let ra = a.rotation, rb = b.rotation
        let sa = V(simd_length(ra.columns.0), simd_length(ra.columns.1), simd_length(ra.columns.2))
        let sb = V(simd_length(rb.columns.0), simd_length(rb.columns.1), simd_length(rb.columns.2))
        func spin(_ r: Rotation, _ s: V) -> simd_quatf? {
            guard simd_reduce_min(s) > 1e-5 else { return nil }
            return simd_quatf(Rotation(columns: (r.columns.0 / s.x, r.columns.1 / s.y, r.columns.2 / s.z)))
        }
        let qa = spin(ra, sa), qb = spin(rb, sb)
        var q = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
        if let qa, let qb { q = simd_slerp(qa, qb, t) } else if let one = qa ?? qb { q = one }
        let r = Rotation(q), s = sa + (sb - sa) * t
        var out = JointTransform()
        out.x = V4(r.columns.0 * s.x, 0)
        out.y = V4(r.columns.1 * s.y, 0)
        out.z = V4(r.columns.2 * s.z, 0)
        out.origin = a.origin + (b.origin - a.origin) * t
        return out
    }

    /// A leg laid again from where the body now holds it to a paw placed
    /// at `toe`. `shank` is the way from the paw up to the joint above it.
    fileprivate mutating func reach(_ leg: Leg, toe: V, shank: V? = nil, pole: V? = nil, foot: Rotation = eye3) {
        let last = rests[leg.end.rawValue]
        let up = simd_normalize(shank ?? (leg.front ? V(-0.07, 1, 0) : V(-0.26, 0.97, 0)))
        let bend = pole ?? V(leg.front ? -1 : 1, 0, 0)
        let got = limb(leg.upper, leg.lower, from: origin(leg.upper), to: toe + up * last, pole: bend)
        lay(leg.end, from: got.end, to: got.end - up * last)
        put(leg.foot, at: got.end - up * last, rot: foot)
    }

    /// The head moved and turned from where it is, in its own axes: toward
    /// its near side, nose up, and over onto its near ear. The ears go
    /// with it and the neck follows.
    fileprivate mutating func nod(shift: V = .zero, yaw: Float = 0, pitch: Float = 0, roll: Float = 0) {
        let old = turn(.head)
        let local = ry(-yaw) * rz(pitch) * rx(roll)
        move([.head, .earL, .earR], by: shift, turn: old * local * old.transpose, about: origin(.head))
        lay(.neck, from: origin(.neck), to: origin(.head), stretched: true)
    }

    /// One ear laid back, out to its side, and turned about its length.
    fileprivate mutating func ear(_ bone: Bone, back: Float, out: Float = 0, twist: Float = 0) {
        let skull = turn(.head), side: Float = bone == .earL ? 1 : -1
        swivel(bone, skull * rz(back) * rx(side * out) * ry(side * twist) * skull.transpose)
    }

    /// The tail laid link by link the way a turn wants it, each link in
    /// the direction given for how far along it is: `amount` of the way
    /// there from where the rig swings it. `girth` bristles it.
    fileprivate mutating func brush(_ amount: Float, girth: Float = 1, _ way: (Float) -> V) {
        guard amount > 0.0005 || girth != 1 else { return }
        let link = simd_length(origin(.tail1) - origin(.tail0))
        var at = origin(.tail0)
        for (i, bone) in Bone.tail.enumerated() {
            let old = simd_quatf(turn(bone))
            let new = simd_quatf(Self.swing(from: V(0, -1, 0), to: way((Float(i) + 0.5) / 12)))
            let r = Rotation(simd_slerp(old, new, sat(amount)))
            put(bone, at: at, rot: r, scale: V(girth, 1, girth))
            at += r * V(0, -link, 0)
        }
    }
}

// MARK: - Personal prop work
extension FoxCast {
    private static let individualityColors = Swatches([
        0xE6C992, 0x426B73, 0x70AEB3, 0x628A41, 0xAC753E, 0xF3EFE0, 0x4D392C, 0xCF7861,
        0x793047, 0xB75361, 0x465332, 0x6D5134, 0xAD7839, 0x815031, 0xC7A76A, 0x453428,
    ])
    private static let cacheLeaves: [Bone] = [.wingL, .wingR, .tipL, .tipR]
    func pages() -> [CGImage] {
        let own = individualityBasePages() + [Self.individualityColors.page()].compactMap { $0 }
        if let figure = QuadrupedFigure.loaded(.fox) { return own + [figure.page] }
        return own + FelinePortrait.pages(.fox) + QuadrupedFinish.pages(.fox)
    }
    /// Keep the face details together, including the lids and whiskers already fitted.
    private func individualityLook(_ sk: inout Skeleton, pitch: Float, yaw: Float = 0, w: Float) {
        sk.move(
            [.head, .earL, .earR, .prop0, .prop1, .prop2, .prop3, .prop4, .prop5, .prop6, .prop7],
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

        AnimalKeepsakes.berries(&mesh, bone: .prop21,
            paints: [ink(8, gloss: 0.40), ink(9, gloss: 0.34), ink(10), ink(11)])
        for k in 0..<12 {
            let f = Float(k), a = f * 2.399
            AnimalKeepsakes.leaf(&mesh, bone: .prop22, paint: ink(k % 2 == 0 ? 12 : 13), vein: ink(14),
                length: 0.068 + 0.020 * sin(f), width: 0.039,
                origin: V(0.10 * sqrt(f / 12) * cos(a), 0.001 * Float(k % 3), 0.065 * sqrt(f / 12) * sin(a)),
                turn: ry(a), curl: 0.003 + 0.002 * sin(f) * sin(f))
        }
        AnimalKeepsakes.leaf(&mesh, bone: .prop23, paint: ink(12), vein: ink(14), length: 0.18, width: 0.09)
        for (i, bone) in Self.cacheLeaves.enumerated() {
            AnimalKeepsakes.leaf(&mesh, bone: bone, paint: ink(i % 2 == 0 ? 13 : 12), vein: ink(14),
                length: 0.042 + Float(i) * 0.004, width: 0.024, curl: 0.005)
        }

    }
    private func finishIndividuality(_ sk: inout Skeleton, _ m: LiveMotion) {
        defer { finishHabits(&sk, m) }
        for bone in Self.cacheLeaves { sk.hide(bone) }
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        guard a.name == "cache" else { return }
        let work = a.during(0.04, 0.95, soft: 0.09)
        let bury = a.during(0.24, 0.69), sweep = a.ramp(0.63, 0.79)
        individualityLook(&sk, pitch: -0.54 * bury + 0.12 * a.during(0.81, 0.92), w: w)
        let hole = V(0.36, 0.008, side * 0.04)
        let mouth = sk.point(.head, QuadrupedFigure.lips(.fox) ?? V(0.22, -0.028, 0))
        let drop = a.ramp(0.36, 0.46)
        let berryTurn = ry(a.t)
        sk.put(
            .prop21, at: mix3(mouth - berryTurn * AnimalKeepsakes.berryGrip, hole + V(0, 0.02, 0), drop), rot: berryTurn,
            scale: work * w * (1 - a.ramp(0.70, 0.79)))
        sk.put(.prop22, at: hole, scale: work * w)
        let cover = mix3(hole + V(0.04, 0, side * 0.06), hole + V(0, 0.022, 0), sweep)
        let coverTurn = ry(-0.4 * sweep)
        sk.put(.prop23, at: cover, rot: coverTurn, scale: work * w)
        let leaf = cover + coverTurn * V(-0.070, 0.003, side * 0.008) * work * w
        AnimalKeepsakes.paw(&sk, actor: .fox, near: near, contact: leaf,
            amount: work * w * a.during(0.49, 0.85))
        for (i, bone) in Self.cacheLeaves.enumerated() {
            let f = (a.t * 2 + Float(i) * 0.25).truncatingRemainder(dividingBy: 1)
            sk.put(
                bone, at: hole + V(-0.15 * f, 0.025 + 0.06 * sin(.pi * f), side * (0.02 + 0.09 * f)),
                rot: rz(f * 4), scale: bury * sin(.pi * f) * work * w * 0.8)
        }
        // Check the hiding place over one shoulder before leaving it.
        individualityLook(&sk, pitch: 0, yaw: 0.32 * a.during(0.82, 0.92), w: w)

    }
}

// MARK: - Personal habits and equipment
extension FoxCast {
    private func finishHabits(_ sk: inout Skeleton, _ m: LiveMotion) {

        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        guard a.name == "nestle" else { return }
        let work = a.during(0.05, 0.94, soft: 0.11)
        let rest = a.during(0.20, 0.84, soft: 0.14)
        sk.brush(rest * w) { t in V(-0.10 + 1.20 * t, -0.65 + 0.80 * t, side * 0.55 * (1 - t)) }
        settleRestingBrush(&sk)
        sk.nod(shift: V(0.01, -0.065, 0) * rest * w, yaw: side * 0.12 * rest * w, pitch: -0.26 * rest * w)
        let mouse = V(0.28, 0.038, side * 0.12)
        sk.put(Self.toy, at: mouse, rot: ry(0.12), scale: work * w)
        individualityHand(&sk, near: near, to: mouse + V(-0.015, 0.025, side * 0.018), w: rest * w)
        var face = Face()
        face.shut = 0.78 * rest * w
        face.look = UV(0, -0.15 * rest * w)
        face.jaw = 0.03 * sin(a.t * 1.8) * rest * w
        express(&sk, m, face)

    }
    private func directHabits(_ m: inout LiveMotion) {
        guard let a = Take(m) else { return }

        guard a.name == "nestle" else { return }
        m.sit = max(m.sit, CGFloat(0.72 * a.during(0.11, 0.90, soft: 0.13) * a.w))
        m.load += CGFloat(0.06 * a.during(0.18, 0.86) * a.w)

    }


    /// Stop the final, enlarged muzzle at the floor without moving a planted paw.
    /// Include the opening jaw and the rounded nose, rather than only the head pivot.
    private func settleGroundMuzzle(_ sk: inout Skeleton, floor: Float) {
        var low = Float.greatestFiniteMagnitude
        func note(_ bone: Bone, _ local: V) {
            low = min(low, (sk.origin(bone) + sk.basis(bone) * local).y)
        }
        for (bone, table, offset) in [(Bone.head, Self.skull, V.zero), (Self.jaw, Self.mandible, Self.hinge)] {
            for ring in table {
                for k in 0..<16 { note(bone, ring.at(Float(k) * 2 * .pi / 16) - offset) }
            }
        }
        func rounded(_ bone: Bone, _ centre: V, _ radii: V) {
            let r = sk.basis(bone), at = sk.origin(bone) + r * centre
            let drop = simd_length(V(r.columns.0.y * radii.x, r.columns.1.y * radii.y, r.columns.2.y * radii.z))
            low = min(low, at.y - drop)
        }
        rounded(.head, Self.noseTip - V(0.006, 0, 0), V(0.0135, 0.0115, 0.015))
        rounded(.head, V(0.142, -0.014, 0), V(0.040, 0.016, 0.034))
        rounded(Self.tongue, V(0.046, 0, 0), V(0.050, 0.005, 0.014))
        let lift = max(0, floor - low)
        guard lift > 0 else { return }
        sk.move(
            [.head, .earL, .earR, Self.jaw, Self.tongue] + Self.eyes + Self.upperLids + Self.lowerLids,
            by: V(0, lift, 0))
        sk.lay(.neck, from: sk.origin(.neck), to: sk.origin(.head), stretched: true)
    }

    /// The curl travels along the floor, including the intermediate quaternion poses.
    /// Preserve link length and axial twist instead of letting the brush swing through the shelf.
    private func settleRestingBrush(_ sk: inout Skeleton) {
        let link = max(0.001, simd_length(sk.origin(.tail1) - sk.origin(.tail0)))
        // A fox brush is up to 0.102 thick on either side of its chain.
        // The clearance applies during the sit as well as the finished curl.
        let floor: Float = 0.118
        var at = sk.origin(.tail0)
        for bone in Bone.tail {
            let old = sk.turn(bone), direction = old * V(0, -1, 0)
            let dy = min(link, max(-link, max(direction.y * link, floor - at.y)))
            var across = V(direction.x, 0, direction.z)
            if simd_length_squared(across) < 1e-8 { across = V(1, 0, 0) }
            let delta = simd_normalize(across) * sqrt(max(0, link * link - dy * dy)) + V(0, dy, 0)
            let newDirection = simd_normalize(delta)
            let turn = Skeleton.swing(from: direction, to: newDirection) * old
            sk.put(bone, at: at, rot: turn)
            at += delta
        }
    }
}
