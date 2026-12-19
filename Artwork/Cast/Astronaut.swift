import CoreGraphics
import Foundation
import LoopCore
import simd

/// The astronaut: what it has besides the rig it shares, and how each of its
/// turns (LoopCore/Antics/Astronaut.swift) looks. See Cast.swift.
///
/// Its rig is `Biped`. Nothing of the photographed body is kept: a suit
/// measured from one side view shows the arm it was photographed with on
/// the trunk and smears when it turns to the viewer. The whole figure is
/// made here instead, on the rig's own bones and to its own measures:
/// helmet and visor, suit, pack, chest unit, gloves and boots.
struct AstronautCast: CastMember {
    // MARK: Measures, in body heights

    private enum Fit {
        /// The middle of the helmet from the head's pivot, and its radius.
        static let dome = V(0.005, 0.062, 0)
        static let shell: Float = 0.087
        /// The rig's own lengths, which the limbs made here have to keep.
        static let upperArm: Float = 0.166, forearm: Float = 0.161
        static let thigh: Float = 0.223, calf: Float = 0.234
        /// Where the pack hangs on the trunk, and its jets under it.
        static let pack = V(-0.108, 0.205, 0)
        static let jet = V(-0.108, 0.07, 0.05)
        static let mast = V(-0.126, 0.372, 0)
        /// The lamps on the chest unit, and the screen on a forearm.
        static let lamp = V(0.1062, 0.196, 0.027)
        static let screen = V(0, -0.098, 0.0512)
        static let poleLength: Float = 1.0
        static let poleTip: Float = 0.0004
    }

    /// Bones nothing else uses on this rig, for parts that move by themselves.
    private enum Part {
        static let mast = Bone.tail0
        static let lamps: [Bone] = [.earL, .nose, .earR]
        static let screenL = Bone.wristL, screenR = Bone.wristR
        static let pole = Bone.prop0
        static let cloth: [Bone] = [.prop1, .prop2, .prop3]
        static let wrench = Bone.prop4
        static let flames: [Bone] = [.prop5, .prop6]
        static let puffs: [Bone] = [.prop7, .prop8, .prop9, .prop10, .prop11, .prop12]
        static let spark = Bone.prop13
    }

    // MARK: Paint

    private typealias Area = (min: UV, max: UV)

    /// Flat colours, in the order of `Ink`.
    private static let inks = Swatches([
        0xE9E7E1, 0xCFC9BE, 0x6C6964, 0x8B8E93, 0x3E4045, 0xB7382B, 0x2F62B0, 0xB9C1CB,
        0x26282C, 0x8F8C85, 0xA3A7AB, 0x7DEBFF, 0x6CFF9A, 0xFFB52E, 0xFF5A3C, 0xD9A533,
        0xF4FBFF, 0xC6C1B7, 0xD8D4CA, 0xEAFBFF, 0x58B8FF, 0xF26A1B, 0x33373D, 0x8E959E,
        0xB3ADA2,
    ])
    private enum Ink: Int {
        case shell, suit, glove, boot, sole, red, blue, steel
        case rubber, webbing, hose, cyan, green, amber, alarm, gold
        case white, pack, dust, flame, jet, orange, plate, pole
        case fold
    }

    /// Where things are on the two painted pages, in their pixels.
    private enum Cloth {
        static let side: CGFloat = 512
        static let tile = CGRect(x: 0, y: 0, width: 256, height: 256)
        static let torso = CGRect(x: 256, y: 0, width: 256, height: 192)
        static let pack = CGRect(x: 256, y: 192, width: 256, height: 160)
        static let boot = CGRect(x: 0, y: 256, width: 256, height: 96)
        /// The weave repeats this often, so a sleeve closes on itself.
        static let period: CGFloat = 240
    }
    private enum Marks {
        static let side: CGFloat = 256
        static let flag = CGRect(x: 0, y: 112, width: 160, height: 96)
        static let patch = CGRect(x: 192, y: 0, width: 64, height: 64)
        static let panel = CGRect(x: 192, y: 64, width: 64, height: 48)
        static let screen = CGRect(x: 160, y: 112, width: 32, height: 48)
        static let dial = CGRect(x: 192, y: 112, width: 32, height: 48)
        static let spark = CGRect(x: 160, y: 160, width: 48, height: 48)
    }

    private static func area(_ r: CGRect, of side: CGFloat, inset: CGFloat = 0.5) -> Area {
        let q = r.insetBy(dx: inset, dy: inset)
        return (UV(Float(q.minX / side), Float(q.minY / side)), UV(Float(q.maxX / side), Float(q.maxY / side)))
    }
    /// A band of the weave: the whole way round, between two heights of it.
    private static func weave(_ from: CGFloat, _ to: CGFloat) -> Area {
        let x0 = (Cloth.tile.width - Cloth.period) / 2
        return (
            UV(Float(x0 / Cloth.side), Float(from / Cloth.side)),
            UV(Float((x0 + Cloth.period) / Cloth.side), Float(to / Cloth.side))
        )
    }

    private func individualityBasePages() -> [CGImage] {
        [Self.clothPage(), Self.marksPage(), Self.inks.page()].compactMap { $0 }
    }

    // MARK: Painting the pages

    private struct Dice {
        var state: UInt64
        mutating func roll() -> CGFloat {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return CGFloat((state >> 33) & 0xFFFFFF) / CGFloat(0x1000000)
        }
    }

    private static func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(
            srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }

    private static func wash(_ c: CGContext, _ r: CGRect, _ stops: [(CGFloat, Int, CGFloat)], across: Bool = false) {
        let colors = stops.map { color($0.1, $0.2) } as CFArray
        let places = stops.map(\.0)
        guard let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors, locations: places)
        else { return }
        c.saveGState()
        c.clip(to: r)
        let end = across ? CGPoint(x: r.maxX, y: r.minY) : CGPoint(x: r.minX, y: r.maxY)
        c.drawLinearGradient(g, start: r.origin, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        c.restoreGState()
    }

