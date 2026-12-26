import CoreGraphics
import Foundation
import LoopCore
import simd

/// An original adult rope artist: a fitted teal costume, swept gold hair
/// ribbon, split silk streamers and soft slippers. Every surface is made here.
struct SilkCast: CastMember {
    private enum Ink: Int {
        case teal, deep, saffron, gold, skin, skinShade, hair, cream
        case rope, ropeShade, pupil, white, coral, steel, chalk, seam
        // Violet and black streamers for Tripo's climbing suit, and a
        // charcoal-violet rope with gunmetal fittings to go with it.
        case violet, violetDeep, black
        case cord, cordLight, cordShade, gunmetal
    }
    private static let colors = Swatches([
        0x247C79, 0x204D50, 0xC99D44, 0xD5B879, 0xAF7959, 0x80543E, 0x241E1A, 0xD9D1B7,
        0xD8B875, 0x78522B, 0x18353D, 0xFFFAE8, 0xD26547, 0xC8D5CE, 0xEBF5E9, 0x54B5A9,
        0x5E2D8C, 0x3A1C58, 0x1C1B21, 0x3A3142, 0x544A61, 0x221C29, 0x6B6875,
    ])
    private enum Part {
        static let upper = Array(Bone.prop.prefix(12))
        static let lower = Array(Bone.prop[12..<18])
        static let chalk = Bone.prop18
        static let dust: [Bone] = [.prop19, .prop20, .prop21, .prop22]
        static let clasp = Bone.prop23
        static let shackle = Bone.tail4
        static let ribbons: [Bone] = [.tail0, .tail1, .tail2, .tail3]
        static let lids: [Bone] = [.earL, .earR]
        static let knuckles: [Bone] = [.wristL, .wristR]
        static let fingers: [Bone] = [.wingL, .wingR]
        static let thumbs: [Bone] = [.tipL, .tipR]
    }
    /// Centre of the channel enclosed by the fingers, in hand axes.
    private static let gripPoint = V(0, -0.044, 0.016)
    private static func ink(_ color: Ink, _ page: Int, gloss: Float = 0) -> Paint {
        let paint = colors.paint(color.rawValue, on: page, gloss: gloss)
        switch color {
        case .gold, .steel, .gunmetal: return paint.finished(.metal)
        case .teal, .deep, .saffron, .rope, .ropeShade, .cream, .seam, .violet, .violetDeep, .black,
             .cord, .cordLight, .cordShade:
            return paint.finished(.woven)
        default: return paint
        }
    }

    func tune(_ s: inout Biped.Study) {
        s.head = xy(0.52, 0.198); s.hat = 0.16
        s.shoulder = xy(0.50, 0.242); s.elbow = xy(0.50, 0.405)
        s.wrist = xy(0.51, 0.565); s.palm = xy(0.52, 0.592)
        s.hip = xy(0.50, 0.50); s.knee = xy(0.50, 0.71); s.heel = xy(0.48, 0.928)
        s.floor = 0.985; s.foot = (0.35, 0.99, 0.58)
        s.large = 0.86; s.shoulderSpan = 0.076; s.thigh = 0.043; s.ankle = 0.023
        s.pace = 2.55; s.span = 1.06
        // With Tripo's climbing suit the rig takes the model's shoulders and head.
        CastFigure.tune(&s, .silk)
    }

    var grade: Grade {
        var g = Grade()
        g.rim = V4(0.035, 0.11, 0.105, 1)
        g.light = V4(1.08, 0.94, 0.84, 0.93); g.tone = V4(1.025, 1.07, 0.035, 1.04)
        return g
    }

    func pages() -> [CGImage] {
        [Self.colors.page(), paintPage { c in
            for panel in 0..<2 {
                let base = panel == 0 ? 0x158C89 : 0xF5B637
                let r = CGRect(x: panel * 128, y: 0, width: 128, height: 256)
                c.setFillColor(Self.color(base)); c.fill(r)
                c.saveGState(); c.clip(to: r)
                for i in 0..<64 {
                    let x = CGFloat(panel * 128 + i * 2)
                    c.setStrokeColor(Self.color(panel == 0 ? 0xA7DDD0 : 0xFFF1B2, 0.11))
                    c.setLineWidth(0.65); c.move(to: CGPoint(x: x, y: 0)); c.addLine(to: CGPoint(x: x + 8, y: 256))
                    c.strokePath()
                }
                for i in 0..<85 {
                    c.setStrokeColor(Self.color(0x143B3D, 0.065)); c.setLineWidth(0.6)
                    c.move(to: CGPoint(x: r.minX, y: CGFloat(i * 3)))
                    c.addLine(to: CGPoint(x: r.maxX, y: CGFloat(i * 3 + 2))); c.strokePath()
                }
                for i in 0..<5 {
                    let y = CGFloat(22 + i * 48)
                    c.setStrokeColor(Self.color(panel == 0 ? 0x0C666C : 0xD79027, 0.18)); c.setLineWidth(3)
                    c.move(to: CGPoint(x: r.minX, y: y))
                    c.addCurve(to: CGPoint(x: r.maxX, y: y + 12),
                               control1: CGPoint(x: r.minX + 40, y: y - 10), control2: CGPoint(x: r.maxX - 24, y: y + 21))
                    c.strokePath()
                }
                c.restoreGState()
            }
        }].compactMap { $0 } + AerialMaterials.pages(.silk)
            // Tripo's climbing suit's texture comes last (CastFigure.dress).
            + [AerialEquipment.bootPage(jet: false), CastFigure.whole(.silk)?.page].compactMap { $0 }
    }

