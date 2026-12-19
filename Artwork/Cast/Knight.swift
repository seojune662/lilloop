import CoreGraphics
import Foundation
import LoopCore
import simd

/// The knight: what it has besides the rig it shares, and how each of its
/// turns (LoopCore/Antics/Knight.swift) looks. See Cast.swift.
///
/// Its rig is `Biped`, but nothing of the rig's photographic body is kept:
/// the armour is made here, plate by plate, on the rig's own bones, so that
/// it holds from every side. The sword hand is the near one (`armL`), the
/// shield is strapped to the far forearm (`elbowR`), the scabbard hangs at
/// the near hip.
struct KnightCast: CastMember {
    // MARK: Bones of its own

    private enum Part {
        static let visor = Bone.prop0, eyes = Bone.prop1
        static let fingersL = Bone.prop2, fingersR = Bone.prop3
        static let scabbard = Bone.prop4, sword = Bone.prop5, shield = Bone.prop6
        static let glint = Bone.prop7, burst = Bone.prop8, rag = Bone.prop9, rings = Bone.prop10
        static let zs: [Bone] = [.prop11, .prop12, .prop13]
        /// Inside Tripo's helmet, seen when its visor is up.
        static let shade = Bone.prop17
        static let pauldronL = Bone.wristL, pauldronR = Bone.wristR
        static let plume: [Bone] = [.tail0, .tail1, .tail2, .tail3, .tail4, .tail5]
        static let cape: [Bone] = [.cloth0, .cloth1, .cloth2, .cloth3, .cloth4, .cloth5, .cloth6, .cloth7, .cloth8]
    }

    /// Tripo's knight (CastFigure): its helmet's visor comes off the model
    /// onto the visor's bone and lifts about the rivets at the helmet's
    /// sides; behind it, a dark face with eyes. In the head's axes as the
    /// rig stands, measured on the model.
    private enum Helm {
        static let model = CastFigure.uses(.knight)
        static let pivot = V(0.037, 0.037, 0)
        /// What of the helmet is the visor: from the rivets forward, under
        /// the brow. What the skin gave mostly to the neck stays, as a chin
        /// guard would.
        static func visor(_ i: Int, _ p: V) -> Bool { p.x > 0.03 - 0.3 * max(0, 0.01 - p.y) && p.y < 0.047 && p.y > -0.05 }
        static let eyeLine = V(0, 0.008, 0)
        /// Where the hand takes the visor: its near lower corner.
        static let rim = V(0.09, -0.034, 0.04)
    }
    private static var visorPivot: V { Helm.model ? Helm.pivot : Size.visorPivot }
    private static var eyeLine: V { Helm.model ? Helm.eyeLine : Size.eyeLine }

    /// Measures the parts and the poses share, in body heights.
    private enum Size {
        static let visorPivot = V(0, 0.082, 0)
        static let eyeLine = V(0, 0.082, 0)
        static let knuckles = V(0, -0.056, 0)
        static let plumeRoot = V(-0.022, 0.176, 0)
        static let plumeLink: Float = 0.036
        static let capeRoot = V(-0.062, 0.264, 0)
        static let capeLink: Float = 0.056
        /// On the pelvis: where the scabbard's mouth hangs.
        static let scabbardMouth = V(0.068, 0.022, 0.118)
        static let blade: Float = 0.42
        /// On the far forearm: where the shield is strapped.
        static let strap = V(0.0, -0.075, -0.052)
    }

    // MARK: Paint

    private typealias Tile = KnightTile

    private struct Tiles {
        var steel = Tile(x: 0, y: 0, w: 256, h: 256, gloss: 0.52)
        var gold = Tile(x: 256, y: 0, w: 128, h: 128, gloss: 0.57)
        var dark = Tile(x: 384, y: 0, w: 128, h: 128, gloss: 0.23)
        var red = Tile(x: 256, y: 128, w: 128, h: 128, gloss: 0.04)
        var blue = Tile(x: 384, y: 128, w: 128, h: 128, gloss: 0.08)
        var device = Tile(x: 0, y: 256, w: 256, h: 256, gloss: 0.22)
        var leather = Tile(x: 256, y: 256, w: 64, h: 64, gloss: 0.1)
        var black = Tile(x: 320, y: 256, w: 64, h: 64)
        var eye = Tile(x: 384, y: 256, w: 64, h: 64, gloss: 0.23)
        var lining = Tile(x: 448, y: 256, w: 64, h: 64)
        var star = Tile(x: 256, y: 320, w: 96, h: 96, glow: 1)
        var burst = Tile(x: 352, y: 320, w: 96, h: 96, glow: 1)
        var zed = Tile(x: 448, y: 320, w: 64, h: 96, glow: 1)
        var arcs = Tile(x: 256, y: 416, w: 160, h: 96, glow: 1)
        var linen = Tile(x: 416, y: 416, w: 64, h: 64)
        init(page: Int) {
            steel.material = .metal; gold.material = .metal; dark.material = .metal
            red.material = .woven; lining.material = .woven; linen.material = .woven
            blue.material = .enamel; device.material = .enamel
            steel.page = page; gold.page = page; dark.page = page; red.page = page; blue.page = page
            device.page = page; leather.page = page; black.page = page; eye.page = page; lining.page = page
            star.page = page; burst.page = page; zed.page = page; arcs.page = page; linen.page = page
        }
    }