    private static func halo(_ c: CGContext, at p: CGPoint, radius: CGFloat, _ hex: Int, _ alpha: CGFloat) {
        let colors = [color(hex, alpha), color(hex, 0)] as CFArray
        guard let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors, locations: [0, 1])
        else { return }
        c.drawRadialGradient(g, startCenter: p, startRadius: 0, endCenter: p, endRadius: radius, options: [])
    }

    private static func line(
        _ c: CGContext, _ a: CGPoint, _ b: CGPoint, bend: CGPoint? = nil, width: CGFloat, _ hex: Int, _ alpha: CGFloat = 1
    ) {
        c.setLineCap(.round)
        c.setLineWidth(width)
        c.setStrokeColor(color(hex, alpha))
        c.move(to: a)
        if let bend { c.addQuadCurve(to: b, control: bend) } else { c.addLine(to: b) }
        c.strokePath()
    }

    private static func disc(_ c: CGContext, _ p: CGPoint, _ radius: CGFloat, _ hex: Int, _ alpha: CGFloat = 1) {
        c.setFillColor(color(hex, alpha))
        c.fillEllipse(in: CGRect(x: p.x - radius, y: p.y - radius, width: 2 * radius, height: 2 * radius))
    }

    private static func block(_ c: CGContext, _ r: CGRect, _ hex: Int, _ alpha: CGFloat = 1, round: CGFloat = 0) {
        c.setFillColor(color(hex, alpha))
        if round > 0 {
            c.addPath(CGPath(roundedRect: r, cornerWidth: round, cornerHeight: round, transform: nil))
            c.fillPath()
        } else {
            c.fill(r)
        }
    }

    /// Crumpled cloth: a ground colour, uneven in tone, and folds that are
    /// dark in the valley and lit on the lip under it. It repeats after
    /// `period`, so the two edges of a sleeve meet without a seam.
    private static func crumple(
        _ c: CGContext, _ r: CGRect, period: CGSize, seed: UInt64, base: Int, shade: Int, folds: Int,
        strength: CGFloat = 1
    ) {
        var dice = Dice(state: seed)
        c.saveGState()
        c.clip(to: r)
        c.setFillColor(color(base))
        c.fill(r)
        c.translateBy(x: r.minX, y: r.minY)
        let shifts: [CGFloat] = [-1, 0, 1]
        for _ in 0..<22 {
            let p = CGPoint(x: dice.roll() * period.width, y: dice.roll() * min(period.height, r.height))
            let radius = 18 + 44 * dice.roll()
            let dark = dice.roll() < 0.55
            let alpha = (0.05 + 0.08 * dice.roll()) * strength
            for sx in shifts {
                for sy in shifts where period.height < r.height * 2 || sy == 0 {
                    let q = CGPoint(x: p.x + sx * period.width, y: p.y + sy * period.height)
                    guard q.x > -radius, q.x < r.width + radius, q.y > -radius, q.y < r.height + radius else { continue }
                    halo(c, at: q, radius: radius, dark ? shade : 0xFFFFFF, alpha)
                }
            }
        }
        for _ in 0..<folds {
            let p = CGPoint(x: dice.roll() * period.width, y: dice.roll() * min(period.height, r.height))
            let steep = dice.roll() < 0.22
            let angle = (dice.roll() - 0.5) * (steep ? 2.6 : 1.0)
            let length = 9 + 30 * dice.roll() * dice.roll() + 8 * dice.roll()
            let d = CGPoint(x: cos(angle), y: sin(angle)), n = CGPoint(x: -d.y, y: d.x)
            let sag = (dice.roll() - 0.5) * 0.5 * length
            let width = 0.9 + 2.0 * dice.roll()
            let alpha = (0.10 + 0.24 * dice.roll()) * strength
            let lip = width * 0.8 + 0.9
            for sx in shifts {
                for sy in shifts where period.height < r.height * 2 || sy == 0 {
                    let q = CGPoint(x: p.x + sx * period.width, y: p.y + sy * period.height)
                    guard q.x > -length, q.x < r.width + length, q.y > -length, q.y < r.height + length else { continue }
                    let a = CGPoint(x: q.x - d.x * length / 2, y: q.y - d.y * length / 2)
                    let b = CGPoint(x: q.x + d.x * length / 2, y: q.y + d.y * length / 2)
                    let m = CGPoint(x: q.x + n.x * sag, y: q.y + n.y * sag)
                    line(c, a, b, bend: m, width: width * 2.6, shade, alpha * 0.32)
                    line(c, a, b, bend: m, width: width, shade, alpha)
                    let down = CGPoint(x: 0.3 * lip, y: lip)
                    line(
                        c, CGPoint(x: a.x + down.x, y: a.y + down.y), CGPoint(x: b.x + down.x, y: b.y + down.y),
                        bend: CGPoint(x: m.x + down.x, y: m.y + down.y), width: width * 1.2, 0xFFFFFF, alpha * 1.25)
                }
            }
        }
        c.restoreGState()
    }

    private static func clothPage() -> CGImage? {
        paintPage(width: Int(Cloth.side), height: Int(Cloth.side)) { c in
            let repeatAll = CGSize(width: Cloth.period, height: Cloth.period)
            // The suit, wherever it is only cloth: arms, legs, hips, collar.
            crumple(c, Cloth.tile, period: repeatAll, seed: 11, base: 0xD3CEC4, shade: 0x6F6657, folds: 250)

            // The trunk, unrolled from the middle of the back.
            let t = Cloth.torso
            crumple(
                c, t, period: CGSize(width: t.width - 8, height: 4000), seed: 23, base: 0xD3CEC4, shade: 0x6F6657,
                folds: 170, strength: 0.9)
            c.saveGState()
            c.clip(to: t)
            c.translateBy(x: t.minX, y: t.minY)
            func tx(_ u: CGFloat) -> CGFloat { 4 + (t.width - 8) * u }
            func ty(_ v: CGFloat) -> CGFloat { 2 + (t.height - 4) * v }
            // Shade where the arms hang and under the chest unit.
            for u: CGFloat in [0.25, 0.75] {
                c.saveGState()
                c.translateBy(x: tx(u), y: ty(0.42))
                c.scaleBy(x: 0.45, y: 1.3)
                halo(c, at: .zero, radius: 52, 0x5C5346, 0.34)
                c.restoreGState()
            }
            halo(c, at: CGPoint(x: tx(0.5), y: ty(0.5)), radius: 34, 0x4D463B, 0.42)
            // The belt, the front closure and the seams down the sides.
            block(c, CGRect(x: 0, y: ty(0.865), width: t.width, height: 9), 0xA9A398, 0.9)
            line(c, CGPoint(x: 0, y: ty(0.865)), CGPoint(x: t.width, y: ty(0.865)), width: 1.2, 0x6F6657, 0.55)
            line(c, CGPoint(x: 0, y: ty(0.865) + 9), CGPoint(x: t.width, y: ty(0.865) + 9), width: 1.2, 0x6F6657, 0.5)
            line(c, CGPoint(x: 0, y: ty(0.865) + 10.5), CGPoint(x: t.width, y: ty(0.865) + 10.5), width: 1, 0xFFFFFF, 0.5)
            block(c, CGRect(x: tx(0.5) - 8, y: ty(0.865) - 2, width: 16, height: 13), 0xB9C1CB, 1, round: 2)
            block(c, CGRect(x: tx(0.5) - 5, y: ty(0.865) + 1, width: 10, height: 7), 0x4A4F57, 1, round: 1)
            line(c, CGPoint(x: tx(0.5), y: ty(0.47)), CGPoint(x: tx(0.5), y: ty(0.85)), width: 2.2, 0x6F6657, 0.5)
            line(c, CGPoint(x: tx(0.5) + 2, y: ty(0.47)), CGPoint(x: tx(0.5) + 2, y: ty(0.85)), width: 1, 0xFFFFFF, 0.55)
            for u: CGFloat in [0.25, 0.75] {
                line(c, CGPoint(x: tx(u), y: ty(0.3)), CGPoint(x: tx(u), y: ty(1)), width: 1.4, 0x6F6657, 0.3)
            }
            // The connectors the hoses plug into: blue for what comes in,
            // red for what goes out, and a smaller pair under them.
            for (u, v, radius, hex) in [
                (0.43, 0.575, 6.5, 0x2F62B0), (0.57, 0.575, 6.5, 0xB7382B), (0.445, 0.705, 4.6, 0xB7382B),
                (0.555, 0.705, 4.6, 0x2F62B0),
            ] as [(CGFloat, CGFloat, CGFloat, Int)] {
                let p = CGPoint(x: tx(u), y: ty(v))
                disc(c, CGPoint(x: p.x + 1, y: p.y + 1.5), radius + 1.5, 0x4D463B, 0.4)
                disc(c, p, radius + 1, 0xC9CED6)
                disc(c, p, radius - 1, hex)
                disc(c, CGPoint(x: p.x - radius * 0.3, y: p.y - radius * 0.3), radius * 0.3, 0xFFFFFF, 0.55)
            }
            // A name tape on the chest.
            block(c, CGRect(x: tx(0.34), y: ty(0.2), width: 22, height: 8), 0x31558F, 1, round: 1)
            line(c, CGPoint(x: tx(0.34) + 4, y: ty(0.2) + 4), CGPoint(x: tx(0.34) + 18, y: ty(0.2) + 4), width: 1.6, 0xF4F2EC, 0.95)
            c.restoreGState()

            // The cover of the pack, unrolled from the side against the back.
            let k = Cloth.pack
            crumple(
                c, k, period: CGSize(width: k.width - 8, height: 4000), seed: 37, base: 0xC9C5BC, shade: 0x6B655B,
                folds: 70, strength: 0.55)
            c.saveGState()
            c.clip(to: k)
            c.translateBy(x: k.minX, y: k.minY)
            func kx(_ u: CGFloat) -> CGFloat { 4 + (k.width - 8) * u }
            func ky(_ v: CGFloat) -> CGFloat { 2 + (k.height - 4) * v }
            wash(c, CGRect(x: 0, y: ky(0.6), width: k.width, height: ky(1) - ky(0.6)), [(0, 0x5B554B, 0), (1, 0x5B554B, 0.3)])
            // Piping down its corners, the flap over the top, two straps.
            for u: CGFloat in [0.125, 0.375, 0.625, 0.875] {
                line(c, CGPoint(x: kx(u), y: 0), CGPoint(x: kx(u), y: k.height), width: 2.4, 0x6B655B, 0.42)
                line(c, CGPoint(x: kx(u) + 2, y: 0), CGPoint(x: kx(u) + 2, y: k.height), width: 1, 0xFFFFFF, 0.5)
            }
            line(c, CGPoint(x: 0, y: ky(0.27)), CGPoint(x: k.width, y: ky(0.27)), width: 2.2, 0x5B554B, 0.55)
            line(c, CGPoint(x: 0, y: ky(0.27) + 2.2), CGPoint(x: k.width, y: ky(0.27) + 2.2), width: 1.1, 0xFFFFFF, 0.6)
            for v: CGFloat in [0.5, 0.78] {
                block(c, CGRect(x: 0, y: ky(v), width: k.width, height: 9), 0x8A877F, 1)
                line(c, CGPoint(x: 0, y: ky(v)), CGPoint(x: k.width, y: ky(v)), width: 1, 0x55524B, 0.7)
                line(c, CGPoint(x: 0, y: ky(v) + 9), CGPoint(x: k.width, y: ky(v) + 9), width: 1, 0x55524B, 0.7)
                block(c, CGRect(x: kx(0.5) - 7, y: ky(v) - 1.5, width: 14, height: 12), 0xB9C1CB, 1, round: 1.5)
                block(c, CGRect(x: kx(0.5) - 4, y: ky(v) + 1.5, width: 8, height: 6), 0x3E4045, 1)
            }
            // A plate with its markings, a valve cap, snaps at the corners.
            block(c, CGRect(x: kx(0.5) - 19, y: ky(0.07), width: 38, height: 15), 0x33373D, 1, round: 2)
            block(c, CGRect(x: kx(0.5) - 16, y: ky(0.07) + 3, width: 9, height: 9), 0xF26A1B, 1)
            for i in 0..<3 {
                let y = ky(0.07) + 4 + CGFloat(i) * 3.5
                line(c, CGPoint(x: kx(0.5) - 3, y: y), CGPoint(x: kx(0.5) + 15, y: y), width: 1.2, 0xE9E7E1, 0.9)
            }
            disc(c, CGPoint(x: kx(0.585), y: ky(0.66)), 7, 0xC9CED6)
            disc(c, CGPoint(x: kx(0.585), y: ky(0.66)), 5, 0xB7382B)
            for (u, v) in [(0.4, 0.035), (0.6, 0.035), (0.4, 0.955), (0.6, 0.955)] as [(CGFloat, CGFloat)] {
                disc(c, CGPoint(x: kx(u), y: ky(v)), 2.6, 0x55524B)
            }
            c.restoreGState()

            // The overshoe: unrolled from under the sole, heel at the top.
            let b = Cloth.boot
            crumple(
                c, b, period: CGSize(width: b.width - 8, height: 4000), seed: 51, base: 0x8E9197, shade: 0x3A3C42,
                folds: 60, strength: 0.6)
            c.saveGState()
            c.clip(to: b)
            c.translateBy(x: b.minX, y: b.minY)
            for v: CGFloat in [0.4, 0.66] {
                let y = 2 + (b.height - 4) * v
                block(c, CGRect(x: 0, y: y, width: b.width, height: 8), 0x5E6067, 1)
                line(c, CGPoint(x: 0, y: y + 8.6), CGPoint(x: b.width, y: y + 8.6), width: 1.2, 0xC6C9CE, 0.7)
                line(c, CGPoint(x: 0, y: y - 0.6), CGPoint(x: b.width, y: y - 0.6), width: 1, 0x33353A, 0.6)
            }
            wash(c, CGRect(x: 0, y: b.height * 0.84, width: b.width, height: b.height * 0.16), [(0, 0xA7AAB0, 0), (1, 0xA7AAB0, 0.8)])
            c.restoreGState()
        }
    }

    private static func marksPage() -> CGImage? {
        paintPage(width: Int(Marks.side), height: Int(Marks.side)) { c in
            // The flag: a ringed planet on blue, over a stripe.
            let f = Marks.flag
            c.saveGState()
            c.clip(to: f)
            c.translateBy(x: f.minX, y: f.minY)
            block(c, CGRect(origin: .zero, size: f.size), 0x2452C4)
            block(c, CGRect(x: 0, y: f.height - 20, width: f.width, height: 20), 0xF26A1B)
            block(c, CGRect(x: 0, y: f.height - 24, width: f.width, height: 4), 0xF4F2EC)
            let middle = CGPoint(x: f.width * 0.5, y: 37)
            c.saveGState()
            c.translateBy(x: middle.x, y: middle.y)
            c.rotate(by: -0.38)
            c.setStrokeColor(color(0xF4F2EC))
            c.setLineWidth(4.5)
            c.strokeEllipse(in: CGRect(x: -38, y: -10, width: 76, height: 20))
            c.restoreGState()
            disc(c, middle, 17, 0xFFC93C)
            c.saveGState()
            c.translateBy(x: middle.x, y: middle.y)
            c.rotate(by: -0.38)
            c.clip(to: CGRect(x: -40, y: 0, width: 80, height: 14))
            c.setStrokeColor(color(0xF4F2EC))
            c.setLineWidth(4.5)
            c.strokeEllipse(in: CGRect(x: -38, y: -10, width: 76, height: 20))
            c.restoreGState()
            disc(c, CGPoint(x: 24, y: 16), 3.2, 0xF4F2EC)
            disc(c, CGPoint(x: 138, y: 22), 2.4, 0xF4F2EC)
            disc(c, CGPoint(x: 128, y: 58), 2, 0xF4F2EC)
            // Folds, as a stiff cloth keeps them.
            for x: CGFloat in [26, 54, 80, 107, 133] {
                wash(c, CGRect(x: x - 7, y: 0, width: 14, height: f.height), [(0, 0x08153A, 0), (0.5, 0x08153A, 0.2), (1, 0x08153A, 0)], across: true)
                wash(c, CGRect(x: x + 6, y: 0, width: 10, height: f.height), [(0, 0xFFFFFF, 0), (0.5, 0xFFFFFF, 0.14), (1, 0xFFFFFF, 0)], across: true)
            }
            c.restoreGState()

            // The mission patch. Outside its round edge nothing is painted.
            let p = Marks.patch
            let pm = CGPoint(x: p.midX, y: p.midY)
            disc(c, pm, 30, 0xE7B53C)
            disc(c, pm, 26.5, 0x1B2F6B)
            c.saveGState()
            c.translateBy(x: pm.x, y: pm.y)
            c.rotate(by: -0.5)
            c.setStrokeColor(color(0xF4F2EC))
            c.setLineWidth(3.4)
            c.strokeEllipse(in: CGRect(x: -22, y: -8, width: 44, height: 16))
            c.restoreGState()
            disc(c, pm, 8.5, 0xD9A533)
            disc(c, CGPoint(x: pm.x + 13, y: pm.y - 13), 3.2, 0xF4F2EC)
            c.setFillColor(color(0xD8402F))
            c.move(to: CGPoint(x: pm.x - 19, y: pm.y + 17))
            c.addLine(to: CGPoint(x: pm.x - 3, y: pm.y + 6))
            c.addLine(to: CGPoint(x: pm.x - 9, y: pm.y + 21))
            c.closePath()
            c.fillPath()

            // The face of the chest unit, with the sockets of its lamps.
            let n = Marks.panel
            c.saveGState()
            c.clip(to: n)
            c.translateBy(x: n.minX, y: n.minY)
            block(c, CGRect(origin: .zero, size: n.size), 0x9A9FA6)
            block(c, CGRect(x: 2.5, y: 2.5, width: n.width - 5, height: n.height - 5), 0x2B2F35, 1, round: 3)
            block(c, CGRect(x: 8, y: 7, width: n.width - 16, height: 11), 0x0E2B33, 1, round: 2)
            for i in 0..<3 {
                let x = n.width / 2 + CGFloat(i - 1) * 16.5
                disc(c, CGPoint(x: x, y: 28.5), 5.4, 0x565B63)
                disc(c, CGPoint(x: x, y: 28.5), 4, 0x15171A)
            }
            for i in 0..<5 {
                let x = 10 + CGFloat(i) * 11
                block(c, CGRect(x: x, y: 38, width: 7, height: 4.5), i == 3 ? 0xB7382B : 0x6E747D, 1, round: 1)
            }
            c.restoreGState()

            // The screen on the forearm, lit, and the same asleep.
            let s = Marks.screen
            c.saveGState()
            c.clip(to: s)
            c.translateBy(x: s.minX, y: s.minY)
            block(c, CGRect(origin: .zero, size: s.size), 0xB5F7FF)
            block(c, CGRect(x: 3, y: 3, width: s.width - 6, height: s.height - 6), 0x7DEBFF, 1, round: 2)
            for i in 0..<5 {
                let y = 8 + CGFloat(i) * 7
                let w: CGFloat = [18, 11, 21, 14, 8][i]
                block(c, CGRect(x: 6, y: y, width: w, height: 3.4), i == 2 ? 0xFFFFFF : 0x0E6E86, 1, round: 1)
            }
            disc(c, CGPoint(x: s.width - 8, y: s.height - 8), 3.4, 0xFFFFFF)
            c.restoreGState()
            let d = Marks.dial
            c.saveGState()
            c.clip(to: d)
            c.translateBy(x: d.minX, y: d.minY)
            block(c, CGRect(origin: .zero, size: d.size), 0x5A6068)
            block(c, CGRect(x: 3, y: 3, width: d.width - 6, height: d.height - 6), 0x13262C, 1, round: 2)
            for i in 0..<5 {
                let y = 8 + CGFloat(i) * 7
                let w: CGFloat = [18, 11, 21, 14, 8][i]
                block(c, CGRect(x: 6, y: y, width: w, height: 3.4), 0x1F4954, 1, round: 1)
            }
            c.restoreGState()

            // A glint: four points, cut out of nothing.
            let g = Marks.spark
            let gm = CGPoint(x: g.midX, y: g.midY)
            c.setFillColor(color(0xFFFDF0))
            for turn in [0, CGFloat.pi / 2] {
                c.saveGState()
                c.translateBy(x: gm.x, y: gm.y)
                c.rotate(by: turn)
                c.move(to: CGPoint(x: -22, y: 0))
                c.addQuadCurve(to: CGPoint(x: 22, y: 0), control: CGPoint(x: 0, y: -5.5))
                c.addQuadCurve(to: CGPoint(x: -22, y: 0), control: CGPoint(x: 0, y: 5.5))
                c.fillPath()
                c.restoreGState()
            }
            disc(c, gm, 5, 0xFFFFFF)
        }
    }

    // MARK: Building the figure

    private static func ink(_ i: Ink, on paint: Int, gloss: Float = 0, glow: Float = 0, light: Float = 1) -> Paint {
        let kind: Paint.Material = switch i {
        case .shell, .pack: .enamel
        case .steel, .gold, .plate, .pole: .metal
        case .suit, .webbing, .glove: .woven
        case .rubber, .boot, .sole: .rubber
        default: .plain
        }
        return inks.paint(i.rawValue, on: paint + 2, gloss: gloss, glow: glow, light: light).finished(kind)
    }

    /// With Tripo's astronaut (CastFigure) the rig takes the model's shoulders and head.
    func tune(_ study: inout Biped.Study) { CastFigure.tune(&study, .astronaut) }

    func build(_ mesh: inout Skin, paint: Int) {
        if let whole = CastFigure.whole(.astronaut) {
            // The whole model wears the suit, helmet, gloves, boots and
            // pack; the staff, flag, spanner, jets, puffs, the screen that
            // lights on a forearm and the sample kit stay ours.
            props(&mesh, paint)
            screens(&mesh, paint)
            buildIndividuality(&mesh, page: paint + 3)
            CastFigure.dress(&mesh, whole, rest: Biped(.astronaut).pose(LiveMotion(), view: .wall))
            return
        }
        mesh.remove([
            .head, .neck, .trunk, .pelvis, .armL, .armR, .elbowL, .elbowR, .handL, .handR, .thighL, .thighR, .calfL,
            .calfR, .footL, .footR,
        ])
        helmet(&mesh, paint)
        trunk(&mesh, paint)
        pack(&mesh, paint)
        for side: Float in [1, -1] {
            arm(&mesh, paint, side)
            leg(&mesh, paint, side)
        }
        props(&mesh, paint)
    
        buildIndividuality(&mesh, page: paint + 3)
    }

    private func helmet(_ mesh: inout Skin, _ paint: Int) {
        let at = Fit.dome, r = Fit.shell
        let shell = Self.ink(.shell, on: paint, gloss: 0.56, light: 0.935)
        mesh.ball(.head, shell, at: at, radii: V(r, r * 1.004, r * 0.985), rings: 38, sides: 60)
        // The stripe a commander wears over the crown, front to back.
        let red = Self.ink(.red, on: paint).at
        mesh.decal(
            .head, page: paint + 2, area: (red - UV(0.01, 0.01), red + UV(0.01, 0.01)), toward: -2.24, half: 1.5,
            from: -0.016, to: 0.016, radius: r + 0.0018, gloss: 0.5, at: at, rot: rx(.pi / 2), columns: 38)
        // The glass and the dark seal it sits in.
        mesh.visor(
            .head, Self.ink(.rubber, on: paint, gloss: 0.35), centre: at, radius: r + 0.0022, wide: 1.42,
            tall: 0.86, tilt: -0.17)
        mesh.visor(
            .head, Self.ink(.gold, on: paint, gloss: 0.96).finished(.goldVisor),
            centre: at, radius: r + 0.004, wide: 1.31, tall: 0.75, tilt: -0.17, bulge: 0.0035)
        let alloy = Self.ink(.steel, on: paint, gloss: 0.74)
        let graphite = Self.ink(.plate, on: paint, gloss: 0.56)
        // The rolled outer gasket and its narrow polished retaining strip
        // follow the same superellipse as the edge of the window.
        for (wide, tall, inset, diameter, material) in [
            (Float(1.308), Float(0.748), Float(0.0044), Float(0.0045), graphite),
            (1.35, 0.793, 0.004, 0.0028, alloy), (1.411, 0.845, 0.002, 0.004, shell)
        ] {
            let edge = (0...96).map { i -> V in
                let a = Float(i) / 96 * 2 * .pi
                let direction = Skin.domeNormal(a, reach: 1, wide: wide, tall: tall)
                return at + (rz(-0.17) * direction) * (r + inset)
            }
            mesh.aerialTube(.head, material, edge, radius: diameter / 2, sides: 8)
        }
        // Recessed crown track and the two visor guide rails under it.
        for side: Float in [1, -1] {
            let path = (0...34).map { i -> V in
                let angle = mixf(0.83, 3.76, Float(i) / 34)
                return at + V(0.0724 * cos(angle), 0.0725 * sin(angle), side * 0.048)
            }
            mesh.aerialTube(.head, Self.ink(.pack, on: paint, gloss: 0.4), path, radius: 0.0022)
            let flange = at + V(-0.008, 0.005, side * 0.0844)
            mesh.block(.head, graphite, at: flange, radii: V(0.015, 0.028, 0.0045),
                       rot: rz(0.36), square: 3.4)
            mesh.block(.head, shell, at: flange + V(-0.001, 0.001, side * 0.0038),
                       radii: V(0.0142, 0.0275, 0.0042), rot: rz(0.36), square: 3.2)
            for j in 0..<3 {
                let slot = flange + V(-0.004 - Float(j) * 0.0015, 0.011 + Float(j) * 0.004, side * 0.0081)
                mesh.box(.head, graphite, at: slot, size: V(0.014, 0.00135, 0.001), rot: rz(0.36))
            }
            // Where the glass is hinged, and the locking pins around it.
            let hub = at + V(-0.014, -0.02, side * 0.079)
            mesh.lathe(
                .head, shell, at: hub, rot: rx(side * .pi / 2),
                profile: [(0, 0.031), (0.009, 0.031), (0.0125, 0.026), (0.0135, 0.0004)], sides: 32)
            mesh.lathe(.head, alloy, at: hub, rot: rx(side * .pi / 2),
                       profile: [(0.0125, 0.017), (0.0147, 0.0165), (0.015, 0.013), (0.013, 0.012)], sides: 28)
            for k in 0..<6 {
                let angle = Float(k) * .pi / 3
                let bolt = hub + V(0.0215 * cos(angle), 0.0215 * sin(angle), side * 0.013)
                mesh.rod(.head, Self.ink(.steel, on: paint, gloss: 0.73),
                         from: bolt, to: bolt + V(0, 0, side * 0.002), radius: 0.0025, rounded: false, sides: 6)
            }
            mesh.lathe(
                .head, Self.ink(.red, on: paint, gloss: 0.6), at: hub + V(0, 0, side * 0.0135), rot: rx(side * .pi / 2),
                profile: [(0, 0.012), (0.003, 0.011), (0.0045, 0.0004)], sides: 22)
            mesh.box(.head, graphite, at: hub + V(0, 0, side * 0.018),
                     size: V(0.013, 0.0024, 0.0009), rot: rz(0.65))
        }
        // The ring the helmet locks onto, lower in front.
        let neck = at + V(0.003, -0.077, 0)
        mesh.lathe(
            .head, Self.ink(.steel, on: paint, gloss: 0.88), at: neck, rot: rz(-0.16),
            profile: [(-0.011, 0.054), (-0.007, 0.0665), (0.005, 0.0685), (0.011, 0.063), (0.013, 0.05)], sides: 22)
        mesh.lathe(
            .head, Self.ink(.red, on: paint, gloss: 0.7), at: neck, rot: rz(-0.16),
            profile: [(-0.019, 0.052), (-0.016, 0.0625), (-0.011, 0.0635), (-0.009, 0.054)], sides: 22)
        for j in 0..<14 {
            let a = Float(j) / 14 * 2 * .pi
            let buckle = neck + rz(-0.16) * V(0.067 * cos(a), -0.002, 0.067 * sin(a))
            mesh.box(.head, graphite, at: buckle, size: V(0.003, 0.0078, 0.0085), rot: rz(-0.16) * ry(-a))
        }
        // The collar under it, which gives as the head turns.
        mesh.hull(
            .neck, Paint(paint, 0, 0, gloss: 0.05).finished(.woven), area: Self.weave(8, 60),
            [
                Rib(0, 0.012, 0.046, 0.05, v: 0), Rib(0, -0.04, 0.056, 0.066, v: 0.4),
                Rib(0, -0.09, 0.064, 0.084, v: 0.8), Rib(0, -0.125, 0.066, 0.09, v: 1),
            ], sides: 14)
    }

    /// The controls, sockets and retaining handles are part of the hard
    /// upper torso. Only the coloured lenses are on the lamp joints.
    private func console(_ mesh: inout Skin, _ paint: Int) {
        let lid = Self.ink(.pack, on: paint, gloss: 0.28)
        let metal = Self.ink(.steel, on: paint, gloss: 0.73)
        let bezel = Self.ink(.plate, on: paint, gloss: 0.4)
        let pad = Self.ink(.rubber, on: paint, gloss: 0.18)
        let axis = rz(-.pi / 2)
        mesh.block(.trunk, pad, at: V(0.071, 0.208, 0), radii: V(0.014, 0.048, 0.064), square: 4.7)
        mesh.block(.trunk, lid, at: V(0.086, 0.208, 0),
                   radii: V(0.018, 0.042, 0.057), square: 5, rings: 16, sides: 28)
        let face = Self.area(Marks.panel, of: Marks.side, inset: 1.5)
        mesh.card(.trunk, page: paint + 1, from: face.min, to: face.max, at: V(0.1045, 0.208, 0),
                  size: UV(0.094, 0.07), rot: ry(.pi / 2), gloss: 0.24)
        mesh.block(.trunk, bezel, at: V(0.105, 0.2265, 0), radii: V(0.003, 0.0105, 0.039), square: 4)
        let glass = Self.ink(.blue, on: paint, gloss: 0.75, light: 0.48).finished(.glass)
        mesh.box(.trunk, glass, at: V(0.108, 0.2265, 0), size: V(0.001, 0.0143, 0.070))
        for i in 0..<16 {
            let lamp = Self.ink(i == 14 ? .amber : .cyan, on: paint, glow: i < 12 || i == 14 ? 0.7 : 0.1,
                                light: i == 12 || i == 13 || i == 15 ? 0.34 : 0.92)
            mesh.box(.trunk, lamp, at: V(0.1087, 0.2265, Float(i) * 0.0042 - 0.0315),
                     size: V(0.0006, i % 4 == 0 ? 0.0102 : 0.0064, 0.0024))
        }
        for (i, colour) in [Ink.green, .amber, .cyan].enumerated() {
            let socket = V(0.1048, Fit.lamp.y, Float(1 - i) * Fit.lamp.z)
            mesh.lathe(.trunk, metal, at: socket, rot: axis,
                       profile: [(0, 0.010), (0.002, 0.010), (0.003, 0.0082), (0.003, 0.0068)], sides: 24)
            mesh.lathe(.trunk, pad, at: socket, rot: axis,
                       profile: [(0.001, 0.008), (0.002, 0.0078), (0.002, 0.0001)], sides: 20)
            mesh.ball(Part.lamps[i], Self.ink(colour, on: paint, glow: 0.84).finished(.glass),
                      radii: V(0.0068, 0.0074, 0.0074), rings: 9, sides: 14)
        }
        for i in 0..<5 {
            let centre = V(0.107, 0.1795, Float(i - 2) * 0.0168)
            mesh.box(.trunk, pad, at: centre, size: V(0.004, 0.007, 0.012))
            mesh.box(.trunk, i == 1 ? Self.ink(.red, on: paint) : metal, at: centre + V(0.0024, 0, 0),
                     size: V(0.003, 0.005, 0.009), rot: rz(i == 1 ? -0.4 : 0.34))
        }
        for side: Float in [-1, 1] {
            let z = side * 0.053
            let guardRail = [
                V(0.099, 0.181, z), V(0.111, 0.181, z), V(0.114, 0.185, z),
                V(0.114, 0.231, z), V(0.111, 0.235, z), V(0.099, 0.235, z),
            ]
            mesh.aerialTube(.trunk, metal, guardRail, radius: 0.0021, sides: 10)
            for j: Float in [-1, 1] {
                let p = V(0.103, 0.208 + j * 0.032, side * 0.043)
                mesh.rod(.trunk, metal, from: p, to: p + V(0.0038, 0, 0),
                         radius: 0.0026, rounded: false, sides: 6)
            }
            for k in 0..<6 {
                let p = V(0.085, 0.197 + Float(k) * 0.0054, side * 0.057)
                mesh.box(.trunk, pad, at: p, size: V(0.018, 0.0022, 0.0014))
            }
        }
    }

    /// Interpolating spline through a handful of mounting points. Used
    /// only while constructing the model, never during playback.
    private static func path(_ anchors: [V], steps: Int) -> [V] {
        var p = [V]()
        for i in 0..<(anchors.count - 1) {
            let b = anchors[i], c = anchors[i + 1]
            let lead = (c - anchors[max(0, i - 1)]) * 0.5
            let trail = (b - anchors[min(anchors.count - 1, i + 2)]) * 0.5
            for j in 0..<steps {
                let t = Float(j) / Float(steps)
                let u = 1 - t
                let tangent = (lead * u + trail * t) * (t * u)
                p.append(mix3(b, c, t * t * (3 - 2 * t)) + tangent)
            }
        }
        p.append(anchors[anchors.count - 1])
        return p
    }

    private func trunk(_ mesh: inout Skin, _ paint: Int) {
        let cloth = Paint(paint, 0, 0, gloss: 0.05).finished(.woven)
        // From under the hips to the collar: v runs down the picture.
        func v(_ y: Float) -> Float { (0.352 - y) / 0.387 }
        let chest: [(Float, Float, Float, Float)] = [
            (-0.035, 0, 0.0006, 0.0006), (-0.03, 0, 0.04, 0.062), (-0.012, 0, 0.066, 0.099), (0.04, 0, 0.068, 0.103),
            (0.1, 0, 0.064, 0.099), (0.17, 0.004, 0.071, 0.108), (0.23, 0.004, 0.072, 0.112),
            (0.275, 0.003, 0.066, 0.104), (0.31, 0.003, 0.056, 0.082), (0.34, 0.003, 0.046, 0.06),
            (0.352, 0.003, 0.0006, 0.0006),
        ]
        mesh.hull(
            .trunk, cloth, area: Self.area(Cloth.torso, of: Cloth.side, inset: 4),
            chest.map { Rib($0.1, $0.0, $0.2, $0.3, v: v($0.0)) }, sides: 22, corner: 2.5)
        mesh.hull(
            .pelvis, cloth, area: Self.weave(60, 180),
            [
                Rib(0, -0.058, 0.0006, 0.0006, v: 1), Rib(0, -0.053, 0.04, 0.066, v: 0.94),
                Rib(0, -0.033, 0.065, 0.095, v: 0.72), Rib(0, 0, 0.071, 0.106, v: 0.45),
                Rib(0, 0.04, 0.072, 0.105, v: 0.2), Rib(0, 0.072, 0.05, 0.08, v: 0),
            ], sides: 18, corner: 2.4)

        console(&mesh, paint)

        // The harness the pack hangs from, over each shoulder.
        let strap = Self.ink(.webbing, on: paint, gloss: 0.08)
        let tube = Self.ink(.hose, on: paint, gloss: 0.35)
        for side: Float in [1, -1] {
            let over: [V] = [
                V(-0.07, 0.262, side * 0.07), V(-0.035, 0.305, side * 0.068), V(0.02, 0.312, side * 0.066),
                V(0.058, 0.278, side * 0.064), V(0.075, 0.225, side * 0.06), V(0.071, 0.165, side * 0.057),
            ]
            let harness = Self.path(over, steps: 5)
            for i in 0..<(harness.count - 1) {
                let a = harness[i], b = harness[i + 1]
                let turn = rz(atan2(b.y - a.y, b.x - a.x))
                mesh.box(.trunk, strap, at: (a + b) * 0.5,
                         size: V(simd_length(b - a) + 0.0016, 0.009, 0.031), rot: turn)
            }
            for s: Float in [-1, 1] {
                mesh.aerialTube(.trunk, Self.ink(.fold, on: paint), harness.map { $0 + V(0, 0, s * 0.014) },
                                radius: 0.0038, sides: 8)
            }
            let keeper = V(0.07, 0.262, side * 0.063)
            let steel = Self.ink(.steel, on: paint, gloss: 0.8)
            let tilt = rz(0.35)
            mesh.block(.trunk, steel, at: keeper, radii: V(0.006, 0.0115, 0.019), rot: tilt, square: 4)
            mesh.box(.trunk, strap, at: keeper + tilt * V(0.006, 0, 0), size: V(0.003, 0.012, 0.03), rot: tilt)
            mesh.box(.trunk, steel, at: keeper + tilt * V(0.009, 0, 0), size: V(0.002, 0.006, 0.032), rot: tilt)
            // A hose from the front of the suit round under the arm to
            // the pack, blue on one side and red on the other.
            let run: [V] = [
                V(0.064, 0.133, side * 0.047), V(0.088, 0.108, side * 0.07), V(0.062, 0.082, side * 0.106),
                V(-0.01, 0.07, side * 0.114), V(-0.066, 0.085, side * 0.1), V(-0.094, 0.11, side * 0.08),
            ]
            let arc = Self.path(run, steps: 9)
            mesh.aerialTube(.trunk, tube, arc, radius: 0.0098, sides: 14)
            let ribs = Self.ink(.fold, on: paint, gloss: 0.24)
            var remaining: Float = 0.003
            for (a, b) in zip(arc, arc.dropFirst()) {
                let length = simd_length(b - a)
                let axis = simd_normalize(b - a)
                while remaining < length {
                    let centre = a + axis * remaining
                    mesh.rod(.trunk, ribs, from: centre - axis * 0.00145, to: centre + axis * 0.00145,
                             radius: 0.011, rounded: false, sides: 14)
                    remaining += 0.0064
                }
                remaining -= length
            }
            let coupling = Self.ink(.steel, on: paint, gloss: 0.8)
            mesh.rod(.trunk, coupling, from: mix3(run[0], run[1], 0.38), to: mix3(run[0], run[1], 0.6),
                     radius: 0.014, rounded: false, sides: 12)
            mesh.rod(.trunk, coupling, from: mix3(run[4], run[5], 0.65), to: run[5],
                     radius: 0.0138, rounded: false, sides: 12)
            let colour = Self.ink(side > 0 ? .blue : .red, on: paint, gloss: 0.8)
            mesh.rod(.trunk, colour, from: run[0], to: mix3(run[0], run[1], 0.42), radius: 0.0135, rounded: false, sides: 8)
        }
    }

    private func pack(_ mesh: inout Skin, _ paint: Int) {
        let c = Fit.pack
        let cover = Paint(paint, 0, 0, gloss: 0.07)
        // (height, half depth, half width, how far down the picture)
        let body: [(Float, Float, Float, Float)] = [
            (0.077, 0.0006, 0.0006, 1), (0.079, 0.022, 0.064, 0.99), (0.087, 0.037, 0.083, 0.96),
            (0.1, 0.0415, 0.088, 0.9), (0.2, 0.0425, 0.089, 0.5), (0.31, 0.0415, 0.088, 0.1),
            (0.325, 0.037, 0.083, 0.04), (0.333, 0.022, 0.064, 0.01), (0.335, 0.0006, 0.0006, 0),
        ]
        mesh.hull(
            .trunk, cover, area: Self.area(Cloth.pack, of: Cloth.side, inset: 4),
            body.map { Rib(c.x, $0.0, $0.1, $0.2, v: $0.3) }, sides: 20, corner: 5, rot: ry(.pi))
        // Follow the pack's rounded rectangular section for the two
        // circumferential straps, including their overlapping catches.
        let metal = Self.ink(.steel, on: paint, gloss: 0.64)
        let webbing = Self.ink(.webbing, on: paint, gloss: 0.1)
        let seal = Self.ink(.rubber, on: paint, gloss: 0.18)
        for h: Float in [0.198, 0.126] {
            let ring = [Rib(c.x, h + 0.010, 0.041, 0.088, v: 0),
                        Rib(c.x, h + 0.008, 0.044, 0.091, v: 0),
                        Rib(c.x, h - 0.008, 0.044, 0.091, v: 0),
                        Rib(c.x, h - 0.010, 0.041, 0.088, v: 0)]
            mesh.hull(.trunk, webbing, ring, sides: 48, corner: 5)
            mesh.block(.trunk, metal, at: V(c.x - 0.046, h, 0), radii: V(0.004, 0.012, 0.021), square: 4)
            mesh.box(.trunk, seal, at: V(c.x - 0.050, h, 0), size: V(0.001, 0.014, 0.029))
            mesh.box(.trunk, webbing, at: V(c.x - 0.051, h, 0), size: V(0.002, 0.012, 0.021))
            mesh.box(.trunk, metal, at: V(c.x - 0.053, h, 0), size: V(0.002, 0.020, 0.005))
        }
        for side: Float in [-1, 1] {
            let back = c.x - 0.040
            let piping = [V(back + 0.012, 0.093, side * 0.065), V(back, 0.106, side * 0.067),
                          V(back - 0.001, 0.208, side * 0.068), V(back, 0.306, side * 0.067),
                          V(back + 0.010, 0.322, side * 0.065)]
            mesh.aerialTube(.trunk, Self.ink(.suit, on: paint), Self.path(piping, steps: 6), radius: 0.0034)
            let control = V(c.x, 0.286, side * 0.089)
            mesh.block(.trunk, metal, at: control, radii: V(0.026, 0.023, 0.005), square: 4)
            mesh.box(.trunk, seal, at: control + V(0, 0, side * 0.005), size: V(0.041, 0.034, 0.0015))
            for i in 0..<5 {
                let p = control + V(0, Float(i - 2) * 0.006, side * 0.006)
                mesh.box(.trunk, metal, at: p, size: V(0.036, 0.002, 0.004), rot: rx(-side * 0.32))
            }
            for y: Float in [0.22, 0.242] {
                let port = V(c.x - 0.033, y, 0.069 * side)
                mesh.rod(.trunk, metal, from: port, to: port - V(0.010, 0, 0),
                         radius: 0.0077, rounded: false, sides: 10)
                mesh.rod(.trunk, seal, from: port - V(0.01, 0, 0), to: port - V(0.011, 0, 0),
                         radius: 0.0045, rounded: false, sides: 6)
            }
        }
        // The second unit on top of it, behind the helmet.
        let top = Self.ink(.pack, on: paint, gloss: 0.1)
        let upper: [(Float, Float, Float)] = [
            (0.33, 0.026, 0.06), (0.338, 0.034, 0.072), (0.362, 0.034, 0.072), (0.371, 0.027, 0.062),
            (0.373, 0.0006, 0.0006),
        ]
        mesh.hull(.trunk, top, upper.map { Rib(c.x + 0.004, $0.0, $0.1, $0.2, v: 0) }, sides: 16, corner: 4.5)
        // The jets under it and the foot of the aerial on it.
        let dark = Self.ink(.rubber, on: paint, gloss: 0.5)
        for side: Float in [1, -1] {
            mesh.lathe(
                .trunk, dark, at: V(Fit.jet.x, 0.092, side * Fit.jet.z),
                profile: [(-0.024, 0.0195), (-0.008, 0.013), (0, 0.012)], sides: 10)
        }
        mesh.lathe(
            .trunk, dark, at: Fit.mast + V(0, -0.004, 0), profile: [(0, 0.009), (0.007, 0.007), (0.009, 0.0004)], sides: 8
        )
        mesh.rod(
            Part.mast, Self.ink(.steel, on: paint, gloss: 0.7), from: .zero, to: V(0, 0.1, 0), radius: 0.0042, end: 0.003,
            sides: 6)
        mesh.ball(Part.mast, Self.ink(.orange, on: paint, gloss: 0.5), at: V(0, 0.104, 0), radii: V(repeating: 0.0095), rings: 6, sides: 10)
    }

    /// The lit screen over a forearm's panel, on a bone of its own.
    private func screen(_ mesh: inout Skin, _ paint: Int, _ side: Float) {
        let lit = Self.area(Marks.screen, of: Marks.side)
        mesh.card(
            side > 0 ? Part.screenL : Part.screenR, page: paint + 1, from: lit.min, to: lit.max, size: UV(0.036, 0.05),
            rot: side > 0 ? eye3 : ry(.pi), glow: 1)
    }

    private func screens(_ mesh: inout Skin, _ paint: Int) {
        for side: Float in [1, -1] { screen(&mesh, paint, side) }
    }

    private func arm(_ mesh: inout Skin, _ paint: Int, _ side: Float) {
        let near = side > 0
        let upper: Bone = near ? .armL : .armR, fore: Bone = near ? .elbowL : .elbowR
        let hand: Bone = near ? .handL : .handR
        let cloth = Paint(paint + 4, 0.5, 0.5, gloss: 0.06, light: 1.07).finished(.woven)
        let thread = Self.ink(.fold, on: paint, light: 0.94).finished(.woven)
        let sleeve = SuitLimb(upper, Fit.upperArm, 0.059, 0.045, side: side, fullness: 0.0020,
                              squash: 0.94, pleat: 0.0026, offset: 0.0024)
        let forearm = SuitLimb(fore, Fit.forearm, 0.046, 0.036, side: side, fullness: 0.0036,
                             squash: 0.96, pleat: 0.0025)
        sleeve.build(&mesh, fabric: cloth, thread: thread)
        forearm.build(&mesh, fabric: cloth, thread: thread)
        sleeve.band(&mesh, from: 0.413, to: 0.547, fabric: Self.ink(.red, on: paint).finished(.woven))
        // The patch lies on the wrinkles of the shoulder. Hidden corners
        // are cut out by its own alpha in both the colour and shadow passes.
        let patch = Self.area(Marks.patch, of: Marks.side)
        var grid = [(p: V, n: V, uv: UV?)](), faces = [UInt32]()
        for row in 0...18 {
            let v = Float(row) / 18
            for col in 0...18 {
                let u = Float(col) / 18
                let angle = side * .pi / 2 + mixf(-0.51, 0.51, u)
                let at = sleeve.point(mixf(0.027, 0.374, v), angle, raise: 0.0017)
                let uv = UV(mixf(patch.min.x, patch.max.x, 1 - u), mixf(patch.min.y, patch.max.y, v))
                grid.append((at, V(cos(angle), 0.12, sin(angle)), uv))
                if row < 18 && col < 18 {
                    let i = UInt32(row * 19 + col)
                    faces += [i, i + 1, i + 19, i + 1, i + 20, i + 19]
                }
            }
        }
        mesh.add(upper, Paint(paint + 1, 0, 0, gloss: 0.08).finished(.woven), points: grid, triangles: faces)
        for i in 0..<3 {
            let t = 0.025 + Float(i) * 0.079
            forearm.band(&mesh, from: t, to: t + 0.077, fabric: cloth, roll: 0.0009,
                       bias: 0.035, bulge: 0.0026, textured: true)
        }
        for h: Float in [0.46, 0.71] {
            forearm.band(&mesh, from: h, to: h + 0.056, fabric: thread, roll: 0.0011)
        }
        // The ring the glove locks onto: red on one hand, blue on the other.
        mesh.lathe(
            fore, Self.ink(near ? .red : .blue, on: paint, gloss: 0.85), at: V(0, -Fit.forearm - 0.006, 0),
            profile: [(0, 0.033), (0.003, 0.0405), (0.014, 0.0405), (0.017, 0.035)], sides: 14)
        // The panel on the outside of the forearm, asleep. The lit
        // screen over it is on a bone of its own.
        mesh.box(fore, Self.ink(.plate, on: paint, gloss: 0.4), at: V(0, -0.098, side * 0.0425), size: V(0.044, 0.058, 0.014))
        let facing = near ? eye3 : ry(.pi)
        let asleep = Self.area(Marks.dial, of: Marks.side)
        mesh.card(
            fore, page: paint + 1, from: asleep.min, to: asleep.max, at: V(0, -0.098, side * 0.0497),
            size: UV(0.036, 0.05), rot: facing, gloss: 0.5)
        screen(&mesh, paint, side)

        // The glove: a cuff, a palm, four fingers a little curled and a
        // thumb ahead of them. The palm is toward the body.
        let glove = Self.ink(.glove, on: paint, gloss: 0.12)
        mesh.lathe(
            hand, glove, at: V(0, 0.006, 0), rot: rx(.pi), profile: [(0, 0.035), (0.02, 0.034), (0.034, 0.027)],
            squash: 0.82, sides: 12)
        mesh.ball(hand, glove, at: V(0.003, -0.041, 0), radii: V(0.031, 0.029, 0.0165), rings: 8, sides: 12)
        let palm = Self.ink(.sole, on: paint, gloss: 0.1, light: 1.08)
        mesh.block(hand, palm, at: V(0.003, -0.038, -side * 0.012),
                   radii: V(0.024, 0.023, 0.0064), square: 1.8)
        // Protective pads follow the metacarpals and fold into a broad,
        // light thermal cuff on the back of the glove.
        let gauntlet = Self.ink(.suit, on: paint, gloss: 0.08)
        mesh.block(hand, gauntlet, at: V(0.001, -0.0295, side * 0.014),
                   radii: V(0.028, 0.024, 0.009), square: 2.1)
        let curl = -side
        for (i, x) in ([-0.021, -0.007, 0.007, 0.021] as [Float]).enumerated() {
            let long: Float = [0.03, 0.036, 0.037, 0.032][i]
            let knuckle = V(x, -0.059, curl * 0.001), middle = V(x * 1.04, -0.059 - long * 0.55, curl * 0.006)
            let tip = V(x * 1.06, -0.059 - long, curl * 0.017)
            let pad = V(x, -0.044, side * (0.020 - 0.28 * abs(x)))
            mesh.block(hand, gauntlet, at: pad, radii: V(0.0064, 0.015, 0.0047), square: 1.6)
            mesh.digit(PoleGlove.proximal(side), glove, from: knuckle, to: middle, radius: 0.0088, end: 0.0082)
            mesh.digit(PoleGlove.distal(side), glove, from: middle, to: tip, radius: 0.0082, end: 0.0072)
        }
        mesh.digit(hand, glove, from: V(0.026, -0.022, curl * 0.004), to: V(0.043, -0.042, curl * 0.01), radius: 0.0105, end: 0.0095)
        mesh.digit(hand, glove, from: V(0.043, -0.042, curl * 0.01), to: V(0.047, -0.062, curl * 0.018), radius: 0.0095, end: 0.008)
    }

    private func leg(_ mesh: inout Skin, _ paint: Int, _ side: Float) {
        let near = side > 0
        let thigh: Bone = near ? .thighL : .thighR, calf: Bone = near ? .calfL : .calfR
        let foot: Bone = near ? .footL : .footR
        let cloth = Paint(paint + 4, 0.5, 0.5, gloss: 0.06, light: 1.07).finished(.woven)
        let thread = Self.ink(.fold, on: paint, light: 0.94).finished(.woven)
        let top = SuitLimb(thigh, Fit.thigh, 0.064, 0.057, side: side, fullness: 0.0048,
                           squash: 0.96, pleat: 0.0038, offset: 0.002)
        let boot = SuitLimb(calf, Fit.calf, 0.057, 0.043, side: side, fullness: 0.0053,
                            squash: 0.98, pleat: 0.0035, offset: -0.004)
        top.build(&mesh, fabric: cloth, thread: thread)
        boot.build(&mesh, fabric: cloth, thread: thread)
        top.band(&mesh, from: 0.539, to: 0.644, fabric: Self.ink(.red, on: paint).finished(.woven))
        for i in 0..<3 {
            let t = 0.014 + Float(i) * 0.076
            boot.band(&mesh, from: t, to: t + 0.074, fabric: cloth, roll: 0.0007,
                      bias: -0.031, bulge: 0.0033, textured: true)
        }
        boot.band(&mesh, from: 0.717, to: 0.864, fabric: cloth, roll: 0.0017, bias: 0.012,
                  bulge: 0.0032, textured: true)
        // The overshoe: a cuff round the ankle, the shoe lying forward
        // from it and a dark sole. The ankle is 0.077 above the ground.
        let upper = Paint(paint, 0, 0, gloss: 0.12).finished(.woven)
        let grey = Self.ink(.boot, on: paint, gloss: 0.12)
        // Roll the collar all the way in to the sock so there is no
        // see-through gap above the boot when the foot pivots.
        mesh.hull(
            foot, grey, [
                Rib(-0.003, 0.046, 0.0002, 0.0002, v: 0), Rib(-0.003, 0.046, 0.033, 0.033, v: 0),
                Rib(-0.003, 0.049, 0.042, 0.042, v: 0), Rib(-0.003, 0.048, 0.0495, 0.051, v: 0),
                Rib(-0.003, 0.043, 0.052, 0.053, v: 0), Rib(-0.003, 0.036, 0.052, 0.053, v: 0),
                Rib(-0.002, 0.033, 0.049, 0.050, v: 0), Rib(0.000, 0.019, 0.048, 0.048, v: 0),
                Rib(0.004, 0.006, 0.049, 0.047, v: 0), Rib(0.012, -0.009, 0.056, 0.0475, v: 0),
                Rib(0.019, -0.019, 0.062, 0.048, v: 0), Rib(0.018, -0.038, 0.059, 0.047, v: 0),
            ], sides: 32, corner: 2.21)
        let binding = Self.ink(.sole, on: paint, gloss: 0.08, light: 1.45).finished(.woven)
        let trim = Self.ink(.hose, on: paint, gloss: 0.1).finished(.woven)
        let steel = Self.ink(.steel, on: paint, gloss: 0.65)
        for h: Float in [0.032, 0.042] {
            mesh.hull(foot, trim, Self.band(h + 0.0012, h - 0.0012, 0.0533, lip: 0.0005), sides: 32)
        }
        mesh.hull(foot, binding, Self.band(0.026, 0.005, 0.051, lip: 0.0019), sides: 32)
        let buckle = V(0.009, 0.015, side * 0.0515)
        mesh.block(foot, steel, at: buckle, radii: V(0.016, 0.012, 0.004), square: 3.7)
        mesh.box(foot, binding, at: buckle + V(0, 0, side * 0.0039), size: V(0.022, 0.015, 0.0025))
        mesh.box(foot, steel, at: buckle + V(0, 0, side * 0.0056), size: V(0.005, 0.021, 0.003))
        for i in 0..<3 {
            let y = Float(i) * 0.008
            mesh.block(foot, grey, at: V(0.056 + 0.022 * Float(i), -0.017 - y, 0),
                       radii: V(0.017, 0.014 - y * 0.18, 0.040), rot: rz(-0.31), square: 1.75)
        }
        // (how far forward, middle height, half height, half width, v)
        let shoe: [(Float, Float, Float, Float, Float)] = [
            (-0.063, -0.04, 0.0006, 0.0006, 0), (-0.061, -0.04, 0.02, 0.026, 0.02), (-0.052, -0.037, 0.033, 0.042, 0.08),
            (-0.02, -0.034, 0.037, 0.049, 0.25), (0.035, -0.037, 0.034, 0.051, 0.52), (0.09, -0.044, 0.027, 0.05, 0.78),
            (0.122, -0.05, 0.02, 0.043, 0.92), (0.136, -0.054, 0.012, 0.03, 0.98), (0.139, -0.056, 0.0006, 0.0006, 1),
        ]
        mesh.hull(
            foot, upper, area: Self.area(Cloth.boot, of: Cloth.side, inset: 4),
            shoe.map { Rib(at: V($0.0, $0.1, 0), a: $0.2, b: $0.3, v: $0.4) }, sides: 30, corner: 2.55, rot: rz(.pi / 2))
        let sole: [(Float, Float)] = [
            (-0.066, 0.0006), (-0.064, 0.03), (-0.05, 0.047), (-0.01, 0.053), (0.06, 0.055), (0.115, 0.05),
            (0.138, 0.034), (0.1425, 0.0006),
        ]
        mesh.hull(
            foot, Self.ink(.sole, on: paint, gloss: 0.15),
            sole.map { Rib(at: V($0.0, -0.0665, 0), a: $0.1 < 0.001 ? 0.0006 : 0.0098, b: $0.1, v: 0) }, sides: 12,
            corner: 3.2, rot: rz(.pi / 2))
        // Raised protective welt and segmented tread share the existing sole plane.
        let tread = Self.ink(.rubber, on: paint, gloss: 0.05)
        for i in 0..<10 {
            let x = -0.048 + 0.018 * Float(i)
            let dz: Float = i == 0 || i == 9 ? 0.048 : 0.054
            mesh.box(foot, tread, at: V(x, -0.0735, 0), size: V(0.010, 0.006, dz * 2))
            for s: Float in [-1, 1] {
                mesh.rod(foot, grey, from: V(x - 0.007, -0.057, dz * s * 0.95),
                         to: V(x + 0.006, -0.057, dz * s * 0.95), radius: 0.0017, sides: 6)
            }
        }
        // The toe guard and the webbing over the arch curve around the
        // instep. Their lower ends are captured inside the side welt.
        mesh.hull(foot, binding, [
            Rib(at: V(0.101, -0.045, 0), a: 0.022, b: 0.043, v: 0),
            Rib(at: V(0.107, -0.045, 0), a: 0.024, b: 0.0498, v: 0),
            Rib(at: V(0.121, -0.047, 0), a: 0.0222, b: 0.046, v: 0),
            Rib(at: V(0.135, -0.051, 0), a: 0.016, b: 0.038, v: 0),
            Rib(at: V(0.141, -0.055, 0), a: 0.0094, b: 0.024, v: 0),
            Rib(at: V(0.142, -0.057, 0), a: 0.0003, b: 0.0003, v: 0),
        ], sides: 28, corner: 2.7, rot: rz(.pi / 2))
        for x: Float in [0.048, 0.079] {
            let y: Float = -0.006 - (x - 0.048) * 0.32
            let steps = Self.path([V(x - 0.013, -0.055, -0.052), V(x - 0.01, y - 0.015, -0.041),
                                   V(x, y - 0.001, -0.023), V(x, y, 0), V(x, y - 0.001, 0.023),
                                   V(x - 0.01, y - 0.015, 0.041), V(x - 0.013, -0.055, 0.052)], steps: 5)
            mesh.aerialTube(foot, binding, steps, radius: 0.0052)
            mesh.aerialTube(foot, trim, steps.map { $0 + V(0.004, 0, 0) }, radius: 0.0029)
            mesh.box(foot, steel, at: V(x - 0.011, -0.037, side * 0.051),
                     size: V(0.017, 0.008, 0.005), rot: rz(-0.1))
        }
    }

    private func props(_ mesh: inout Skin, _ paint: Int) {
        // The flag: a staff that draws out, a bar across its top, and
        // the cloth in three lengths that hang from the bar.
        let metal = Self.ink(.pole, on: paint, gloss: 0.8)
        mesh.rod(Part.pole, metal, from: V(0, 0.012, 0), to: V(0, Fit.poleLength, 0), radius: 0.0105, sides: 8)
        mesh.lathe(Part.pole, metal, profile: [(0, Fit.poleTip), (0.024, 0.0105)], sides: 8)
        mesh.ball(Part.pole, Self.ink(.gold, on: paint, gloss: 0.85), at: V(0, Fit.poleLength + 0.008, 0), radii: V(repeating: 0.013), rings: 6, sides: 10)
        let flag = Self.area(Marks.flag, of: Marks.side, inset: 1)
        let width: Float = 0.3 / 3, height: Float = 0.18
        for (i, bone) in Part.cloth.enumerated() {
            let u0 = mixf(flag.min.x, flag.max.x, Float(i) / 3), u1 = mixf(flag.min.x, flag.max.x, Float(i + 1) / 3)
            mesh.card(
                bone, page: paint + 1, from: UV(u0, flag.min.y), to: UV(u1, flag.max.y),
                at: V(width / 2, -height / 2 - 0.004, 0), size: UV(width, height), gloss: 0.1)
            mesh.rod(bone, metal, from: V(-0.004, 0, 0), to: V(width + 0.004, 0, 0), radius: 0.0052, rounded: false, sides: 6)
        }

        // A spanner, open at both ends.
        let steel = Self.ink(.steel, on: paint, gloss: 0.9)
        mesh.box(Part.wrench, steel, size: V(0.112, 0.02, 0.009))
        for end: Float in [1, -1] {
            let size: Float = end > 0 ? 1 : 0.78
            mesh.ball(Part.wrench, steel, at: V(end * 0.064, 0, 0), radii: V(0.021, 0.024, 0.0065) * size, rings: 6, sides: 10)
            for jaw: Float in [1, -1] {
                mesh.rod(
                    Part.wrench, steel, from: V(end * 0.07, jaw * 0.014 * size, 0),
                    to: V(end * (0.07 + 0.032 * size), jaw * 0.017 * size, 0), radius: 0.0078 * size, squash: 0.75, sides: 6)
            }
        }

        for bone in Part.flames {
            mesh.exhaust(bone, width: 0.038, length: 0.14)
        }
        for bone in Part.puffs {
            mesh.volume(bone, .dust, at: V(0,0.008,0), radii: V(0.089,0.049,0.078))
        }
        let star = Self.area(Marks.spark, of: Marks.side)
        mesh.card(Part.spark, page: paint + 1, from: star.min, to: star.max, size: UV(0.13, 0.13), glow: 1)
    }

    /// A narrow band round a limb, between two heights.
    private static func band(_ from: Float, _ to: Float, _ radius: Float, lip: Float = 0.003) -> [Rib] {
        let edge = abs(from - to) * 0.22
        return [
            Rib(0, from, radius - lip, radius - lip, v: 0), Rib(0, from - edge, radius, radius, v: 0),
            Rib(0, to + edge, radius, radius, v: 0), Rib(0, to, radius - lip, radius - lip, v: 0),
        ]
    }

    var grade: Grade {
        Grade(rim: V4(0.36, 0.5, 0.74, 0.55), light: V4(2.3, 1.5, 1.7, 1.2), tone: V4(1.04, 1.04, 0, 1))
    }

    // MARK: Every frame

    /// What a turn asks of the parts that move by themselves.
    private struct Fittings {
        /// The three lamps of the chest unit, each from dark to lit, when
        /// a turn works them itself.
        var lamps: V?
        var lampWeight: Float = 0
        /// The screen on a forearm: how lit, and on which side.
        var screen: Float = 0
        var screenSide: Float = 1
        /// How far the aerial is thrown forward and to the side.
        var whip = UV(0, 0)
    }

    func direct(_ m: inout LiveMotion) {
        defer { directIndividuality(&m) }
        guard let take = Take(m) else { return }
        switch take.name {
        case "bound": boundDirect(&m, take)
        case "jetpack": jetpackDirect(&m, take)
        case "doze": dozeDirect(&m, take)
        case "flag": flagDirect(&m, take)
        case "wrist": wristDirect(&m, take)
        case "stumble": stumbleDirect(&m, take)
        case "float": floatDirect(&m, take)
        default: break
        }
    }

    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        defer {
            finishIndividuality(&sk, m)
            PoleGlove.fit(&sk, m, suited: true)
        }
        var fit = Fittings()
        if let take = Take(m) {
            switch take.name {
            case "bound": bound(&sk, take, &fit)
            case "jetpack": jetpack(&sk, take, &fit)
            case "doze": doze(&sk, take, &fit)
            case "flag": flag(&sk, m, take, &fit)
            case "wrist": wrist(&sk, take, &fit)
            case "knock": knock(&sk, m, take, &fit)
            case "stumble": stumble(&sk, m, take, &fit)
            case "float": float(&sk, m, take, &fit)
            case "moonwalk": moonwalk(&sk, take, &fit)
            default: break
            }
        }
        fittings(&sk, m, fit)
    }

    // MARK: Limbs

    private typealias Limbs = (arm: Bone, fore: Bone, hand: Bone, thigh: Bone, calf: Bone, foot: Bone)
    private func limbs(_ side: Float) -> Limbs {
        side > 0 ? (.armL, .elbowL, .handL, .thighL, .calfL, .footL) : (.armR, .elbowR, .handR, .thighR, .calfR, .footR)
    }
    /// The side of the body the viewer sees: 1 for the near limbs.
    private func shown(_ m: LiveMotion) -> Float { cos(Float(m.heading)) >= 0 ? 1 : -1 }

    /// Where a joint is to point: as the rig has it, and `w` of the way
    /// to what a turn wants, so that nothing moves when `w` is nothing.
    private func pole(_ sk: Skeleton, _ upper: Bone, _ lower: Bone, wanted: V, _ w: Float) -> V {
        let was = sk.origin(lower) - sk.origin(upper)
        let now = simd_length_squared(was) > 1e-10 ? simd_normalize(was) : V(0, -1, 0)
        return mix3(now, simd_normalize(wanted), w)
    }

    /// Takes a hand `w` of the way to a place, the elbow toward `elbow`.
    /// `wrist` bends the hand and is the caller's to fade. Returns where
    /// the hand got to.
    /// `face` turns the forearm about itself until its outer side, where
    /// the panel is, looks that way, by as much as `facing`.
    @discardableResult private func carry(
        _ sk: inout Skeleton, _ side: Float, to target: V, elbow: V, _ w: Float, wrist: Rotation = eye3,
        face: V? = nil, facing: Float = 0
    ) -> V {
        let b = limbs(side)
        let from = sk.origin(b.arm)
        let goal = mix3(sk.origin(b.hand), target, w)
        let aim = pole(sk, b.arm, b.fore, wanted: elbow, w)
        let r = sk.limb(b.arm, b.fore, from: from, to: goal, pole: aim)
        if let face, facing != 0 {
            let now = sk.turn(b.fore)
            let roll = atan2(side * simd_dot(now.columns.0, face), side * simd_dot(now.columns.2, face))
            sk.put(b.fore, at: r.joint, rot: now * ry(roll * facing))
        }
        sk.put(b.hand, at: r.end, rot: sk.turn(b.fore) * wrist)
        return r.end
    }

    /// The same for a foot: the ankle to a place, the knee toward `knee`.
    private func plant(
        _ sk: inout Skeleton, _ side: Float, to ankle: V, _ w: Float, pitch: Float = 0, knee: V = V(1, 0, 0)
    ) {
        let b = limbs(side)
        let from = sk.origin(b.thigh)
        let goal = mix3(sk.origin(b.foot), ankle, w)
        let aim = pole(sk, b.thigh, b.calf, wanted: knee, w)
        let r = sk.limb(b.thigh, b.calf, from: from, to: goal, pole: aim)
        sk.put(b.foot, at: r.end, rot: sk.turn(b.foot) * rz(pitch * w))
    }

    /// Legs with no weight on them: hanging, toes down, swaying a little.
    private func dangle(_ sk: inout Skeleton, _ t: Float, _ k: Float) {
        for side: Float in [1, -1] {
            let hip = sk.origin(limbs(side).thigh)
            let sway = 0.035 * sin(1.3 * t + (side > 0 ? 0 : 2.2))
            let fold: Float = side > 0 ? 0.045 : 0.008
            plant(&sk, side, to: hip + V(sway + (side > 0 ? 0.03 : -0.035), -0.445 + fold, 0), k, pitch: -0.5)
        }
    }

    // MARK: A slow bound with a somersault at the top

    /// Under a sixth of the gravity the desktop has: a long way up for a
    /// small push, and a long time coming down. Then one more small hop,
    /// as anything does that lands so lightly.
    private enum Bound {
        static let gravity: Float = 2.3, windup: Float = 0.62, pause: Float = 0.36
        static let heights: [Float] = [0.58, 0.1]
        static func flight(_ height: Float) -> Float { 2 * sqrt(2 * height / gravity) }
    }
    private struct Leap {
        var y: Float = 0, v: Float = 0, load: Float = 0, air: Float = 0
        /// How far through a flight, or less than nothing on the ground.
        var part: Float = -1
        var hop = 0
    }
    private func leap(_ t: Float) -> Leap {
        var out = Leap()
        let f0 = Bound.flight(Bound.heights[0]), f1 = Bound.flight(Bound.heights[1])
        let up0 = Bound.windup, down0 = up0 + f0, up1 = down0 + Bound.pause, down1 = up1 + f1
        func fly(_ since: Float, _ height: Float, _ whole: Float) {
            let push = sqrt(2 * Bound.gravity * height)
            out.y = max(0, push * since - 0.5 * Bound.gravity * since * since)
            out.v = push - Bound.gravity * since
            out.part = since / whole
            out.air = ease(since / 0.2) * ease((whole - since) / 0.26)
        }
        if t < up0 {
            out.load = 0.8 * ease(t / (up0 - 0.15)) * (1 - ease((t - up0 + 0.15) / 0.15))
        } else if t < down0 {
            fly(t - up0, Bound.heights[0], f0)
        } else if t < up1 {
            let s = t - down0
            out.load = 0.6 * ease(s / 0.1) * (1 - ease((s - 0.2) / (Bound.pause - 0.2)))
            out.v = -sqrt(2 * Bound.gravity * Bound.heights[0]) * exp(-9 * s)
        } else if t < down1 {
            out.hop = 1
            fly(t - up1, Bound.heights[1], f1)
            out.air *= 0.45
        } else {
            let s = t - down1
            out.hop = 2
            out.load = 0.4 * ease(s / 0.09) * exp(-5 * s)
            out.v = -sqrt(2 * Bound.gravity * Bound.heights[1]) * exp(-9 * s)
        }
        return out
    }

    private func boundDirect(_ m: inout LiveMotion, _ take: Take) {
        let now = leap(take.t), w = CGFloat(take.w)
        m.load += w * CGFloat(now.load)
        m.air += w * CGFloat(now.air) * (1 - m.air)
        m.vertical += w * CGFloat(2.4 * now.v)
        // Up at where it is going, then down at where it will land.
        let look: Float = now.part < 0 ? (take.t < Bound.windup ? 0.5 * ease(take.t / 0.4) : 0) : 0.5 - now.part
        m.gaze += w * CGFloat(look)
    }

    private func bound(_ sk: inout Skeleton, _ take: Take, _ fit: inout Fittings) {
        let now = leap(take.t), w = take.w
        guard now.part >= 0 else { return }
        var angle: Float = 0
        if now.hop == 0 {
            // Over backwards or forwards, as it feels like this time.
            let way: Float = take.seed < 0.5 ? 1 : -1
            angle = way * 2 * .pi * ease((now.part - 0.07) / 0.86)
            // Knees drawn up and held while it goes round.
            let tuck = w * ease((now.part - 0.12) / 0.22) * ease((0.88 - now.part) / 0.26)
            for side: Float in [1, -1] {
                let b = limbs(side)
                plant(&sk, side, to: sk.origin(b.thigh) + V(0.14, -0.19, 0), tuck, pitch: -0.35, knee: V(1, 0.4, 0))
                carry(&sk, side, to: sk.origin(b.calf) + V(0.035, 0.015, side * 0.05), elbow: V(-0.5, -0.4, side), tuck)
            }
            // The aerial is left behind by the turning.
            fit.whip.x = way * 0.5 * w * sin(.pi * sat((now.part - 0.07) / 0.86))
        }
        sk.moveAll(by: V(0, now.y * w, 0), turn: rz(angle * w), about: V(0, 0.5, 0))
    }

    private func fittings(_ sk: inout Skeleton, _ m: LiveMotion, _ fit: Fittings) {
        let t = Float(m.seconds)
        // The lamps: one breathes, one blinks twice now and then, one
        // answers the first.
        let blink = (t / 4.6 - floor(t / 4.6)) * 4.6
        let twice = ease(blink / 0.05) * ease((0.16 - blink) / 0.05) + ease((blink - 0.3) / 0.05) * ease((0.46 - blink) / 0.05)
        var lamps = V(0.84 + 0.16 * sin(1.3 * t), twice, 0.84 - 0.16 * sin(1.3 * t))
        if let asked = fit.lamps { lamps = mix3(lamps, asked, fit.lampWeight) }
        for (i, bone) in Part.lamps.enumerated() {
            let k = sat(lamps[i])
            sk.attach(bone, to: .trunk, at: Fit.lamp + V(0, 0, -Fit.lamp.z * Float(i)), scale: V(k, k, k))
        }
        // The aerial leans against whatever the body is doing.
        let stride = Float(m.stride.truncatingRemainder(dividingBy: 1024)) * 4 * Float.pi
        let fore = -0.42 * Float(m.lean) - 0.05 * Float(m.vertical) + 0.05 * Float(m.pace) * sin(stride) + fit.whip.x
        let aside = 0.5 * Float(m.wobble) + 0.02 * sin(2.3 * t + 1) + fit.whip.y
        sk.attach(Part.mast, to: .trunk, at: Fit.mast, rot: rz(0.12 + fore + 0.025 * sin(1.7 * t)) * rx(aside))
        // The screens stay dark unless a turn lights one.
        for (bone, parent, side) in [(Part.screenL, Bone.elbowL, Float(1)), (Part.screenR, Bone.elbowR, Float(-1))] {
            let k = fit.screenSide * side > 0 ? fit.screen : 0
            sk.attach(bone, to: parent, at: V(Fit.screen.x, Fit.screen.y, side * Fit.screen.z), scale: V(k, k, 1))
        }
    }

    // MARK: Hovering on the pack

    private func hoverHeight(_ t: Float, _ length: Float) -> Float {
        let aloft = ease((t - 0.45) / 1.1) * (1 - ease((t - (length - 1.3)) / 0.75))
        return aloft * (0.4 + 0.03 * sin(5.2 * t) + 0.02 * sin(2.1 * t + 1))
    }
    private func jets(_ t: Float, _ length: Float) -> Float {
        ease((t - 0.22) / 0.2) * (1 - ease((t - (length - 0.66)) / 0.14))
    }

    private func jetpackDirect(_ m: inout LiveMotion, _ take: Take) {
        let t = take.t, w = CGFloat(take.w)
        let down = t - (take.length - 0.55)
        // A little crouch as the jets catch, and the knees give at the end.
        let load = 0.3 * take.span(0.05, 0.5, soft: 0.2) + (down > 0 ? 0.4 * ease(down / 0.08) * exp(-6 * down) : 0)
        m.load += w * CGFloat(load)
        m.gaze -= w * CGFloat(0.55 * ease(hoverHeight(t, take.length) / 0.2))
    }

    private func jetpack(_ sk: inout Skeleton, _ take: Take, _ fit: inout Fittings) {
        let t = take.t, w = take.w, length = take.length
        let y = hoverHeight(t, length), burn = jets(t, length)
        let aloft = ease(y / 0.1) * w
        dangle(&sk, t, aloft)
        // Hands out in front, one on each stick.
        for side: Float in [1, -1] {
            let hold = sk.origin(limbs(side).arm) + V(0.17 + 0.012 * sin(3.1 * t + side), -0.2, side * 0.05)
            carry(&sk, side, to: hold, elbow: V(-1, -0.3, side * 0.3), burn * w, wrist: rz(0.3 * burn * w))
        }
        let tilt = 0.07 * sin(1.9 * t) + 0.05 * sin(3.3 * t + 0.7) - 0.06
        sk.moveAll(by: V(0, y * w, 0), turn: rz(tilt * aloft), about: V(-0.06, 0.62, 0))
        // A flame under each jet, longer while it climbs.
        let climbing = ease((t - 0.3) / 0.3) * (1 - ease((t - 1.5) / 0.4))
        for (i, bone) in Part.flames.enumerated() {
            let side: Float = i == 0 ? 1 : -1
            let flicker = 0.85 + 0.25 * sin(37 * t + Float(i) * 2.1) * sin(23 * t + 1)
            let k = burn * w
            sk.attach(
                bone, to: .trunk, at: V(Fit.jet.x, 0.07, side * Fit.jet.z),
                scale: V(k, k * flicker * (0.85 + 0.6 * climbing), k))
        }
        // Puffs let go one after another: each falls from where the jets
        // were when it left them, slows, spreads along the ground, thins.
        let life: Float = 0.75
        for (i, bone) in Part.puffs.enumerated() {
            let turn = t / life + Float(i) / Float(Part.puffs.count)
            let age = turn - floor(turn)
            let born = t - age * life
            let from = V(Fit.jet.x - 0.01, hoverHeight(born, length) * w + 0.05, (i % 2 == 0 ? 1 : -1) * Fit.jet.z)
            let fallen = from.y - 0.62 * (1 - exp(-2.4 * age))
            let along = sat((0.05 - fallen) / 0.3)
            let way: Float = i % 3 == 0 ? -1 : (i % 3 == 1 ? 1 : -0.35)
            let size = jets(born, length) * w * (0.45 + 1.0 * age) * ease(age / 0.1) * (1 - ease((age - 0.6) / 0.4))
            guard size > 0.002 else { continue }
            sk.put(bone, at: V(from.x + way * (0.03 * age + 0.26 * along), max(0.05, fallen), from.z), scale: size)
        }
        fit.lamps = V(1, 0.5 + 0.5 * sin(14 * t), 1)
        fit.lampWeight = burn * w
        fit.whip.x = 0.25 * tilt * aloft
    }

    // MARK: Dozing off upright and drifting up

    private enum Doze {
        static let high: Float = 0.17, gravity: Float = 2.3
        static func wakes(_ length: Float) -> Float { length - 1.6 }
        static var fall: Float { sqrt(2 * high / gravity) }
    }
    private func dozing(_ t: Float, _ length: Float) -> (asleep: Float, y: Float, awake: Float) {
        let awake = t - Doze.wakes(length)
        let asleep = ease((t - 0.3) / 1.4) * (1 - ease(awake / 0.12))
        let risen = Doze.high * ease((t - 1.1) / 2.2) + 0.014 * sin(1.3 * t) * ease((t - 1.6) / 1.5)
        guard awake > 0 else { return (asleep, risen, awake) }
        // Awake with a start: nothing holds it up any more.
        let top = Doze.high + 0.014 * sin(1.3 * Doze.wakes(length))
        return (asleep, max(0, top - 0.5 * Doze.gravity * awake * awake), awake)
    }

    private func dozeDirect(_ m: inout LiveMotion, _ take: Take) {
        let now = dozing(take.t, take.length), w = CGFloat(take.w)
        let down = now.awake - Doze.fall
        m.load += w * CGFloat(down > 0 ? 0.45 * ease(down / 0.09) * exp(-5 * down) : 0)
        m.gaze -= w * CGFloat(0.6 * now.asleep)
    }

    private func doze(_ sk: inout Skeleton, _ take: Take, _ fit: inout Fittings) {
        let t = take.t, w = take.w
        let now = dozing(t, take.length)
        dangle(&sk, 0.6 * t, ease(now.y / 0.08) * w)
        // Arms with nothing to weigh them down float up in front.
        let afloat = ease((t - 0.8) / 1.8) * (1 - ease(now.awake / 0.45)) * w
        for side: Float in [1, -1] {
            let rest = sk.origin(limbs(side).arm) + V(0.2, -0.12 + 0.016 * sin(0.9 * t + side), side * 0.02)
            carry(&sk, side, to: rest, elbow: V(-0.6, -1, side * 0.5), afloat, wrist: rz(-0.95 * afloat))
        }
        // The head sinks, and comes up too far when it wakes.
        let start = now.awake > 0 ? 0.3 * ease(now.awake / 0.1) * exp(-3.5 * now.awake) : 0
        let look = now.awake > Doze.fall ? 0.4 * sin(7 * (now.awake - Doze.fall)) * exp(-2.2 * (now.awake - Doze.fall)) : 0
        sk.swivel(.head, rz((-0.62 * now.asleep - 0.03 * now.asleep * sin(1.3 * t) + start) * w) * ry(look * w))
        let lean = 0.1 * ease(now.y / Doze.high) + 0.03 * sin(0.7 * t) * now.asleep
        sk.moveAll(by: V(0, now.y * w, 0), turn: rz(lean * w), about: V(0, 0.55, 0))
        // One lamp breathing, as on anything that sleeps; all of them
        // in a hurry when it wakes.
        let hurry = now.awake > 0 ? exp(-1.6 * now.awake) : 0
        let flash = 0.5 + 0.5 * sin(26 * t)
        fit.lamps = mix3(V(0.35 + 0.3 * sin(1.5 * t), 0, 0), V(flash, 1 - flash, flash), sat(hurry * 1.4))
        fit.lampWeight = max(now.asleep, sat(hurry * 1.4)) * w
        fit.whip.x = -0.3 * now.asleep * w
    }

    // MARK: Planting a flag and saluting it

    private func flagDirect(_ m: inout LiveMotion, _ take: Take) {
        let w = CGFloat(take.w), length = take.length
        let driven = take.t - 1.34
        let load = 0.2 * take.span(0.9, 1.3, soft: 0.2) + (driven > 0 ? 0.5 * ease(driven / 0.08) * exp(-4 * driven) : 0)
        m.load += w * CGFloat(load)
        let salute = take.rise(2.2, 2.7) * (1 - take.rise(length - 2.0, length - 1.5))
        m.gaze += w * CGFloat(0.55 * salute + 0.3 * take.span(0.7, 1.3, soft: 0.2))
    }

    private func flag(_ sk: inout Skeleton, _ m: LiveMotion, _ take: Take, _ fit: inout Fittings) {
        let t = take.t, w = take.w, length = take.length, s = shown(m)
        // How far up the staff the hand has it.
        let grip: Float = 0.5
        let out = take.rise(0.45, 1.05), lifted = take.rise(0.5, 1.2), driven = take.rise(1.3, 1.46)
        let away = take.rise(1.9, 2.3) * (1 - take.rise(length - 1.8, length - 1.35))
        let pulled = take.rise(length - 1.25, length - 0.95), stowed = take.rise(length - 1.0, length - 0.55)
        let home = take.rise(length - 0.5, length - 0.15)
        let unfurl = take.rise(1.5, 2.3) * (1 - take.rise(length - 1.9, length - 1.3))
        let salute = take.rise(2.2, 2.7) * (1 - take.rise(length - 2.0, length - 1.5))
        // Seated against the desktop surface, the staff shivers.
        let since = t - 1.46
        let quiver = since > 0 ? 0.1 * exp(-4.5 * since) * sin(24 * since) * (1 - pulled) : 0
        let up = 1 - driven + pulled
        let axis = rz(-0.22 * up + quiver)
        let foot = mix3(V(0.31, 0, s * 0.1), V(0.27, 0.24, s * 0.1), up)
        // Drawn out from behind the pack and, at the end, put back: the
        // staff is as long as it has been drawn, about the hand on it.
        let grow = out * (1 - stowed)
        let behind = sk.origin(limbs(s).arm) + V(-0.13, -0.23, -s * 0.02)
        let holding = mix3(behind, foot + axis * V(0, grip, 0), lifted * (1 - stowed))
        let thick = min(1, grow * 6) * w
        var staff = holding - axis * V(0, grip * grow, 0)
        // Even the tiny flat end of the pointed tip stays above the sole
        // plane while the planted staff quivers. Pivot at the surface;
        // there is no soil below a floating window edge to hide a spike.
        staff.y = max(staff.y, Fit.poleTip * thick * abs(axis.columns.0.y))
        sk.swivel(.head, rz(0.16 * salute * w))
        let brow = sk.point(.head, Fit.dome) + V(0.11, 0.0, s * 0.085)
        carry(
            &sk, s, to: mix3(holding, brow, salute),
            elbow: mix3(V(-0.3, -1, s * 0.4), V(0.6, -0.6, s * 0.5), salute),
            w * take.rise(0, 0.45) * (1 - home) * max(1 - away, salute))
        if grow > 0.002 {
            sk.put(Part.pole, at: staff, rot: axis, scale: V(thick, grow * w, thick))
        }
        // The cloth: three lengths, each let out after the one before,
        // with a slow wave going along them that dies down.
        var p = staff + axis * V(0, (Fit.poleLength - 0.03) * grow, 0)
        for (i, bone) in Part.cloth.enumerated() {
            let u = ease(unfurl * 3 - Float(i)) * w
            guard u > 0.002 else { continue }
            let wave = (0.14 + 0.55 * exp(-0.9 * max(0, since - 0.5))) * sin(2.6 * t - 0.95 * Float(i))
            let r = axis * ry(wave * u)
            sk.put(bone, at: p, rot: r, scale: V(u, min(1, u * 5), 1))
            p += r * V(0.1 * u, 0, 0)
        }
        // Dust where it went in.
        let age = since / 0.7
        if age > 0, age < 1 {
            for (i, bone) in Part.puffs.prefix(3).enumerated() {
                let way: Float = [-1, 1, 0.2][i]
                sk.put(
                    bone, at: V(0.31 + way * (0.03 + 0.11 * age), 0.03 + 0.05 * age * (i == 2 ? 1.7 : 1), s * 0.1),
                    scale: sin(.pi * age) * (0.45 + 0.7 * age) * w)
            }
        }
        fit.whip.x = -2 * quiver * w
    }

    // MARK: Waking the panel on the wrist, and a wave

    private func wristDirect(_ m: inout LiveMotion, _ take: Take) {
        let reading = take.rise(0.4, 0.9) * (1 - take.rise(1.95, 2.3))
        m.gaze -= CGFloat(take.w * 0.5 * reading)
    }

    private func wrist(_ sk: inout Skeleton, _ take: Take, _ fit: inout Fittings) {
        let t = take.t, w = take.w, length = take.length
        // The forearm across the chest, its panel to whoever is watching.
        let held = take.rise(0.25, 0.75) * (1 - take.rise(length - 0.75, length - 0.3))
        let near = limbs(1), far = limbs(-1)
        carry(
            &sk, 1, to: sk.origin(near.arm) + V(0.15, -0.14, -0.115), elbow: V(0.2, -0.6, 1), held * w,
            face: V(1, 0.35, 0), facing: held * w)
        let panel = sk.point(near.fore, Fit.screen)
        // Three taps of a finger; the third wakes it.
        let taps: [Float] = [1.0, 1.4, 1.8]
        var dip: Float = 0
        for at in taps {
            let x = (t - at) / 0.2 + 0.5
            if x > 0, x < 1 { dip = max(dip, sin(.pi * x) * sin(.pi * x)) }
        }
        // Then the same hand goes up and waves, slowly.
        let busy = take.rise(0.5, 0.95) * (1 - take.rise(length - 0.9, length - 0.45))
        let waving = take.rise(1.95, 2.5)
        let phase = 2 * Float.pi * 0.62 * (t - 2.1)
        let poke = panel + V(0.035 + 0.05 * (1 - dip), 0.03, -0.1)
        let high = sk.origin(far.arm) + V(0.07, 0.2 + 0.02 * cos(2 * phase), -0.13 - 0.1 * sin(phase))
        carry(
            &sk, -1, to: mix3(poke, high, waving), elbow: mix3(V(0.3, -0.7, -1), V(0.1, -1, -0.7), waving), busy * w,
            wrist: rx(0.35 * sin(phase - 0.7) * waving * busy * w), face: V(-1, 0, 0), facing: waving * busy * w)
        let reading = take.rise(0.4, 0.9) * (1 - take.rise(1.95, 2.3))
        sk.swivel(.head, rz(-0.36 * reading * w) * rx(0.1 * sin(phase) * waving * busy * w))
        let since = t - taps[2]
        if since > 0 {
            let pop = (1 + 0.3 * exp(-7 * since) * cos(20 * since)) * ease(since / 0.07)
            fit.screen = pop * (1 - take.rise(length - 0.85, length - 0.6)) * w
            if since < 0.5 {
                sk.put(
                    Part.spark, at: panel + V(0.05, 0.012, 0), rot: sk.facingViewer * rz(2.2 * since),
                    scale: sin(.pi * since / 0.5) * 1.15 * w)
            }
        }
        // A lamp for each tap, and all three running once it is awake.
        func lit(_ i: Int) -> Float {
            since > 0.25 ? 0.5 + 0.5 * sin(9 * t - 2.1 * Float(i)) : 0.12 + 0.88 * ease((t - taps[i]) / 0.06)
        }
        fit.lamps = V(lit(0), lit(1), lit(2))
        fit.lampWeight = held * w
    }

    // MARK: Answers to a poke

    /// Is this thing on? Three raps on the helmet: the lamps go out at
    /// the second and come back, all of them, at the third.
    private func knock(_ sk: inout Skeleton, _ m: LiveMotion, _ take: Take, _ fit: inout Fittings) {
        let t = take.t, w = take.w, length = take.length, s = shown(m)
        let raps: [Float] = [0.62, 0.92, 1.22]
        var hit: Float = 0, jolt: Float = 0
        for at in raps {
            let x = (t - at) / 0.15 + 0.5
            if x > 0, x < 1 { hit = max(hit, sin(.pi * x)) }
            if t > at { jolt += exp(-9 * (t - at)) * sin(30 * (t - at)) }
        }
        let up = take.rise(0.08, 0.5) * (1 - take.rise(length - 0.75, length - 0.3))
        sk.swivel(.head, rz(0.1 * jolt * w))
        let dome = sk.point(.head, Fit.dome)
        carry(
            &sk, s, to: dome + V(0.045, 0.135 - 0.045 * hit, s * 0.03), elbow: V(0.8, 0.3, s * 0.5), up * w,
            wrist: rz(1.15 * up * w))
        let dark = ease((t - raps[1]) / 0.05) * (1 - ease((t - raps[2]) / 0.05))
        let after = t - raps[2]
        let bright = after > 0 ? 1 - 0.5 * exp(-3 * after) * (0.5 + 0.5 * sin(40 * after)) : 0.8 + 0.2 * jolt
        fit.lamps = V(repeating: bright * (1 - dark))
        fit.lampWeight = take.rise(0.3, 0.6) * (1 - take.rise(length - 0.6, length - 0.3)) * w
        fit.whip.x = 0.6 * jolt * w
    }

    /// A stumble as slow as everything else it does: over onto its toes,
    /// a leg out behind, the arms going round and round, and back.
    private func teeter(_ take: Take) -> (over: Float, angle: Float) {
        let t = take.t, length = take.length
        let over = ease(t / 0.85) * (1 - ease((t - (length - 1.4)) / 0.7))
        let back = (t - (length - 0.8)) / 0.55
        let angle = -0.36 * over - 0.05 * sin(5.5 * t) * over + (back > 0 && back < 1 ? 0.08 * sin(.pi * back) : 0)
        return (over, angle)
    }

    private func stumbleDirect(_ m: inout LiveMotion, _ take: Take) {
        m.gaze -= CGFloat(take.w * 0.5 * teeter(take).over)
    }

    private func stumble(_ sk: inout Skeleton, _ m: LiveMotion, _ take: Take, _ fit: inout Fittings) {
        let t = take.t, w = take.w, s = shown(m)
        let now = teeter(take)
        let spin = take.rise(0.05, 0.4) * (1 - take.rise(take.length - 0.8, take.length - 0.3))
        for side: Float in [1, -1] {
            let phase = -2 * Float.pi * 1.1 * t + (side > 0 ? 0.4 : 0.4 + .pi)
            // Reach forward of the shoulder on the first and last circles.
            // A straight transition to the upper arc folds the arm back on itself.
            let reach = spin * w
            let circle = V(0.285 * cos(phase), 0.285 * sin(phase), side * 0.07)
            let hand = sk.origin(limbs(side).arm) + circle + V(0.45, 0, side * 0.25) * (1 - reach)
            carry(&sk, side, to: hand, elbow: V(-0.3, -0.3, side), reach)
        }
        // The leg the viewer sees goes out behind; the other holds.
        let hip = sk.origin(limbs(s).thigh)
        plant(&sk, s, to: hip + V(-0.25, -0.26 + 0.03 * sin(5.5 * t), 0), now.over * w, pitch: -0.55, knee: V(0.4, -1, 0))
        // On the rebound the weight transfers from the toe of the front
        // boot to the rearmost tread. Pivoting back around the toe would
        // take both heels below the desk, especially when facing left.
        let planted = sk.origin(limbs(-s).foot).x
        let heel = min(planted, sk.origin(limbs(s).foot).x) - 0.064
        let pivot = now.angle > 0 ? heel : planted + 0.138
        sk.moveAll(turn: rz(now.angle * w), about: V(pivot, 0, 0))
        fit.lamps = V(repeating: 0.5 + 0.5 * sin(22 * t))
        fit.lampWeight = now.over * w
        fit.whip.x = -1.2 * now.angle * w
    }

    // MARK: Letting go of a spanner, and catching it

    /// Where the spanner is from the shoulder of the hand that has it,
    /// how big, how far turned over, and whether it is loose.
    private enum Loose {
        static let from: Float = 0.95, to: Float = 3.3
        static let start = V(0.26, -0.06, 0), drift = V(0.034, 0.112, 0)
        static let behind = V(-0.06, -0.2, 0)
        /// From the wrist to what the fingers hold.
        static let fingers = V(0.07, 0.045, 0)
    }
    private func spanner(_ t: Float) -> (at: V, size: Float, turned: Float, loose: Bool) {
        if t < Loose.from {
            return (mix3(Loose.behind, Loose.start, ease((t - 0.3) / 0.5)), ease((t - 0.25) / 0.3), 0, false)
        }
        let aloft = min(t, Loose.to) - Loose.from
        let at = Loose.start + Loose.drift * aloft
        if t < Loose.to { return (at, 1, aloft, true) }
        let away = ease((t - Loose.to - 0.25) / 0.7)
        return (mix3(at, Loose.behind, away), 1 - ease((t - Loose.to - 0.6) / 0.35), aloft, false)
    }

    private func floatDirect(_ m: inout LiveMotion, _ take: Take) {
        let now = spanner(take.t)
        let watching = take.rise(Loose.from - 0.2, Loose.from + 0.4) * (1 - take.rise(Loose.to + 0.2, Loose.to + 0.7))
        m.gaze += CGFloat(take.w * watching * (0.2 + 2.2 * (now.at.y - Loose.start.y)))
    }

    private func float(_ sk: inout Skeleton, _ m: LiveMotion, _ take: Take, _ fit: inout Fittings) {
        let t = take.t, w = take.w, s = shown(m)
        let now = spanner(t)
        let shoulder = sk.origin(limbs(s).arm)
        let side = V(0, 0, s * 0.02)
        // The hand has it, lets it go and waits open under it, then
        // goes up after it.
        var hand = now.at - Loose.fingers
        if now.loose {
            let waiting = Loose.start - Loose.fingers + V(-0.03, -0.075, 0) * take.rise(Loose.from, Loose.from + 0.5)
            hand = mix3(waiting, hand, take.rise(Loose.to - 0.32, Loose.to))
        }
        let busy = take.rise(0, 0.35) * (1 - take.rise(take.length - 0.55, take.length - 0.2))
        carry(&sk, s, to: shoulder + hand + side, elbow: V(-0.4, -1, s * 0.4), busy * w)
        let watching = take.rise(Loose.from - 0.2, Loose.from + 0.4) * (1 - take.rise(Loose.to + 0.2, Loose.to + 0.7))
        sk.swivel(.head, rz((0.08 + 0.9 * (now.at.y - Loose.start.y)) * watching * w))
        if now.size * w > 0.002 {
            sk.put(
                Part.wrench, at: shoulder + now.at + side, rot: rz(0.5 + 1.7 * now.turned) * rx(0.75 * now.turned),
                scale: now.size * w)
        }
        // A glint as it turns flat to the light.
        if now.loose {
            let flash = pow(max(0, sin(0.75 * now.turned * 2 + 0.4)), 12)
            if flash > 0.02 {
                sk.put(Part.spark, at: shoulder + now.at + side + sk.toViewer * 0.02, rot: sk.facingViewer, scale: 0.8 * flash * w)
            }
        }
    }

    // MARK: The moonwalk, on the spot

    private func moonwalk(_ sk: inout Skeleton, _ take: Take, _ fit: inout Fittings) {
        let t = take.t, w = take.w
        let on = take.rise(0.15, 0.6) * (1 - take.rise(take.length - 0.65, take.length - 0.2)) * w
        let beat: Float = 1.05, reach: Float = 0.115
        let middle = 0.5 * (sk.origin(.thighL).x + sk.origin(.thighR).x)
        for side: Float in [1, -1] {
            let b = limbs(side)
            let turn = t / beat + (side > 0 ? 0 : 0.5)
            let part = turn - floor(turn)
            let now = sk.origin(b.foot)
            if part < 0.5 {
                // Flat on the ground and sliding back under the body.
                plant(&sk, side, to: V(middle + reach * cos(2 * .pi * part), now.y, now.z), on)
            } else {
                // Up on its toes and drawn forward, the knee leading.
                let u = (part - 0.5) * 2
                let lifted = sin(.pi * u)
                plant(
                    &sk, side, to: V(middle - reach * cos(.pi * u), now.y + 0.05 * lifted, now.z), on,
                    pitch: -0.62 * lifted)
            }
            // The arms go the other way to the knees, slowly.
            let swing = cos(2 * .pi * turn)
            let hand = sk.origin(b.hand) + V(-0.1 * swing, 0.03 * abs(swing), 0)
            carry(&sk, side, to: hand, elbow: V(-1, -0.4, side * 0.2), on)
        }
        sk.swivel(.head, rz(0.07 * sin(4 * .pi * t / beat) * on))
        fit.whip.x = 0.12 * sin(4 * .pi * t / beat + 1) * on
    }
}

