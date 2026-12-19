import CoreGraphics
import Foundation
import LoopCore
import simd

/// An original airborne workshop mechanic. Wide twin turbine pods, a soft
/// cream boiler suit and small round inspection goggles define the silhouette.
struct JetCast: CastMember {
    private enum Ink: Int {
        case cobalt, blueShade, cream, clothShade, brass, steel, rubber, skin
        case skinShade, hair, lens, glint, orange, cyan, white, ink
        case flame, hot, smoke, red, rag, seam, bolt, gauge
        // Graphite and teal for the turbines on Tripo's flight suit.
        case graphite, teal, tealShade
    }
    private static let colors = Swatches([
        0x315A8C, 0x233D60, 0xDDD6C5, 0xAEA894, 0xB99560, 0xA5B0B4, 0x263746, 0xC69A7B,
        0x9D6248, 0x3D3634, 0x536B70, 0xAABCB9, 0xEB8E46, 0x64E3E6, 0xFFFAE6, 0x203950,
        0x247AC8, 0xEBFFF4, 0x7893A4, 0xD45842, 0xE9B866, 0x6691D3, 0x718D9D, 0x354D59,
        0x3C434A, 0x2E9DA0, 0x1D5C61,
    ])
    private enum Part {
        static let pods: [Bone] = [.prop0, .prop1]
        static let fans: [Bone] = [.prop2, .prop3]
        static let flames: [Bone] = [.prop4, .prop5]
        static let cores: [Bone] = [.prop6, .prop7]
        static let wrench = Bone.prop8, device = Bone.prop9, deviceFan = Bone.prop10, bolt = Bone.prop11
        static let plan: [Bone] = [.prop12, .prop13]
        static let rag = Bone.prop14
        static let sparks: [Bone] = [.prop15, .prop16, .prop17, .prop18]
        static let puffs: [Bone] = [.prop19, .prop20, .prop21, .tail2, .tail3, .tail4]
        static let needle = Bone.prop22, goggles = Bone.prop23
        static let tabs: [Bone] = [.tail0, .tail1]
        static let lids: [Bone] = [.earL, .earR]
        static let listener = Bone.ball, listenerFan = Bone.pad
        static let knuckles: [Bone] = [.wristL, .wristR]
        static let fingers: [Bone] = [.wingL, .wingR]
        static let thumbs: [Bone] = [.tipL, .tipR]
        static let palmJets: [Bone] = [.tail5, .tail6]
    }
    /// The middle of the palm, on the glove's surface, in hand axes.
    private static let palm = V(0.002, -0.026, 0.0148)

    /// Tripo's helmet's visor: the glass of the head (CastFigure.finishes).
    private static func glass(_ whole: CastFigure.Whole, _ i: Int) -> Bool {
        whole.finish[i].x == Paint.Material.glass.rawValue
    }
    /// The top of that visor in the middle, in the head's axes as the rig
    /// stands: the shield over it comes down from here.
    private static let visorHinge: V? = {
        guard let whole = CastFigure.whole(.jet),
            let visor = CastFigure.spot(whole, rest: Biped(.jet).pose(LiveMotion(), view: .wall), bone: .head,
                                        keep: { i, _ in glass(whole, i) })
        else { return nil }
        return V(visor.centre.x, visor.high.y, 0)
    }()
    private static func ink(_ color: Ink, _ page: Int, gloss: Float = 0, glow: Float = 0) -> Paint {
        let paint = colors.paint(color.rawValue, on: page, gloss: gloss, glow: glow)
        switch color {
        case .steel, .brass, .bolt: return paint.finished(.metal)
        case .lens, .glint: return paint.finished(.glass)
        case .rubber: return paint.finished(.rubber)
        case .cream, .clothShade, .rag, .seam: return paint.finished(.woven)
        default: return paint
        }
    }

    func tune(_ s: inout Biped.Study) {
        s.head = xy(0.52, 0.20); s.hat = 0.173
        s.shoulder = xy(0.50, 0.248); s.elbow = xy(0.50, 0.413)
        s.wrist = xy(0.51, 0.574); s.palm = xy(0.52, 0.603)
        s.hip = xy(0.50, 0.512); s.knee = xy(0.50, 0.716); s.heel = xy(0.48, 0.912)
        s.floor = 0.99; s.foot = (0.31, 0.99, 0.63)
        s.large = 1.13; s.shoulderSpan = 0.103; s.thigh = 0.058; s.ankle = 0.034
        s.pace = 2.03; s.span = 0.92
        // With Tripo's flight suit the rig takes the model's shoulders and head.
        CastFigure.tune(&s, .jet)
    }

    var grade: Grade {
        var g = Grade()
        g.rim = V4(0.06, 0.095, 0.17, 1)
        g.light = V4(1.04, 0.96, 0.92, 0.95); g.tone = V4(1.035, 1.02, 0.025, 1.035)
        return g
    }