    private static func ink(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(
            srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }

    private typealias Lamp = (u: CGFloat, v: CGFloat, ru: CGFloat, rv: CGFloat, hex: Int, alpha: CGFloat)

    /// What a surface sees around it: from straight up at the top of the
    /// square to straight down at its bottom, from ahead at the left to
    /// behind at the right, with lamps hung in it.
    private static func surroundings(
        _ c: CGContext, _ t: Tile, _ stops: [(CGFloat, Int)], _ lamps: [Lamp] = []
    ) {
        let r = CGRect(x: CGFloat(t.x), y: CGFloat(t.y), width: CGFloat(t.w), height: CGFloat(t.h))
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        c.saveGState()
        c.clip(to: r)
        let colors = stops.map { ink($0.1) } as CFArray
        if let g = CGGradient(colorsSpace: space, colors: colors, locations: stops.map { $0.0 }) {
            c.drawLinearGradient(
                g, start: CGPoint(x: r.midX, y: r.minY), end: CGPoint(x: r.midX, y: r.maxY),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        for l in lamps {
            c.saveGState()
            c.translateBy(x: r.minX + l.u * r.width, y: r.minY + l.v * r.height)
            c.scaleBy(x: l.ru * r.width, y: l.rv * r.height)
            let fade = [ink(l.hex, l.alpha), ink(l.hex, l.alpha * 0.55), ink(l.hex, 0)] as CFArray
            if let g = CGGradient(colorsSpace: space, colors: fade, locations: [0, 0.5, 1]) {
                c.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
            }
            c.restoreGState()
        }
        c.restoreGState()
    }

    private static func star(_ c: CGContext, _ t: Tile, points: Int, inner: CGFloat, fill: Int, edge: Int, turn: CGFloat = 0) {
        let cx = CGFloat(t.x + t.w / 2), cy = CGFloat(t.y + t.h / 2), big = CGFloat(min(t.w, t.h)) * 0.46
        c.beginPath()
        for i in 0..<(points * 2) {
            let a = CGFloat(i) * .pi / CGFloat(points) + turn
            let r = i % 2 == 0 ? big : big * inner
            let p = CGPoint(x: cx + r * sin(a), y: cy - r * cos(a))
            if i == 0 { c.move(to: p) } else { c.addLine(to: p) }
        }
        c.closePath()
        c.setFillColor(ink(fill))
        c.setStrokeColor(ink(edge))
        c.setLineWidth(3)
        c.setLineJoin(.round)
        c.drawPath(using: .fillStroke)
    }

    private func individualityBasePages() -> [CGImage] {
        let t = Tiles(page: 0)
        let page = paintPage(width: 512, height: 512) { c in
            Self.surroundings(
                c, t.steel,
                [
                    (0, 0xEEF3F8), (0.18, 0xC4CFDB), (0.36, 0x8795A6), (0.46, 0xB9C4D0), (0.5, 0xA1ACB9),
                    (0.56, 0x4A525E), (0.64, 0x363D47), (0.78, 0x6B737F), (0.9, 0x8A919B), (1, 0x5D646E),
                ],
                [
                    (0.72, 0.2, 0.42, 0.2, 0x9DB9E6, 0.4), (0.3, 0.86, 0.5, 0.16, 0xC8AE86, 0.38),
                    (0.64, 0.45, 0.09, 0.3, 0x3C444F, 0.7), (0.31, 0.44, 0.075, 0.32, 0xFFFFFF, 0.95),
                    (0.88, 0.45, 0.05, 0.24, 0xFFFFFF, 0.4), (0.0, 0.47, 0.06, 0.2, 0xFFFFFF, 0.3),
                    (0.48, 0.47, 0.05, 0.25, 0x5A6470, 0.35),
                ])
            Self.surroundings(
                c, t.gold,
                [
                    (0, 0xFFF7D2), (0.2, 0xFFDE7C), (0.4, 0xE2AB3C), (0.52, 0xFFDA74), (0.58, 0x8C5C16),
                    (0.66, 0x70460F), (0.8, 0xBA862A), (1, 0x8E6018),
                ], [(0.33, 0.44, 0.09, 0.3, 0xFFFFFF, 0.8), (0.64, 0.42, 0.1, 0.25, 0x7A4E12, 0.5)])
            Self.surroundings(
                c, t.dark, [(0, 0x6C7682), (0.45, 0x3A414B), (0.6, 0x20242B), (1, 0x2C3139)],
                [(0.33, 0.42, 0.08, 0.25, 0x9AA6B4, 0.5)])
            Self.surroundings(
                c, t.red, [(0, 0xF25A6E), (0.35, 0xD43C52), (0.55, 0xBA2C44), (0.8, 0x8C1E32), (1, 0x721627)],
                [
                    (0.13, 0.5, 0.07, 0.42, 0xFF8A99, 0.4), (0.33, 0.5, 0.06, 0.42, 0x6A1020, 0.45),
                    (0.6, 0.5, 0.08, 0.4, 0xFF7586, 0.25), (0.84, 0.5, 0.07, 0.4, 0x5E0E1C, 0.4),
                ])
            Self.surroundings(c, t.blue, [(0, 0x6C9BE8), (0.4, 0x3E6CC0), (0.6, 0x2C52A0), (1, 0x1C3670)])
            Self.surroundings(c, t.leather, [(0, 0xB88A5E), (0.45, 0x7A4E2C), (0.65, 0x4E2F18), (1, 0x5C3A20)])
            Self.surroundings(c, t.black, [(0, 0x1B1E25), (1, 0x101216)])
            Self.surroundings(c, t.eye, [(0, 0xFFF6CF), (1, 0xFFF0B8)])
            Self.surroundings(c, t.lining, [(0, 0x97253A), (1, 0x5C1223)])
            Self.surroundings(c, t.linen, [(0, 0xFFE88A), (0.5, 0xF2C94C), (1, 0xB98A22)])

            // The shield: azure, a chevron and an annulet or.
            Self.surroundings(c, t.device, [(0, 0x4F82D8), (0.55, 0x345FB4), (1, 0x25438C)])
            let x0 = CGFloat(t.device.x), y0 = CGFloat(t.device.y), s = CGFloat(t.device.w)
            func at(_ u: CGFloat, _ v: CGFloat) -> CGPoint { CGPoint(x: x0 + u * s, y: y0 + v * s) }
            for (width, hex) in [(0.17, 0x9A6A14), (0.125, 0xF6C84A), (0.04, 0xFFEFA8)] as [(CGFloat, Int)] {
                c.beginPath()
                c.move(to: at(0.02, 0.6))
                c.addLine(to: at(0.5, 0.2 + (0.17 - width) * 0.35))
                c.addLine(to: at(0.98, 0.6))
                c.setStrokeColor(Self.ink(hex))
                c.setLineWidth(width * s)
                c.setLineJoin(.miter)
                c.strokePath()
            }
            for (width, hex) in [(0.075, 0x9A6A14), (0.045, 0xF6C84A)] as [(CGFloat, Int)] {
                c.setStrokeColor(Self.ink(hex))
                c.setLineWidth(width * s)
                c.strokeEllipse(in: CGRect(x: x0 + 0.385 * s, y: y0 + 0.555 * s, width: 0.23 * s, height: 0.23 * s))
            }

            KnightArmour.forge(c)
            Self.star(c, t.star, points: 4, inner: 0.16, fill: 0xFFFDF0, edge: 0xF0B43C)
            Self.star(c, t.burst, points: 9, inner: 0.48, fill: 0xFFF3B0, edge: 0xE8862A, turn: 0.2)
            // A letter Z, and the lines a ringing helmet gives off.
            let z = t.zed
            for (width, hex) in [(13, 0x2B3445), (6, 0xF4F7FB)] as [(CGFloat, Int)] {
                c.beginPath()
                c.move(to: CGPoint(x: CGFloat(z.x) + 14, y: CGFloat(z.y) + 22))
                c.addLine(to: CGPoint(x: CGFloat(z.x) + 50, y: CGFloat(z.y) + 22))
                c.addLine(to: CGPoint(x: CGFloat(z.x) + 14, y: CGFloat(z.y) + 74))
                c.addLine(to: CGPoint(x: CGFloat(z.x) + 50, y: CGFloat(z.y) + 74))
                c.setStrokeColor(Self.ink(hex))
                c.setLineWidth(width)
                c.setLineCap(.round)
                c.setLineJoin(.round)
                c.strokePath()
            }
            let a = t.arcs
            let middle = CGPoint(x: CGFloat(a.x + a.w / 2), y: CGFloat(a.y + a.h / 2))
            for (width, hex) in [(9, 0x2B3445), (4, 0xFFF3B0)] as [(CGFloat, Int)] {
                for side: CGFloat in [0, .pi] {
                    for radius: CGFloat in [44, 62] {
                        c.beginPath()
                        c.addArc(center: middle, radius: radius, startAngle: side - 0.5, endAngle: side + 0.5, clockwise: false)
                        c.setStrokeColor(Self.ink(hex))
                        c.setLineWidth(width)
                        c.setLineCap(.round)
                        c.strokePath()
                    }
                }
            }
        }
        return page.map { [$0] } ?? []
    }

    // MARK: Building

    /// One cut across a part made on a lathe that need not be round: how
    /// high, how far ahead of the axis its middle is, and its half sizes
    /// fore and aft and from side to side.
    private typealias Ring = (y: Float, x: Float, a: Float, b: Float)

    /// More cuts between the given ones, on a curve through them.
    private static func smooth(_ rings: [Ring], _ parts: Int) -> [Ring] {
        guard rings.count > 1, parts > 1 else { return rings }
        func spline(_ p0: Float, _ p1: Float, _ p2: Float, _ p3: Float, _ t: Float) -> Float {
            let a = 2 * p1, b = p2 - p0, c = 2 * p0 - 5 * p1 + 4 * p2 - p3, d = -p0 + 3 * p1 - 3 * p2 + p3
            return 0.5 * (a + b * t + c * t * t + d * t * t * t)
        }
        var out = [Ring]()
        for i in 0..<(rings.count - 1) {
            let r0 = rings[max(0, i - 1)], r1 = rings[i], r2 = rings[i + 1], r3 = rings[min(rings.count - 1, i + 2)]
            for k in 0..<parts {
                let t = Float(k) / Float(parts)
                out.append(
                    (
                        mixf(r1.y, r2.y, t), spline(r0.x, r1.x, r2.x, r3.x, t), max(0.0005, spline(r0.a, r1.a, r2.a, r3.a, t)),
                        max(0.0005, spline(r0.b, r1.b, r2.b, r3.b, t))
                    ))
            }
        }
        out.append(rings[rings.count - 1])
        return out
    }

    /// The cut through such a part at any height.
    private static func cut(_ rings: [Ring], _ y: Float) -> Ring {
        guard let first = rings.first, let last = rings.last else { return (y, 0, 0, 0) }
        let rising = last.y > first.y
        if rising ? y <= first.y : y >= first.y { return first }
        for i in 1..<rings.count {
            let a = rings[i - 1], b = rings[i]
            if rising ? y <= b.y : y >= b.y {
                let t = (y - a.y) / (b.y - a.y)
                return (y, mixf(a.x, b.x, t), mixf(a.a, b.a, t), mixf(a.b, b.b, t))
            }
        }
        return last
    }

    private static let skull: [Ring] = smooth(
        [
            (-0.026, 0.002, 0.046, 0.048), (-0.012, 0.003, 0.060, 0.060), (0.012, 0.003, 0.071, 0.069),
            (0.045, 0.001, 0.081, 0.076), (0.086, -0.001, 0.083, 0.077), (0.123, -0.007, 0.079, 0.070),
            (0.151, -0.010, 0.062, 0.053), (0.171, -0.012, 0.026, 0.025), (0.178, -0.012, 0.001, 0.002),
        ], 2)

    private static let chest: [Ring] = smooth(
        [
            (-0.022, 0, 0.077, 0.096), (0.04, 0, 0.075, 0.091), (0.09, 0.006, 0.078, 0.093),
            (0.15, 0.014, 0.086, 0.101), (0.2, 0.012, 0.084, 0.103), (0.245, 0.004, 0.069, 0.095),
            (0.275, 0, 0.052, 0.07), (0.292, 0, 0.04, 0.046),
        ], 3)

    /// A point on the visor, in the visor's own frame: `turn` round the
    /// face from the middle, `s` from its brow (0) to its chin (1), `out`
    /// how far off its surface.
    private static func visor(_ turn: Float, _ s: Float, out: Float = 0) -> V {
        let y = mixf(0.118, 0.01, s)
        let ring = cut(skull, y)
        let beak = sin(.pi * pow(s, 0.85))
        let prow = 0.019 * pow(max(0,1-abs(turn)/1.30),0.65) * pow(max(0, beak),0.92)
        let tuck = 0.017 * ease((s - 0.72) / 0.28)
        let a = ring.a + 0.007 + prow - tuck + out, b = ring.b + 0.007 - 0.5 * tuck + out
        return V(ring.x + a * cos(turn), y, b * sin(turn)) - Size.visorPivot
    }

    /// Behind Tripo's visor: the dark inside of the helmet and two eyes
    /// in it, which blink and look about as the code knight's do.
    private func helm(_ mesh: inout Skin, _ t: Tiles) {
        mesh.orb(Part.shade, t.black, at: V(0.0, 0.01, 0), radii: V(0.042, 0.038, 0.035), rows: 10, sides: 18)
        for side: Float in [-1, 1] {
            let turn = side * 0.35
            let p = V(0.041, 0, side * 0.0155)
            let out = V(cos(turn), 0, sin(turn))
            mesh.orb(Part.eyes, t.eye, at: p, radii: V(0.0026, 0.0042, 0.0072), rot: ry(-turn), rows: 8, sides: 16)
            var iris = t.leather
            iris.gloss = 0.40
            mesh.orb(Part.eyes, iris, at: p + out * 0.0024, radii: V(0.0008, 0.0036, 0.0032), rot: ry(-turn), rows: 7, sides: 16)
            mesh.orb(Part.eyes, t.black, at: p + out * 0.003, radii: V(0.0005, 0.0024, 0.0018), rot: ry(-turn), rows: 6, sides: 12)
            var reflection = t.eye
            reflection.light = 1.4
            reflection.gloss = 0.55
            mesh.orb(Part.eyes, reflection, at: p + out * 0.0034 + V(0, 0.0012, -0.001),
                     radii: V(0.0005, 0.0007, 0.0006), rot: ry(-turn), rows: 4, sides: 8)
        }
    }

    private static func shieldHalf(_ y: Float) -> Float {
        if y >= 0.03 { return 0.118 - 0.012 * ease((y - 0.1) / 0.035) }
        return 0.118 * cos(0.5 * .pi * pow(min(1, (0.03 - y) / 0.205), 1.25))
    }

    /// With Tripo's knight (CastFigure) the rig takes the model's shoulders and head.
    func tune(_ study: inout Biped.Study) { CastFigure.tune(&study, .knight) }

    func build(_ mesh: inout Skin, paint: Int) {
        let t = Tiles(page: paint)
        if let whole = CastFigure.whole(.knight) {
            // The whole model wears the armour, helmet and plume; the sword,
            // its scabbard, the shield, the cape and the turns' effects stay ours.
            arms(&mesh, t)
            effects(&mesh, t)
            cape(&mesh, t)
            buildIndividuality(&mesh, page: paint + 1)
            helm(&mesh, t)
            CastFigure.dress(&mesh, whole, rest: Biped(.knight).pose(LiveMotion(), view: .wall),
                             lift: CastFigure.Lift(bone: .head, prop: Part.visor, origin: Helm.pivot, keep: Helm.visor))
            return
        }
        mesh.remove([
            .head, .neck, .trunk, .pelvis, .gear, .armL, .armR, .elbowL, .elbowR, .handL, .handR, .thighL, .thighR,
            .calfL, .calfR, .footL, .footR,
        ])
        helmet(&mesh, t)
        torso(&mesh, t)
        for near in [true, false] {
            arm(&mesh, t, near: near)
            leg(&mesh, t, near: near)
        }
        plume(&mesh, t)
        cape(&mesh, t)
        arms(&mesh, t)
        effects(&mesh, t)
    
        buildIndividuality(&mesh, page: paint + 1)
    }

    private func helmet(_ mesh: inout Skin, _ t: Tiles) {
        mesh.tube(.head, t.steel, Self.skull, sides: 40)
        // The comb over the crown, the band under it and the hinge of the visor.
        KnightArmour.edge(&mesh,.head,t.steel,[V(0.072,0.118,0),V(0.060,0.150,0),V(0.024,0.176,0),
            V(-0.031,0.177,0),V(-0.072,0.148,0),V(-0.090,0.108,0)],radius:0.0024)
        let brow = Self.cut(Self.skull, 0.126)
        mesh.tube(
            .head, t.gold,
            [
                (0.119, brow.x, brow.a + 0.006, brow.b + 0.006), (0.126, brow.x, brow.a + 0.0045, brow.b + 0.0045),
                (0.133, brow.x, brow.a - 0.001, brow.b - 0.001),
            ], sides: 20, caps: false)
        for side: Float in [-1, 1] {
            mesh.orb(.head, t.gold, at: V(0, 0.082, side * 0.082), radii: V(0.010, 0.010, 0.004), rows: 6, sides: 12)
        }
        mesh.tube(
            .head, t.gold, at: V(-0.012, 0.162, 0), rot: rz(0.35),
            [(0, 0, 0.016, 0.016), (0.012, 0, 0.012, 0.012), (0.024, 0, 0.012, 0.012)], sides: 10)
        // The opening of the face, dark, a little off the steel under it.
        mesh.sheet(t.black, rows: 4, cols: 8, wrap: false, bone: { _ in .head }, inside: { _, _ in V(0, 0.08, 0) }) { u, v in
            let y = mixf(0.112, 0.044, v), turn = (u - 0.5) * 2.2
            let ring = Self.cut(Self.skull, y)
            return V(ring.x + (ring.a + 0.002) * cos(turn), y, (ring.b + 0.002) * sin(turn))
        }
        for side: Float in [-1, 1] {
            let turn = side * 0.4
            let ring = Self.cut(Self.skull, Size.eyeLine.y)
            let p = V(ring.x + (ring.a + 0.0035) * cos(turn), 0, (ring.b + 0.0035) * sin(turn))
            mesh.orb(
                Part.eyes, t.eye, at: p, radii: V(0.003, 0.0048, 0.0085), rot: ry(-turn), rows: 8, sides: 16)
            let out=V(cos(turn),0,sin(turn))
            var iris=t.leather;iris.gloss=0.40
            mesh.orb(Part.eyes,iris,at:p+out*0.0028,radii:V(0.0009,0.0041,0.0037),rot:ry(-turn),rows:7,sides:16)
            mesh.orb(Part.eyes,t.black,at:p+out*0.0035,radii:V(0.0006,0.0027,0.0020),rot:ry(-turn),rows:6,sides:12)
            var reflection=t.eye;reflection.light=1.4;reflection.gloss=0.55
            mesh.orb(Part.eyes,reflection,at:p+out*0.004+V(0,0.0014,-0.0011),
                radii:V(0.0005,0.0008,0.0007),rot:ry(-turn),rows:4,sides:8)
        }
        // The visor, on a bone of its own so that it lifts.
        for span:(Float,Float) in [(0,0.292),(0.359,1)] {
            mesh.sheet(t.steel,rows:18,cols:44,wrap:false,bone:{_ in Part.visor},inside:{_,_ in .zero}) {u,v in
                Self.visor((u-0.5)*3.5,mixf(span.0,span.1,v))
            }
        }
        for side:Float in [-1,1] {
            mesh.sheet(t.steel,rows:3,cols:8,wrap:false,bone:{_ in Part.visor},inside:{_,_ in .zero}) {u,v in
                Self.visor(side*mixf(1.20,1.75,u),mixf(0.292,0.359,v))
            }
            for s:Float in [0.292,0.359] {
                KnightArmour.edge(&mesh,Part.visor,t.steel,(0...24).map {Self.visor(side*Float($0)/24*1.22,s,out:0.001)},radius:0.0010)
            }
        }
        mesh.sheet(t.steel,rows:4,cols:3,wrap:false,bone:{_ in Part.visor},inside:{_,_ in .zero}) {u,v in
            Self.visor((u-0.5)*0.085,mixf(0.292,0.359,v),out:0.001)
        }
        for side: Float in [-1, 1] {
            for k in 0..<3 {
                let turn = side * (0.5 + 0.2 * Float(k))
                mesh.sheet(t.black, rows: 6, cols: 3, wrap: false, bone: { _ in Part.visor }, inside: { _, _ in .zero }) { u, v in
                    Self.visor(turn + (u - 0.5) * 0.045, mixf(0.56, 0.74, v), out: 0.003)
                }
            }
        }
        mesh.sheet(t.gold, rows: 3, cols: 46, wrap: false, bone: { _ in Part.visor }, inside: { _, _ in .zero }) { u, v in
            Self.visor((u - 0.5) * 3.5, mixf(0, 0.075, v), out: 0.0025)
        }
        mesh.sheet(t.gold, rows: 3, cols: 46, wrap: false, bone: { _ in Part.visor }, inside: { _, _ in V(0, -0.05, 0) }) { u, v in
            Self.visor((u - 0.5) * 3.5, mixf(0.93, 1, v), out: 0.0025)
        }
        // The moving visor carries the rounded heads of its fasteners.
        for side: Float in [-1, 1] {
            for s: Float in [0.18, 0.52, 0.83] {
                mesh.orb(Part.visor, t.gold, at: Self.visor(side * 1.34, s, out: 0.0016),
                    radii: V(repeating: 0.0035), rows: 5, sides: 8)
            }
            let at = V(0, 0.082, side * 0.096)
            mesh.orb(.head, t.dark, at: at, radii: V(0.0065,0.0065,0.0018), rows: 6, sides: 10)
            mesh.orb(.head, t.steel, at: at + V(0,0,side * 0.0015), radii: V(0.0048,0.0048,0.002),
                rows: 5, sides: 6)
        }
        // The gorget, in three lames that spread over the shoulders.
        mesh.tube(
            .neck, t.dark, [(0.03, 0, 0.04, 0.04), (0.0, 0, 0.044, 0.044), (-0.04, 0, 0.046, 0.046)], sides: 12)
        mesh.tube(
            .neck, t.steel,
            [
                (0.012, 0, 0.049, 0.05), (-0.006, 0, 0.056, 0.058), (-0.008, 0, 0.053, 0.055),
                (-0.028, 0, 0.064, 0.07), (-0.03, 0, 0.061, 0.067), (-0.052, 0, 0.074, 0.086),
                (-0.058, 0, 0.07, 0.082),
            ], sides: 16, fine: 1, caps: false)
        mesh.tube(
            .neck, t.gold, [(0.02, 0, 0.047, 0.048), (0.012, 0, 0.051, 0.052), (0.006, 0, 0.049, 0.05)], sides: 14,
            fine: 1, caps: false)
        KnightArmour.mail(&mesh,.neck,t.dark,radius:0.047,from:0.008,rows:7)
        // Rolled edges and the flush hinge pins give the moving shell thickness.
        for v: Float in [0, 1] {
            let path = (0...40).map { Self.visor((Float($0) / 40 - 0.5) * 3.5, v, out: 0.0018) }
            KnightArmour.edge(&mesh, Part.visor, t.steel, path, radius: 0.0015)
        }
    }

    private func torso(_ mesh: inout Skin, _ t: Tiles) {
        // The padded arming doublet continues behind all floating plates.
        // It closes the abdomen when trunk, pelvis and fauld turn separately.
        mesh.tube(.trunk, t.dark, [(-0.055, 0, 0.074, 0.092), (0.035, 0, 0.075, 0.092), (0.095, 0, 0.071, 0.087)], sides: 28)
        mesh.tube(.pelvis, t.dark, [(-0.065, 0, 0.077, 0.098), (-0.005, 0, 0.084, 0.105), (0.060, 0, 0.076, 0.093)], sides: 28)
        mesh.tube(.trunk, t.steel, Self.chest, sides: 48, fine: 1)
        // A narrow raised keel follows the curvature of the breastplate.
        // Set the branch tips just inside it so the two plates read as one.
        for sign: Float in [-1, 1] {
            mesh.sheet(t.steel, rows: 18, cols: 5, wrap: false, bone: { _ in .trunk },
                inside: { _, v in V(0,mixf(0.137,0.258,v),0) }) { u, v in
                let y = mixf(0.137,0.258,v)
                let ring = Self.cut(Self.chest,y)
                let turn = sign * (u * 0.13 + 0.76 * v * v)
                let lift = 0.001 + sin(.pi * u) * 0.005 * sin(.pi * v)
                return V(ring.x + (ring.a + lift) * cos(turn),y,(ring.b + lift) * sin(turn))
            }
            for k in 0..<5 {
                let angle = sign * (Float(k) * 0.24 + 0.12)
                let y = 0.094 + 0.034 * pow(max(0,cos(angle)),3)
                let band = Self.cut(Self.chest,y)
                let p = V(band.x + (band.a + 0.004) * cos(angle), y, (band.b + 0.004) * sin(angle))
                mesh.orb(.trunk,t.dark,at:p,radii:V(repeating:0.0033),rows:4,sides:8)
            }
        }
        // The edge of the plackart, rising to a point on the breast.
        mesh.sheet(t.gold, rows: 1, cols: 22, wrap: true, bone: { _ in .trunk }, inside: { _, _ in V(0, 0.1, 0) }) { u, v in
            let turn = u * 2 * .pi
            let y = 0.094 + 0.034 * pow(max(0, cos(turn)), 3) + mixf(0.006, -0.006, v)
            let ring = Self.cut(Self.chest, y)
            let out: Float = 0.003
            return V(ring.x + (ring.a + out) * cos(turn), y, (ring.b + out) * sin(turn))
        }
        // Belt and buckle.
        let waist = Self.cut(Self.chest, 0.04)
        mesh.tube(
            .trunk, t.leather,
            [
                (0.026, 0, waist.a + 0.007, waist.b + 0.007), (0.04, 0, waist.a + 0.009, waist.b + 0.009),
                (0.054, 0, waist.a + 0.008, waist.b + 0.008),
            ], sides: 18, fine: 1, caps: false)
        let buckle = [V(waist.a + 0.012, 0.029, -0.013), V(waist.a + 0.012, 0.051, -0.013),
                      V(waist.a + 0.012, 0.051, 0.013), V(waist.a + 0.012, 0.029, 0.013), V(waist.a + 0.012, 0.029, -0.013)]
        KnightArmour.edge(&mesh, .trunk, t.gold, buckle, radius: 0.002)
        KnightArmour.edge(&mesh, .trunk, t.steel, [V(waist.a + 0.014, 0.04, 0.012), V(waist.a + 0.014, 0.04, -0.008)], radius: 0.0011)
        for y: Float in [0.030, 0.050] {
            for i in 0..<60 where i % 2 == 0 {
                let a = Float(i) / 60 * 2 * Float.pi, b = a + 0.055
                KnightArmour.edge(&mesh, .trunk, t.linen, [V((waist.a + 0.009) * cos(a), y, (waist.b + 0.009) * sin(a)),
                    V((waist.a + 0.009) * cos(b), y, (waist.b + 0.009) * sin(b))], radius: 0.0003)
            }
        }
        // The clasps of the cape.
        for side: Float in [-1, 1] {
            mesh.orb(.trunk, t.gold, at: V(0.036, 0.262, side * 0.06), radii: V(0.012, 0.012, 0.012), rows: 5, sides: 8)
        }
        // Mail under the fauld, the fauld in three lames, and a red skirt.
        mesh.orb(.pelvis, t.dark, at: .zero, radii: V(0.082, 0.075, 0.105), rows: 12, sides: 24)
        mesh.tube(
            .gear, t.steel,
            [
                (0.03, 0, 0.066, 0.083), (0.004, 0, 0.076, 0.093), (0.002, 0, 0.072, 0.089),
                (-0.022, 0, 0.083, 0.101), (-0.024, 0, 0.079, 0.097), (-0.05, 0, 0.091, 0.11),
                (-0.054, 0, 0.086, 0.105),
            ], sides: 20, fine: 1, caps: false)
        mesh.tube(
            .gear, t.red,
            [(-0.03, 0, 0.072, 0.092), (-0.06, 0, 0.075, 0.097), (-0.1, 0, 0.079, 0.104)], sides: 20, fine: 2,
            caps: false)
        mesh.tube(
            .gear, t.gold, [(-0.096, 0, 0.0795, 0.1045), (-0.106, 0, 0.081, 0.106)], sides: 20, fine: 1, caps: false)
    }

    private func pauldron(_ mesh: inout Skin, _ t: Tiles, bone: Bone, side: Float) {
        // The shallow shoulder cap is independent of the sliding outer lames.
        mesh.tube(bone, t.steel, at: V(0, 0, side * 0.006),
            [(0.048, -0.002, 0.003, 0.004), (0.039, -0.002, 0.030, 0.029), (0.021, 0, 0.050, 0.047),
             (-0.004, 0, 0.059, 0.053), (-0.026, 0, 0.057, 0.052)], sides: 36, fine: 3, caps: false)
        for layer in 0..<3 {
            let start = -0.020 - Float(layer) * 0.022
            func lame(_ u: Float, _ v: Float) -> V {
                let turn = mixf(-0.20, .pi + 0.20, u)
                let radius = 0.059 - Float(layer) * 0.003 - v * 0.003
                let y = start - v * (0.028 + 0.006 * sin(u * .pi))
                return V(radius * cos(turn), y, side * (0.006 + (radius - 0.005) * sin(turn)))
            }
            mesh.sheet(t.steel, rows: 7, cols: 28, wrap: false, bone: { _ in bone },
                       inside: { _, v in V(0, start - v * 0.030, 0) }) { u, v in lame(u, v) }
            KnightArmour.edge(&mesh, bone, layer == 2 ? t.gold : t.steel,
                             (0...28).map { lame(Float($0) / 28, 1) }, radius: layer == 2 ? 0.0014 : 0.0011)
            for u: Float in [0.10, 0.90] {
                let point = lame(u, 0.33)
                KnightArmour.rivet(&mesh, bone, t.gold, at: point, normal: V(point.x, 0, point.z), radius: 0.0021)
            }
        }
    }

    private func arm(_ mesh: inout Skin, _ t: Tiles, near: Bool) {
        let side: Float = near ? 1 : -1
        let upper: Bone = near ? .armL : .armR, fore: Bone = near ? .elbowL : .elbowR
        let hand: Bone = near ? .handL : .handR, pad: Bone = near ? Part.pauldronL : Part.pauldronR
        let fingers: Bone = near ? Part.fingersL : Part.fingersR
        mesh.orb(upper, t.dark, at: V(0, -0.012, 0), radii: V(0.040, 0.042, 0.038), rows: 10, sides: 20)
        mesh.tube(upper, t.steel,
            [(0.018, 0, 0.035, 0.034), (-0.035, 0, 0.040, 0.038), (-0.095, 0, 0.036, 0.035), (-0.141, 0, 0.032, 0.031)],
            sides: 28, fine: 3)
        pauldron(&mesh, t, bone: pad, side: side)
        KnightArmour.joint(&mesh, upper: upper, lower: fore, length: 0.166, radius: 0.032, tile: t.dark)
        // A shallow forged cup covers the elbow point, with a swept side wing.
        func couter(_ u: Float, _ v: Float) -> V {
            let turn = .pi + (u - 0.5) * 3.5
            let radius = 0.014 + 0.023 * pow(max(0, sin(v * .pi)), 0.7)
            return V(-0.010 + radius * cos(turn), mixf(0.032, -0.040, v), radius * sin(turn))
        }
        mesh.sheet(t.steel, rows: 12, cols: 24, wrap: false, bone: { _ in fore }, inside: { _, _ in .zero }) { u, v in couter(u, v) }
        KnightArmour.edge(&mesh, fore, t.steel, (0...24).map { couter(Float($0) / 24, 0.95) }, radius: 0.0014)
        mesh.sheet(t.steel, rows: 8, cols: 10, wrap: false, bone: { _ in fore }, inside: { _, _ in .zero }) { u, v in
            let y = mixf(0.030, -0.035, v), arch = sin(v * .pi)
            return V(mixf(-0.031, 0.013, u), y, side * (0.027 + 0.018 * arch + 0.004 * sin(u * .pi)))
        }
        mesh.tube(fore, t.steel,
            [(-0.024, 0, 0.032, 0.031), (-0.062, -0.002, 0.035, 0.033), (-0.122, 0, 0.028, 0.026), (-0.164, 0, 0.024, 0.023)],
            sides: 28, fine: 3)
        mesh.tube(fore, t.leather, [(-0.100, -0.001, 0.031, 0.029), (-0.108, -0.001, 0.0305, 0.0285)], sides: 28, fine: 1, caps: false)
        KnightArmour.rivet(&mesh, fore, t.steel, at: V(-0.001, -0.104, side * 0.030), normal: V(0, 0, side))
        // The gauntlet: a flared cuff, the back of the hand, a thumb, and
        // four fingers on a bone that curls them.
        mesh.tube(
            hand, t.steel,
            [(0.052, 0, 0.043, 0.041), (0.03, 0, 0.037, 0.035), (0.006, 0, 0.03, 0.027), (-0.006, 0, 0.029, 0.022)],
            sides: 12, fine: 2)
        mesh.tube(
            hand, t.gold, [(0.058, 0, 0.0445, 0.0425), (0.05, 0, 0.0445, 0.0425), (0.046, 0, 0.041, 0.039)], sides: 12,
            fine: 1, caps: false)
        mesh.orb(hand, t.steel, at: V(0.002, -0.031, 0), radii: V(0.032, 0.034, 0.02), rows: 6, sides: 10)
        let thumb = simd_normalize(V(0.78, -0.6, -side * 0.22))
        mesh.tube(
            hand, t.steel, at: V(0.022, -0.016, -side * 0.004), rot: Skeleton.swing(from: up3, to: thumb),
            [(0, 0, 0.011, 0.011), (0.022, 0, 0.0105, 0.0105), (0.04, 0, 0.008, 0.008)], sides: 7, fine: 1)
        for k in 0..<4 {
            let x = -0.0225 + 0.015 * Float(k)
            let long: Float = k == 1 || k == 2 ? 1 : 0.86
            mesh.tube(
                fingers, t.steel, at: V(x, 0.004, 0), rot: rx(.pi),
                [(0, 0, 0.0105, 0.0115), (0.027 * long, 0, 0.0102, 0.011)], sides: 6, fine: 1)
            let tip = Skeleton.swing(from: up3, to: V(0, -cos(0.6), -side * sin(0.6)))
            mesh.tube(
                fingers, t.steel, at: V(x, 0.004 - 0.025 * long, 0), rot: tip,
                [(0, 0, 0.0102, 0.011), (0.024 * long, 0, 0.0085, 0.009)], sides: 6, fine: 1)
        }
    }

    private func leg(_ mesh: inout Skin, _ t: Tiles, near: Bool) {
        let side: Float = near ? 1 : -1
        let thigh: Bone = near ? .thighL : .thighR, shin: Bone = near ? .calfL : .calfR
        let foot: Bone = near ? .footL : .footR
        mesh.tube(thigh, t.steel,
            [(0.022, 0, 0.049, 0.048), (-0.036, 0.001, 0.058, 0.054), (-0.108, 0.002, 0.055, 0.051),
             (-0.165, 0.001, 0.047, 0.044), (-0.194, 0, 0.042, 0.040)], sides: 28, fine: 3)
        // Three sliding tasset leaves overlap the cuisse and one another.
        for layer in 0..<3 {
            func tasset(_ u: Float, _ v: Float) -> V {
                let turn = (u - 0.5) * 2.0 + side * 0.48
                let bottom = -0.042 - Float(layer) * 0.041 + 0.012 * pow(2 * u - 1, 2)
                let y = mixf(0.013 - Float(layer) * 0.041, bottom, v)
                let r = 0.072 - Float(layer) * 0.001 + 0.003 * v + 0.0015 * sin(u * .pi)
                return V(0.003 + r * cos(turn), y, (r - 0.004) * sin(turn))
            }
            mesh.sheet(t.steel, rows: 8, cols: 18, wrap: false, bone: { _ in thigh },
                       inside: { _, v in V(0, 0.013 - Float(layer) * 0.041 - v * 0.055, 0) }) { u, v in tasset(u, v) }
            KnightArmour.edge(&mesh, thigh, layer == 2 ? t.gold : t.steel,
                             (0...20).map { tasset(Float($0) / 20, 1) }, radius: 0.0014)
            for u: Float in [0.10, 0.90] {
                let point = tasset(u, 0.25)
                KnightArmour.rivet(&mesh, thigh, t.steel, at: point, normal: V(point.x, 0, point.z), radius: 0.0023)
            }
        }
        for z: Float in [-0.033, 0.033] {
            mesh.facet(thigh, t.leather, [V(0.074, 0.027, z - 0.006), V(0.078, -0.018, z - 0.006),
                       V(0.078, -0.018, z + 0.006), V(0.074, 0.027, z + 0.006)], out: right3)
            KnightArmour.rivet(&mesh, thigh, t.gold, at: V(0.079, -0.012, z), normal: right3, radius: 0.002)
        }
        KnightArmour.joint(&mesh, upper: thigh, lower: shin, length: 0.217, radius: 0.041, tile: t.dark, span: 0.032)
        func knee(_ u: Float, _ v: Float) -> V {
            let turn = (u - 0.5) * 3.4
            let r = 0.012 + 0.038 * pow(max(0, sin(v * .pi)), 0.65)
            return V(0.009 + r * cos(turn), mixf(0.040, -0.049, v), r * 0.96 * sin(turn))
        }
        mesh.sheet(t.steel, rows: 16, cols: 28, wrap: false, bone: { _ in shin },
                   inside: { _, _ in V(0, -0.004, 0) }) { u, v in knee(u, v) }
        KnightArmour.edge(&mesh, shin, t.steel, (0...28).map { knee(Float($0) / 28, 0.93) }, radius: 0.0015)
        mesh.sheet(t.steel, rows: 10, cols: 12, wrap: false, bone: { _ in shin }, inside: { _, _ in .zero }) { u, v in
            let sweep = sin(v * .pi)
            return V(mixf(-0.020, 0.025, u), mixf(0.032, -0.035, v),
                     side * (0.038 + 0.018 * sweep + 0.004 * sin(u * .pi)))
        }
        let greave: [Ring] = Self.smooth([
            (-0.018, 0, 0.041, 0.040), (-0.073, -0.006, 0.047, 0.043),
            (-0.132, -0.004, 0.040, 0.035), (-0.192, 0, 0.031, 0.029),
            (-0.215, 0, 0.033, 0.031), (-0.232, 0, 0.038, 0.035)], 3)
        func shinPlate(_ y: Float, _ a: Float, _ out: Float = 0) -> V {
            let r = Self.cut(greave, y)
            let ridge = 0.0035 * pow(max(0, cos(a)), 12) * sin(.pi * (-y - 0.018) / 0.214)
            let worked = 0.00018 * sin(y * 172 + a * 17) * sin(y * 93 - a * 11)
            return V(r.x + (r.a + out + ridge + worked) * cos(a), y, (r.b + out + worked) * sin(a))
        }
        mesh.sheet(t.steel, rows: 42, cols: 36, wrap: true, bone: { _ in shin },
                   inside: { _, v in V(0, mixf(-0.018, -0.232, v), 0) }) { u, v in
            shinPlate(mixf(-0.018, -0.232, v), u * 2 * .pi)
        }
        // Rear closure straps and a folded ankle lip break up the long greave.
        for y: Float in [-0.074, -0.166] {
            mesh.sheet(t.leather, rows: 2, cols: 22, wrap: false, bone: { _ in shin },
                       inside: { _, _ in V(0, y, 0) }) { u, v in
                shinPlate(y - 0.009 * v, mixf(1.15, 2 * .pi - 1.15, u), 0.0012)
            }
            let pin = shinPlate(y - 0.004, side > 0 ? 1.20 : 2 * .pi - 1.20, 0.002)
            KnightArmour.rivet(&mesh, shin, t.steel, at: pin, normal: V(pin.x, 0, pin.z), radius: 0.0026)
        }
        KnightArmour.edge(&mesh, shin, t.steel, (0...36).map { shinPlate(-0.226, Float($0) / 36 * 2 * .pi, 0.001) }, radius: 0.0016)
        // The sabaton, in lames to a blunt point.
        mesh.orb(foot, t.dark, at: V(0, -0.004, 0), radii: V(0.038, 0.036, 0.036), rows: 5, sides: 10)
        mesh.sheet(t.steel, rows: 9, cols: 12, wrap: true, bone: { _ in foot }, inside: { _, v in V(mixf(-0.02, 0.15, v), -0.06, 0) }) {
            u, v in
            let stations: [(x: Float, top: Float, wide: Float)] = [
                (-0.046, -0.07, 0.006), (-0.04, -0.03, 0.03), (-0.012, 0.004, 0.041), (0.03, -0.012, 0.045),
                (0.062, -0.03, 0.046), (0.064, -0.027, 0.047), (0.1, -0.047, 0.044), (0.102, -0.044, 0.045),
                (0.146, -0.062, 0.03), (0.166, -0.074, 0.008),
            ]
            let st = stations[min(stations.count - 1, Int((v * 9).rounded()))]
            let turn = u * 2 * .pi
            let middle = (st.top - 0.086) * 0.5, half = (st.top + 0.086) * 0.5
            let sn = sin(turn)
            let y = middle + half * (sn < 0 ? max(-1, sn * 1.6) : sn)
            return V(st.x, y, st.wide * cos(turn))
        }
        mesh.orb(foot, t.gold, at: V(0.02, -0.079, 0), radii: V(0.062, 0.007, 0.047), rows: 4, sides: 12)
    }

    private func plume(_ mesh: inout Skin, _ t: Tiles) {
        let radii:[Float]=[0.011,0.026,0.035,0.038,0.031,0.020,0.002]
        let link=Size.plumeLink,length=link*5+0.030,rows=36
        func radius(_ v:Float)->Float {
            let x=min(5.999,max(0,v*6)),i=Int(x)
            return mixf(radii[i],radii[i+1],ease(x-Float(i)))
        }
        func joint(_ row:Int,_ count:Int,_ long:Float)->Int {min(5,Int(Float(row)/Float(count)*long/link))}
        var hair=t.red;hair.material = .plain;hair.gloss=0.17
        mesh.sheet(
            hair,rows:rows,cols:24,wrap:true,bone:{Part.plume[joint($0,rows,length)]},
            inside:{_,v in V(0,v*length,0)},rest:{V(0,Float(joint($0,rows,length))*link,0)},
            picture:{u,v in hair.at(u,v)}
        ) {u,v in
            let a=u*2 * .pi,r=radius(v)*(1+0.035*cos(13*a+v*17))
            return V(r*cos(a),v*length,0.58*r*sin(a))
        }
        // Long dyed horsehair bundles separate at the tip, rather than
        // reading as one red cloth fin. They share the original six links.
        for strand in 0..<64 {
            let a=Float(strand)/64*2 * Float.pi,seed=Float((strand*37)%61)/61
            let long=length*(0.90+0.10*seed)
            var strandPaint=hair;strandPaint.light=0.82+0.25*seed
            mesh.sheet(strandPaint,rows:30,cols:4,wrap:true,
                bone:{Part.plume[joint($0,30,long)]},inside:{_,v in V(0,v*long,0)},
                rest:{V(0,Float(joint($0,30,long))*link,0)},picture:{u,v in hair.at(0.18+0.64*seed,0.03+0.94*v)}) {u,v in
                let y=v*long,r=radius(y/length)*(1.02+0.055*sin(v*12+a))
                let theta=a+0.05*sin(v*9+Float(strand))
                let fiber=0.00062*(1-0.91*pow(v,3)),s=u*2 * Float.pi
                return V(r*cos(theta)+fiber*cos(s),y,0.58*r*sin(theta)+fiber*sin(s))
            }
        }
    }

    private func cape(_ mesh: inout Skin, _ t: Tiles) {
        let segments = Part.cape.count - 1,subdivisions=8,rows=segments*subdivisions
        let link = Size.capeLink
        func fall(_ u: Float, _ v: Float, _ off: Float) -> V {
            let across = 2 * u - 1
            let wide = mixf(0.085, 0.15, v), wrap = mixf(0.012, 0.045, v)
            let pleat = cos(4.7 * .pi * across + 0.66 * v)
            let fold = (0.003 + 0.016 * ease(v * 3)) * pleat + 0.004 * sin(9 * .pi * across - v) * v
            let hem = v * v * (0.004 * pleat + 0.008 * across * across)
            // The first folds hang behind the convex backplate. Without
            // this allowance its highlights punch through the cloth.
            let shoulder = 0.026 * (1 - ease(min(1, v * 2.6)))
            return V(wrap * across * across + fold + off + shoulder, hem - v * Float(segments) * link, wide * across)
        }
        // Local +X points behind the knight along this hanging chain.
        for (tile,off,out) in [(t.red,Float(0.0018),Float(1)),(t.lining,Float(0),Float(-1))] {
            mesh.sheet(
                tile, rows: rows, cols: 52, wrap: false, bone: { Part.cape[min(segments,$0/subdivisions)] },
                inside: { u,v in fall(u,v,off)-V(out,0,0) },
                rest: { V(0,-Float(min(segments,$0/subdivisions))*link,0) },picture:{u,v in tile.at(u,v)}
            ) { u, v in fall(u, v, off) }
        }
        // A folded yoke joins the hanging cloth to the nape, with enough
        // return over the backplate that the cape does not float behind it.
        func yoke(_ u:Float,_ v:Float)->V {
            let across=2*u-1,anchor=V(0.004,0.010,0.078*across)
            return mix3(anchor,fall(u,0,0.0018),v)+V(0,0.003*sin(.pi*v),0)
        }
        for (tile,off,out) in [(t.red,Float(0.0008),Float(1)),(t.lining,Float(-0.0008),Float(-1))] {
            mesh.sheet(tile,rows:10,cols:52,wrap:false,bone:{_ in Part.cape[0]},
                inside:{u,v in yoke(u,v)-V(0,out,0)},picture:{u,v in tile.at(u,0.03+0.12*v)}) {u,v in
                yoke(u,v)+V(0,off,0)
            }
        }
        let hem = Part.cape[segments]
        mesh.sheet(t.linen, rows: 3, cols: 52, wrap: false, bone: { _ in hem }, inside: { u, v in fall(u, 1, 0) - V(1, 0, 0) },picture:{u,v in t.linen.at(u,v)}) {
            u, v in fall(u, 1, 0.0028) - V(0, -Float(segments) * link, 0) + V(0, mixf(0.014, 0, v), 0)
        }
        for u:Float in [0.01,0.99] {
            for j in 0..<segments {
                let bone=Part.cape[j]
                let path=(0...8).map {k->V in
                    let v=(Float(j)+Float(k)/8)/Float(segments)
                    return fall(u,v,0.0025)-V(0,-Float(j)*link,0)
                }
                KnightArmour.edge(&mesh,bone,t.red,path,radius:0.0009)
            }
        }
    }

    /// Sword, scabbard and shield.
    private func arms(_ mesh: inout Skin, _ t: Tiles) {
        let sword = Part.sword
        mesh.orb(sword, t.gold, at: V(0, -0.052, 0), radii: V(0.017, 0.017, 0.013), rows: 6, sides: 10)
        mesh.tube(sword, t.leather, [(-0.04, 0, 0.0095, 0.0095), (0.032, 0, 0.0095, 0.0095)], sides: 8, fine: 1)
        mesh.tube(
            sword, t.gold, at: V(-0.062, 0.038, 0), rot: rz(-.pi / 2),
            [(0, 0, 0.012, 0.011), (0.012, 0, 0.0085, 0.008), (0.062, 0, 0.011, 0.01), (0.112, 0, 0.0085, 0.008), (0.124, 0, 0.012, 0.011)],
            sides: 8, fine: 1)
        // The blade: four flat faces to a point, two of them catching the light.
        let base: Float = 0.044, shoulder = base + Size.blade - 0.05, tip = base + Size.blade
        for sx: Float in [-1, 1] {
            for sz: Float in [-1, 1] {
                let e0 = V(sx * 0.02, base, 0), r0 = V(0, base, sz * 0.006)
                let e1 = V(sx * 0.014, shoulder, 0), r1 = V(0, shoulder, sz * 0.0045)
                mesh.facet(sword, t.steel, [e0, r0, r1, e1], out: V(sx * 0.3, 0, sz))
                mesh.facet(sword, t.steel, [e1, r1, V(0, tip, 0)], out: V(sx * 0.3, 0.1, sz))
            }
        }
        // The scabbard hangs from its mouth.
        let scabbard = Part.scabbard
        mesh.tube(
            scabbard, t.leather,
            [(0, 0, 0.026, 0.0115), (-0.2, 0, 0.021, 0.0105), (-0.4, 0, 0.016, 0.009)], sides: 10, fine: 1)
        mesh.tube(scabbard, t.gold, [(0.004, 0, 0.0285, 0.014), (-0.03, 0, 0.0275, 0.013)], sides: 10, fine: 1)
        mesh.tube(
            scabbard, t.gold, [(-0.37, 0, 0.019, 0.011), (-0.42, 0, 0.016, 0.0105), (-0.44, 0, 0.007, 0.006)], sides: 10,
            fine: 1)
        // A dished timber core, painted hide facing, returned metal rim and
        // leather arm loops. The original azure chevron and annulet are kept.
        let shield = Part.shield
        func plate(_ u: Float, _ v: Float, back: Float = 0) -> V {
            let y = mixf(0.135, -0.175, v)
            let x = (2 * u - 1) * Self.shieldHalf(y)
            let dish = 0.043 * (1 - pow(x / 0.118, 2)) + 0.005 * sin(v * .pi)
            return V(x, y, dish - back)
        }
        let device = t.device
        mesh.sheet(device, rows: 34, cols: 28, wrap: false, bone: { _ in shield },
                   inside: { u, v in plate(u, v, back: 1) },
                   picture: { u, v in
                       let y = mixf(0.135, -0.175, v)
                       return device.at(0.5 + (2 * u - 1) * Self.shieldHalf(y) / 0.25, v)
                   }) { u, v in plate(u, v) }
        mesh.sheet(t.leather, rows: 34, cols: 28, wrap: false, bone: { _ in shield },
                   inside: { u, v in plate(u, v, back: -1) }) { u, v in plate(u, v, back: 0.011) }
        var rim = [V]()
        for i in 0..<24 { rim.append(plate(Float(i) / 24, 0)) }
        for i in 0..<36 { rim.append(plate(1, Float(i) / 36)) }
        for i in 0...36 { rim.append(plate(0, 1 - Float(i) / 36)) }
        mesh.sheet(t.leather, rows: 2, cols: rim.count, wrap: true, bone: { _ in shield },
                   inside: { _, _ in V(0, 0, 0.02) }) { u, v in
            let p = rim[min(rim.count - 1, Int((u * Float(rim.count)).rounded()))]
            return p - V(0, 0, v * 0.011)
        }
        let closedRim = rim + [rim[0]]
        KnightArmour.edge(&mesh, shield, t.gold, closedRim.map { $0 - V(0, 0, 0.0035) }, radius: 0.0042)
        KnightArmour.edge(&mesh, shield, t.steel, closedRim.map { $0 - V(0, 0, 0.008) }, radius: 0.0012)
        for u: Float in [0.040, 0.960] {
            for i in 0..<8 {
                let point = plate(u, 0.05 + Float(i) * 0.120) + V(0, 0, 0.0014)
                KnightArmour.rivet(&mesh, shield, t.gold, at: point, normal: front3, radius: 0.0025)
            }
        }
        // Two stitched enarmes stand off the back rather than a flat badge.
        for y: Float in [0.055, -0.065] {
            func strap(_ u: Float, _ v: Float) -> V {
                let x = mixf(-0.056, 0.056, u)
                let back = 0.043 * (1 - pow(x / 0.118, 2)) - 0.011
                return V(x, y + mixf(-0.008, 0.008, v), back - 0.033 * sin(u * .pi))
            }
            mesh.sheet(t.leather, rows: 4, cols: 24, wrap: false, bone: { _ in shield },
                       inside: { u, v in strap(u, v) + V(0, 0, 1) }) { u, v in strap(u, v) }
            for v: Float in [0.12, 0.88] {
                for i in 0..<24 where i % 2 == 0 {
                    KnightArmour.edge(&mesh, shield, t.linen,
                        [strap(Float(i) / 24, v) - V(0, 0, 0.0006), strap((Float(i) + 0.55) / 24, v) - V(0, 0, 0.0006)], radius: 0.00035)
                }
            }
            for u: Float in [0.02, 0.98] {
                KnightArmour.rivet(&mesh, shield, t.steel, at: strap(u, 0.5) - V(0, 0, 0.001), normal: -front3, radius: 0.003)
            }
        }

    }

    /// What is not armour: the glint on polished steel, the star of a blow,
    /// the rag, the rings of a struck helmet and the letters of sleep.
    private func effects(_ mesh: inout Skin, _ t: Tiles) {
        mesh.card(Part.glint, page: t.star.page, from: t.star.corner, to: t.star.far, size: UV(0.2, 0.2), glow: 1)
        mesh.card(Part.burst, page: t.burst.page, from: t.burst.corner, to: t.burst.far, size: UV(0.2, 0.2), glow: 1)
        mesh.card(Part.rings, page: t.arcs.page, from: t.arcs.corner, to: t.arcs.far, size: UV(0.4, 0.24), glow: 1)
        for bone in Part.zs {
            mesh.card(bone, page: t.zed.page, from: t.zed.corner, to: t.zed.far, size: UV(0.06, 0.09), glow: 1)
        }
        mesh.orb(Part.rag, t.linen, at: .zero, radii: V(0.04, 0.02, 0.044), rows: 5, sides: 10)
        mesh.sheet(t.linen, rows: 3, cols: 4, wrap: false, bone: { _ in Part.rag }, inside: { _, _ in V(0, -0.03, -0.1) }) { u, v in
            V((u - 0.5) * 0.07, -0.01 - 0.075 * v, 0.014 * sin(5 * u + 2 * v))
        }
    }

    // MARK: Every frame

    /// What a turn asks of the parts that are always worn.
    private struct Show {
        var visor: Float = 0
        var lid: Float?
        var look = UV.zero
        var curlL: Float = 0.4, curlR: Float = 0.4
        /// The sword: drawn this far out of the scabbard along its length,
        /// then this far into the hand's keeping, where it is as given.
        var drawn: Float = 0, held: Float = 0
        var swordAt = V.zero
        var swordTurn = eye3
        /// The shield: this far from how it is carried to as given.
        var raised: Float = 0
        var shieldAt = V.zero
        var shieldTurn = eye3
        var wind: Float = 0
        var plume: Float = 0
        var quiet = false
    }

    func direct(_ m: inout LiveMotion) {
        guard let take = Take(m) else { return }
        let w = CGFloat(take.w)
        let t = take.t
        switch take.name {
        case "victory":
            let d = Draw(take, out: 0.3, back: take.length - 1.2)
            let dip = take.span(0.5, 1.0, soft: 0.22)
            m.load += w * CGFloat(0.32 * dip - 0.1 * d.free)
            m.lean -= w * CGFloat(0.4 * d.free - 0.5 * dip)
            m.gaze += w * CGFloat(1.1 * d.free)
        case "salute":
            let bow = take.span(3.25, take.length - 1.3, soft: 0.3)
            m.lean += w * CGFloat(0.75 * bow)
            m.gaze -= w * CGFloat(0.7 * bow)
        case "visor":
            let jolt = Self.ring(t - 2.65, rate: 13, fade: 5)
            m.load += w * CGFloat(0.34 * max(0, jolt))
            m.wobble += w * CGFloat(0.3 * Self.ring(t - 2.65, rate: 9, fade: 3))
        case "bell":
            let tau = t - 0.12
            m.wobble += w * CGFloat(0.9 * Self.ring(tau, rate: 11.5, fade: 1.5))
            m.lean += w * CGFloat(0.55 * Self.ring(tau, rate: 8.5, fade: 1.6))
            m.load += w * CGFloat(0.22 * abs(Self.ring(tau, rate: 6, fade: 2.2)))
            // Small steps on the spot to stay under his own helmet.
            m.pace += w * CGFloat(0.5 * take.span(0.25, 2.0, soft: 0.35))
            m.stride += w * CGFloat(1.5 * ease((t - 0.2) / 1.9))
            m.gaze -= w * CGFloat(0.5 * take.span(0.3, 1.9, soft: 0.3))
        case "polish":
            let near = take.span(1.0, 3.4, soft: 0.3), proud = take.span(3.55, 4.9, soft: 0.35)
            m.gaze += w * CGFloat(-0.9 * near - 0.5 * proud * Self.pulse(t, 3.6, 0.9))
            m.lean += w * CGFloat(0.3 * near - 0.5 * proud)
            m.load += w * CGFloat(-0.08 * proud)
        case "doze":
            let d = Draw(take, out: 0.3, back: take.length - 1.25)
            let slip = Self.slip(take)
            m.lean += w * CGFloat(0.5 * d.free + 1.0 * slip)
            m.load += w * CGFloat(0.08 * d.free + 0.42 * slip)
            m.gaze -= w * CGFloat(0.5 * d.free * (1 - slip))
        case "guard":
            let up = take.span(0.1, take.length - 0.75, soft: 0.3)
            let first = abs(Self.ring(t - 0.75, rate: 9, fade: 4.5)), second = abs(Self.ring(t - 1.3, rate: 8, fade: 3))
            m.load += w * CGFloat(0.22 * up + 0.45 * first + 0.7 * second)
            m.wobble += w * CGFloat(0.75 * Self.ring(t - 1.32, rate: 10, fade: 2.2))
            m.lean -= w * CGFloat(0.35 * up)
            m.gaze += w * CGFloat(0.9 * take.span(1.95, take.length - 0.6, soft: 0.3))
        case "kneel":
            let down = Self.knelt(take)
            m.gaze -= w * CGFloat(0.7 * down)
            m.wobble += w * CGFloat(0.35 * Self.ring(t - (take.length - 2.3), rate: 7, fade: 2.2))
        case "fence":
            let f = Bout(take)
            m.gaze += w * CGFloat(0.25 * f.parry - 0.15 * f.lunge)
        case "thumb":
            let flick = Self.flick(take)
            m.lean += w * CGFloat(0.55 * flick)
            m.gaze += w * CGFloat(0.5 * flick)
        default: break
        }
    }

    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        defer { finishIndividuality(&sk, m) }
        var show = Show()
        if let take = Take(m), take.w > 0.0005 {
            switch take.name {
            case "victory": victory(&sk, m, take, &show)
            case "salute": salute(&sk, m, take, &show)
            case "visor": peer(&sk, m, take, &show)
            case "bell": bell(&sk, m, take, &show)
            case "polish": polish(&sk, m, take, &show)
            case "doze": doze(&sk, m, take, &show)
            case "guard": ward(&sk, m, take, &show)
            case "kneel": kneel(&sk, m, take, &show)
            case "fence": fence(&sk, m, take, &show)
            case "thumb": thumb(&sk, m, take, &show)
            default: break
            }
        }
        dress(&sk, m, show)
    }

    // MARK: What the turns share

    /// A blow dying away: nothing before it, then a swing that fades.
    private static func ring(_ tau: Float, rate: Float, fade: Float) -> Float {
        tau <= 0 ? 0 : exp(-fade * tau) * sin(rate * tau)
    }

    /// Once up and down again, smoothly, over `length` from `start`.
    private static func pulse(_ t: Float, _ start: Float, _ length: Float) -> Float {
        let s = sin(.pi * sat((t - start) / length))
        return s * s
    }

    /// The sword on its way out of the scabbard and back: the hand on the
    /// hilt, the blade pulled clear, and the sword free to go where the
    /// turn wants it. Out at `a` seconds; back from `b`, home 0.85 s later.
    private struct Draw {
        let reach: Float, pull: Float, free: Float
        init(_ take: Take, out a: Float, back b: Float) {
            let t = take.t
            reach = ease((t - a) / 0.28) * (1 - ease((t - b - 0.55) / 0.3))
            pull = ease((t - a - 0.24) / 0.3) * (1 - ease((t - b - 0.25) / 0.32))
            free = ease((t - a - 0.42) / 0.4) * (1 - ease((t - b) / 0.4))
        }
    }

    /// Where the sword rests when it is this far out of the scabbard.
    private func stowed(_ sk: Skeleton, _ m: LiveMotion, drawn: Float) -> (at: V, turn: Rotation) {
        let sheath = scabbard(sk, m, drawn: drawn)
        return (sheath.at + sheath.turn * V(0, 0.04 + drawn * (Size.blade + 0.02), 0), sheath.turn * rz(.pi))
    }

    /// Axes for the sword: the blade along `blade`, its flat toward `flat`.
    private func edge(_ blade: V, flat: V) -> Rotation {
        let y = simd_normalize(blade)
        var z = flat - simd_dot(flat, y) * y
        if simd_length_squared(z) < 1e-6 {
            z = abs(y.y) < 0.9 ? up3 : right3
            z -= simd_dot(z, y) * y
        }
        z = simd_normalize(z)
        return Rotation(columns: (simd_cross(y, z), y, z))
    }

    private func blend(_ a: Rotation, _ b: Rotation, _ f: Float) -> Rotation {
        Rotation(simd_slerp(simd_quatf(a), simd_quatf(b), sat(f)))
    }

    /// An arm to a place, as far as `w` says: at 0 it is as the rig left
    /// it. `turn` is how the hand is held there. Returns where it got to.
    @discardableResult
    private func reach(
        _ sk: inout Skeleton, near: Bool, to target: V, pole: V, w: Float, turn: Rotation? = nil, settleElbow: Float? = nil
    ) -> V {
        let upper: Bone = near ? .armL : .armR, fore: Bone = near ? .elbowL : .elbowR
        let hand: Bone = near ? .handL : .handR
        guard w > 0.0001 else { return sk.origin(hand) }
        let shoulder = sk.origin(upper)
        let was = sk.turn(hand)
        let bent = simd_normalize(sk.origin(fore) - shoulder)
        let goal = mix3(sk.origin(hand), target, w)
        var bend = mix3(bent, simd_normalize(pole), w)
        if let settle = settleElbow {
            let sourceAxis = simd_normalize(sk.origin(hand) - shoulder)
            let natural = sk.origin(fore) - shoulder
            let sourceBend = natural - sourceAxis * simd_dot(natural, sourceAxis)
            // Carry the existing hinge plane across shoulder height, then
            // turn within that plane into the original settled guard pose.
            let transported = simd_quatf(from: sourceAxis, to: simd_normalize(goal - shoulder)).act(sourceBend)
            let axis = simd_normalize(goal - shoulder)
            let out = pole - axis * simd_dot(pole, axis)
            if simd_length_squared(transported) > 1e-8, simd_length_squared(out) > 1e-8 {
                let from = simd_normalize(transported), to = simd_normalize(out)
                let angle = atan2(simd_dot(axis, simd_cross(from, to)), simd_dot(from, to)) * sat(settle)
                bend = from * cos(angle) + simd_cross(axis, from) * sin(angle)
            } else { bend = transported }
        }
        let r = sk.limb(upper, fore, from: shoulder, to: goal, pole: bend)
        sk.put(hand, at: r.end, rot: blend(was, turn ?? sk.turn(fore), w))
        return r.end
    }

    /// Where in the hand a hilt lies.
    private static let palm = V(0, -0.04, -0.012)

    /// The sword in the near hand: its hilt at `grip`, its axes `frame`.
    private func wield(
        _ sk: inout Skeleton, _ show: inout Show, grip: V, frame: Rotation, pole: V, w: Float, held: Float
    ) {
        let fist = frame * rz(.pi / 2)
        let at = reach(&sk, near: true, to: grip - fist * Self.palm, pole: pole, w: w, turn: fist)
        let now = sk.turn(.handL)
        show.swordAt = at + now * Self.palm
        show.swordTurn = now * rz(-.pi / 2)
        show.held = held
        show.curlL = mixf(show.curlL, 1.3, w)
    }

    /// The sword through a turn that draws it: in the scabbard, drawn, and
    /// then with its hilt at `grip` and its blade along `blade`.
    private func brandish(
        _ sk: inout Skeleton, _ m: LiveMotion, _ take: Take, _ show: inout Show, _ d: Draw, grip: V, blade: V,
        flat: V, pole: V
    ) {
        let w = take.w
        let home = stowed(sk, m, drawn: d.pull * w)
        let frame = blend(home.turn, edge(blade, flat: flat), d.free)
        let hilt = mix3(home.at, grip, d.free)
        let elbow = mix3(V(-0.7, -0.1, 0.7), pole, d.free)
        let held = ease((d.reach - 0.85) / 0.15) * ease((w - 0.2) / 0.6)
        wield(&sk, &show, grip: hilt, frame: frame, pole: elbow, w: d.reach * w, held: held)
        show.drawn = d.pull * w
    }

    /// The point of the sword, wherever it is held.
    private func point(_ show: Show, along: Float = 1) -> V {
        show.swordAt + show.swordTurn * V(0, 0.044 + Size.blade * along, 0)
    }

    private func sparkle(_ sk: inout Skeleton, at p: V, size: Float, turn: Float) {
        guard size > 0.001 else { return }
        sk.put(Part.glint, at: p + sk.toViewer * 0.07, rot: sk.facingViewer * rz(turn), scale: size)
    }

    // MARK: The sword held up in victory

    private func victory(_ sk: inout Skeleton, _ m: LiveMotion, _ take: Take, _ show: inout Show) {
        let w = take.w, t = take.t
        let d = Draw(take, out: 0.3, back: take.length - 1.2)
        let shoulder = sk.origin(.armL)
        let pump = 0.022 * sin(2.6 * (t - 1.1)) * d.free
        let sway = 0.06 * sin(1.7 * t + 6 * take.seed)
        // It overshoots the top and comes back.
        let punch = 0.05 * Self.ring(t - 1.0, rate: 11, fade: 5)
        let grip = shoulder + V(0.09, 0.275 + pump + punch, 0.01)
        brandish(&sk, m, take, &show, d, grip: grip, blade: V(0.1 + sway, 1, 0.03), flat: front3, pole: V(0.3, -0.2, 1))
        sk.swivel(.head, rz(0.3 * d.free * w))
        // The shield comes forward with it.
        reach(&sk, near: false, to: sk.origin(.armR) + V(0.16, -0.15, -0.09), pole: V(-0.4, -0.6, -0.7), w: d.free * w)
        show.wind = 0.6 * take.span(0.75, 1.6, soft: 0.4) * w
        show.quiet = true
        let flash = Self.pulse(t, 1.12, 0.62) + 0.85 * Self.pulse(t, 1.95, 0.55)
        sparkle(&sk, at: point(show), size: 1.3 * flash * d.free * w, turn: 1.4 * t)
    }

    // MARK: A flourish and a salute

    private func salute(_ sk: inout Skeleton, _ m: LiveMotion, _ take: Take, _ show: inout Show) {
        let w = take.w, t = take.t
        let d = Draw(take, out: 0.3, back: take.length - 1.2)
        let spin = take.rise(1.05, 1.8), present = take.rise(1.7, 2.05), sweep = take.rise(3.0, 3.4)
        let angle = 2 * Float.pi * spin + 2.2 * sweep
        let shoulder = sk.origin(.armL)
        let side = shoulder + V(0.13, -0.1, 0.1)
        let face = shoulder + V(0.15, 0.07, -0.088)
        let low = shoulder + V(0.1, -0.24, 0.14)
        let grip = mix3(mix3(side, face, present), low, sweep)
        let blade = V(0.04 + 0.2 * sweep, cos(angle), sin(angle))
        brandish(&sk, m, take, &show, d, grip: grip, blade: blade, flat: right3, pole: V(-0.2, -0.7, 0.7))
        // The chin comes up for the salute and goes down with the bow.
        let bow = take.span(3.25, take.length - 1.3, soft: 0.3)
        let proud = take.span(1.9, 3.0, soft: 0.25)
        sk.swivel(.head, rz((0.12 * proud - 0.3 * bow) * w))
        show.quiet = true
        let run = take.rise(2.2, 2.75)
        sparkle(&sk, at: point(show, along: 0.15 + 0.8 * run), size: 0.95 * sin(.pi * run) * w, turn: 2 * t)
    }

    // MARK: Lifting the visor, which will not stay up

    private func peer(_ sk: inout Skeleton, _ m: LiveMotion, _ take: Take, _ show: inout Show) {
        let w = take.w, t = take.t
        // Up with the hand, left alone it stays a moment and then falls;
        // the second time the hand keeps hold of it.
        let fall = t - 2.45
        var open = take.rise(0.75, 1.1)
        if fall > 0 {
            let q = fall / 0.2
            open = q < 1 ? 1 - q * q : 0.2 * abs(Self.ring(fall - 0.2, rate: 21, fade: 8))
        }
        let again = take.rise(3.5, 3.85) * (1 - take.rise(4.5, 4.95))
        open = t < 3.3 ? open : again
        let lifted: Float = 1.05 * open * w
        show.visor = lifted
        let on = max(take.span(0.35, 1.6, soft: 0.4), take.span(3.1, 5.35, soft: 0.4))
        let rim = Helm.model
            ? Helm.pivot + rz(lifted) * (Helm.rim - Helm.pivot)
            : Size.visorPivot + rz(lifted) * Self.visor(0.55, 0.96, out: 0.024)
        reach(&sk, near: true, to: sk.point(.head, rim), pole: V(0.1, -1, 0.7), w: on * w)
        show.curlL = mixf(show.curlL, 0.9, on * w)
        // He looks one way and the other.
        let look = take.span(1.3, 1.8, soft: 0.14) - take.span(1.85, 2.35, soft: 0.14)
        show.look = UV(0.012 * look, 0)
        let slam = Self.ring(t - 2.65, rate: 15, fade: 6)
        let shake = Self.ring(t - 2.75, rate: 26, fade: 3.5)
        sk.swivel(.head, ry((0.3 * look + 0.1 * shake) * w) * rz(-0.3 * slam * w))
        show.plume = 0.12 * slam * w
        let bang = Self.pulse(t, 2.63, 0.3)
        if bang > 0.001 {
            let chin = sk.point(.head, V(0.1, 0.02, 0))
            sk.put(Part.burst, at: chin + sk.toViewer * 0.1, rot: sk.facingViewer * rz(3 * t), scale: 1.1 * bang * w)
        }
    }

    // MARK: The helmet rings like a bell

    private func bell(_ sk: inout Skeleton, _ m: LiveMotion, _ take: Take, _ show: inout Show) {
        let w = take.w, t = take.t
        let tau = t - 0.12
        let hum = Self.ring(tau, rate: 44, fade: 2.1)
        let late = Self.ring(t - 2.3, rate: 17, fade: 4)
        sk.swivel(.head, rz(0.2 * hum * w) * rx(0.16 * Self.ring(tau, rate: 39, fade: 2.1) * w) * ry(0.3 * late * w))
        show.visor = 0.16 * abs(Self.ring(tau, rate: 30, fade: 2.6)) * w
        show.plume = 0.2 * Self.ring(tau, rate: 22, fade: 2) * w
        // Both hands to the helmet, to hold it still.
        let hold = take.span(0.4, 2.2, soft: 0.42) * w
        let shiver = 0.012 * hum
        reach(&sk, near: true, to: sk.point(.head, V(0.035, 0.07 + shiver, 0.115)), pole: V(0.2, -0.5, 1), w: hold)
        reach(&sk, near: false, to: sk.point(.head, V(0.035, 0.07 - shiver, -0.115)), pole: V(0.2, -0.5, -1), w: hold)
        show.curlL = mixf(show.curlL, 0.2, hold)
        show.curlR = mixf(show.curlR, 0.2, hold)
        let loud = ease(tau / 0.06) * ease((1.7 - tau) / 0.5)
        if loud > 0.001 {
            let size = (1 + 0.2 * sin(31 * tau)) * loud * w
            let crown = sk.point(.head, V(0, 0.08, 0))
            sk.put(Part.rings, at: crown + sk.toViewer * 0.02, rot: sk.facingViewer * rz(0.12 * sin(19 * tau)), scale: size)
        }
        let bang = Self.pulse(t, 0.1, 0.3)
        if bang > 0.001 {
            let crown = sk.point(.head, V(-0.02, 0.19, 0))
            sk.put(Part.burst, at: crown + sk.toViewer * 0.12, rot: sk.facingViewer * rz(2 * t), scale: 1.2 * bang * w)
        }
    }

    // MARK: Polishing the breastplate

    private func polish(_ sk: inout Skeleton, _ m: LiveMotion, _ take: Take, _ show: inout Show) {
        let w = take.w, t = take.t
        // To the belt for the rag, to the breast, out to the side, and back to the belt.
        let out = take.span(0.3, 5.95, soft: 0.4) * w
        let toChest = take.rise(0.8, 1.15) * (1 - take.rise(3.3, 3.7))
        let aside = take.rise(3.3, 3.75) * (1 - take.rise(4.85, 5.3))
        let belt = sk.point(.pelvis, V(0.085, 0.06, 0.085))
        // Wide slow rounds first, then short hard ones at a spot that will not come off.
        let hard = take.rise(2.3, 2.6)
        let turn: Float = 7.5 * (t - 1.1) + 9 * max(0, t - 2.4)
        let size = mixf(0.05, 0.018, hard)
        let spot = V(0.128, mixf(0.17, 0.2, hard), mixf(0, 0.028, hard))
        let rub = sk.point(.trunk, spot + V(0, size * sin(turn), size * cos(turn)))
        let held = sk.origin(.armL) + V(0.1, -0.2, 0.17)
        let hand = mix3(mix3(belt, rub, toChest), held, aside)
        reach(&sk, near: true, to: hand, pole: V(-0.3, -0.5, 0.8), w: out)
        show.curlL = mixf(show.curlL, 1.1, out)
        let cloth = take.span(0.5, 5.6, soft: 0.25) * w
        let flap = 0.3 * sin(turn) * toChest
        sk.attach(Part.rag, to: .handL, at: V(0.012, -0.04, -0.02), rot: rz(flap), scale: V(repeating: cloth))
        // The far fist on the hip while he admires it.
        let proud = take.span(3.55, 4.9, soft: 0.35) * w
        reach(&sk, near: false, to: sk.point(.pelvis, V(0.02, 0.06, -0.12)), pole: V(-0.5, -0.2, -1), w: proud)
        show.quiet = true
        let shine = Self.pulse(t, 3.65, 0.7) + Self.pulse(t, 4.2, 0.75)
        sparkle(&sk, at: sk.point(.trunk, V(0.11, 0.2, 0.02)) + sk.toViewer * 0.05, size: 1.5 * shine * w, turn: 1.6 * t)
    }

    // MARK: Leaning on the sword and nodding off

    /// The point of the sword goes from under him, late in the turn.
    private static func slip(_ take: Take) -> Float {
        let at = take.length - 3.1
        return ease((take.t - at) / 0.16) * (1 - ease((take.t - at - 0.55) / 0.75))
    }

    private func doze(_ sk: inout Skeleton, _ m: LiveMotion, _ take: Take, _ show: inout Show) {
        let w = take.w, t = take.t
        let d = Draw(take, out: 0.3, back: take.length - 1.25)
        let slip = Self.slip(take)
        let woken = ease((t - (take.length - 3.1)) / 0.12)
        // The point stands on the ground ahead of his feet; the hilt comes
        // down and forward when it slides.
        let tip = V(0.27 + 0.22 * slip, 0.012, 0.03)
        let hilt = V(0.235 + 0.07 * slip, 0.475 - 0.19 * slip, 0.03)
        let blade = simd_normalize(tip - hilt)
        brandish(&sk, m, take, &show, d, grip: tip - blade * (0.044 + Size.blade), blade: blade, flat: front3, pole: V(-0.6, -0.4, 0.6))
        // The other hand on the pommel.
        let pommel = show.swordAt - show.swordTurn * V(0, 0.07, 0) + V(0.0, 0.035, -0.03)
        reach(&sk, near: false, to: pommel, pole: V(-0.6, -0.4, -0.6), w: d.free * w)
        // The head sinks, a little further every time, and comes up with a start.
        let asleep = take.rise(1.5, 2.3) * (1 - woken)
        let nod = 0.5 + 0.5 * sin(1.9 * (t - 1.5) - 0.9 * sin(1.9 * (t - 1.5)))
        let sink = asleep * (0.22 + 0.26 * nod)
        let start = Self.ring(t - (take.length - 3.05), rate: 16, fade: 4)
        sk.swivel(.head, rz((-sink + 0.25 * woken * d.free + 0.12 * start) * w))
        show.plume = (0.1 * asleep - 0.15 * start) * w
        show.visor = 0.14 * abs(Self.ring(t - (take.length - 3.0), rate: 24, fade: 5)) * w
        // Sleep rises from the helmet.
        let crown = sk.point(.head, V(-0.03, 0.2, 0))
        for (i, bone) in Part.zs.enumerated() {
            let turn = (t - 1.9) / 1.7 - Float(i) / 3
            let q = turn - floor(turn)
            let size = pow(sin(.pi * q), 0.7) * (0.7 + 0.9 * q) * asleep * w
            guard turn > 0, size > 0.001 else { continue }
            let drift = V(-0.05 - 0.16 * q + 0.03 * sin(5 * q + Float(i)), 0.03 + 0.32 * q, 0)
            sk.put(bone, at: crown + drift + sk.toViewer * 0.1, rot: sk.facingViewer * rz(0.25 * sin(4 * q)), scale: size)
        }
    }

    // MARK: The shield against a blow from above

    private func ward(_ sk: inout Skeleton, _ m: LiveMotion, _ take: Take, _ show: inout Show) {
        let w = take.w, t = take.t
        let peek = take.span(1.95, take.length - 0.6, soft: 0.3)
        let up = take.span(0.1, take.length - 0.75, soft: 0.5)
        let first = Self.ring(t - 0.75, rate: 18, fade: 6), second = Self.ring(t - 1.3, rate: 16, fade: 4.5)
        let hit = max(0, first) + 1.5 * max(0, second)
        // Over the head, its face to the sky and a little to whoever watches.
        let crown = sk.point(.head, V(0.02, 0.17, 0))
        let over = crown + V(0.07 + 0.05 * peek, 0.17 - 0.1 * hit - 0.07 * peek, 0) - sk.toViewer * 0.05
        let face = simd_normalize(V(0.3 - 0.35 * peek, 0.8, 0) + sk.toViewer * 0.6)
        var top = V(-0.8, 0.3 + 0.5 * peek, 0)
        top = simd_normalize(top - simd_dot(top, face) * face)
        let settled = take.span(0.65, take.length - 1.15, soft: 0.3) * w
        show.raised = up * w
        show.shieldAt = over
        show.shieldTurn = Rotation(columns: (simd_cross(top, face), top, face))
        reach(&sk, near: false, to: over + V(-0.03, -0.045, -0.02), pole: V(-0.3, -0.3, -1), w: up * w, settleElbow: settled)
        // The sword hand braces its rim.
        let brace = take.span(0.20, take.length - 0.9, soft: 0.45) * (1 - 0.6 * peek)
        reach(&sk, near: true, to: over + V(0.1, -0.05, 0.03) + sk.toViewer * 0.06, pole: V(0.2, -0.4, 1), w: brace * w, settleElbow: settled)
        show.curlL = mixf(show.curlL, 0.25, brace * w)
        sk.swivel(.head, rz((-0.16 * up + 0.34 * peek - 0.2 * max(0, second)) * w))
        show.plume = 0.5 * up * (1 - 0.5 * peek) * w
        let bang = Self.pulse(t, 0.73, 0.3) + 1.25 * Self.pulse(t, 1.28, 0.34)
        if bang > 0.001 {
            let on = over + face * 0.07 + V(0.02, 0.02, 0)
            sk.put(Part.burst, at: on + sk.toViewer * 0.1, rot: sk.facingViewer * rz(3 * t), scale: 1.2 * bang * w)
        }
    }

    // MARK: Over the feet

    private static let legs: [Bone] = [.thighL, .thighR, .calfL, .calfR, .footL, .footR]
    private static let above: [Bone] = Bone.allCases.filter { !legs.contains($0) }

    /// Up and held and down again: `attack` to get there, `release` to come back.
    private static func bump(_ t: Float, _ start: Float, _ attack: Float, _ hold: Float, _ release: Float) -> Float {
        ease((t - start) / attack) * (1 - ease((t - start - attack - hold) / release))
    }

    /// The body moved over its feet: everything above the legs shifted and
    /// tipped about the hips, each foot put where it is wanted (a place for
    /// its ankle and how far it is turned), and the legs made to fit.
    private func stand(
        _ sk: inout Skeleton, shift: V, tip: Float = 0, near: (at: V, turn: Float)? = nil,
        far: (at: V, turn: Float)? = nil, kneeNear: V = V(1, 0.2, 0.1), kneeFar: V = V(1, 0.2, -0.1), w: Float
    ) {
        guard w > 0.0001 else { return }
        let hips = sk.origin(.pelvis)
        sk.move(Self.above, by: shift * w, turn: rz(tip * w), about: hips)
        for isNear in [true, false] {
            let thigh: Bone = isNear ? .thighL : .thighR, calf: Bone = isNear ? .calfL : .calfR
            let foot: Bone = isNear ? .footL : .footR
            let hip = sk.origin(thigh)
            let was = sk.origin(foot)
            let want = isNear ? near : far
            let bent = simd_normalize(sk.origin(calf) - hip)
            let pole = mix3(bent, simd_normalize(isNear ? kneeNear : kneeFar), w)
            let turned = sk.turn(foot) * rz((want?.turn ?? 0) * w)
            let r = sk.limb(thigh, calf, from: hip + shift * w, to: mix3(was, want?.at ?? was, w), pole: pole)
            sk.put(foot, at: r.end, rot: turned)
        }
    }

    // MARK: On one knee, the sword point down

    private static func knelt(_ take: Take) -> Float {
        take.rise(1.0, 1.9) * (1 - take.rise(take.length - 2.35, take.length - 1.4))
    }

    private func kneel(_ sk: inout Skeleton, _ m: LiveMotion, _ take: Take, _ show: inout Show) {
        let w = take.w
        let d = Draw(take, out: 0.3, back: take.length - 1.25)
        let down = Self.knelt(take)
        // The far foot goes back onto its toes and that knee to the ground.
        let footR = sk.origin(.footR)
        let back = footR + V(-0.216 * down, 0.074 * down + 0.05 * sin(.pi * down), 0)
        stand(
            &sk, shift: V(-0.05, -0.245, 0) * down, tip: -0.1 * down, far: (back, -0.6 * down),
            kneeFar: V(0.25, -1, -0.05), w: w)
        let tip = V(0.265, 0.012, 0.04)
        let hilt = V(0.225, 0.47, 0.04)
        let blade = simd_normalize(tip - hilt)
        brandish(&sk, m, take, &show, d, grip: tip - blade * (0.044 + Size.blade), blade: blade, flat: front3, pole: V(-0.5, -0.5, 0.7))
        let pommel = show.swordAt - show.swordTurn * V(0, 0.07, 0) + V(0, 0.035, -0.03)
        reach(&sk, near: false, to: pommel, pole: V(-0.6, -0.4, -0.6), w: d.free * down * w)
        sk.swivel(.head, rz(-0.36 * down * w))
        show.plume = 0.12 * down * w
        show.quiet = true
        let shine = Self.pulse(take.t, 2.6, 0.7)
        sparkle(&sk, at: point(show, along: 0.05), size: 0.9 * shine * down * w, turn: take.t)
    }

    // MARK: Fencing nobody

    /// A lunge, a parry and a longer lunge, from on guard.
    private struct Bout {
        let guardUp: Float, lunge: Float, parry: Float, step: Float
        init(_ take: Take) {
            let t = take.t
            guardUp = take.rise(0.9, 1.25) * (1 - take.rise(take.length - 1.65, take.length - 1.25))
            let first = KnightCast.bump(t, 1.5, 0.15, 0.22, 0.36), second = KnightCast.bump(t, 3.1, 0.15, 0.42, 0.42)
            lunge = first + 1.15 * second
            step = sat(first + second)
            parry = KnightCast.bump(t, 2.45, 0.14, 0.28, 0.25)
        }
    }

    private func fence(_ sk: inout Skeleton, _ m: LiveMotion, _ take: Take, _ show: inout Show) {
        let w = take.w, t = take.t
        let d = Draw(take, out: 0.25, back: take.length - 1.2)
        let f = Bout(take)
        // The front foot leaves the ground to go forward and comes down flat.
        let footL = sk.origin(.footL)
        let rise = 0.05 * 4 * f.step * (1 - f.step) + 0.035 * 4 * f.guardUp * (1 - f.guardUp)
        let ahead = footL + V(0.08 * f.guardUp + 0.22 * f.lunge, rise, 0)
        let shift = V(0.03 * f.guardUp + 0.17 * f.lunge - 0.06 * f.parry, -0.06 * f.guardUp - 0.07 * f.lunge, 0)
        stand(&sk, shift: shift, tip: -0.22 * f.lunge + 0.12 * f.parry, near: (ahead, 0), w: w)
        let shoulder = sk.origin(.armL)
        let onGuard = shoulder + V(0.2, -0.1, 0.02)
        let warded = shoulder + V(0.17, 0.1, 0.02)
        let thrust = shoulder + V(0.315, 0.0, 0)
        let reachOut = sat(f.lunge)
        let grip = mix3(mix3(onGuard, warded, f.parry), thrust, reachOut)
        let aim = mix3(mix3(V(1, 0.5, 0), V(0.3, 1, 0), f.parry), V(1, 0.02, 0), reachOut)
        brandish(&sk, m, take, &show, d, grip: grip, blade: aim, flat: front3, pole: V(-0.3, -0.8, 0.5))
        // The shield arm goes back to balance the lunge.
        let shoulderR = sk.origin(.armR)
        reach(&sk, near: false, to: shoulderR + V(-0.2, -0.03, -0.1), pole: V(-0.5, -0.6, -0.6), w: reachOut * w, settleElbow: 0)
        show.wind = (0.45 * reachOut + 0.15 * f.guardUp) * w
        show.plume = (0.22 * f.lunge - 0.2 * f.parry) * w
        show.quiet = true
        let clash = Self.pulse(t, 2.5, 0.28)
        if clash > 0.001 {
            sk.put(
                Part.burst, at: point(show, along: 0.6) + sk.toViewer * 0.08, rot: sk.facingViewer * rz(4 * t),
                scale: 0.85 * clash * w)
        }
        sparkle(&sk, at: point(show), size: 1.1 * Self.pulse(t, 3.22, 0.45) * w, turn: 2 * t)
    }

    // MARK: Biting his thumb

    private static func flick(_ take: Take) -> Float {
        bump(take.t, 1.0, 0.11, 0.28, 0.3) + bump(take.t, 2.1, 0.11, 0.5, 0.35)
    }

    private func thumb(_ sk: inout Skeleton, _ m: LiveMotion, _ take: Take, _ show: inout Show) {
        let w = take.w, t = take.t
        let on = take.span(0.3, take.length - 0.35, soft: 0.35) * w
        let flick = Self.flick(take)
        // The visor up far enough to get a thumb under; it shuts with each jerk of the head.
        let bite = take.span(0.35, take.length - 0.7, soft: 0.25) * (1 - sat(flick))
        show.visor = 0.5 * bite * w
        let mouth = sk.point(.head, V(0.105, 0.03, 0.02))
        let shoulder = sk.origin(.armL)
        let shake = 0.02 * Self.ring(t - 1.11, rate: 30, fade: 6) + 0.02 * Self.ring(t - 2.21, rate: 30, fade: 6)
        let out = shoulder + V(0.2, 0.13 + shake, 0.2)
        reach(&sk, near: true, to: mix3(mouth, out, sat(flick)), pole: V(-0.2, -0.8, 0.6), w: on)
        show.curlL = mixf(show.curlL, 1.5, on)
        let gnaw = 0.05 * sin(18 * t) * bite
        sk.swivel(.head, rz((0.22 * flick - 0.1 * bite + gnaw) * w))
        show.plume = -0.2 * flick * w
        // The other fist on the hip.
        reach(&sk, near: false, to: sk.point(.pelvis, V(0.02, 0.06, -0.12)), pole: V(-0.5, -0.2, -1), w: on)
    }

    /// Where the scabbard's mouth is and how it hangs.
    private func scabbard(_ sk: Skeleton, _ m: LiveMotion, drawn: Float) -> (at: V, turn: Rotation) {
        let d = Drive(m, run: 1.84)
        let planted = (1 - d.air) * (1 - d.grip)
        let mouth = sk.point(.pelvis, Size.scabbardMouth)
        var back: Float = 0.52 + 0.1 * d.pace * sin(d.phase) + 0.14 * d.run + 0.3 * d.air + 0.03 * sin(0.9 * d.t)
        // Its tip stays off the ground when the hips come down.
        let clear = acos(max(-1, min(1, (mouth.y - 0.035) / 0.45)))
        back = mixf(back, 0.16, drawn)
        back = mixf(back, max(back, clear), planted)
        return (mouth, rz(-back) * rx(-0.1))
    }

    private func dress(_ sk: inout Skeleton, _ m: LiveMotion, _ show: Show) {
        let d = Drive(m, run: 1.84)
        let t = d.t
        let planted = (1 - d.air) * (1 - d.grip)
        // Pauldrons follow the arm part of the way.
        for (pad, arm) in [(Part.pauldronL, Bone.armL), (Part.pauldronR, Bone.armR)] {
            let own = sk.turn(arm)
            let part = simd_slerp(simd_quatf(sk.turn(.trunk)), simd_quatf(own), 0.42)
            sk.attach(pad, to: arm, rot: own.transpose * Rotation(part))
        }
        sk.attach(Part.visor, to: .head, at: Self.visorPivot, rot: rz(show.visor))
        if Helm.model { sk.attach(Part.shade, to: .head) }
        // The eyes blink, and look where they are told.
        let wink = t / 3.7 - floor(t / 3.7)
        let lid = show.lid ?? (1 - ease(1 - abs(wink - 0.5) / 0.018) * 0.92)
        sk.attach(
            Part.eyes, to: .head, at: Self.eyeLine + V(0, show.look.y, show.look.x), scale: V(1, max(0.06, lid), 1))
        sk.attach(Part.fingersL, to: .handL, at: Size.knuckles, rot: rx(show.curlL))
        sk.attach(Part.fingersR, to: .handR, at: Size.knuckles, rot: rx(-show.curlR))

        // Scabbard, and the sword in it or out of it.
        let sheath = scabbard(sk, m, drawn: show.drawn)
        sk.put(Part.scabbard, at: sheath.at, rot: sheath.turn)
        let home = stowed(sk, m, drawn: show.drawn)
        sk.put(Part.sword, at: mix3(home.at, show.swordAt, show.held), rot: blend(home.turn, show.swordTurn, show.held))

        // The shield hangs upright on the far forearm, turned a little to the front.
        let fore = sk.turn(.elbowR)
        let out = simd_normalize(fore * V(0.42, 0, -1))
        var rise = up3 + 0.3 * (fore * up3)
        rise = simd_normalize(rise - simd_dot(rise, out) * out)
        let carried = Rotation(columns: (simd_cross(rise, out), rise, out))
        let strap = sk.point(.elbowR, Size.strap) - carried * V(0, 0.02, 0.012)
        let turnS = simd_slerp(simd_quatf(carried), simd_quatf(show.shieldTurn), show.raised)
        sk.put(Part.shield, at: mix3(strap, show.shieldAt, show.raised), rot: Rotation(turnS))
        sk.joints[Part.shield.rawValue].origin.w = sk.brightness(.elbowR)

        // The plume: a chain that curls back over the crown, bobs with the
        // step and streams when he runs or falls.
        let head = sk.turn(.head)
        var at = sk.point(.head, Size.plumeRoot)
        let lean = head * simd_normalize(V(-0.42, 0.9, 0))
        var angle = atan2(-lean.x, lean.y)
        let step = d.pace * (1 - d.air)
        let fall = max(-1, min(1, d.reach / 3)) * d.air
        for (i, bone) in Part.plume.enumerated() {
            let k = Float(i)
            let breeze = 0.05 * sin(1.3 * t - 0.5 * k) + 0.03 * sin(2.9 * t - 0.8 * k)
            let bob = 0.1 * step * sin(2 * d.phase - 0.7 * k)
            angle += 0.3 + 0.07 * d.run + 0.03 * d.tired + breeze * (0.4 + 0.2 * k) + bob + 0.1 * fall + show.plume
            let along = V(-sin(angle), cos(angle), 0.04 * sin(1.1 * t - 0.6 * k) * k)
            let y = simd_normalize(along)
            let z = simd_normalize(simd_cross(simd_cross(y, head * front3), y) * -1)
            let x = simd_cross(y, z)
            sk.put(bone, at: at, rot: Rotation(columns: (x, y, z)))
            sk.joints[bone.rawValue].origin.w = sk.brightness(.head)
            at += y * Size.plumeLink
        }

        // The cape: a chain from the shoulders that hangs by its weight,
        // stays behind the body and lies on the ground where it meets it.
        let trunk = sk.turn(.trunk)
        var p = sk.point(.trunk, Size.capeRoot)
        let root = sk.origin(.pelvis)
        let ground: Float = mixf(-9, 0.014, planted)
        let stream = 0.1 + 0.5 * d.run * step + 0.55 * max(0, -fall) - 0.06 * max(0, fall) + show.wind
        var points = [p]
        let down0 = simd_normalize(trunk * V(-0.25, -1, 0))
        for j in 1..<Part.cape.count {
            let k = Float(j) / Float(Part.cape.count - 1)
            let wave =
                (0.025 + 0.05 * step + 0.09 * d.run * step) * k
                * sin((step > 0.3 ? 2 * d.phase : 1.1 * t) - 4.4 * k + 0.6 * sin(0.7 * t))
            // Out over the hips, then down.
            let hang = stream * (0.45 + 0.55 * k) + wave + 0.2 * sin(.pi * min(1, k * 1.5))
            var dir = V(-sin(hang), -cos(hang), 0)
            dir = simd_normalize(mix3(down0, dir, min(1, 0.45 + k * 1.6)))
            var q = p + dir * Size.capeLink
            // Behind the hips and the legs.
            let behind = root.x - 0.088 - 0.02 * k
            if q.y < root.y + 0.12 && q.x > behind {
                let dx = max(-Size.capeLink, min(Size.capeLink, behind - p.x))
                q = V(p.x + dx, p.y - (Size.capeLink * Size.capeLink - dx * dx).squareRoot(), q.z)
            }
            if q.y < ground {
                let dy = max(-Size.capeLink, min(0, ground - p.y))
                q = V(p.x - (Size.capeLink * Size.capeLink - dy * dy).squareRoot(), p.y + dy, q.z)
            }
            points.append(q)
            p = q
        }
        for (j, bone) in Part.cape.enumerated() {
            let before = points[max(0, j - 1)], after = points[min(points.count - 1, j + 1)]
            let along = simd_normalize(after - before)
            let y = -along
            let x = simd_normalize(V(along.y, -along.x, 0))
            sk.put(bone, at: points[j], rot: Rotation(columns: (x, y, simd_cross(x, y))))
            sk.joints[bone.rawValue].origin.w = sk.brightness(.trunk)
        }

        // Now and then the light catches the steel.
        if !show.quiet {
            let every: Float = 6.3
            let n = floor(t / every), part = (t - n * every) / 0.5
            if part < 1 {
                let spots: [(Bone, V)] = [(.head, V(0.035, 0.145, 0.03)), (Part.pauldronL, V(0.02, 0.05, 0.04)), (.trunk, V(0.09, 0.17, 0.03))]
                let spot = spots[Int(n) % spots.count]
                let size = sin(.pi * part)
                sk.put(
                    Part.glint, at: sk.point(spot.0, spot.1) + sk.toViewer * 0.12, rot: sk.facingViewer * rz(part * 1.2),
                    scale: 0.5 * size * size)
            }
        }
    }

    var grade: Grade {
        var g = Grade()
        g.rim = V4(0.075, 0.095, 0.125, 1)
        g.light = V4(1.15, 1.1, 1.2, 1)
        g.tone = V4(1.05, 1.06, 0, 1)
        return g
    }
}

// MARK: - Making parts

/// One region of this knight's material atlas. Neutral forged steel uses
/// the common lighting; cloth and the original heraldry have explicit UVs.
struct KnightTile {
    let x, y, w, h: Float
    var material: Paint.Material = .plain
    var gloss: Float = 0
    var glow: Float = 0
    var light: Float = 1
    var page = 0
    var finish: Float { glow > 0 ? 2 + min(1, glow) : min(1, max(0, gloss)) }
    func at(_ u: Float, _ v: Float) -> UV {
        let m = min(8, w * 0.07)
        let px = x + m + u * (w - 2 * m), py = y + m + v * (h - 2 * m)
        return UV(px / 512, py / 512)
    }
    func facing(_ n: V) -> UV {
        let flat = (n.x * n.x + n.z * n.z).squareRoot()
        let u: Float = flat < 1e-5 ? 0.5 : acos(max(-1, min(1, n.x / flat))) / .pi
        return at(u, acos(max(-1, min(1, n.y))) / .pi)
    }
    /// Corners for a picture, a little in from the neighbouring squares.
    var corner: UV { UV((x + 4) / 512, (y + 4) / 512) }
    var far: UV { UV((x + w - 4) / 512, (y + h - 4) / 512) }
}


extension Skin {
    /// A surface laid over a grid of points, each row on a bone of its
    /// own if wanted. Colour comes from where each point's normal faces
    /// on the tile, or from a picture.
    mutating func sheet(
        _ tile: KnightTile, rows: Int, cols: Int, wrap: Bool, bone: (Int) -> Bone, inside: (Float, Float) -> V,
        rest: (Int) -> V = { _ in .zero }, picture: ((Float, Float) -> UV)? = nil, _ f: (Float, Float) -> V
    ) {
        let page = self[tile.page]
        let across = wrap ? cols : cols + 1
        var grid = [V]()
        grid.reserveCapacity(across * (rows + 1))
        for j in 0...rows {
            for i in 0..<across { grid.append(f(Float(i) / Float(cols), Float(j) / Float(rows))) }
        }
        func at(_ i: Int, _ j: Int) -> V {
            let row = max(0, min(rows, j))
            let column = wrap ? (i + cols) % cols : max(0, min(cols, i))
            return grid[row * across + column]
        }
        let base = UInt32(vertices.count)
        for j in 0...rows {
            let joint = bone(j)
            let origin = rest(j)
            var bounds = regions[joint.rawValue]
            for i in 0..<across {
                let p = at(i, j)
                let u = Float(i) / Float(cols), v = Float(j) / Float(rows)
                var n = simd_cross(at(i + 1, j) - at(i - 1, j), at(i, j + 1) - at(i, j - 1))
                let out = p - inside(u, v)
                if simd_length_squared(n) < 1e-16 { n = out }
                if simd_dot(n, out) < 0 { n = -n }
                n = simd_length_squared(n) > 1e-16 ? simd_normalize(n) : up3
                let uv = page.tex(picture?(u, v) ?? tile.facing(n))
                let local = p - origin
                vertices.append(
                    MeshPoint(
                        point: V4(local, Float(joint.rawValue)), normal: V4(n, tile.light),
                        uv: V4(uv.x, uv.y, tile.material.rawValue, tile.finish)))
                bounds.add(local)
            }
            regions[joint.rawValue] = bounds
        }
        let n = UInt32(across)
        for j in 0..<rows {
            for i in 0..<cols {
                let a = base + UInt32(j) * n + UInt32(i)
                let b = base + UInt32(j) * n + UInt32(wrap ? (i + 1) % cols : i + 1)
                indices += [a, b, a + n, b, b + n, a + n]
            }
        }
    }

    /// A part turned on a lathe that need not be round. `flute` scallops
    /// it: how many folds round, and how deep as a part of its size.
    mutating func tube(
        _ bone: Bone, _ tile: KnightTile, at centre: V = .zero, rot: Rotation = eye3,
        _ rings: [(y: Float, x: Float, a: Float, b: Float)], sides: Int = 14, fine: Int = 2, caps: Bool = true,
        flute: (Int, Float)? = nil
    ) {
        var path = [(y: Float, x: Float, a: Float, b: Float)]()
        if fine > 1 {
            for i in 0..<(rings.count - 1) {
                let r1 = rings[i], r2 = rings[i + 1]
                for k in 0..<fine {
                    let t = Float(k) / Float(fine), e = t * t * (3 - 2 * t)
                    let s = 0.5 * (t + e)
                    path.append((mixf(r1.y, r2.y, t), mixf(r1.x, r2.x, s), mixf(r1.a, r2.a, s), mixf(r1.b, r2.b, s)))
                }
            }
            path.append(rings[rings.count - 1])
        } else {
            path = rings
        }
        if caps, let first = path.first, let last = path.last {
            path.insert((first.y, first.x, 0.0001, 0.0001), at: 0)
            path.append((last.y, last.x, 0.0001, 0.0001))
        }
        let rows = path.count - 1
        let middle = 0.5 * (path[0].y + path[rows].y)
        sheet(
            tile, rows: rows, cols: sides, wrap: true, bone: { _ in bone },
            inside: { _, v in
                let ring = path[min(rows, Int((v * Float(rows)).rounded()))]
                return centre + rot * V(ring.x, ring.y + (middle - ring.y) * 0.3, 0)
            }
        ) { u, v in
            let ring = path[min(rows, Int((v * Float(rows)).rounded()))]
            let turn = u * 2 * .pi
            let wave: Float = flute.map { 1 + $0.1 * cos(Float($0.0) * turn) } ?? 1
            return centre + rot * V(ring.x + ring.a * wave * cos(turn), ring.y, ring.b * wave * sin(turn))
        }
    }

    mutating func orb(
        _ bone: Bone, _ tile: KnightTile, at centre: V, radii: V, rot: Rotation = eye3, rows: Int = 8, sides: Int = 12
    ) {
        sheet(tile, rows: rows, cols: sides, wrap: true, bone: { _ in bone }, inside: { _, _ in centre }) { u, v in
            let phi = (v - 0.5) * .pi, turn = u * 2 * .pi
            return centre + rot * (V(cos(turn) * cos(phi), sin(phi), sin(turn) * cos(phi)) * radii)
        }
    }

    /// One flat face, of one colour: the side of a blade.
    mutating func facet(_ bone: Bone, _ tile: KnightTile, _ corners: [V], out: V) {
        guard corners.count >= 3 else { return }
        var n = simd_cross(corners[1] - corners[0], corners[2] - corners[0])
        if simd_dot(n, out) < 0 { n = -n }
        n = simd_normalize(n)
        let uv = self[tile.page].tex(tile.facing(n))
        let base = UInt32(vertices.count)
        var bounds = regions[bone.rawValue]
        for p in corners {
            vertices.append(
                MeshPoint(point: V4(p, Float(bone.rawValue)), normal: V4(n, tile.light), uv: V4(uv.x, uv.y, tile.material.rawValue, tile.finish)))
            bounds.add(p)
        }
        regions[bone.rawValue] = bounds
        for k in 1..<(corners.count - 1) { indices += [base, base + UInt32(k), base + UInt32(k + 1)] }
    }
}

// MARK: - Personal prop work
extension KnightCast {
    private static let individualityColors = Swatches([
        0xE6C992, 0x426B73, 0x70AEB3, 0x628A41, 0xAC753E, 0xF3EFE0, 0x4D392C, 0xCF7861,
    ])
    func pages() -> [CGImage] {
        individualityBasePages() + [Self.individualityColors.page(), CastFigure.whole(.knight)?.page].compactMap { $0 }
    }
    /// Keep the face details together, including the lids and whiskers already fitted.
    private func individualityLook(_ sk: inout Skeleton, pitch: Float, yaw: Float = 0, w: Float) {
        sk.move([.head, .earL, .earR, .prop0, .prop1], turn: ry(yaw * w) * rz(pitch * w), about: sk.origin(.head))
    }

    /// Solve the reach with the rig's actual segment lengths.
    @discardableResult private func individualityHand(
        _ sk: inout Skeleton, near: Bool, to target: V, w: Float, angle: Float = 0
    ) -> V {
        let upper: Bone = near ? .armL : .armR, lower: Bone = near ? .elbowL : .elbowR
        let hand: Bone = near ? .handL : .handR
        let old = sk.origin(hand), oldTurn = sk.turn(hand)
        let goal = mix3(old, target, sat(w))
        let shoulder = sk.origin(upper)
        let bend = sk.origin(lower) - (shoulder + old) * 0.5
        let pole = simd_length_squared(bend) > 1e-8 ? simd_normalize(bend) : V(-1, 0, near ? 0.2 : -0.2)
        let reach = sk.limb(upper, lower, from: shoulder, to: goal, pole: pole)
        let end = reach.end
        sk.put(hand, at: end, rot: rz(angle * w) * oldTurn)
        return end
    }

    private func buildIndividuality(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(n, on: page, gloss: gloss) }

        mesh.box(.prop14, ink(4), at: V(0, -0.025, 0), size: V(0.16, 0.05, 0.11))
        mesh.box(.prop14, ink(1), at: V(0, 0.005, 0), size: V(0.14, 0.018, 0.09))
        // A compact trestle takes the sharpening load all the way to the floor.
        for x: Float in [-1, 1] {
            for z: Float in [-1, 1] {
                mesh.rod(.prop14, ink(4), from: V(x * 0.05, -0.025, z * 0.035),
                    to: V(x * 0.08, -0.415, z * 0.055), radius: 0.012)
            }
        }
        mesh.rod(.prop14, ink(4), from: V(-0.065, -0.25, 0), to: V(0.065, -0.25, 0), radius: 0.009)
        for k in 0..<5 {
            let x = Float(k) * 0.023 - 0.046
            mesh.rod(.prop14, ink(2), from: V(x, 0.015, -0.035), to: V(x + 0.01, 0.015, 0.035), radius: 0.001, sides: 5)
        }
        for bone in [Bone.prop15, .prop16] {
            mesh.rod(
                bone, Self.individualityColors.paint(0, on: page, glow: 0.5),
                from: V(-0.02, 0, 0), to: V(0.02, 0, 0), radius: 0.002, end: 0.0008, sides: 5)
        }

    }
    private func finishIndividuality(_ sk: inout Skeleton, _ m: LiveMotion) {
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        guard a.name == "whetstone" else { return }
        let work = a.during(0.04, 0.95, soft: 0.10)
        let draw = a.ramp(0.11, 0.29) * (1 - a.ramp(0.81, 0.94))
        let sharpen = a.during(0.32, 0.77)
        let stroke = sin(a.t * 7) * sharpen
        let stone = V(0.40, 0.43, side * 0.07)
        sk.put(.prop14, at: stone, scale: work * w)
        individualityLook(&sk, pitch: -0.25 * work, w: w)
        let hilt = V(0.14 + 0.055 * stroke, 0.46, side * 0.07)
        let hand = individualityHand(&sk, near: near, to: hilt, w: work * w * draw)
        let old = sk.origin(Part.sword), oldTurn = sk.turn(Part.sword)
        let flat = rz(-.pi / 2) * ry(0.12 * stroke)
        let bladeTurn = Rotation(simd_slerp(simd_quatf(oldTurn), simd_quatf(flat), draw * w))
        sk.put(Part.sword, at: mix3(old, hand, draw * w), rot: bladeTurn)
        individualityHand(&sk, near: !near, to: stone + V(0, 0.035, -side * 0.02), w: work * w * draw)
        // Refit gauntlet fingers and shoulder plates after the two-handed reach.
        for (f, h, z) in [(Part.fingersL, Bone.handL, Float(1)), (Part.fingersR, Bone.handR, Float(-1))] {
            sk.attach(f, to: h, at: Size.knuckles, rot: rx(z * 1.1))
        }
        for (pad, arm) in [(Part.pauldronL, Bone.armL), (Part.pauldronR, Bone.armR)] {
            sk.attach(pad, to: arm, rot: sk.turn(arm).transpose * sk.turn(.trunk))
        }
        // The shield is held clear while the edge passes over the stone.
        sk.move([Part.shield], by: V(-0.06, 0, -side * 0.035) * draw * w)
        for (i, bone) in [Bone.prop15, .prop16].enumerated() {
            let f = (a.t * 3 + Float(i) * 0.5).truncatingRemainder(dividingBy: 1)
            sk.put(
                bone, at: stone + V(0.04 * f, 0.03 + 0.025 * sin(.pi * f), side * 0.06 * f),
                rot: rz(-0.6 + f * 2), scale: sin(.pi * f) * sharpen * work * w)
        }

    }
}