// MARK: Shapes this figure is made of

/// One cross-section of a hull: its middle, its half sizes along the
/// hull's own x and z, and how far down the picture it is.
private struct Rib {
    var at: V
    var a: Float, b: Float, v: Float
    init(at: V, a: Float, b: Float, v: Float) { self.at = at; self.a = a; self.b = b; self.v = v }
    init(_ x: Float, _ y: Float, _ a: Float, _ b: Float, v: Float) { self.init(at: V(x, y, 0), a: a, b: b, v: v) }
}

extension Skin {
    /// A skin over a row of cross-sections, with a picture wrapped once
    /// round it: the middle of the picture on the side of `rot`'s x, its
    /// two edges meeting opposite. `corner` above 2 squares the sections.
    fileprivate mutating func hull(
        _ bone: Bone, _ paint: Paint, area: (min: UV, max: UV)? = nil, _ ribs: [Rib], sides: Int = 14,
        corner: Float = 2, rot: Rotation = eye3
    ) {
        guard ribs.count >= 2 else { return }
        let power = 2 / corner
        func place(_ j: Int, _ theta: Float) -> V {
            let rib = ribs[j]
            let c = cos(theta), s = sin(theta)
            let x = (c < 0 ? -1 : 1) * pow(abs(c), power), z = (s < 0 ? -1 : 1) * pow(abs(s), power)
            return rib.at + rot * V(rib.a * x, 0, rib.b * z)
        }
        let last = ribs.count - 1
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        for j in 0...last {
            let closing = max(ribs[j].a, ribs[j].b) < 0.002
            for i in 0...sides {
                let u = Float(i) / Float(sides)
                let theta = Float.pi - 2 * Float.pi * u
                let p = place(j, theta)
                var n: V
                if closing {
                    n = j == 0 ? ribs[0].at - ribs[1].at : ribs[j].at - ribs[j - 1].at
                } else {
                    let around = place(j, theta + 0.05) - place(j, theta - 0.05)
                    let along = place(min(last, j + 1), theta) - place(max(0, j - 1), theta)
                    n = simd_cross(around, along)
                    let out = p - ribs[j].at
                    if simd_length_squared(n) < 1e-16 { n = out } else if simd_dot(n, out) < 0 { n = -n }
                }
                let uv = area.map { UV(mixf($0.min.x, $0.max.x, u), mixf($0.min.y, $0.max.y, ribs[j].v)) }
                points.append((p, n, uv))
                if j < last, i < sides {
                    let a = UInt32(j * (sides + 1) + i), b = a + 1, row = UInt32(sides + 1)
                    triangles += [a, b, a + row, b, b + row, a + row]
                }
            }
        }
        add(bone, paint, points: points, triangles: triangles)
    }