    private static func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }

    func pages() -> [CGImage] {
        // Tripo's flight suit's texture comes last (CastFigure.dress).
        [Self.colors.page(), Self.textile(), Self.blueprint()].compactMap { $0 } + AerialMaterials.pages(.jet)
            + [AerialEquipment.bootPage(jet: true), CastFigure.whole(.jet)?.page].compactMap { $0 }
    }

    private static func textile() -> CGImage? {
        paintPage { c in
            c.setFillColor(color(0xF1E6C8)); c.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
            for i in 0..<128 {
                let y = CGFloat(i * 2)
                c.setStrokeColor(color(0x8D8064, 0.1)); c.setLineWidth(0.6)
                c.move(to: CGPoint(x: 0, y: y)); c.addLine(to: CGPoint(x: 256, y: y + 2)); c.strokePath()
                c.setStrokeColor(color(0xFFFFFF, 0.16))
                c.move(to: CGPoint(x: y, y: 0)); c.addLine(to: CGPoint(x: y + 6, y: 256)); c.strokePath()
            }
            for i in 0..<8 {
                c.setStrokeColor(color(0xA89876, 0.14)); c.setLineWidth(2)
                let y = CGFloat(i * 34)
                c.move(to: CGPoint(x: 0, y: y)); c.addQuadCurve(to: CGPoint(x: 256, y: y + 9), control: CGPoint(x: 160, y: y - 15)); c.strokePath()
            }
            // Small oily scuffs are deliberately irregular but deterministic.
            for i in 0..<32 {
                let x = CGFloat((i * 67 + 31) % 256), y = CGFloat((i * 97 + 19) % 256)
                c.setFillColor(color(0x767E77, 0.05))
                let width = CGFloat(5 + i % 9), height = CGFloat(2 + i % 5)
                c.fillEllipse(in: CGRect(x: x, y: y, width: width, height: height))
            }
        }
    }

    private static func blueprint() -> CGImage? {
        paintPage(width: 512, height: 256) { c in
            c.setFillColor(color(0x285183)); c.fill(CGRect(x: 0, y: 0, width: 512, height: 256))
            for x in stride(from: 12, to: 512, by: 16) {
                c.setStrokeColor(color(0xC4E4E7, 0.14)); c.setLineWidth(0.7)
                c.move(to: CGPoint(x: x, y: 0)); c.addLine(to: CGPoint(x: x, y: 256)); c.strokePath()
            }
            for y in stride(from: 12, to: 256, by: 16) {
                c.move(to: CGPoint(x: 0, y: y)); c.addLine(to: CGPoint(x: 512, y: y)); c.strokePath()
            }
            c.setStrokeColor(color(0xE7F5E6, 0.9)); c.setLineWidth(2)
            c.stroke(CGRect(x: 11, y: 11, width: 490, height: 234))
            for side in 0..<2 {
                let x = CGFloat(128 + side * 256)
                for r: CGFloat in [48, 34, 12] { c.strokeEllipse(in: CGRect(x: x - r, y: 104 - r, width: 2 * r, height: 2 * r)) }
                for blade in 0..<6 {
                    let a = CGFloat(blade) * .pi / 3
                    c.move(to: CGPoint(x: x + 15 * cos(a), y: 104 + 15 * sin(a)))
                    c.addQuadCurve(to: CGPoint(x: x + 43 * cos(a + 0.42), y: 104 + 43 * sin(a + 0.42)),
                                   control: CGPoint(x: x + 34 * cos(a + 0.1), y: 104 + 34 * sin(a + 0.1))); c.strokePath()
                }
                c.move(to: CGPoint(x: x - 62, y: 168)); c.addLine(to: CGPoint(x: x + 62, y: 168)); c.strokePath()
                for k in 0..<4 {
                    let y = CGFloat(184 + k * 10)
                    c.setLineWidth(k == 0 ? 3 : 1)
                    c.move(to: CGPoint(x: x - 60, y: y)); c.addLine(to: CGPoint(x: x + CGFloat(35 - k * 13), y: y)); c.strokePath()
                }
                c.setLineWidth(1)
                c.move(to: CGPoint(x: x - 64, y: 45)); c.addLine(to: CGPoint(x: x - 64, y: 153))
                c.move(to: CGPoint(x: x - 68, y: 49)); c.addLine(to: CGPoint(x: x - 60, y: 41))
                c.move(to: CGPoint(x: x - 68, y: 157)); c.addLine(to: CGPoint(x: x - 60, y: 149)); c.strokePath()
            }
            c.setStrokeColor(color(0xF7CF82)); c.setLineWidth(2)
            c.move(to: CGPoint(x: 256, y: 15)); c.addLine(to: CGPoint(x: 256, y: 241)); c.strokePath()
        }
    }

    func build(_ mesh: inout Skin, paint: Int) {
        mesh.remove(Set(Bone.allCases))
        if let whole = CastFigure.whole(.jet) {
            // The whole model wears the flight suit and helmet; the twin
            // turbines, the palm jets and the tools stay ours.
            buildEngines(&mesh, paint, suit: true)
            buildTools(&mesh, paint)
            for side: Float in [-1, 1] { palmJet(&mesh, paint, side) }
            let rest = Biped(.jet).pose(LiveMotion(), view: .wall)
            if let hinge = Self.visorHinge, let place = CastFigure.place(whole, rest: rest) {
                // A lit shield the shape of the helmet's visor, over it, on
                // the goggles' bone: the goggles turn brings it down.
                CastFigure.copy(&mesh, whole, place: place, from: .head, onto: Part.goggles, origin: hinge, lift: 0.0025,
                                paint: Self.ink(.cyan, paint, glow: 1)) { Self.glass(whole, $0) }
            }
            CastFigure.dress(&mesh, whole, rest: rest, removing: [])
            return
        }
        let cream = Self.ink(.cream, paint), blue = Self.ink(.cobalt, paint), dark = Self.ink(.rubber, paint)
        let brass = Self.ink(.brass, paint, gloss: 0.65), steel = Self.ink(.steel, paint, gloss: 0.65)
        let cloth = AerialMaterials.paint(.cloth, paint + 3, gloss: 0.035)
        let leather = Paint(paint + 13, 0.5, 0.5, gloss: 0.13).finished(.rubber)
        let fit = AerialGarment.Torso(cut: .jet)
        let webbing = AerialMaterials.paint(.webbing, paint + 3, gloss: 0.035)
        let accent = AerialMaterials.paint(.accent, paint + 3, gloss: 0.035)
        let shade = Self.ink(.clothShade, paint), stitch = Self.ink(.cream, paint)
        AerialGarment.body(&mesh, fit, cloth: cloth, seam: shade, thread: stitch)
        AerialGarment.pelvis(&mesh, cut: .jet, cloth: cloth)
        AerialGarment.collar(&mesh, cut: .jet, cloth: cloth, facing: blue, thread: stitch)
        AerialGarment.harness(&mesh, fit: fit, webbing: webbing, edge: Self.ink(.blueShade, paint), thread: Self.ink(.seam, paint))
        // A cropped cobalt waistcoat, modeled separately from the boiler suit.
        for side: Float in [-1, 1] {
            let pocket = fit.face(0.105, side * 0.055, lift: 0.003)
            AerialGarment.pocket(&mesh, .trunk, at: pocket, width: 0.052, height: 0.054, depth: 0.008,
                                cloth: accent, seam: Self.ink(.blueShade, paint), thread: Self.ink(.seam, paint), snap: brass,
                                drape: { fit.face($0.y, $0.z, lift: 0.003) })
            // Folded adjusters visibly pass through the shoulder webbing.
            let tab = fit.face(0.168, side * 0.060, lift: 0.007)
            let frame = [tab + V(0, 0.008, -0.012), tab + V(0, 0.008, 0.012),
                         tab + V(0, -0.008, 0.012), tab + V(0, -0.008, -0.012), tab + V(0, 0.008, -0.012)]
            mesh.aerialTube(.trunk, steel, frame, radius: 0.0013, sides: 7)
            mesh.rod(.trunk, steel, from: tab + V(0.001, 0, -0.011), to: tab + V(0.001, 0, 0.011), radius: 0.0011, sides: 7)
            // Webbing, hose routing and metal buckles support each turbine.
            mesh.aerialTube(.trunk, dark, [V(-0.09, 0.23, side * 0.091), V(-0.11, 0.16, side * 0.13),
                                          V(-0.10, 0.06, side * 0.12), V(0, 0.033, side * 0.1)], radius: 0.009, sides: 8)
            mesh.box(.trunk, steel, at: V(-0.052, 0.18, side * 0.111), size: V(0.045, 0.031, 0.014))
            mesh.box(.trunk, dark, at: V(-0.052, 0.18, side * 0.12), size: V(0.027, 0.017, 0.008))
        }
        AerialGarment.belt(&mesh, cut: .jet, band: dark, seam: shade, thread: stitch)
        let buckle = [V(0.083, 0.036, -0.018), V(0.083, 0.036, 0.018), V(0.083, 0.014, 0.018),
                      V(0.083, 0.014, -0.018), V(0.083, 0.036, -0.018)]
        mesh.aerialTube(.pelvis, brass, buckle, radius: 0.0023, sides: 8)
        mesh.box(.pelvis, dark, at: V(0.081, 0.025, 0), size: V(0.003, 0.016, 0.026))
        mesh.rod(.pelvis, steel, from: V(0.086, 0.025, -0.016), to: V(0.086, 0.025, 0.005), radius: 0.0013, sides: 7)
        // Bellows and folded lips give the tool apron a sewn, loaded shape.
        AerialGarment.pocket(&mesh, .pelvis, at: V(0.051, -0.046, 0.096), width: 0.064, height: 0.112,
                            depth: 0.009, normal: V(0, 0, 1), cloth: accent,
                            seam: Self.ink(.blueShade, paint), thread: Self.ink(.seam, paint), snap: brass)
        for i in 0..<3 {
            let x = 0.04 + Float(i) * 0.012
            mesh.rod(.pelvis, i == 1 ? brass : steel, from: V(x, -0.021, 0.11), to: V(x, -0.07, 0.11), radius: 0.0045, sides: 6)
        }
        mesh.block(.trunk, dark, at: V(-0.102, 0.145, 0), radii: V(0.0325, 0.09, 0.075), square: 3.2,
                   rings: 16, sides: 28)
        mesh.block(.trunk, blue, at: V(-0.142, 0.156, 0), radii: V(0.011, 0.055, 0.055), square: 3,
                   rings: 14, sides: 24)
        for y: Float in [0.125, 0.148, 0.171, 0.194] {
            mesh.rod(.trunk, steel, from: V(-0.156, y, -0.035), to: V(-0.156, y, 0.035), radius: 0.003, sides: 6)
        }
        // An analog pressure gauge on the chest; its needle is a live bone.
        mesh.aerialRing(.trunk, brass, at: V(0.079, 0.201, 0.022), radius: 0.021, tube: 0.003, rot: rz(-.pi / 2))
        mesh.ball(.trunk, cream, at: V(0.080, 0.201, 0.022), radii: V(0.003, 0.019, 0.019), sides: 24)
        for i in 0..<7 {
            let a = Float(i) * .pi / 5 - 0.3
            let p = V(0.084, 0.201 + 0.015 * cos(a), 0.022 + 0.015 * sin(a))
            mesh.ball(.trunk, dark, at: p, radii: V(repeating: 0.0018), rings: 4, sides: 6)
        }
        mesh.rod(Part.needle, Self.ink(.red, paint), from: .zero, to: V(0, 0.015, 0), radius: 0.0018, end: 0.001, sides: 5)
        buildHead(&mesh, paint)
        for side: Float in [-1, 1] {
            let b = AerialRig.limbs(side)
            AerialGarment.shoulder(&mesh, cut: .jet, side: side, cloth: cloth)
            let arm = SuitLimb(b.arm, 0.166, 0.040, 0.0325, side: side,
                               fullness: 0.0010, squash: 0.94, pleat: 0.0010, offset: 0.002)
            let fore = SuitLimb(b.fore, 0.161, 0.034, 0.0245, side: side,
                                fullness: 0.0012, squash: 0.94, pleat: 0.0018, offset: 0.002)
            mesh.aerialHull(b.arm, cloth, AerialGarment.sleeve(0.166, upper: arm.shoulder, lower: arm.cuff),
                            sides: 48, area: (UV(0.005, 0.005), UV(0.995, 0.995)), folds: 0.0011)
            fore.build(&mesh, fabric: cloth, thread: shade)
            fore.band(&mesh, from: 0.77, to: 0.91, fabric: accent, roll: 0.0013, bulge: 0.0005)
            fore.band(&mesh, from: 0.82, to: 0.84, fabric: stitch, roll: 0.0016)
            buildHand(&mesh, paint, side)
            mesh.ball(b.hand, blue, at: V(-0.015, -0.027, 0), radii: V(0.009, 0.021, 0.018), sides: 10)
            let thigh = SuitLimb(b.thigh, 0.21, 0.051, 0.041, side: side,
                                 fullness: 0.0024, squash: 0.96, pleat: 0.0015, offset: 0.004)
            let calf = SuitLimb(b.calf, 0.203, 0.042, 0.029, side: side,
                                fullness: 0.0032, squash: 0.95, pleat: 0.0020, offset: -0.001)
            thigh.build(&mesh, fabric: cloth, thread: shade)
            calf.build(&mesh, fabric: cloth, thread: shade)
            // Cordura knee reinforcement is sewn to the leg, not a blue ball.
            func knee(_ v: Float, _ u: Float) -> V {
                let a = (u - 0.5) * (1.30 - 0.25 * abs(v - 0.5) * 2)
                return thigh.point(mixf(0.72, 0.99, v), a,
                    raise: 0.0016 + 0.0025 * sin(.pi * v) * sin(.pi * u))
            }
            AerialRig.surface(&mesh, b.thigh, accent, rows: 20, sides: 22, closed: false, at: knee)
            for u: Float in [0.04, 0.96] {
                AerialGarment.sewn(&mesh, b.thigh, (0...20).map { knee(Float($0) / 20, u) },
                    seam: Self.ink(.blueShade, paint), thread: stitch, width: 0.0007)
            }
            AerialGarment.pocket(&mesh, b.thigh, at: V(0, -0.084, side * 0.052), width: 0.056, height: 0.066,
                                depth: 0.006, normal: V(0, 0, side), cloth: cloth,
                                seam: shade, thread: stitch, snap: steel)
            Footwear(.work).build(&mesh, b.foot, upper: leather, sole: dark, thread: cream, trim: brass)
        }
        AerialGarment.joints(&mesh, cut: .jet, cloth: cloth)
        for (i, bone) in Part.tabs.enumerated() {
            mesh.aerialRibbon(bone, i == 0 ? blue : Self.ink(.rag, paint), edge: cream, length: 0.09, width: 0.021)
        }
        buildEngines(&mesh, paint)
        buildTools(&mesh, paint)
    }

    private func buildHead(_ mesh: inout Skin, _ page: Int) {
        AerialPortrait.build(&mesh, person: .jet, material: page + 3, lids: Part.lids)
        let cloth = AerialMaterials.paint(.cloth, page + 3, gloss: 0.035)
        let blue = Self.ink(.cobalt, page), brass = Self.ink(.brass, page, gloss: 0.5)
        // A soft six-gore mechanic's flight cap, with a stitched curved bill.
        func cap(_ v: Float, _ a: Float, raise: Float = 0) -> V {
            let dome = sqrt(max(0.00001, 1 - v * v))
            let wrinkle = 0.00045 * sin(a * 6 + 1) * pow(1 - v, 2)
            return V(0.010 + (0.050 * dome + wrinkle + raise) * cos(a),
                     0.095 + 0.034 * v + 0.0008 * sin(a * 2) * (1 - v),
                     (0.0468 * dome + wrinkle + raise) * sin(a))
        }
        AerialRig.surface(&mesh, .head, cloth, rows: 28, sides: 64) { cap($0, $1 * 2 * .pi) }
        let band = (0...64).map { cap(0.025, Float($0) * 2 * .pi / 64, raise: 0.0006) }
        mesh.aerialTube(.head, blue, band, radius: 0.00135, sides: 8)
        for k in 0..<6 {
            let a = Float(k) * .pi / 3
            let seam = (0...24).map { cap(Float($0) / 24, a, raise: 0.0003) }
            mesh.aerialTube(.head, Self.ink(.clothShade, page), seam, radius: 0.00027, sides: 5)
            if k != 0 {
                let p = cap(0.27, a, raise: 0.0002)
                mesh.ball(.head, Self.ink(.rubber, page), at: p, radii: V(repeating: 0.0011), rings: 6, sides: 9)
            }
        }
        for layer: Float in [-1, 1] {
            AerialRig.surface(&mesh, .head, layer > 0 ? cloth : blue, rows: 12, sides: 40, closed: false) { v, u in
                let z = (u - 0.5) * 0.084
                let front = 0.063 + 0.032 * sqrt(max(0, 1 - pow(z / 0.043, 2)))
                let back = 0.030 + 0.016 * sqrt(max(0, 1 - pow(z / 0.043, 2)))
                return V(mixf(back, front, v), 0.095 - 0.005 * v - 0.002 * pow(z / 0.043, 2) + layer * 0.0007, z)
            }
        }
        let bill = (0...40).map { i -> V in
            let z = (Float(i) / 40 - 0.5) * 0.084
            return V(0.063 + 0.032 * sqrt(max(0, 1 - pow(z / 0.043, 2))),
                     0.090 - 0.002 * pow(z / 0.043, 2), z)
        }
        mesh.aerialTube(.head, blue, bill, radius: 0.0007, sides: 7)
        AerialEquipment.goggles(&mesh, bone: Part.goggles, rim: brass,
            gasket: Self.ink(.rubber, page), lens: Self.ink(.lens, page, gloss: 0.35),
            glint: Self.ink(.glint, page, gloss: 0.38), webbing: AerialMaterials.paint(.leather, page + 3, gloss: 0.025),
            thread: Self.ink(.clothShade, page))
    }

    private func buildHand(_ mesh: inout Skin, _ page: Int, _ side: Float) {
        let i = side > 0 ? 0 : 1, hand = AerialRig.limbs(side).hand
        let glove = AerialMaterials.paint(.leather, page + 3, gloss: 0.07)
        mesh.rod(hand, glove, from: V(0, 0.016, 0), to: V(0.002, -0.025, 0), radius: 0.018, end: 0.021, sides: 18)
        mesh.ball(hand, glove, at: V(0.002, -0.025, 0), radii: V(0.023, 0.029, 0.015), patch: UV(0.3, 0.3), rings: 18, sides: 24)
        for digit in 0..<4 {
            let x = -0.014 + Float(digit) * 0.01
            mesh.rod(Part.knuckles[i], glove, from: V(x, 0, 0), to: V(x, -0.018, 0), radius: 0.006, end: 0.0053, sides: 10)
            mesh.rod(Part.fingers[i], glove, from: V(x, 0, 0),
                     to: V(x, digit == 0 || digit == 3 ? -0.014 : -0.019, 0.003), radius: 0.0053, end: 0.0044, sides: 10)
        }
        mesh.aerialTube(Part.thumbs[i], glove, [.zero, V(0.013, -0.019, 0.005), V(0.008, -0.028, 0.012)], radius: 0.006, sides: 10)
        AerialRig.handDetail(&mesh, hand, glove, seam: Self.ink(.seam, page), glove: true)
        palmJet(&mesh, page, side)
    }

    /// A palm stabiliser: a brass collar round a small glowing nozzle, and its jet.
    private func palmJet(_ mesh: inout Skin, _ page: Int, _ side: Float) {
        let i = side > 0 ? 0 : 1, hand = AerialRig.limbs(side).hand
        mesh.aerialRing(hand, Self.ink(.brass, page, gloss: 0.6), at: Self.palm, radius: 0.0088, tube: 0.0019,
                        rot: rx(.pi / 2), sides: 20)
        mesh.ball(hand, Self.ink(.cyan, page, glow: 0.7), at: Self.palm, radii: V(0.0068, 0.0068, 0.0024),
                  rings: 6, sides: 14)
        mesh.exhaust(Part.palmJets[i], width: 0.03, length: 1)
    }

    private func rotor(_ mesh: inout Skin, _ bone: Bone, _ page: Int, radius: Float) {
        let steel = AerialMaterials.paint(.metal, page + 3, gloss: 0.52)
        mesh.lathe(bone, steel, profile: [(-0.006, radius * 0.25), (0.003, radius * 0.24),
                                          (0.015, radius * 0.13), (0.019, 0.001)], sides: 28)
        for i in 0..<9 {
            let angle = Float(i) * 2 * .pi / 9
            for layer: Float in [-1, 1] {
                AerialRig.surface(&mesh, bone, steel, rows: 12, sides: 8, closed: false) { v, u in
                    let r = radius * mixf(0.22, 0.98, v)
                    let chord = radius * mixf(0.35, 0.18, v)
                    let a = angle + 0.26 * v
                    let camber = 0.0018 * sin(.pi * u) * sin(.pi * v)
                    let y = (u - 0.5) * chord * (0.6 - 0.25 * v) + 0.0007 * layer + camber
                    return ry(a) * V(r, y, (u - 0.5) * chord)
                }
            }
        }
    }

    /// `suit` paints the nacelles graphite and teal to match Tripo's flight suit.
    private func buildEngines(_ mesh: inout Skin, _ page: Int, suit: Bool = false) {
        let blue = Self.ink(suit ? .teal : .cobalt, page), dark = Self.ink(.rubber, page)
        let steel = AerialMaterials.paint(.metal, page + 3, gloss: 0.55), brass = Self.ink(.brass, page, gloss: 0.5)
        let enamel = suit ? Self.ink(.graphite, page, gloss: 0.3).finished(.enamel)
            : AerialMaterials.paint(.enamel, page + 3, gloss: 0.22)
        let shade = Self.ink(suit ? .tealShade : .blueShade, page)
        for i in 0..<2 {
            let bone = Part.pods[i]
            // A flat swatch must not be wrapped like the enamel page.
            AerialRig.surface(&mesh, bone, enamel, rows: 48, sides: 56, textured: !suit) { v, u in
                let y = mixf(-0.17, 0.079, v), a = u * 2 * Float.pi
                let r = AerialRig.profile([(-0.17, 0.025), (-0.155, 0.041), (-0.12, 0.046),
                                            (0.027, 0.052), (0.065, 0.058), (0.079, 0.056)], y)
                return V(r * cos(a), y, r * sin(a))
            }
            mesh.lathe(bone, dark, profile: [(0.078, 0.055), (0.05, 0.049), (0.033, 0.008)], sides: 24)
            for y: Float in [-0.124, 0.013] {
                mesh.aerialRing(bone, blue, at: V(0, y, 0), radius: y < 0 ? 0.045 : 0.052, tube: 0.007, sides: 24)
            }
            for side: Float in [-1, 1] {
                // A bolted, curved service cover follows the nacelle wall;
                // the old raised oval looked like an unrelated blue pad.
                func cover(_ v: Float, _ u: Float) -> V {
                    let a = u * 2 * Float.pi, theta = side * .pi / 2 + 0.67 * v * cos(a)
                    let y = -0.055 + 0.052 * v * sin(a)
                    let radius = AerialRig.profile([(-0.12, 0.046), (0.027, 0.052)], y)
                        + 0.0011 + 0.0006 * (1 - v * v)
                    return V(radius * cos(theta), y, radius * sin(theta))
                }
                AerialRig.surface(&mesh, bone, blue, rows: 18, sides: 40, textured: false) { cover($0, $1) }
                mesh.aerialTube(bone, shade,
                    (0...48).map { cover(1, Float($0) / 48) }, radius: 0.0007, sides: 7)
                mesh.rod(bone, brass, from: V(-0.018, -0.089, side * 0.058), to: V(-0.018, -0.026, side * 0.058),
                         radius: 0.0026, sides: 6)
                for y: Float in [-0.093, -0.017] {
                    mesh.ball(bone, steel, at: V(0.018, y, side * 0.054), radii: V(repeating: 0.0035), rings: 5, sides: 7)
                }
            }
            mesh.aerialRing(bone, steel, at: V(0, 0.078, 0), radius: 0.056, tube: 0.0026, sides: 64)
            mesh.aerialRing(bone, dark, at: V(0, 0.072, 0), radius: 0.0527, tube: 0.0012, sides: 56)
            mesh.lathe(bone, steel, profile: [(-0.177, 0.032), (-0.165, 0.039), (-0.153, 0.034)], sides: 20)
            mesh.lathe(bone, dark, profile: [(-0.178, 0.030), (-0.145, 0.022), (-0.14, 0.001)], sides: 18)
            for k in 0..<8 {
                let a = Float(k) * .pi / 4, d = V(cos(a), 0, sin(a))
                mesh.rod(bone, brass, from: d * 0.05 + V(0, -0.10, 0), to: d * 0.054 + V(0, -0.033, 0), radius: 0.0028, sides: 6)
                mesh.ball(bone, steel, at: d * 0.058 + V(0, 0.061, 0), radii: V(repeating: 0.0034), rings: 5, sides: 7)
            }
            // Rolled housing seams, cooling slots, slotted screw heads and
            // two oil lines read as assembled, serviceable machinery.
            for y: Float in [-0.137, -0.105, -0.092, -0.079, -0.066] {
                mesh.aerialRing(bone, y < -0.12 ? steel : dark, at: V(0, y, 0), radius: y < -0.12 ? 0.043 : 0.0475,
                                tube: y < -0.12 ? 0.0015 : 0.0007, sides: 48)
            }
            for side: Float in [-1, 1] {
                let hose = [V(-0.032, 0.025, side * 0.042), V(-0.040, -0.009, side * 0.047),
                            V(-0.039, -0.068, side * 0.045), V(-0.021, -0.106, side * 0.042)]
                mesh.aerialTube(bone, dark, hose, radius: 0.0034, sides: 10)
                for y: Float in [-0.10, 0.025] {
                    mesh.ball(bone, steel, at: V(-0.03, y, side * 0.046), radii: V(0.006, 0.006, 0.002), rings: 10, sides: 16)
                    mesh.rod(bone, dark, from: V(-0.033, y, side * 0.048), to: V(-0.027, y, side * 0.048), radius: 0.0006, sides: 5)
                }
            }
            // Intake crossbars make the spinning fan read as machinery.
            for a: Float in [0, .pi / 2] {
                mesh.rod(bone, steel, from: V(-0.053 * cos(a), 0.081, -0.053 * sin(a)),
                         to: V(0.053 * cos(a), 0.081, 0.053 * sin(a)), radius: 0.002, sides: 6)
            }
            mesh.box(bone, blue, at: V(0.049, -0.055, 0), size: V(0.014, 0.041, 0.027))
            mesh.ball(bone, Self.ink(.cyan, page, glow: 0.6), at: V(0.058, -0.047, 0), radii: V(0.003, 0.009, 0.006), sides: 10)
            rotor(&mesh, Part.fans[i], page, radius: 0.045)
            // The ceramic throat glows while the gas expands beyond it.
            mesh.lathe(Part.cores[i], Self.ink(.hot, page, glow: 0.91),
                       profile: [(0.025, 0.025), (0.001, 0.024), (-0.008, 0.022), (-0.008,0.0001)], sides: 32)
            mesh.exhaust(Part.flames[i], width: 0.057, length: 1)
        }
    }

    private func buildTools(_ mesh: inout Skin, _ page: Int) {
        let steel = Self.ink(.steel, page, gloss: 0.75), brass = Self.ink(.brass, page, gloss: 0.7)
        let dark = Self.ink(.rubber, page), cream = Self.ink(.cream, page), blue = Self.ink(.cobalt, page)
        mesh.rod(Part.wrench, steel, from: V(0, -0.09, 0), to: V(0, 0.066, 0), radius: 0.010, end: 0.013, sides: 8)
        mesh.rod(Part.wrench, dark, from: V(0, -0.055, 0), to: V(0, 0.015, 0), radius: 0.012, sides: 8)
        mesh.aerialRing(Part.wrench, steel, at: V(0, -0.105, 0), radius: 0.015, tube: 0.006, rot: rx(.pi / 2), sides: 16)
        for sign: Float in [-1, 1] {
            mesh.rod(Part.wrench, steel, from: V(0, 0.057, 0), to: V(sign * 0.024, 0.078, 0), radius: 0.010, sides: 7)
            mesh.rod(Part.wrench, steel, from: V(sign * 0.024, 0.078, 0), to: V(sign * 0.018, 0.103, 0), radius: 0.008, sides: 7)
        }
        // A portable turbine jig: feet, vice, open housing and separate rotor.
        mesh.box(Part.device, blue, at: V(0, -0.075, 0), size: V(0.22, 0.027, 0.15))
        for x: Float in [-0.08, 0.08] {
            for z: Float in [-0.05, 0.05] {
                mesh.ball(Part.device, dark, at: V(x, -0.095, z), radii: V(0.02, 0.012, 0.018), rings: 6, sides: 10)
            }
        }
        mesh.box(Part.device, steel, at: V(0, -0.033, 0), size: V(0.055, 0.068, 0.065))
        mesh.lathe(Part.device, cream, at: V(0, 0.019, 0), rot: rz(-.pi / 2),
                   profile: [(-0.079, 0.047), (-0.07, 0.057), (0.05, 0.057), (0.077, 0.049)], sides: 24)
        for x: Float in [-0.075, 0.075] {
            mesh.aerialRing(Part.device, brass, at: V(x, 0.019, 0), radius: 0.05, tube: 0.005, rot: rz(-.pi / 2))
        }
        for z: Float in [-0.02, 0.02] {
            mesh.rod(Part.device, dark, from: V(-0.04, 0.072, z), to: V(0.04, 0.072, z), radius: 0.003, sides: 6)
        }
        rotor(&mesh, Part.deviceFan, page, radius: 0.042)
        mesh.lathe(Part.bolt, steel, profile: [(-0.015, 0.006), (0.01, 0.006), (0.01, 0.011), (0.018, 0.011)], sides: 6)
        for i in 0..<2 {
            let bone = Part.plan[i]
            mesh.card(bone, page: page + 2, from: UV(Float(i) * 0.5 + 0.005, 0.005),
                      to: UV(Float(i + 1) * 0.5 - 0.005, 0.995), size: UV(0.17, 0.20))
            for y: Float in [-0.10, 0.10] {
                mesh.rod(bone, cream, from: V(-0.085, y, 0), to: V(0.085, y, 0), radius: 0.002, sides: 5)
            }
        }
        mesh.aerialRibbon(Part.rag, Self.ink(.rag, page), edge: cream, length: 0.087, width: 0.035)
        for bone in Part.sparks {
            for a: Float in [0, .pi / 3, 2 * .pi / 3] {
                mesh.rod(bone, Self.ink(.hot, page, glow: 1), from: V(-0.025 * cos(a), -0.025 * sin(a), 0),
                         to: V(0.025 * cos(a), 0.025 * sin(a), 0), radius: 0.0024, end: 0.001, sides: 5)
            }
        }
        for bone in Part.puffs {
            mesh.volume(bone, .mist, at: V(0,0.012,0), radii: V(0.072,0.047,0.066))
        }
        // A palm-sized test rotor is held to the ear during a poke response.
        mesh.lathe(Part.listener, blue, profile: [(-0.035, 0.016), (-0.027, 0.027),
                                                  (0.025, 0.027), (0.036, 0.022)], sides: 18)
        for y: Float in [-0.027, 0.031] {
            mesh.aerialRing(Part.listener, brass, at: V(0, y, 0), radius: 0.025, tube: 0.003, sides: 18)
        }
        for i in 0..<6 {
            let a = Float(i) * .pi / 3, d = V(cos(a), 0, sin(a))
            mesh.rod(Part.listener, steel, from: d * 0.028 + V(0, -0.015, 0),
                     to: d * 0.028 + V(0, 0.018, 0), radius: 0.0023, sides: 6)
        }
        rotor(&mesh, Part.listenerFan, page, radius: 0.021)
    }

    private struct Fittings {
        var power: Float
        var difference: Float = 0
        var bank: Float = 0
        var toolMoved = false
        var gogglesMoved = false
    }

    func direct(_ m: inout LiveMotion) {
        guard let t = Take(m) else { return }
        let w = CGFloat(t.w)
        switch t.name {
        case "repair":
            let busy = CGFloat(t.during(0.08, 0.91, soft: 0.1)) * w
            m.sit = max(m.sit, busy * 0.25); m.lean += busy * 0.5; m.gaze -= busy * 0.65
        case "blueprint": m.lean += 0.14 * w; m.gaze -= 0.2 * w
        case "goggles": m.gaze -= 0.15 * w
        case "cooldown": m.lean += CGFloat(0.10 + 0.035 * sin(t.t * 1.5)) * w; m.gaze -= 0.15 * w
        default: break
        }
    }

    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        var fit = Fittings(power: sat(Float(m.thrust)))
        sk.hide(Part.listener); sk.hide(Part.listenerFan)
        if fit.power > 0.001 { flying(&sk, m, fit.power) }
        let palms = sat(Float(m.palmThrust))
        if palms > 0.001 { stabilise(&sk, m, palms) }
        if let t = Take(m) {
            switch t.name {
            case "hover": hover(&sk, t, &fit)
            case "calibrate": calibrate(&sk, t, &fit)
            case "repair": repair(&sk, t, &fit)
            case "wrench": toss(&sk, t, &fit)
            case "goggles": if Self.visorHinge != nil { shield(&sk, t, &fit) } else { goggles(&sk, t, &fit) }
            case "blueprint": blueprint(&sk, t)
            case "ignition": ignition(&sk, t, &fit)
            case "salute": salute(&sk, t, &fit)
            case "listen": listen(&sk, t)
            case "cooldown": cooldown(&sk, t)
            default: break
            }
        }
        // Each finger bends at the existing wrist/wing spare joints. Tool
        // anchors and the palm position remain the ones the actions posed.
        AerialRig.brace(&sk, m)
        let work = Take(m).map { ["repair", "wrench", "goggles", "blueprint", "listen", "cooldown"].contains($0.name) ? $0.w : 0 } ?? 0
        // Open hands while the palm jets fire; a flat hand on the ground.
        let flat = max(palms, sat(Float(m.brace)))
        let curl = (0.20 + 0.40 * max(fit.power, work)) * (1 - 0.85 * flat)
        for i in 0..<2 {
            let hand: Bone = i == 0 ? .handL : .handR
            sk.attach(Part.knuckles[i], to: hand, at: V(0, -0.039, 0), rot: rx(-0.10 - curl * 0.85))
            sk.attach(Part.fingers[i], to: Part.knuckles[i], at: V(0, -0.018, 0), rot: rx(-0.12 - curl))
            sk.attach(Part.thumbs[i], to: hand, at: V(0.021, -0.017, 0), rot: ry(-0.5 * curl) * rz(0.4 * curl))
        }
        fittings(&sk, m, fit)
        AerialPortrait.followNeck(&sk)
        AerialRig.jointCloth(&sk, jet: true)
    }

    private func flying(_ sk: inout Skeleton, _ m: LiveMotion, _ power: Float) {
        let t = Float(m.seconds), w = ease(power * 2), cruise = sat(Float(m.speed) / 2.5)
        let climb = max(-1, min(1, Float(m.vertical) * 0.3))
        for side: Float in [-1, 1] {
            let b = AerialRig.limbs(side), hip = sk.origin(b.thigh)
            let lag = 0.014 * sin(t * 3.4 - side * 0.4)
            AerialRig.foot(&sk, side, hip + V(-0.15 - 0.07 * cruise + side * 0.035 + lag,
                                             side > 0 ? -0.255 : -0.29, side * 0.025), w,
                           pitch: -0.65, pole: V(1, 0.25, side * 0.3))
            let hand = side > 0 ? V(0.22, -0.075 + climb * 0.025, 0.06) : V(0.10, -0.19, -0.04)
            AerialRig.hand(&sk, side, sk.origin(b.arm) + hand, w,
                           pole: V(-0.4, -0.4, side), wrist: rz(-0.4))
        }
        sk.moveAll(turn: rz((-0.09 - 0.28 * cruise + 0.035 * climb) * w)
                       * rx(0.025 * sin(t * 2.1) * w), about: sk.origin(.pelvis))
        sk.swivel(.head, rz((0.08 + 0.19 * cruise) * w))
    }

    /// The palm jets hold the body: along the sides with the palms back
    /// while cruising, then down and out with the palms to the ground over
    /// a landing, the legs hanging together beneath.
    private func stabilise(_ sk: inout Skeleton, _ m: LiveMotion, _ palms: Float) {
        let w = ease(palms * 2.5), hover = sat((palms - 0.35) / 0.45)
        for side: Float in [-1, 1] {
            let b = AerialRig.limbs(side), shoulder = sk.origin(b.arm)
            let along = V(-0.13, -0.26, side * 0.085), out = V(0.035, -0.235, side * 0.175)
            AerialRig.hand(&sk, side, shoulder + mix3(along, out, hover), w,
                           pole: V(-0.4, 0.1, side), wrist: rx(.pi / 2))
            let hip = sk.origin(b.thigh), t = Float(m.seconds)
            AerialRig.foot(&sk, side, hip + V(-0.04 + 0.012 * sin(t * 3.1 + side), -0.405, side * 0.045),
                           hover * w, pitch: -0.4, pole: V(1, 0.1, side * 0.2))
        }
    }

    private func hover(_ sk: inout Skeleton, _ t: Take, _ fit: inout Fittings) {
        let on = t.during(0.1, 0.91, soft: 0.14), w = on * t.w
        fit.power = max(fit.power, 0.68 * w)
        for side: Float in [-1, 1] {
            let b = AerialRig.limbs(side)
            AerialRig.foot(&sk, side, sk.origin(b.thigh) + V(-0.07 + side * 0.04, -0.34, side * 0.01), w, pitch: -0.4)
            AerialRig.hand(&sk, side, sk.origin(b.arm) + V(0.16, -0.16, side * 0.07), w, pole: V(-0.3, -0.5, side))
        }
        sk.moveAll(by: V(0.025 * sin(t.t * 2.4) * w, (0.255 + 0.018 * sin(t.t * 5.2)) * w, 0),
                   turn: rz(-0.075 * w), about: sk.origin(.pelvis))
    }

    private func calibrate(_ sk: inout Skeleton, _ t: Take, _ fit: inout Fittings) {
        let on = t.during(0.11, 0.88, soft: 0.13), w = on * t.w, wave = sin(t.t * 4.2)
        fit.power = max(fit.power, 0.43 * w); fit.difference = 0.24 * wave * w; fit.bank = -0.18 * wave * w
        for side: Float in [-1, 1] {
            let b = AerialRig.limbs(side)
            AerialRig.hand(&sk, side, sk.origin(b.arm) + V(0.16, -0.06 + side * 0.045 * wave, side * 0.16),
                           w, wrist: rx(side * wave * 0.4))
            AerialRig.foot(&sk, side, sk.origin(b.thigh) + V(side * 0.04, -0.36, 0), w, pitch: -0.3)
        }
        sk.moveAll(by: V(0.06 * wave * w, (0.12 + 0.015 * cos(t.t * 8.4)) * w, 0),
                   turn: rx(0.10 * wave * w) * rz(0.12 * wave * w), about: sk.origin(.pelvis))
        sk.swivel(.head, rx(-0.16 * wave * w))
    }

    private func repair(_ sk: inout Skeleton, _ t: Take, _ fit: inout Fittings) {
        let show = t.during(0.04, 0.96, soft: 0.08) * t.w
        let work = t.during(0.2, 0.76, soft: 0.09) * t.w
        let at = V(0.35, 0.111, 0.035), click = sin(t.t * 11)
        sk.put(Part.device, at: at, scale: show)
        sk.put(Part.deviceFan, at: at + V(0.081, 0.019, 0), rot: rz(-.pi / 2) * ry(t.t * (2 + 5 * t.ramp(0.65, 0.85))), scale: show)
        let target = at + V(0.025, 0.10, 0.025)
        AerialRig.hand(&sk, 1, target + V(0.012 * click, 0.025, 0.035), work,
                       pole: V(0.6, -0.5, 1), wrist: rx(0.4 * click * work))
        AerialRig.hand(&sk, -1, at + V(0.05, 0.058, -0.05), work, pole: V(0.5, -0.4, -1), wrist: rz(0.8))
        sk.attach(Part.wrench, to: .handL, at: V(0, -0.046, 0), rot: rz(.pi * 0.85) * rx(0.3 * click), scale: V(repeating: show))
        fit.toolMoved = true
        let remove = t.during(0.31, 0.54, soft: 0.06)
        sk.put(Part.bolt, at: target + V(-0.02, 0.02 + 0.055 * remove, -0.025), rot: ry(t.t * 9), scale: remove * t.w)
        sparks(&sk, target, t.t, work * 0.65)
        let proud = t.during(0.82, 0.95)
        AerialRig.hand(&sk, 1, sk.origin(.armL) + V(0.12, 0.1, 0.12), proud * t.w, wrist: rz(-0.5))
        sk.swivel(.head, rz((-0.24 * work + 0.13 * proud) * t.w))
    }

    private func toss(_ sk: inout Skeleton, _ t: Take, _ fit: inout Fittings) {
        let hold = t.during(0.07, 0.94, soft: 0.1) * t.w
        let shoulder = sk.origin(.armL), at = shoulder + V(0.19, -0.08, 0.08)
        let u = sat((t.u - 0.29) / 0.43), flying = t.during(0.29, 0.72, soft: 0.025)
        let height = 0.23 * 4 * u * (1 - u)
        AerialRig.hand(&sk, 1, at + V(0, 0.018 * sin(t.t * 9) * (1 - flying), 0), hold, wrist: rz(-0.5))
        AerialRig.hand(&sk, -1, sk.origin(.armR) + V(-0.02, -0.23, -0.025), hold)
        let centre = mix3(sk.point(.handL, V(0, -0.035, 0)), at + V(0, height, 0), flying)
        sk.put(Part.wrench, at: centre, rot: sk.facingViewer * rz(-2 * .pi * u), scale: hold)
        fit.toolMoved = true
        sk.swivel(.head, rz((0.16 + height * 0.8) * hold))
    }

    private func goggles(_ sk: inout Skeleton, _ t: Take, _ fit: inout Fittings) {
        let off = t.during(0.17, 0.83, soft: 0.13), clean = t.during(0.34, 0.66), w = t.w
        let face = sk.point(.head, V(0.068, 0.066, 0))
        let centre = mix3(face, sk.point(.trunk, V(0.19, 0.18, 0.025)), off * w)
        AerialRig.hand(&sk, 1, centre + V(0.01, 0.025, 0.045), w, pole: V(0.3, -0.3, 1), wrist: rz(0.2))
        AerialRig.hand(&sk, -1, centre + V(0.015, -0.015 + 0.025 * sin(t.t * 16) * clean, -0.025), w,
                       pole: V(0.4, -0.4, -1), wrist: rx(0.3 * sin(t.t * 16) * clean))
        let r = Rotation(simd_slerp(simd_quatf(sk.turn(.head)), simd_quatf(ry(0.4) * rz(0.15)), off * w))
        sk.put(Part.goggles, at: centre, rot: r)
        sk.attach(Part.rag, to: .handR, at: V(0.008, -0.035, 0), rot: rx(0.8), scale: V(repeating: clean * w))
        fit.gogglesMoved = true
        sk.swivel(.head, rz(-0.12 * off * w))
    }

    /// With Tripo's helmet: a touch at its side brings a lit shield down
    /// over the visor with a flash; a look round through it, a wipe with
    /// the rag, and another touch sends it back up.
    private func shield(_ sk: inout Skeleton, _ t: Take, _ fit: inout Fittings) {
        guard let hinge = Self.visorHinge else { return }
        let w = t.w
        let press = max(t.during(0.08, 0.34, soft: 0.08), t.during(0.68, 0.9, soft: 0.08)) * w
        let click = t.during(0.2, 0.26, soft: 0.03) + t.during(0.74, 0.8, soft: 0.03)
        AerialRig.hand(&sk, 1, sk.point(.head, V(0.035 - 0.006 * click, -0.012, 0.098)), press,
                       pole: V(0.2, -0.6, 1), wrist: rz(0.35))
        let down = t.ramp(0.23, 0.31) * (1 - t.ramp(0.74, 0.82))
        let arrived = t.t - 0.31 * t.length
        let flash = arrived > 0 ? exp(-arrived * 5) * (1 - t.ramp(0.74, 0.82)) : 0
        // A look round through it, then a wipe.
        let scan = t.during(0.34, 0.5, soft: 0.05)
        let wipe = t.during(0.48, 0.66, soft: 0.06) * w
        let rub = sin(t.t * 15)
        AerialRig.hand(&sk, -1, sk.point(.head, V(0.165, -0.018 + 0.022 * rub * wipe, -0.01)), wipe,
                       pole: V(0.4, -0.4, -1), wrist: rx(0.3 * rub))
        sk.attach(Part.rag, to: .handR, at: V(0.008, -0.035, 0), rot: rx(0.8), scale: V(repeating: wipe))
        if down * w > 0.01 {
            sk.attach(Part.goggles, to: .head, at: hinge, rot: rz(0.45 * (1 - down)),
                      scale: V(1, max(0.02, down), 1) * sat(down * w * 4))
            sk.joints[Part.goggles.rawValue].origin.w = (0.5 + 1.7 * flash + 0.1 * sin(t.t * 9) * scan + 0.25 * wipe) * sat(w * 2)
        }
        fit.gogglesMoved = true
        sk.swivel(.head, ry(0.38 * sin((t.u - 0.34) / 0.16 * 2 * .pi) * scan * w) * rz(-0.08 * wipe))
    }

    private func blueprint(_ sk: inout Skeleton, _ t: Take) {
        let open = t.during(0.1, 0.91, soft: 0.13), w = open * t.w
        let centre = sk.point(.trunk, V(0.19, 0.16, 0)), right = sk.toScreenRight
        for side: Float in [-1, 1] {
            AerialRig.hand(&sk, side, centre + V(0, -0.055, side * 0.16), w,
                           pole: V(0.5, -0.4, side), wrist: rz(0.5))
        }
        for (i, bone) in Part.plan.enumerated() {
            let sign: Float = i == 0 ? -1 : 1
            let fold = sign * (1 - open) * 1.4
            sk.put(bone, at: centre + right * (sign * 0.083 * open), rot: sk.facingViewer * ry(fold) * rx(-0.18), scale: w)
        }
        let reading = t.during(0.25, 0.79) * t.w
        sk.swivel(.head, ry(0.14 * sin(t.t * 2.4) * reading) * rz(-0.22 * reading))
    }

    private func ignition(_ sk: inout Skeleton, _ t: Take, _ fit: inout Fittings) {
        let warm = t.during(0.12, 0.71, soft: 0.08), jump = t.during(0.36, 0.74, soft: 0.07)
        let kick = sin(.pi * sat((t.u - 0.34) / 0.42)), w = t.w
        fit.power = max(fit.power, (0.12 * warm + 0.84 * jump) * w)
        fit.difference = 0.23 * jump * sin(t.t * 16) * w
        for side: Float in [-1, 1] {
            let b = AerialRig.limbs(side)
            AerialRig.hand(&sk, side, sk.origin(b.arm) + V(0.09, 0.19 * jump - 0.12 * (1 - jump), side * 0.18), warm * w,
                           pole: V(-0.4, 0.1, side), wrist: rz(-0.5 * jump))
            AerialRig.foot(&sk, side, sk.origin(b.thigh) + V(side * 0.08, -0.34, 0), jump * w, pitch: -0.4)
        }
        sk.moveAll(by: V(-0.055 * kick * w, 0.19 * kick * w, 0), turn: rz(0.14 * kick * w), about: sk.origin(.pelvis))
        sparks(&sk, sk.point(.trunk, V(-0.10, 0.05, 0.13)), t.t, jump * w)
        sk.swivel(.head, rz(0.16 * jump * w))
    }

    private func salute(_ sk: inout Skeleton, _ t: Take, _ fit: inout Fittings) {
        let hello = t.during(0.12, 0.85, soft: 0.14) * t.w
        let shoulder = sk.origin(.armL), wave = sin(t.t * 9)
        AerialRig.hand(&sk, 1, shoulder + V(0.12, 0.17, 0.15), hello, pole: V(-0.4, 0, 1), wrist: rx(0.28 * wave))
        AerialRig.hand(&sk, -1, sk.point(.pelvis, V(0.04, 0.07, -0.10)), hello, pole: V(0.3, -0.2, -1))
        sk.attach(Part.wrench, to: .handL, at: V(0.005, -0.045, 0), rot: rz(.pi), scale: V(repeating: hello))
        fit.toolMoved = true
        sk.swivel(.head, rx(-0.12 * hello) * rz(0.06 * wave * hello))
    }

    private func listen(_ sk: inout Skeleton, _ t: Take) {
        let held = t.during(0.12, 0.87, soft: 0.14) * t.w
        let hearing = t.during(0.32, 0.72, soft: 0.08) * t.w
        let ear = sk.point(.head, V(0.015, 0.035, 0.12))
        AerialRig.hand(&sk, 1, ear, held, pole: V(-0.4, -0.3, 1), wrist: rz(0.5))
        sk.attach(Part.listener, to: .handL, at: V(0.005, -0.04, 0.005), rot: rz(0.8), scale: V(repeating: held))
        sk.attach(Part.listenerFan, to: Part.listener, at: V(0, 0.032, 0) * held,
                  rot: ry(t.t * 19 + 0.4 * sin(t.t * 8)), scale: V(repeating: held))
        let tap = sk.origin(Part.listener) + V(0.045, -0.035, -0.025)
        AerialRig.hand(&sk, -1, tap + V(0, 0.012 * sin(t.t * 13) * hearing, 0), held,
                       pole: V(0.4, -0.5, -1), wrist: rz(1.1))
        sk.swivel(.head, rx(-0.23 * hearing) * rz(0.07 * sin(t.t * 7) * hearing))
    }

    private func cooldown(_ sk: inout Skeleton, _ t: Take) {
        let rest = t.during(0.1, 0.91, soft: 0.14) * t.w
        let wipe = t.during(0.23, 0.69, soft: 0.1), cycle = sin(t.t * 5.6)
        let brow = sk.point(.head, V(0.075, 0.115, 0.035))
        let low = sk.point(.trunk, V(0.12, 0.11, 0.07))
        AerialRig.hand(&sk, 1, mix3(low, brow + V(0, 0, 0.028 * cycle), wipe), rest,
                       pole: V(0.3, -0.3, 1), wrist: rx(0.4 * cycle * wipe))
        AerialRig.hand(&sk, -1, sk.point(.pelvis, V(0.055, 0.05, -0.105)), rest, pole: V(0.3, -0.5, -1))
        sk.attach(Part.rag, to: .handL, at: V(0.005, -0.04, 0), rot: rx(0.8), scale: V(repeating: wipe * rest))
        sk.swivel(.head, rz((-0.08 + 0.025 * sin(t.t * 1.6)) * rest) * rx(-0.04 * wipe * rest))
    }

    private func sparks(_ sk: inout Skeleton, _ from: V, _ seconds: Float, _ amount: Float) {
        for (i, bone) in Part.sparks.enumerated() {
            let age = (seconds * 3.7 + Float(i) * 0.25).truncatingRemainder(dividingBy: 1)
            let a = Float(i) * 2.4 + seconds * 0.7
            let at = from + V(0.07 * age * cos(a), 0.055 * age - 0.13 * age * age, 0.065 * age * sin(a))
            sk.put(bone, at: at, rot: sk.facingViewer * rz(a + age * 8), scale: sin(.pi * age) * amount * 0.8)
        }
    }

    private func fittings(_ sk: inout Skeleton, _ m: LiveMotion, _ fit: Fittings) {
        let seconds = Float(m.seconds), power = sat(fit.power)
        for i in 0..<2 {
            let side: Float = i == 0 ? 1 : -1, pod = Part.pods[i]
            let level = sat(power + side * fit.difference)
            let demand = -Float(m.speed) * 0.025 + fit.bank + side * fit.difference * 0.35
            let burn = ease(level * 3.5)
            let deflect = max(-0.31, min(0.24, demand) - 0.088 * burn)
            // The workshop mounts are deliberately staggered: both exhaust
            // cores remain visible in a pure side view at desktop scale.
            let mount = V(i == 0 ? -0.075 : -0.155, i == 0 ? 0.222 : 0.240, side * 0.131)
            // Cant each live turbine outboard of its leg, especially in
            // flight when the heels trail behind the hips.
            sk.attach(pod, to: .trunk, at: mount, rot: rz(deflect) * rx(side * (0.08 - 0.216 * burn)))
            // A constant angular clock avoids jumps when thrust changes.
            // More thrust reveals a wider, brighter exhaust rather than
            // multiplying absolute time by a changing angular velocity.
            sk.attach(Part.fans[i], to: pod, at: V(0, 0.062, 0), rot: ry(side * seconds * 41))
            let flicker = 0.91 + 0.06 * sin(seconds * 63 + side) + 0.03 * sin(seconds * 97 - side)
            let length = (0.065 + 0.33 * level) * flicker
            let width = ease(level * 7) * (0.85 + level * 0.35)
            sk.attach(Part.flames[i], to: pod, at: V(0, -0.177, 0), scale: V(width, length, width))
            sk.attach(Part.cores[i], to: pod, at: V(0, -0.179, 0), scale: V(width, length, width))
        }
        for (i, bone) in Part.puffs.enumerated() {
            let age = (seconds * 2.1 + Float(i) / Float(Part.puffs.count)).truncatingRemainder(dividingBy: 1)
            let side: Float = i % 2 == 0 ? 1 : -1
            let pod = Part.pods[i % 2], nozzle = sk.point(pod, V(0, -0.177, 0))
            let exhaust = sk.turn(pod) * V(0, -1, 0)
            var at = nozzle + exhaust * (0.15 + 0.44 * age)
            at += V(-min(0.16, Float(m.speed) * 0.045) * age, 0, side * 0.035 * age)
            at.y = max(0.045, at.y)
            let size = (0.5 + age * 0.8) * sin(.pi * age) * power
            sk.put(bone, at: at, rot: ry(age * 4), scale: V(1.15, 0.72, 1.1) * size)
        }
        // The palm jets go out the moment a hand meets the ground.
        let palms = sat(Float(m.palmThrust)) * (1 - sat(Float(m.brace) * 3))
        for i in 0..<2 {
            let side: Float = i == 0 ? 1 : -1, hand: Bone = side > 0 ? .handL : .handR
            let flicker = 0.9 + 0.07 * sin(seconds * 71 + side * 2) + 0.03 * sin(seconds * 113 - side)
            let length = (0.03 + 0.21 * palms) * flicker
            let width = ease(palms * 6) * (0.6 + 0.4 * palms)
            if width < 0.001 {
                sk.hide(Part.palmJets[i])
            } else {
                sk.attach(Part.palmJets[i], to: hand, at: Self.palm + V(0, 0, 0.002 + 0.16 * length),
                          rot: rx(-.pi / 2), scale: V(width, length, width))
            }
        }
        // Dust thrown out along the ground by a braced landing.
        let age = Float(m.braceAge)
        if m.brace > 0.01, age > 0, power < 0.3 {
            let burst = 1 - (1 - sat(age / 0.6)) * (1 - sat(age / 0.6))
            let fade = sin(.pi * sat(age / 0.95))
            for (i, bone) in Part.puffs.enumerated() {
                let side: Float = i % 2 == 0 ? 1 : -1, k = Float(i / 2)
                let reach = 0.09 + 0.06 * k + 0.3 * burst
                let at = V(side * reach + 0.03, 0.02 + 0.03 * k * burst, (k - 1) * 0.07)
                sk.put(bone, at: at, rot: ry(1.3 * k + side), scale: V(1.4, 0.6, 1.2) * (0.6 + 0.25 * k) * fade)
            }
        }
        if !fit.toolMoved {
            sk.attach(Part.wrench, to: .pelvis, at: V(-0.018, -0.045, -0.116), rot: rz(-0.15) * rx(-0.12))
        }
        if !fit.gogglesMoved, Self.visorHinge == nil { sk.attach(Part.goggles, to: .head, at: V(0.068, 0.066, 0)) }
        let blink = AerialRig.blink(seconds, salt: 2.1)
        for (i, bone) in Part.lids.enumerated() {
            sk.attach(bone, to: .head, at: AerialPortrait.lid(i == 0 ? 1 : -1, .jet), scale: V(1, blink, 1) * sat(blink * 12))
        }
        sk.attach(Part.needle, to: .trunk, at: V(0.085, 0.201, 0.022),
                  rot: rx(-1.0 + power * 2.1 + 0.025 * sin(seconds * 12)))
        for (i, bone) in Part.tabs.enumerated() {
            let side: Float = i == 0 ? -1 : 1
            sk.attach(bone, to: .pelvis, at: V(-0.035, 0.025, side * 0.099),
                      rot: rz(-0.15 - 0.35 * power + (0.06 + 0.09 * power) * sin(seconds * 4.5 - side)) * rx(side * 0.12))
        }
    }
}