    private static func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }

    func build(_ mesh: inout Skin, paint: Int) {
        mesh.remove(Set(Bone.allCases))
        if let whole = CastFigure.whole(.silk) {
            // The whole model wears the masked suit; the rope, its clasp
            // and the chalk stay ours, and so do the sash streamers the
            // ribbon tricks swing, in the suit's violet and black.
            let edge = Self.ink(.black, paint, gloss: 0.05)
            for (i, bone) in Part.ribbons.enumerated() {
                mesh.aerialRibbon(bone, Self.ink(i < 2 ? .violet : .violetDeep, paint, gloss: 0.12), edge: edge,
                                  length: i < 2 ? 0.17 : 0.145, width: i < 2 ? 0.035 : 0.027)
            }
            buildRope(&mesh, paint, suit: true)
            buildKit(&mesh, paint, suit: true)
            CastFigure.dress(&mesh, whole, rest: Biped(.silk).pose(LiveMotion(), view: .wall), removing: [])
            return
        }
        let teal = Self.ink(.teal, paint), deep = Self.ink(.deep, paint), gold = Self.ink(.gold, paint, gloss: 0.3)
        let saffron = Self.ink(.saffron, paint), skin = AerialMaterials.paint(.skin, paint + 2, gloss: 0.05)
        let cloth = AerialMaterials.paint(.cloth, paint + 2, gloss: 0.025)
        let leather = Paint(paint + 12, 0.5, 0.5, gloss: 0.11).finished(.rubber)
        let area = (min: UV(0.005, 0.005), max: UV(0.995, 0.995))

        let fit = AerialGarment.Torso(cut: .silk)
        let satin = AerialMaterials.paint(.accent, paint + 2, gloss: 0.045)
        let webbing = AerialMaterials.paint(.webbing, paint + 2, gloss: 0.04)
        let thread = Self.ink(.seam, paint)
        AerialGarment.body(&mesh, fit, cloth: cloth, seam: deep, thread: thread)
        AerialGarment.pelvis(&mesh, cut: .silk, cloth: cloth)
        AerialGarment.collar(&mesh, cut: .silk, cloth: cloth, facing: gold, thread: thread)
        AerialGarment.sash(&mesh, fit: fit, satin: satin, edge: gold, thread: Self.ink(.cream, paint))
        AerialGarment.belt(&mesh, cut: .silk, band: webbing, seam: deep, thread: satin)
        for z: Float in [-0.046, 0.046] {
            mesh.rod(.pelvis, deep, from: V(0.055, 0.018, z), to: V(0.038, -0.058, z), radius: 0.007, sides: 7)
        }
        mesh.aerialRing(.pelvis, Self.ink(.steel, paint, gloss: 0.55), at: V(0.060, 0.020, 0.043),
                        radius: 0.0095, tube: 0.0018, rot: rz(.pi / 2))
        // A folded chalk pouch and a real coil of spare rope behind the hip.
        mesh.aerialHull(.trunk, deep, [.init(-0.02, 0.001, 0.001, x: -0.073),
                                      .init(0.005, 0.023, 0.031, x: -0.073),
                                      .init(0.05, 0.026, 0.032, x: -0.073),
                                      .init(0.056, 0.001, 0.001, x: -0.073)], square: 2.8, sides: 12)
        mesh.aerialRing(.trunk, gold, at: V(-0.073, 0.049, 0), radius: 0.023, tube: 0.003, squash: 1.3)
        let coil = (0...140).map { i -> V in
            let u = Float(i) / 140, a = u * 8 * .pi
            return V(-0.058 + 0.026 * cos(a), -0.008 + 0.043 * sin(a), -0.086 - 0.018 * u)
        }
        mesh.aerialTube(.pelvis, Self.ink(.rope, paint), coil, radius: 0.0037, sides: 6)

        buildHead(&mesh, paint)
        for side: Float in [-1, 1] {
            let b = AerialRig.limbs(side)
            // One full sleeve, one bare shoulder: a deliberately asymmetric costume.
            AerialGarment.shoulder(&mesh, cut: .silk, side: side, cloth: side > 0 ? skin : cloth)
            if side > 0 {
                mesh.aerialHull(b.arm, skin, AerialGarment.sleeve(0.166, upper: 0.030, lower: 0.0225),
                                sides: 48, area: area)
            } else {
                let sleeve = SuitLimb(b.arm, 0.166, 0.030, 0.023, side: side,
                         fullness: 0.001, squash: 0.95, pleat: 0.00045, offset: 0.001)
                mesh.aerialHull(b.arm, cloth, AerialGarment.sleeve(0.166, upper: sleeve.shoulder, lower: sleeve.cuff),
                                sides: 48, area: area, folds: 0.0006)
            }
            let fore = SuitLimb(b.fore, 0.161, 0.025, 0.018, side: side,
                                fullness: 0.0012, squash: 0.94, pleat: 0.00065, offset: 0.001)
            fore.build(&mesh, fabric: cloth, thread: deep)
            for t: Float in [0.78, 0.88, 0.97] {
                fore.band(&mesh, from: t - 0.012, to: t + 0.012, fabric: saffron, roll: 0.0005)
            }
            buildHand(&mesh, paint, side)
            let thigh = SuitLimb(b.thigh, 0.216, 0.041, 0.031, side: side,
                                 fullness: 0.0010, squash: 0.96, pleat: 0.00045, offset: 0.002)
            let calf = SuitLimb(b.calf, 0.225, 0.0315, 0.0205, side: side,
                                fullness: 0.0020, squash: 0.95, pleat: 0.00055, offset: -0.001)
            thigh.build(&mesh, fabric: cloth, thread: deep)
            calf.build(&mesh, fabric: cloth, thread: deep)
            for limb in [thigh, calf] {
                let seam = (0...40).map { limb.point(Float($0) / 40, side * .pi / 2, raise: 0.00035) }
                mesh.aerialTube(limb.bone, saffron, seam, radius: 0.00065, sides: 6)
            }
            mesh.rod(b.foot, leather, from: V(0, 0.016, 0), to: V(0.005, -0.029, 0), radius: 0.022, end: 0.023, sides: 20)
            mesh.aerialRing(b.foot, gold, at: V(0, 0.003, 0), radius: 0.022, tube: 0.003, squash: 0.94)
            Footwear(.slipper).build(&mesh, b.foot, upper: leather, sole: deep, thread: gold, trim: saffron)
        }
        AerialGarment.joints(&mesh, cut: .silk, cloth: cloth, skin: skin)
        for (i, bone) in Part.ribbons.enumerated() {
            mesh.aerialRibbon(bone, i < 2 ? saffron : teal, edge: gold, length: i < 2 ? 0.17 : 0.145, width: i < 2 ? 0.035 : 0.027)
        }
        buildRope(&mesh, paint)
        buildKit(&mesh, paint)
    }

    /// The rope's clasp, a lump of chalk and its dust.
    private func buildKit(_ mesh: inout Skin, _ paint: Int, suit: Bool = false) {
        let gold = Self.ink(suit ? .gunmetal : .gold, paint, gloss: 0.3)
        mesh.aerialRing(Part.clasp, Self.ink(.steel, paint, gloss: 0.8), radius: 0.021, tube: 0.0035,
                        rot: rz(.pi / 2), squash: 0.67)
        mesh.rod(Part.clasp, gold, from: V(0, 0.013, -0.014), to: V(0, -0.012, -0.014), radius: 0.004, sides: 7)
        mesh.ball(Part.chalk, Self.ink(.chalk, paint), radii: V(0.016, 0.022, 0.014), rings: 6, sides: 10)
        for bone in Part.dust {
            for i in 0..<5 {
                let a = Float(i) * 2.4
                mesh.ball(bone, Self.ink(.chalk, paint), at: V(0.015 * cos(a), Float(i) * 0.006, 0.011 * sin(a)),
                          radii: V(repeating: 0.006 + Float(i % 2) * 0.003), rings: 4, sides: 7)
            }
        }
    }

    private func buildHead(_ mesh: inout Skin, _ page: Int) {
        AerialPortrait.build(&mesh, person: .silk, material: page + 2, lids: Part.lids)
        let gold = Self.ink(.gold, page, gloss: 0.25), saffron = Self.ink(.saffron, page)
        // A small gold ribbon over the swept bun keeps the original crest
        // silhouette, with the scale and thickness of a real hair ornament.
        mesh.aerialRing(.head, saffron, at: V(-0.053, 0.079, -0.004), radius: 0.026,
                        tube: 0.0025, rot: rz(.pi / 2), squash: 0.9, sides: 32)
        let ribbon = [V(-0.018, 0.091, 0.006), V(-0.027, 0.100, 0.006),
                      V(-0.040, 0.107, 0.006), V(-0.053, 0.108, 0.007), V(-0.068, 0.098, 0.007)]
        mesh.aerialStrap(.head, saffron, ribbon, width: 0.009, normal: front3, edge: gold)
        for side: Float in [-1, 1] {
            mesh.aerialRing(.head, gold, at: V(0.006, 0.0365, side * 0.043), radius: 0.006,
                            tube: 0.0009, rot: rx(.pi / 2), sides: 24)
        }
    }

    private func buildRope(_ mesh: inout Skin, _ page: Int, suit: Bool = false) {
        // The swivel stays at the anchor while the rope changes angle.
        // The dark seat, steel pin and returned loop read at desktop size.
        // With the whole model's suit the rope is charcoal-violet and its
        // fittings gunmetal, not gold.
        let bronze = Self.ink(suit ? .gunmetal : .gold, page, gloss: 0.63)
        let dark = Self.ink(suit ? .black : .deep, page)
        let strands: [Ink] = suit ? [.cord, .cordLight, .cordShade] : [.rope, .gold, .ropeShade]
        let steel = Self.ink(.steel, page, gloss: 0.8)
        let fixture = Part.shackle
        mesh.lathe(fixture, dark, at: V(0, 0.014, 0),
            profile: [(0, 0.006), (0.007, 0.036), (0.017, 0.053), (0.026, 0.053), (0.029, 0.0001)],
            sides: 28)
        mesh.aerialRing(fixture, bronze, at: V(0, 0.034, 0), radius: 0.050, tube: 0.0031, sides: 30)
        mesh.aerialRing(fixture, steel, at: V(0, 0.005, 0), radius: 0.022, tube: 0.005,
            rot: rx(.pi / 2), squash: 0.88, sides: 26)
        mesh.rod(fixture, dark, from: V(0, 0.009, -0.015), to: V(0, 0.009, 0.015), radius: 0.011, sides: 14)
        mesh.rod(fixture, bronze, from: V(0, 0.009, -0.018), to: V(0, 0.009, 0.018), radius: 0.0065, sides: 10)
        for j in 0...3 {
            let p = V(0, -0.016 - 0.007 * Float(j), 0)
            mesh.aerialRing(fixture, j == 3 ? dark : bronze, at: p, radius: 0.012, tube: 0.004,
                rot: rz(0.14), sides: 15)
        }
        for bone in Part.upper + Part.lower {
            mesh.rod(bone, Self.ink(strands[2], page), from: .zero, to: up3, radius: 0.0088,
                     rounded: false, sides: 8)
            for strand in 0..<3 {
                let path = (0...24).map { i -> V in
                    let u = Float(i) / 24, a = u * 4 * .pi + Float(strand) * 2 * .pi / 3
                    return V(0.0078 * cos(a), u, 0.0078 * sin(a))
                }
                let color = strands[strand]
                mesh.aerialTube(bone, Self.ink(color, page), path, radius: 0.0031, sides: 5)
            }
        }
    }

    private func buildHand(_ mesh: inout Skin, _ page: Int, _ side: Float) {
        let i = side > 0 ? 0 : 1, hand = AerialRig.limbs(side).hand
        let skin = AerialMaterials.paint(.skin, page + 2, gloss: 0.055)
        mesh.rod(hand, skin, from: V(0, 0.014, 0), to: V(0.002, -0.025, 0), radius: 0.016, end: 0.019, sides: 10)
        mesh.ball(hand, skin, at: V(0.002, -0.026, 0), radii: V(0.022, 0.029, 0.013), rings: 7, sides: 12)
        for digit in 0..<4 {
            let x = -0.014 + Float(digit) * 0.01
            mesh.rod(Part.knuckles[i], skin, from: V(x, 0, 0), to: V(x, -0.018, 0),
                     radius: 0.0055, end: 0.0048, sides: 7)
            mesh.rod(Part.fingers[i], skin, from: V(x, 0, 0),
                     to: V(x, digit == 0 || digit == 3 ? -0.014 : -0.019, 0.003), radius: 0.0048, end: 0.0039, sides: 7)
        }
        mesh.rod(Part.thumbs[i], skin, from: .zero, to: V(0.013, -0.019, 0.005), radius: 0.006, end: 0.005, sides: 8)
        mesh.rod(Part.thumbs[i], skin, from: V(0.013, -0.019, 0.005), to: V(0.008, -0.028, 0.012), radius: 0.005, end: 0.0042, sides: 8)
        AerialRig.handDetail(&mesh, hand, skin, seam: Self.ink(.skinShade, page), glove: false)
    }

    func direct(_ m: inout LiveMotion) {
        if let tether = m.tether {
            let anchor = AerialRig.local(tether, m), shoulder = V(0, 0.74, 0)
            let delta = anchor - shoulder
            let direction = simd_length_squared(delta) > 1e-8 ? simd_normalize(delta) : up3
            let high = shoulder + direction * 0.285
            let world = ry(-Float(m.heading))
            let first = world * high, second = world * (high - direction * 0.115)
            m.hand = CGPoint(x: CGFloat(first.x), y: CGFloat(first.y))
            m.otherHand = CGPoint(x: CGFloat(second.x), y: CGFloat(second.y))
            m.grip = max(m.grip, CGFloat(ease(Float(m.air) * 1.5 + 0.2)))
            m.pace = 0; m.load = 0
            return
        }
        guard let t = Take(m) else { return }
        let on = CGFloat(t.w)
        switch t.name {
        case "chalk", "knot": m.lean += 0.12 * on; m.gaze -= 0.32 * on
        case "curtain": m.lean += CGFloat(0.45 * t.during(0.28, 0.73)) * on
        case "ribbon": m.stance = m.stance * (1 - on) + 0.45 * on
        case "breath": m.lean += CGFloat(0.05 + 0.025 * sin(t.t * 1.4)) * on; m.gaze -= 0.15 * on
        default: break
        }
    }

    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        let seconds = Float(m.seconds)
        var rope: Float = 0, ribbon: Float = 0, liftedRibbon: Float = 0, wink: Float = 0
        var fingers: Float = 0, anchor = V(0.07, 1.43, 0.01)
        if let t = Take(m), m.tether == nil {
            switch t.name {
            case "pendulum": pendulum(&sk, t); rope = t.w
            case "handclimb": climb(&sk, t); rope = t.w; anchor.y = 1.62
            case "flag": flag(&sk, t); rope = t.w; anchor = V(-0.22, 1.44, 0)
            case "inversion": inversion(&sk, t); rope = t.w; anchor.y = 1.58
            case "ribbon": ribbonTurn(&sk, t); ribbon = t.w * t.during(0.12, 0.9)
            case "chalk": chalk(&sk, t)
            case "knot": knot(&sk, t)
            case "curtain": curtain(&sk, t); ribbon = t.w * t.during(0.1, 0.8)
            case "ribbonwink":
                liftedRibbon = ribbonWink(&sk, t); wink = t.w * t.during(0.43, 0.57, soft: 0.04)
                fingers = 0.65 * liftedRibbon
            case "breath": breath(&sk, t)
            default: break
            }
            fingers = max(fingers, rope * 0.95)
        }
        if let tether = m.tether {
            anchor = AerialRig.local(tether, m); rope = 1
            hanging(&sk, m, anchor)
            if m.tetherReach < 1 { throwLine(&sk, m, anchor) }
            fingers = max(Float(m.grip), ease(Float(m.air) * 1.5 + 0.2))
        }
        AerialRig.brace(&sk, m)
        AerialRig.tuck(&sk, m)
        if rope > 0.001 {
            ropes(&sk, m, anchor, rope)
        } else {
            sk.hide(Part.shackle, at: sk.origin(.trunk))
        }
        dress(&sk, m, ribbon, liftedRibbon)
        hands(&sk, fingers)
        AerialRig.tumble(&sk, m)
        let blink = AerialRig.blink(seconds, salt: 0.8)
        for (i, bone) in Part.lids.enumerated() {
            let closed = max(blink, i == 0 ? wink : 0)
            sk.attach(bone, to: .head, at: AerialPortrait.lid(i == 0 ? 1 : -1, .silk), scale: V(1, closed, 1) * sat(closed * 12))
        }
        AerialPortrait.followNeck(&sk)
        AerialRig.jointCloth(&sk, jet: false)
    }

    /// When the wrist travels from the hip to above the head, a straight
    /// interpolation can pass right through the shoulder. Rotate each link
    /// of the articulated arm into the solved pose instead.
    private func reachRope(_ sk: inout Skeleton, _ side: Float, _ target: V, _ amount: Float,
                           pole: V, wrist: Rotation) {
        let w = sat(amount)
        guard w > 0.00001 else { return }
        let b = AerialRig.limbs(side)
        let a = sk.origin(b.arm)
        let upper = sk.turn(b.arm), lower = sk.turn(b.fore), hand = sk.turn(b.hand)
        let l1 = simd_distance(sk.origin(b.fore), a), l2 = simd_distance(sk.origin(b.hand), sk.origin(b.fore))
        AerialRig.hand(&sk, side, target, 1, pole: pole, wrist: wrist)
        guard w < 1 else { return }
        func blend(_ start: Rotation, _ end: Rotation) -> Rotation {
            Rotation(simd_slerp(simd_quatf(start), simd_quatf(end), w))
        }
        let shoulder = blend(upper, sk.turn(b.arm))
        let elbow = blend(upper.transpose * lower, sk.turn(b.arm).transpose * sk.turn(b.fore))
        let fingers = blend(lower.transpose * hand, sk.turn(b.fore).transpose * sk.turn(b.hand))
        let bend = a - shoulder * up3 * l1
        let forearm = shoulder * elbow
        sk.put(b.arm, at: a, rot: shoulder)
        sk.put(b.fore, at: bend, rot: forearm)
        sk.put(b.hand, at: bend - forearm * up3 * l2, rot: forearm * fingers)
    }

    private func held(_ sk: inout Skeleton, _ w: Float, high: Float = 0.99, low: Float = 0.84) {
        reachRope(&sk, 1, V(0.08, high, 0.018), w, pole: V(-0.4, 0, 0.5), wrist: rz(1.1))
        reachRope(&sk, -1, V(0.08, low, -0.018), w, pole: V(0.6, -0.3, -0.7), wrist: rz(0.9))
    }

    private func pendulum(_ sk: inout Skeleton, _ t: Take) {
        let on = t.during(0.07, 0.94, soft: 0.1), phase = t.t * 3.1
        held(&sk, t.w * t.during(0, 1, soft: 0.1))
        for side: Float in [-1, 1] {
            AerialRig.foot(&sk, side, V(0.04 + side * 0.08 + 0.07 * sin(phase - 0.5), 0.17, side * 0.045),
                           t.w * on, pitch: -0.45)
        }
        let angle = 0.34 * sin(phase) * on * t.w
        sk.moveAll(by: V(0.23 * sin(phase) * on * t.w, (0.1 + 0.055 * cos(2 * phase)) * on * t.w, 0),
                   turn: rz(-angle), about: V(0.08, 0.99, 0))
        sk.swivel(.head, rz(0.12 * sin(phase + 0.4) * t.w))
    }

    private func climb(_ sk: inout Skeleton, _ t: Take) {
        let on = t.during(0.08, 0.92, soft: 0.12), phase = t.t * 4.7
        for side: Float in [-1, 1] {
            let cycle = 0.5 + 0.5 * sin(phase + (side > 0 ? 0 : .pi))
            reachRope(&sk, side, V(0.085, 0.82 + 0.18 * cycle, side * 0.013), t.w * t.during(0, 1, soft: 0.1),
                           pole: V(-0.5, -0.1, side * 0.6), wrist: rz(1.05))
            AerialRig.foot(&sk, side, V(0.10, 0.16 + 0.13 * (1 - cycle), side * 0.025), t.w * on,
                           pitch: 0.45, pole: V(1, 0, side * 0.3))
        }
        sk.moveAll(by: V(0, (0.08 + 0.12 * t.ramp(0.12, 0.65) + 0.013 * sin(phase * 2)) * on * t.w, 0))
        sk.swivel(.head, rz(0.18 * on * t.w))
    }

    private func flag(_ sk: inout Skeleton, _ t: Take) {
        let open = t.during(0.16, 0.83, soft: 0.15) * t.w
        held(&sk, t.w * t.during(0, 1, soft: 0.1), high: 1.01, low: 0.82)
        AerialRig.foot(&sk, 1, V(0.14, 0.13, 0.10), open, pitch: -0.3)
        AerialRig.foot(&sk, -1, V(-0.02, 0.14, -0.09), open, pitch: -0.3)
        sk.moveAll(by: V(-0.2 * open, 0.02 * open, 0), turn: rz(-0.94 * open), about: V(0.08, 1.0, 0))
        sk.swivel(.head, rz(0.3 * open))
    }

    private func inversion(_ sk: inout Skeleton, _ t: Take) {
        let fold = t.during(0.1, 0.9, soft: 0.12), upside = t.during(0.20, 0.80, soft: 0.15)
        held(&sk, t.w * t.during(0, 1, soft: 0.1), high: 0.94, low: 0.87)
        for side: Float in [-1, 1] {
            AerialRig.foot(&sk, side, V(0.12, 0.49, side * 0.05), fold * t.w,
                           pitch: -0.55, pole: V(1, 0.3, side * 0.4))
        }
        sk.moveAll(by: V(0, 0.12 * fold * t.w, 0), turn: rz(.pi * upside * t.w), about: V(0.08, 0.76, 0))
        let wave = t.during(0.38, 0.63, soft: 0.07)
        reachRope(&sk, -1, sk.origin(.armR) + V(0.18, -0.05, -0.20), wave * t.w,
                  pole: V(-0.3, 0.25, -0.7), wrist: rz(0.25 * sin(t.t * 17)))
    }

    private func ribbonTurn(_ sk: inout Skeleton, _ t: Take) {
        let spread = t.during(0.1, 0.9, soft: 0.12) * t.w
        for side: Float in [-1, 1] {
            AerialRig.hand(&sk, side, sk.origin(AerialRig.limbs(side).arm) + V(0.07, 0.04, side * 0.27),
                           spread, pole: V(0.6, -0.2, side), wrist: rz(-0.2))
        }
        let theta = 2 * Float.pi * t.ramp(0.23, 0.75)
        sk.moveAll(turn: ry(atan2(sin(theta), cos(theta)) * t.w), about: sk.origin(.pelvis))
        AerialRig.foot(&sk, -1, V(-0.055, 0.13, -0.065), spread, pitch: -0.4)
        sk.swivel(.head, rz(0.12 * spread))
    }

    private func chalk(_ sk: inout Skeleton, _ t: Take) {
        let gather = t.during(0.1, 0.86), rub = t.during(0.27, 0.68), phase = t.t * 14
        let centre = sk.point(.trunk, V(0.17, 0.16, 0))
        for side: Float in [-1, 1] {
            let gap = 0.018 + 0.028 * (0.5 + 0.5 * cos(phase)) * rub
            AerialRig.hand(&sk, side, centre + V(0.012 * sin(phase) * rub, side * 0.016, side * gap),
                           gather * t.w, pole: V(0.5, -0.5, side), wrist: rx(side * 0.8))
        }
        sk.attach(Part.chalk, to: .handR, at: V(0.01, -0.035, 0), scale: V(repeating: gather * t.w))
        for (i, bone) in Part.dust.enumerated() {
            let age = (t.t * 1.8 + Float(i) * 0.25).truncatingRemainder(dividingBy: 1)
            let size = sin(.pi * age) * rub * t.w
            sk.put(bone, at: centre + V(0.025 + age * 0.09, 0.025 + age * 0.10,
                                         (Float(i) - 1.5) * (0.018 + age * 0.03)), scale: size)
        }
        sk.swivel(.head, rz(-0.15 * gather * t.w))
    }

    private func knot(_ sk: inout Skeleton, _ t: Take) {
        let work = t.during(0.12, 0.87, soft: 0.1) * t.w
        let point = sk.point(.pelvis, V(0.16, 0.12, 0.035)), twist = sin(t.t * 8.5)
        AerialRig.hand(&sk, 1, point + V(0, 0.015, 0.028), work, wrist: ry(0.5 * twist * work))
        AerialRig.hand(&sk, -1, point + V(0.012, -0.014, -0.04), work, pole: V(0.8, -0.5, -1))
        sk.attach(Part.clasp, to: .handL, at: V(0.01, -0.045, 0), rot: rx(0.3 * twist), scale: V(repeating: work))
        sk.swivel(.head, rz(-0.27 * work))
        // A short section of rope drawn through the moving clasp.
        let a = sk.point(.handR, V(0, -0.05, 0)), b = sk.point(.handL, V(0, -0.05, 0))
        AerialRig.link(&sk, Part.lower[0], a, b, width: work)
    }

    private func curtain(_ sk: inout Skeleton, _ t: Take) {
        let spread = t.during(0.08, 0.37), bow = t.during(0.31, 0.8, soft: 0.13)
        for side: Float in [-1, 1] {
            let shoulder = sk.origin(AerialRig.limbs(side).arm)
            AerialRig.hand(&sk, side, shoulder + V(0.05, 0.12 * spread - 0.13 * bow, side * (0.25 * spread + 0.04)),
                           t.w, pole: V(-0.7, -0.45, side * 0.65))
        }
        sk.swivel(.head, rz(-0.34 * bow * t.w))
    }

    /// The tether carries the weight even when the traversal motor is not
    /// climbing a wall. Both knees fold together; neither leg runs in the air.
    private func hanging(_ sk: inout Skeleton, _ m: LiveMotion, _ anchor: V) {
        let w = max(sat(Float(m.grip)), ease(Float(m.air) * 1.5 + 0.2))
        let root = sk.origin(.pelvis), t = Float(m.seconds)
        let pull = max(-0.48, min(0.48, atan2(anchor.x - root.x, max(0.25, anchor.y - root.y))))
        sk.moveAll(turn: rz(-0.64 * pull * w), about: root)
        let shoulder = (sk.origin(.armL) + sk.origin(.armR)) * 0.5
        let delta = anchor - shoulder
        let direction = simd_length_squared(delta) > 1e-8 ? simd_normalize(delta) : up3
        let high = shoulder + direction * 0.285
        ropeHand(&sk, 1, high, direction, w)
        let contact = sk.point(.handL, Self.gripPoint)
        let toward = anchor - contact
        let axis = simd_length_squared(toward) > 1e-8 ? simd_normalize(toward) : up3
        ropeHand(&sk, -1, contact - axis * 0.115, axis, w)
        for side: Float in [-1, 1] {
            let hip = sk.origin(AerialRig.limbs(side).thigh)
            let lag = 0.014 * sin(t * 2.4 - side * 0.35)
            let rear = -0.09 - min(0.075, Float(m.speed) * 0.025)
            AerialRig.foot(&sk, side, hip + V(rear + side * 0.025 + lag, side > 0 ? -0.265 : -0.305,
                                             side * 0.015), w, pitch: -0.55, pole: V(1, 0.15, side * 0.2))
        }
        sk.swivel(.head, rz((0.12 + pull * 0.2) * w))
    }

    /// Standing, the line goes up overarm: the throwing hand starts cocked
    /// behind the head and follows the hook toward the anchor while the
    /// other pays rope out from the hip.
    private func throwLine(_ sk: inout Skeleton, _ m: LiveMotion, _ anchor: V) {
        let w = 1 - sat(Float(m.air) * 2)
        guard w > 0.001 else { return }
        let reach = sat(Float(m.tetherReach)), shoulder = sk.origin(.armL)
        let delta = anchor - shoulder
        let way = simd_length_squared(delta) > 1e-8 ? simd_normalize(delta) : up3
        let arm = mix3(V(-0.1, 0.13, 0.03), way * 0.3, ease(reach * 2.2))
        AerialRig.hand(&sk, 1, shoulder + arm, w, pole: V(-0.4, -0.5, 0.5), wrist: rz(0.5))
        AerialRig.hand(&sk, -1, sk.point(.pelvis, V(0.07, 0.03, -0.1)), w, pole: V(0.3, -0.4, -1))
        sk.swivel(.head, rz(0.3 * w * ease(reach * 3)))
    }

    /// Orient the enclosed finger channel along the rope, then solve for
    /// the wrist behind it. The rope meets the palm rather than a fingertip.
    private func ropeHand(_ sk: inout Skeleton, _ side: Float, _ palm: V, _ axis: V, _ w: Float) {
        let b = AerialRig.limbs(side)
        var across = sk.origin(b.arm) - palm
        across -= axis * simd_dot(across, axis)
        if simd_length_squared(across) < 1e-8 {
            across = abs(axis.z) < 0.9 ? front3 : right3
            across -= axis * simd_dot(across, axis)
        }
        across = simd_normalize(across)
        let frame = Rotation(columns: (axis, across, simd_normalize(simd_cross(axis, across))))
        let wrist = palm - frame * Self.gripPoint
        AerialRig.hand(&sk, side, wrist, w, pole: V(-0.45, -0.12, side * 0.7))
        let turned = Rotation(simd_slerp(simd_quatf(sk.turn(b.hand)), simd_quatf(frame), w))
        sk.put(b.hand, at: sk.origin(b.hand), rot: turned)
    }

    private func hands(_ sk: inout Skeleton, _ curl: Float) {
        let w = sat(curl)
        for i in 0..<2 {
            let hand: Bone = i == 0 ? .handL : .handR
            sk.attach(Part.knuckles[i], to: hand, at: V(0, -0.039, 0), rot: rx(-0.12 - w * 0.86))
            sk.attach(Part.fingers[i], to: Part.knuckles[i], at: V(0, -0.018, 0), rot: rx(-0.13 - w * 1.13))
            sk.attach(Part.thumbs[i], to: hand, at: V(0.021, -0.017, 0), rot: ry(-0.65 * w) * rz(0.65 * w))
        }
    }

    private func ribbonWink(_ sk: inout Skeleton, _ t: Take) -> Float {
        let held = t.during(0.13, 0.84, soft: 0.14) * t.w
        let cheek = sk.point(.head, V(0.085, 0.075, 0.085))
        AerialRig.hand(&sk, 1, cheek, held, pole: V(0.2, -0.5, 1), wrist: rz(0.4))
        let wave = t.during(0.43, 0.79) * t.w
        AerialRig.hand(&sk, -1, sk.origin(.armR) + V(0.08, 0.10, -0.24), held,
                       pole: V(-0.2, -0.3, -1), wrist: rx(0.4 * sin(t.t * 12) * wave))
        sk.swivel(.head, rx(-0.16 * held) * rz(0.06 * held))
        return held
    }

    private func breath(_ sk: inout Skeleton, _ t: Take) {
        let calm = t.during(0.1, 0.91, soft: 0.15) * t.w, cycle = sin(t.t * 1.7)
        let rest = sk.point(.trunk, V(0.13, 0.09, 0))
        AerialRig.hand(&sk, 1, rest + V(0, 0.02 * cycle, 0.055), calm, wrist: ry(0.5 * cycle * calm))
        AerialRig.hand(&sk, -1, rest + V(0, -0.018, -0.025), calm, pole: V(0.4, -0.5, -1), wrist: rz(0.3))
        sk.swivel(.head, rz((-0.10 + 0.035 * cycle) * calm))
        sk.move([.head, .neck, .armL, .armR, .elbowL, .elbowR, .handL, .handR], by: V(0, 0.007 * cycle * calm, 0))
    }

    private func ropes(_ sk: inout Skeleton, _ m: LiveMotion, _ anchor: V, _ visible: Float) {
        // Finish after all body movements, so the rope touches the actual palm.
        let grip = sk.point(.handL, Self.gripPoint), second = sk.point(.handR, Self.gripPoint)
        let time = Float(m.seconds), taut = m.tether != nil ? 1 : visible
        // A thrown line: the hook flies out ahead of the rope.
        let out = m.tether != nil ? sat(Float(m.tetherReach)) : visible
        let top = mix3(grip, anchor, out)
        sk.put(Part.shackle, at: top, rot: ry(Float(m.heading)), scale: visible)
        let sag = (1 - taut) * 0.035
        for (i, bone) in Part.upper.enumerated() {
            func at(_ u: Float) -> V {
                mix3(grip, top, u) + V(sag * sin(.pi * u) * sin(time * 1.7), -sag * sin(.pi * u), 0)
            }
            let u = Float(i) / Float(Part.upper.count), v = Float(i + 1) / Float(Part.upper.count)
            AerialRig.link(&sk, bone, at(u), at(v), width: visible)
        }
        // The free end hangs under gravity when the other hand waves.
        let loose: Float
        if let t = Take(m), t.name == "inversion", m.tether == nil {
            loose = t.during(0.37, 0.64, soft: 0.06) * t.w
        } else {
            loose = 0
        }
        let sway = V(0.022 * sin(time * 3.5), -0.104, 0.018)
        let end = mix3(grip, mix3(second, grip + sway, loose), visible)
        let drop = min(0.29, max(0, end.y - 0.14))
        let trail = min(0.16, 0.07 + Float(m.speed) * 0.028)
        for (i, bone) in Part.lower.enumerated() {
            func at(_ u: Float) -> V {
                let hang = max(0, u - 1 / 3) * 1.5 * visible
                let contact = mix3(grip, end, min(1, u * 3))
                return contact + V(-trail * hang * hang + 0.018 * hang * sin(time * 2 - u * 4), -drop * hang,
                                   0.022 * hang * sin(time * 1.7 - u * 3))
            }
            let u = Float(i) / Float(Part.lower.count), v = Float(i + 1) / Float(Part.lower.count)
            AerialRig.link(&sk, bone, at(u), at(v), width: visible)
        }
    }

    private func dress(_ sk: inout Skeleton, _ m: LiveMotion, _ flourish: Float, _ lifted: Float) {
        let t = Float(m.seconds), sway = Float(m.speed) * 0.09 + Float(m.air) * 0.3
        var root = sk.point(.pelvis, V(-0.025, 0.024, 0.075))
        var basis = sk.turn(.pelvis)
        root = mix3(root, sk.point(.handL, V(0, -0.05, 0)), lifted)
        basis = Rotation(simd_slerp(simd_quatf(basis), simd_quatf(ry(0.3)), lifted))
        // The sash is his own costume's. On a received character's model
        // its ends come out for the two turns that are about them.
        var out: Float = 1
        if GuestFigure.on(.silk) != nil {
            out = ["ribbon", "ribbonwink"].contains(m.act?.name) ? min(1, 3 * max(flourish, lifted)) : 0
        }
        for (i, bone) in Part.ribbons.enumerated() {
            if i == 2 { root = sk.point(.pelvis, V(-0.025, 0.024, -0.075)); basis = sk.turn(.pelvis) }
            let stage = Float(i % 2), side: Float = i < 2 ? 1 : -1
            let lag = sin(t * 3.2 - stage * 0.85) * (0.08 + sway + flourish * 0.48)
            var r = basis * rz(-0.12 - sway + lag) * rx(side * (0.16 + flourish * 0.9))
            // As the hips descend into a crouch, let the ends trail
            // behind along the ground. Keep both cloth panels full length.
            let link = V(0, i < 2 ? -0.17 : -0.145, 0)
            let end = r * link
            if root.y + end.y < 0.009 {
                let arc = max(0.0001, hypot(end.x, end.y))
                let contact = -acos(min(1, max(-1, (root.y - 0.009) / arc)))
                r = rz(contact - atan2(end.x, -end.y)) * r
            }
            sk.put(bone, at: root, rot: r, scale: out)
            root += r * link
            basis = r
        }
    }
}