    fileprivate static func domeNormal(_ psi: Float, reach: Float, wide: Float, tall: Float) -> V {
        let c = cos(psi), s = sin(psi)
        let squared = pow(pow(abs(c), 2.7) + pow(abs(s), 2.7), -1 / 2.7) * reach
        let across = wide * squared * c, up = tall * squared * s
        return V(cos(up) * cos(across), sin(up), cos(up) * sin(across))
    }

    /// A piece of a sphere with rounded corners: so wide and so tall, in
    /// radians either way from its middle, which looks along x and is
    /// tipped by `tilt`. The reflected room follows the normal.
    fileprivate mutating func visor(
        _ bone: Bone, _ paint: Paint, centre: V, radius: Float, wide: Float, tall: Float,
        tilt: Float, bulge: Float = 0, rings: Int = 22, sides: Int = 72
    ) {
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        let tip = rz(tilt)
        for k in 0...rings {
            let reach = Float(k) / Float(rings)
            for i in 0..<sides {
                let psi = Float(i) / Float(sides) * 2 * Float.pi
                let d = tip * Self.domeNormal(psi, reach: reach, wide: wide, tall: tall)
                points.append((centre + d * (radius + bulge * (1 - reach * reach)), d, nil))
                if k < rings {
                    let a = UInt32(k * sides + i), b = UInt32(k * sides + (i + 1) % sides), n = UInt32(sides)
                    triangles += [a, b, a + n, b, b + n, a + n]
                }
            }
        }
        add(bone, paint, points: points, triangles: triangles)
    }

    /// A picture laid round a limb: on the side `toward` (an angle about
    /// the bone, 0 ahead of it), so far either way and between two
    /// heights. Where the picture is not painted, nothing is drawn.
    fileprivate mutating func decal(
        _ bone: Bone, page: Int, area: (min: UV, max: UV), toward: Float, half: Float, from: Float, to: Float,
        radius: Float, gloss: Float = 0.1, at centre: V = .zero, rot: Rotation = eye3, columns: Int = 6
    ) {
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        let rows = 2
        for j in 0...rows {
            let t = Float(j) / Float(rows)
            for i in 0...columns {
                let s = Float(i) / Float(columns)
                let theta = toward - half + 2 * half * s
                let n = V(cos(theta), 0, sin(theta))
                points.append((
                    centre + rot * (V(0, mixf(to, from, t), 0) + n * radius), rot * n,
                    UV(mixf(area.max.x, area.min.x, s), mixf(area.min.y, area.max.y, t))
                ))
                if j < rows, i < columns {
                    let a = UInt32(j * (columns + 1) + i), b = a + 1, row = UInt32(columns + 1)
                    triangles += [a, b, a + row, b, b + row, a + row]
                }
            }
        }
        add(bone, Paint(page, 0, 0, gloss: gloss), points: points, triangles: triangles)
    }

    /// A finger joint: a short rod with few sides.
    fileprivate mutating func digit(_ bone: Bone, _ paint: Paint, from a: V, to b: V, radius: Float, end: Float) {
        let d = b - a
        let length = simd_length(d)
        guard length > 0.0001 else { return }
        lathe(
            bone, paint, at: a, rot: Skeleton.swing(from: up3, to: d),
            profile: [
                (-radius * 0.8, 0.0004), (-radius * 0.35, radius * 0.82), (0, radius), (length, end),
                (length + end * 0.45, end * 0.82), (length + end, 0.0004),
            ], sides: 6)
    }
}

// MARK: - Personal prop work
extension AstronautCast {
    private static let individualityColors = Swatches([
        0x9B9186, 0x263441, 0x277483, 0xD7DDE0, 0x81786D, 0xF3EFE0, 0x585251, 0xF0983C,
    ])
    func pages() -> [CGImage] {
        let cloth = FieldCloth.thermal.page ?? Self.inks.page()
        // Tripo's astronaut's texture comes last (CastFigure.dress).
        return individualityBasePages() + [Self.individualityColors.page(), cloth, CastFigure.whole(.astronaut)?.page]
            .compactMap { $0 }
    }

    /// The same mineral appears on the exposed face of the rock and the small
    /// fragment that rides in the scoop. Edges are rough but the base is flat.
    private func sampleRock(_ mesh: inout Skin, _ bone: Bone, _ paint: Paint, size: V) {
        let first = mesh.vertices.count
        let rows = bone == .prop14 ? 18 : 9
        AerialRig.surface(&mesh, bone, paint.finished(.mineral), rows: rows, sides: rows * 2, textured: false) { t, u in
            let angle = u * 2 * .pi
            let lat = (t - 0.5) * Float.pi
            let d = V(cos(lat) * cos(angle), sin(lat), cos(lat) * sin(angle))
            let ridge = 0.085 * sin(d.x * 5.1 + d.y * 4.4) + 0.07 * cos(d.y * 7.2 - d.z * 6.3)
            let rough = 0.036 * sin(simd_dot(d, V(17, 23, 14))) * cos(d.z * 23)
            var p = d * (1 + ridge + rough)
            p.x += 0.17 * p.y
            p.y = max(-1, p.y * 1.16 - 0.23 + 0.08 * p.z)
            return p * size
        }
        for i in first..<mesh.vertices.count {
            let p = mesh.vertices[i].point
            let grain = sin(p.x * 574 + p.z * 639) * cos(p.y * 451)
            mesh.vertices[i].normal.w = 0.96 + 0.20 * grain
        }
    }

    private func buildIndividuality(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(n, on: page, gloss: gloss) }
        let steel = ink(3, gloss: 0.65).finished(.metal)
        let black = ink(1).finished(.rubber)
        let enamel = ink(2, gloss: 0.48).finished(.enamel)
        let stripe = ink(7, gloss: 0.3).finished(.enamel)
        sampleRock(&mesh, .prop14, ink(4), size: V(0.077, 0.045, 0.061))
        sampleRock(&mesh, .prop18, ink(0), size: V(0.017, 0.014, 0.014))

        // A telescoping geological scoop. Only the slender centre shaft
        // changes length. Grip, collar, bowl and sample keep their shape.
        mesh.lathe(.prop15, steel, profile: [(-1, 0.004), (-0.72, 0.004), (-0.72, 0.006), (0, 0.006)])
        mesh.lathe(.prop20, black, profile: [(-0.055, 0), (-0.055, 0.012), (-0.048, 0.013),
            (0.045, 0.013), (0.055, 0.015), (0.058, 0)])
        for j in -2...2 {
            let y = Float(j) * 0.021
            mesh.lathe(.prop20, j == -2 ? stripe : enamel, at: V(0, y, 0),
                profile: [(-0.003, 0.013), (0, 0.014), (0.003, 0.013)])
        }
        mesh.lathe(.prop19, steel, profile: [(-0.011, 0), (-0.010, 0.012), (-0.006, 0.025), (0.004, 0.034),
            (0.010, 0.036), (0.011, 0.033), (0.002, 0.029), (-0.005, 0.016), (-0.007, 0)], squash: 0.74, sides: 24)
        mesh.rod(.prop19, steel, from: V(-0.025, 0, 0), to: V(-0.033, 0.012, 0), radius: 0.007)
        mesh.ball(.prop19, stripe, at: V(-0.033, 0.012, 0), radii: V(repeating: 0.0065), rings: 6, sides: 10)

        // A rolled rim, elastomer seal, recessed floor and a captive cap.
        mesh.lathe(.prop16, enamel, profile: [(-0.054, 0), (-0.054, 0.033), (-0.049, 0.041), (0.038, 0.041),
            (0.041, 0.039), (0.042, 0.035), (-0.042, 0.035), (-0.043, 0)], sides: 28)
        for y: Float in [-0.049, 0.038] {
            mesh.lathe(.prop16, steel, at: V(0, y, 0), profile: [(-0.005, 0.04), (-0.004, 0.043),
                (0.003, 0.043), (0.006, 0.037), (0.006, 0.035)], sides: 28)
        }
        mesh.lathe(.prop16, black, profile: [(0.043, 0.041), (0.046, 0.041), (0.046, 0.035), (0.043, 0.035)], sides: 28)
        for side: Float in [-1, 1] {
            mesh.box(.prop16, ink(5), at: V(0, 0, 0.041 * side), size: V(0.034, 0.035, 0.003))
            mesh.box(.prop16, stripe, at: V(0, 0.012, 0.043 * side), size: V(0.034, 0.009, 0.001))
            for j in 0..<5 {
                let x = Float(j - 2) * 0.005
                mesh.box(.prop16, black, at: V(x, -0.005, 0.043 * side),
                    size: V(j % 3 == 0 ? 0.003 : 0.0016, 0.016, 0.001))
            }
        }
        mesh.rod(.prop16, steel, from: V(0.042, 0.048, -0.021), to: V(0.042, 0.048, 0.021), radius: 0.008)
        mesh.lathe(.prop17, steel, profile: [(-0.006, 0), (-0.006, 0.042), (0, 0.044), (0.007, 0.042),
            (0.011, 0.036), (0.011, 0)], sides: 28)
        mesh.lathe(.prop17, enamel, profile: [(0.010, 0.032), (0.013, 0.03), (0.013, 0)], sides: 28)
        mesh.box(.prop17, stripe, at: V(-0.041, 0, 0), size: V(0.015, 0.017, 0.02))
    }
    private func finishIndividuality(_ sk: inout Skeleton, _ m: LiveMotion) {
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        guard a.name == "sample" else { return }
        let work = a.during(0.04, 0.95, soft: 0.10)
        let visibility = work * w
        let gather = a.during(0.18, 0.46), lift = a.ramp(0.41, 0.63)
        let tip = a.ramp(0.62, 0.692), close = a.ramp(0.75, 0.85)
        let rock = V(0.365, 0.045, side * 0.082)
        sk.put(.prop14, at: rock, scale: visibility)
        let jarTarget = sk.origin(.trunk) + V(0.24, 0.09, -side * 0.090)
        let jarHand = carry(&sk, -side, to: jarTarget, elbow: V(-0.5, -1, -side * 0.4), visibility)
        let holding = limbs(-side).hand
        let jarTurn = simd_slerp(simd_quatf(sk.turn(holding)), simd_quatf(rz(1.48)), visibility)
        sk.put(holding, at: jarHand, rot: Rotation(jarTurn))
        let jar = sk.point(holding, V(0.003, -0.055, side * 0.047))
        sk.put(.prop16, at: jar, scale: visibility)
        let hinge = V(0.042, 0, 0), cover = rz(-2.0 * (1 - close))
        let cap = jar + (V(0.042, 0.052, 0) - cover * hinge) * visibility
        sk.put(.prop17, at: cap, rot: cover, scale: visibility)

        let search = sin(a.t * 7) * gather
        let dig = V(0.345 + 0.021 * search, 0.17, side * 0.125)
        let pourAt = jar + V(-0.038, 0.207, side * 0.17)
        carry(&sk, side, to: mix3(dig, pourAt, a.ramp(0.39, 0.579)), elbow: V(-1, -0.4, side * 0.3),
                         visibility, wrist: rz((0.25 - 0.74 * lift) * visibility))
        let grip = sk.point(limbs(side).hand, V(0.010, -0.051, -side * 0.018))
        let toolScale = visibility * (1 - close)
        let pick = rock + V(-0.043 + 0.009 * search, 0.041 + 0.062 * (1 - gather), side * 0.017)
        let tilt = rz(-0.22 * gather - 1.72 * tip)
        let above = jar + V(-0.034 * tip, 0.115, 0)
        let bowl = mix3(pick, above, lift) + V(0.075, 0.041, 0.031 * side) * sin(.pi * lift)
        let scoop = mix3(grip, bowl, toolScale)
        let joint = scoop + tilt * V(-0.033, 0.012, 0) * toolScale
        let delta = joint - grip
        let shaft = simd_length_squared(delta) > 1e-12 ? Skeleton.swing(from: -up3, to: delta) : eye3
        sk.put(.prop15, at: grip, rot: shaft, scale: V(toolScale, simd_length(delta), toolScale))
        sk.put(.prop19, at: scoop, rot: tilt, scale: toolScale)
        sk.put(.prop20, at: grip, rot: shaft, scale: toolScale)

        // The chip stays in the dish until its lip passes over the open jar.
        // Horizontal movement finishes first, then gravity pulls it through the rim.
        let drop = sat((a.u - 0.653) / 0.075)
        let from = scoop + tilt * V(0.008, 0.008, 0) * toolScale
        let target = jar - V(0, 0.027, 0)
        var chip = mix3(from, target, ease(min(1, drop * 1.85)))
        chip.y = from.y + (target.y - from.y) * drop * drop
        sk.put(.prop18, at: chip, rot: rz(-1.1 * tip - drop * 3),
               scale: visibility * a.ramp(0.31, 0.38) * (1 - a.ramp(0.736, 0.78)))
        let watch = (0.27 - 0.18 * lift) * visibility
        sk.move([.head], turn: rz(-watch), about: sk.origin(.head))
        // The arm panels stay attached after the sample reaches change the elbows.
        for (screen, parent, z) in [(Part.screenL, Bone.elbowL, Float(1)), (Part.screenR, Bone.elbowR, Float(-1))] {
            sk.attach(screen, to: parent, at: V(Fit.screen.x, Fit.screen.y, z * Fit.screen.z), scale: V(0, 0, 1))
        }

    }
    private func directIndividuality(_ m: inout LiveMotion) {
        guard let a = Take(m) else { return }

        guard a.name == "sample" else { return }
        let crouch = a.during(0.09, 0.80, soft: 0.10) * a.w
        m.load += CGFloat(0.95 * crouch)
        m.lean += CGFloat(0.25 * crouch)
        m.gaze -= CGFloat(0.40 * crouch)

    }
}
