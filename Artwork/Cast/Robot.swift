import CoreGraphics
import Foundation
import LoopCore
import simd

/// The robot: what it has besides the rig it shares, and how each of its
/// turns (LoopCore/Antics/Robot.swift) looks. See Cast.swift.
///
/// Its rig is `Biped`, but nothing of the rig's photographic body is kept:
/// every part is made again here as enamelled shells over dark joints, so
/// that it is crisp from every side. The spare bones carry its lights (which
/// are dimmed and lit through their brightness) and the props of its turns.
struct RobotCast: CastMember {
    // MARK: Paint

    private enum Ink: Int {
        case shell, shade, dark, steel, accent, visor, cyan, amber
        case red, green, smoke, white, rubber, gunmetal, ice, glare
    }
    private static let inks = Swatches([
        0xCECABF, 0xAFABA1, 0x2A2E35, 0x8E96A1, 0xF0861C, 0x07090D, 0x4FE9FF, 0xFFB81F,
        0xFF3A2C, 0x74FF62, 0x9FA1A6, 0xFFFFFF, 0x14161A, 0x4B515B, 0xD9FCFF, 0xFFF0B4,
    ])

    private func individualityBasePages() -> [CGImage] { [Self.inks.page()].compactMap { $0 } }

    // MARK: Bones of its own

    private enum Part {
        static let eyeL = Bone.prop0, eyeR = Bone.prop1
        static let glad = Bone.prop2, alarm = Bone.prop3, cross = Bone.prop4
        static let ears = Bone.prop5, antenna = Bone.prop6, core = Bone.prop7, meter = Bone.prop8
        static let sparks: [Bone] = [.prop9, .prop10, .prop11, .prop12]
        static let puffs: [Bone] = [.prop13, .prop14, .prop15]
        static let beam = Bone.prop16, digit = Bone.prop17, tubeA = Bone.prop18, tubeB = Bone.prop19
    }

    /// Places on the head, from the base of the skull.
    private enum Face {
        static let visorAt = V(0.031, 0.06, 0), visorRadii = V(0.071, 0.055, 0.0695)
        static let eyeLine: Float = 0.07
        /// A point on the visor, by its angle round from straight ahead and up.
        static func on(_ around: Float, _ up: Float, out: Float = 0) -> V {
            let d = V(cos(up) * cos(around), sin(up), cos(up) * sin(around))
            return visorAt + visorRadii * d + simd_normalize(d / visorRadii) * out
        }
        static func axes(_ around: Float, _ up: Float) -> Rotation {
            let d = V(cos(up) * cos(around), sin(up), cos(up) * sin(around))
            let n = simd_normalize(d / visorRadii)
            let y = simd_normalize(up3 - simd_dot(up3, n) * n)
            return Rotation(columns: (n, y, simd_cross(n, y)))
        }
        static let eyeAround: Float = 0.64, eyeUp: Float = 0.14
        static let antennaAt = V(-0.052, 0.138, 0)
    }

    /// Where the meter on the chest and on the pack begins, on the trunk.
    private static let meterFoot: Float = 0.187
    /// Where the scanning beam comes out of the visor, between the eyes.
    private static var beamAt: V {
        guard let face = model else { return Face.on(0, Face.eyeUp, out: 0.004) }
        return face.centre + simd_normalize(face.line - face.centre) * (face.radius + 0.004)
    }

    // MARK: Tripo's robot

    /// Tripo's robot keeps its own visor and eyes. The eyes are lifted off
    /// the visor onto the eye bones, so that they blink and look about as
    /// the code robot's do, and the other faces are drawn on the visor in
    /// their place. Everything here is in the head's axes as the rig stands.
    private struct ModelFace {
        /// The middle of each eye (near, far) and which way it faces.
        var eyes: [V], facing: [V]
        /// The visor, as part of a ball through both eyes.
        var centre: V, radius: Float
        /// Between the eyes: what the other faces hang from.
        var line: V { (eyes[0] + eyes[1]) / 2 }
        /// A point on the visor from an eye, `across` toward the near side
        /// and `up`, `out` off it.
        func on(_ eye: Int, _ across: Float, _ up: Float, out: Float = 0) -> V {
            let (u, v) = axes(eye)
            return centre + simd_normalize(eyes[eye] + u * across + v * up - centre) * (radius + out)
        }
        /// Across (toward the near side) and up the visor at an eye.
        func axes(_ eye: Int) -> (V, V) {
            let n = facing[eye]
            let v = simd_normalize(up3 - simd_dot(up3, n) * n)
            return (simd_normalize(simd_cross(n, v)), v)
        }
        /// Turned about the ball: round toward the near side, and up.
        func turn(_ round: Float, _ up: Float) -> Rotation {
            Rotation(columns: (V(cos(round), 0, sin(round)), up3, V(-sin(round), 0, cos(round)))) * rz(up)
        }
    }
    private static let model: ModelFace? = {
        guard let whole = CastFigure.whole(.robot) else { return nil }
        let rest = Biped(.robot).pose(LiveMotion(), view: .wall)
        func eye(_ near: Bool) -> (centre: V, normal: V, low: V, high: V)? {
            CastFigure.spot(whole, rest: rest, bone: .head) { i, p in whole.finish[i].y >= 2 && (p.z > 0) == near }
        }
        guard let near = eye(true), let far = eye(false), abs(near.normal.z - far.normal.z) > 0.1 else { return nil }
        // The ball whose surface faces each eye's way where the eye is.
        let radius = (near.centre.z - far.centre.z) / (near.normal.z - far.normal.z)
        guard radius > 0.03, radius < 0.4 else { return nil }
        let centre = (near.centre - near.normal * radius + far.centre - far.normal * radius) / 2
        return ModelFace(eyes: [near.centre, far.centre], facing: [near.normal, far.normal], centre: centre,
                         radius: radius)
    }()
    /// On the chest of Tripo's robot, as the rig stands (measured on the
    /// model): the lamp under the dark slot, and where the meter in the
    /// slot begins and how long it is.
    private static let modelCore = V(0.0945, 0.171, 0), modelCoreFacing = V(0.97, -0.24, 0)
    private static let modelMeter = V(0.0885, 0.208, -0.022), modelMeterLength: Float = 0.058

    /// What the code robot's lamps become on Tripo's: its eyes on the eye
    /// bones with the visor drawn again over where they were (on the ears'
    /// bone, which has nothing else on it), the other faces in its cyan,
    /// a lamp in the chest and a meter in the slot above it.
    private func lamps(_ mesh: inout Skin, _ whole: CastFigure.Whole, _ face: ModelFace, paint: Int) {
        let rest = Biped(.robot).pose(LiveMotion(), view: .wall)
        guard let place = CastFigure.place(whole, rest: rest), let head = place[.head] else { return }
        func ink(_ i: Ink, gloss: Float = 0, glow: Float = 0) -> Paint {
            Self.inks.paint(i.rawValue, on: paint, gloss: gloss, glow: glow)
        }
        let cyan = ink(.cyan, glow: 1), green = ink(.green, glow: 1)
        let glass = ink(.visor, gloss: 0.9).finished(.glass), gunmetal = ink(.gunmetal, gloss: 0.55).finished(.metal)
        func lit(_ i: Int) -> Bool { whole.finish[i].y >= 2 }
        func near(_ i: Int) -> Bool { head.bind.local(whole.model.positions[i]).z > 0 }
        CastFigure.copy(&mesh, whole, place: place, from: .head, onto: Part.ears, lift: 0.0012, paint: glass, keep: lit)
        for (k, eye) in [Part.eyeL, Part.eyeR].enumerated() {
            CastFigure.copy(&mesh, whole, place: place, from: .head, onto: eye, origin: face.eyes[k], lift: 0.0026) {
                lit($0) && near($0) == (k == 0)
            }
        }
        let line = face.line
        for k in 0..<2 {
            func at(_ across: Float, _ up: Float) -> V { face.on(k, across, up, out: 0.003) - line }
            // Glad: two arches.
            let arch: [(Float, Float)] = [(-0.015, -0.007), (-0.0105, 0.005), (0, 0.0105), (0.0105, 0.005), (0.015, -0.007)]
            for j in 0..<arch.count - 1 {
                mesh.rod(Part.glad, cyan, from: at(arch[j].0, arch[j].1), to: at(arch[j + 1].0, arch[j + 1].1),
                         radius: 0.0032, sides: 6)
            }
            // Out of order: two crosses.
            mesh.rod(Part.cross, cyan, from: at(-0.011, -0.011), to: at(0.011, 0.011), radius: 0.003, sides: 6)
            mesh.rod(Part.cross, cyan, from: at(-0.011, 0.011), to: at(0.011, -0.011), radius: 0.003, sides: 6)
            // Alarmed: wide open.
            let (u, v) = face.axes(k), n = simd_normalize(face.on(k, 0, 0) - face.centre)
            mesh.ball(Part.alarm, cyan, at: face.on(k, 0, 0, out: 0.0015) - line, radii: V(0.0025, 0.021, 0.015),
                      rot: Rotation(columns: (n, simd_normalize(v - simd_dot(v, n) * n), u)), rings: 8, sides: 16)
        }
        // The lamp in the chest: a rim, a glass and a light behind it.
        let facing = simd_normalize(Self.modelCoreFacing)
        let lamp = Skeleton.swing(from: V(1, 0, 0), to: facing) * rz(-.pi / 2)
        let core = Self.modelCore
        mesh.hoop(Part.core, gunmetal, at: core, rot: lamp, radius: 0.0108, thick: 0.0018, sides: 28)
        mesh.hoop(Part.core, ink(.cyan, glow: 0.42), at: core + facing * 0.0008, rot: lamp, radius: 0.0088,
                  thick: 0.0014, sides: 28, around: 6)
        mesh.ball(Part.core, glass, at: core, radii: V(0.0034, 0.0086, 0.0086),
                  rot: Skeleton.swing(from: V(1, 0, 0), to: facing), rings: 12, sides: 24)
        mesh.ball(Part.core, ink(.cyan, glow: 0.3), at: core + facing * 0.0025, radii: V(0.0012, 0.0042, 0.0042),
                  rot: Skeleton.swing(from: V(1, 0, 0), to: facing), rings: 8, sides: 16)
        // The meter: four bars along the slot, from where it begins.
        let bar = Self.modelMeterLength / 4
        for j in 0..<4 {
            mesh.box(Part.meter, green, at: V(0, 0, bar * (Float(j) + 0.5)), size: V(0.003, 0.0085, bar * 0.8))
        }
    }

    // MARK: Building

    /// With Tripo's robot (CastFigure) the rig takes the model's shoulders and head.
    func tune(_ study: inout Biped.Study) { CastFigure.tune(&study, .robot) }

    func build(_ mesh: inout Skin, paint: Int) {
        guard mesh.textile.swatches.count > paint else { return }
        if let whole = CastFigure.whole(.robot) {
            props(&mesh, paint: paint)
            if let face = Self.model { lamps(&mesh, whole, face, paint: paint) }
            buildIndividuality(&mesh, page: paint + 1)
            CastFigure.dress(&mesh, whole, rest: Biped(.robot).pose(LiveMotion(), view: .wall))
            return
        }
        func ink(_ i: Ink, gloss: Float = 0, glow: Float = 0, light: Float = 1) -> Paint {
            let kind: Paint.Material = switch i {
            case .shell, .shade, .accent: .enamel
            case .steel, .gunmetal: .metal
            case .visor: .glass
            case .rubber, .dark: .rubber
            default: .plain
            }
            return Self.inks.paint(i.rawValue, on: paint, gloss: gloss, glow: glow, light: light).finished(kind)
        }
        let shell = ink(.shell, gloss: 0.62), shade = ink(.shade, gloss: 0.5), dark = ink(.dark, gloss: 0.3)
        let steel = ink(.steel, gloss: 0.8), accent = ink(.accent, gloss: 0.45), glass = ink(.visor, gloss: 1)
        let rubber = ink(.rubber, gloss: 0.12), gunmetal = ink(.gunmetal, gloss: 0.55)
        let housing = RobotHardware.enamel(paint + 2)
        let cyan = ink(.cyan, glow: 1), amber = ink(.amber, glow: 1), red = ink(.red, glow: 1)
        let green = ink(.green, glow: 1), ice = ink(.ice, glow: 1), glare = ink(.glare, glow: 1)

        mesh.remove([
            .head, .neck, .trunk, .pelvis, .armL, .armR, .elbowL, .elbowR, .handL, .handR, .thighL, .thighR, .calfL,
            .calfR, .footL, .footR,
        ])
        let alongZ = rx(.pi / 2), alongX = rz(-.pi / 2)

        // Head: a helmet, a visor let into its front, a crest and two ears.
        RobotHardware.casing(&mesh,.head,housing,at:V(-0.012,0.073,0),radii:V(0.091,0.079,0.077))
        mesh.ball(.head, glass, at: Face.visorAt, radii: Face.visorRadii, rings: 24, sides: 44)
        mesh.ball(.head, accent, at: V(-0.013, 0.074, 0), radii: V(0.0945, 0.0845, 0.013), rings: 12, sides: 28)
        mesh.drum(.head, dark, at: V(0.004, -0.012, 0), rot: eye3, radius: 0.04, length: 0.02, sides: 16)
        for z: Float in [1, -1] {
            let out = alongZ * (z > 0 ? eye3 : rx(.pi))
            mesh.drum(.head, dark, at: V(-0.014, 0.066, z * 0.068), rot: out, radius: 0.038, length: 0.017, sides: 20)
            mesh.drum(.head, steel, at: V(-0.014, 0.066, z * 0.085), rot: out, radius: 0.013, length: 0.007, sides: 12)
            mesh.hoop(Part.ears, cyan, at: V(-0.014, 0.066, z * 0.0855), rot: out, radius: 0.025, thick: 0.0065)
        }

        // Eyes, each on a bone of its own at its place on the visor.
        for eye in [Part.eyeL, Part.eyeR] {
            mesh.drum(eye,gunmetal,at:V(-0.003,0,0),rot:alongX,radius:0.017,length:0.007,sides:28)
            mesh.hoop(eye,ink(.cyan,glow:0.38),at:V(0.0042,0,0),rot:alongX,radius:0.0116,thick:0.0021,sides:28,around:6)
            mesh.ball(eye,glass,at:V(0.005,0,0),radii:V(0.0035,0.0108,0.0108),rings:12,sides:24)
            mesh.ball(eye,ink(.cyan,glow:0.18),at:V(0.006,0,0),radii:V(0.0012,0.005,0.005),rings:8,sides:18)
            mesh.ball(eye,ice,at:V(0.007,0.004,-0.003),radii:V(0.0007,0.0018,0.0018),rings:5,sides:10)
        }
        // The other faces it can make: both eyes on one bone at the eye line.
        let line = V(0, Face.eyeLine, 0)
        for z: Float in [1, -1] {
            let a = Face.eyeAround * z, u = Face.eyeUp
            func at(_ da: Float, _ du: Float) -> V { Face.on(a + da * z, u + du, out: 0.002) - line }
            // Glad: two arches.
            let arch: [(Float, Float)] = [(-0.2, -0.13), (-0.12, 0.1), (0, 0.19), (0.12, 0.1), (0.2, -0.13)]
            for k in 0..<arch.count - 1 {
                mesh.rod(
                    Part.glad, cyan, from: at(arch[k].0, arch[k].1), to: at(arch[k + 1].0, arch[k + 1].1),
                    radius: 0.0065, sides: 6)
            }
            // Out of order: two crosses.
            mesh.rod(Part.cross, amber, from: at(-0.17, -0.2), to: at(0.17, 0.2), radius: 0.006, sides: 6)
            mesh.rod(Part.cross, amber, from: at(-0.17, 0.2), to: at(0.17, -0.2), radius: 0.006, sides: 6)
            // Alarmed: wide and red.
            mesh.ball(
                Part.alarm, red, at: Face.on(a, u, out: 0.001) - line, radii: V(0.0055, 0.025, 0.017),
                rot: Face.axes(a, u), rings: 8, sides: 14)
        }
        // A beacon that comes up out of the crown with the red eyes.
        mesh.ball(Part.alarm, red, at: V(0.004, 0.166, 0) - line, radii: V(0.031, 0.029, 0.031), rings: 8, sides: 14)
        mesh.ball(Part.alarm, glare, at: V(0.012, 0.176, 0) - line, radii: V(0.016, 0.014, 0.016), rings: 6, sides: 10)

        // Antenna: a spring of a mast with a lamp on it.
        mesh.ball(Part.antenna, dark, at: .zero, radii: V(0.013, 0.009, 0.013), rings: 6, sides: 10)
        mesh.rod(Part.antenna, steel, from: .zero, to: V(0, 0.072, 0), radius: 0.0038, sides: 6)
        mesh.ball(Part.antenna, amber, at: V(0, 0.082, 0), radii: V(repeating: 0.0145), rings: 8, sides: 12)
        mesh.ball(Part.antenna, glare, at: V(0, 0.083, 0), radii: V(repeating: 0.0088), rings: 6, sides: 10)
        for z: Float in [1, -1] {
            mesh.ball(Part.antenna, glare, at: V(0, 0.083, z * 0.0075), radii: V(repeating: 0.0082), rings: 6, sides: 10)
        }

        // Bearing at the base of the tilting head. The nested shaft
        // remains visible when the robot lifts its head to look around.
        mesh.drum(.head, gunmetal, at: V(0,-0.023,0), radius: 0.033, length: 0.017, sides: 28)
        mesh.hoop(.head, steel, at: V(0,-0.017,0), radius: 0.035, thick: 0.003, sides: 24)
        // Neck: a ribbed column.
        mesh.drum(.neck, dark, at: V(0, -0.119, 0), radius: 0.026, length: 0.125, sides: 14)
        for y: Float in [-0.012, -0.036, -0.06] {
            mesh.hoop(.neck, steel, at: V(0, y, 0), radius: 0.027, thick: 0.006, sides: 14, around: 6)
        }

        // Trunk: a ribbed waist, a chest, a pack on the back.
        var ribs = [(y: Float, r: Float)]()
        for k in 0...10 {
            let y = -0.02 + Float(k) * 0.0145
            ribs.append((y, k % 2 == 0 ? 0.044 : 0.05))
        }
        mesh.lathe(.trunk, dark, profile: ribs, squash: 1.22, sides: 18)
        RobotHardware.casing(&mesh,.trunk,housing,at:V(0.004,0.203,0),radii:V(0.074,0.086,0.081))
        mesh.block(.trunk, shade, at: V(0.006, 0.128, 0), radii: V(0.06, 0.03, 0.068), square: 1.8, rings: 8, sides: 20)
        mesh.block(.trunk, shade, at: V(-0.084, 0.208, 0), radii: V(0.04, 0.074, 0.061), square: 2.2, rings: 10, sides: 20)
        mesh.block(.trunk, dark, at: V(-0.120,0.206,0),
            radii: V(0.006,0.046,0.035), square: 2.5, rings: 16, sides: 26)
        for i in 0..<8 {
            let y = 0.171 + Float(i) * 0.0097
            mesh.box(.trunk, steel, at: V(-0.125, y, 0), size: V(0.006, 0.0037, 0.063), rot: rz(-0.36))
        }
        mesh.rod(.trunk, accent, from: V(-0.09, 0.287, -0.034), to: V(-0.09, 0.287, 0.034), radius: 0.008, sides: 8)
        mesh.rod(.trunk, dark, from: V(0.002, 0.238, -0.1), to: V(0.002, 0.238, 0.1), radius: 0.025, sides: 12)
        mesh.drum(.trunk, dark, at: V(0.014, 0.280, 0), radius: 0.043, length: 0.027, sides: 24)
        mesh.hoop(.trunk, steel, at: V(0.014,0.302,0), radius: 0.0415, thick: 0.0025, sides: 24)
        mesh.hoop(.trunk, accent, at: V(0.014, 0.297, 0), radius: 0.039, thick: 0.006, sides: 18, around: 6)
        // The lamp in the chest and the meter either side of it and on the pack.
        mesh.drum(.trunk, dark, at: V(0.072, 0.213, 0), rot: alongX, radius: 0.031, length: 0.0085, sides: 20)
        mesh.hoop(Part.core,ink(.cyan,glow:0.42),at:V(0.083,0.213,0),rot:alongX,radius:0.018,thick:0.0022,sides:36,around:6)
        mesh.ball(Part.core,glass,at:V(0.083,0.213,0),radii:V(0.006,0.018,0.018),rings:14,sides:28)
        mesh.ball(Part.core,ink(.cyan,glow:0.22),at:V(0.088,0.213,0),radii:V(0.0015,0.007,0.007),rings:8,sides:16)
        // The fittings share the shell's curved surface. Recess the
        // gauges in one removable panel and seat its fasteners through it.
        let socket = ink(.rubber, gloss: 0.05)
        mesh.block(.trunk, shade, at: V(0.062, 0.209, 0),
            radii: V(0.0165, 0.067, 0.071), square: 2.2, rings: 20, sides: 38)
        mesh.block(.trunk, shell, at: V(0.067, 0.211, 0),
            radii: V(0.0117, 0.064, 0.068), square: 2.5, rings: 20, sides: 38)
        for z: Float in [1, -1] {
            for y: Float in [0.156, 0.267] {
                let seat = V(0.069, y, z * 0.052)
                mesh.drum(.trunk, gunmetal, at: seat, rot: alongX, radius: 0.0057, length: 0.009, sides: 16)
                mesh.drum(.trunk, steel, at: seat + V(0.009,0,0), rot: alongX, radius: 0.0042, length: 0.001, sides: 10)
                mesh.drum(.trunk, socket, at: seat + V(0.010,0,0), rot: alongX, radius: 0.002, length: 0.0008, sides: 6)
            }
            // Wrap the pack rails round the side of the air intake.
            mesh.rod(.trunk, gunmetal, from: V(-0.116, 0.157, z * 0.040),
                to: V(-0.116, 0.26, z * 0.040), radius: 0.0042, sides: 10)
            for y: Float in [0.163, 0.254] {
                mesh.drum(.trunk, steel, at: V(-0.108, y, z * 0.040), rot: rz(.pi / 2),
                    radius: 0.005, length: 0.016, sides: 12)
            }
        }
        for k in -2...2 {
            let z = Float(k) * 0.009
            mesh.box(.trunk, socket, at: V(0.078, 0.162, z), size: V(0.0035,0.014,0.004))
        }
        let foot = Self.meterFoot
        for z: Float in [1, -1] {
            mesh.block(.trunk, dark, at: V(0.074, 0.212, z * 0.052),
                radii: V(0.006, 0.048, 0.0135), square: 3.2, rings: 16, sides: 22)
            mesh.box(Part.core, amber, at: V(0.0775, 0.176, z * 0.052), size: V(0.008, 0.017, 0.017))
            mesh.box(Part.meter, green, at: V(0.0775, 0.034, z * 0.052), size: V(0.008, 0.068, 0.017))
            mesh.box(.trunk, dark, at: V(-0.084, 0.212, z * 0.0595), size: V(0.036, 0.096, 0.006))
            mesh.box(Part.core, amber, at: V(-0.084, 0.176, z * 0.061), size: V(0.024, 0.017, 0.006))
            mesh.box(Part.meter, green, at: V(-0.084, 0.034, z * 0.061), size: V(0.024, 0.068, 0.006))
            for k in 0..<4 {
                let y = foot - 0.0015 + Float(k) * 0.0227
                mesh.box(.trunk, dark, at: V(0.0795, y, z * 0.052), size: V(0.006, 0.0045, 0.019))
                mesh.box(.trunk, dark, at: V(-0.084, y, z * 0.0625), size: V(0.026, 0.0045, 0.005))
            }
            // Two stripes on each shoulder of the chest.
            for k in 0..<2 {
                mesh.box(
                    .trunk, accent, at: V(0.076, 0.273 - Float(k) * 0.007, z * 0.029),
                    size: V(0.006, 0.003, 0.021), rot: rz(-0.3))
            }
        }

        // Hips.
        mesh.block(.pelvis, shell, at: V(0, -0.012, 0), radii: V(0.054, 0.045, 0.078), square: 2, rings: 10, sides: 22)
        mesh.drum(.pelvis, dark, at: V(0, 0.026, 0), radius: 0.052, length: 0.012, sides: 18)
        mesh.block(.pelvis, gunmetal, at: V(0.049, -0.006, 0), radii: V(0.008, 0.017, 0.03), square: 2, rings: 6, sides: 12)

        props(&mesh, paint: paint)

        for near in [true, false] {
            let z: Float = near ? 1 : -1
            let out = alongZ * (near ? eye3 : rx(.pi))
            let upper: Bone = near ? .armL : .armR, fore: Bone = near ? .elbowL : .elbowR
            let hand: Bone = near ? .handL : .handR
            // Seal the rotating shoulder against the axle in the chest.
            mesh.drum(upper, gunmetal, at: V(0,0,-z * 0.047), rot: out, radius: 0.024, length: 0.052, sides: 20)
            mesh.hoop(upper, steel, at: V(0,0,-z * 0.031), rot: out, radius: 0.025, thick: 0.003)
            mesh.hoop(upper, rubber, at: V(0,0,-z * 0.036), rot: out, radius: 0.024, thick: 0.0025)
            // Shoulder ball under a cap, and the upper arm.
            mesh.ball(upper, dark, radii: V(repeating: 0.036), rings: 10, sides: 16)
            RobotHardware.casing(&mesh,upper,housing,at:V(0,0.012,z*0.012),radii:V(0.044,0.032,0.036))
            mesh.drum(upper, gunmetal, at: V(0,0.010,z * 0.030), rot: out, radius: 0.023, length: 0.018, sides: 28)
            mesh.hoop(upper, accent, at: V(0,0.010,z * 0.048), rot: out, radius: 0.020, thick: 0.0025, sides: 28)
            mesh.drum(upper, steel, at: V(0,0.010,z * 0.048), rot: out, radius: 0.013, length: 0.002, sides: 20)
            mesh.drum(upper, dark, at: V(0,0.010,z * 0.050), rot: out, radius: 0.007, length: 0.001, sides: 6)
            mesh.hoop(upper, gunmetal, at: V(0,-0.053,0), radius: 0.0295, thick: 0.0026)
            mesh.hoop(upper, steel, at: V(0,-0.131,0), radius: 0.027, thick: 0.0025)
            mesh.lathe(
                upper, shell,
                profile: [(-0.146, 0.0001), (-0.146, 0.022), (-0.14, 0.027), (-0.05, 0.031), (-0.038, 0.027), (-0.038, 0.0001)],
                squash: 0.94, sides: 14)
            // Elbow: a drum across with a bolt at each end; a forearm that widens to the cuff.
            mesh.drum(fore, dark, at: V(0, 0, -0.033), rot: alongZ, radius: 0.029, length: 0.066, sides: 16)
            mesh.drum(fore, steel, at: V(0, 0, 0.033), rot: alongZ, radius: 0.013, length: 0.005, sides: 6)
            mesh.drum(fore, steel, at: V(0, 0, -0.033), rot: alongZ * rx(.pi), radius: 0.013, length: 0.005, sides: 6)
            mesh.lathe(
                fore, shell,
                profile: [(-0.146, 0.0001), (-0.146, 0.03), (-0.14, 0.035), (-0.12, 0.036), (-0.04, 0.025), (-0.03, 0.02), (-0.03, 0.0001)],
                squash: 0.92, sides: 14)
            mesh.drum(fore, accent, at: V(0, -0.127, 0), radius: 0.0372, length: 0.011, squash: 0.92, sides: 14)
            mesh.drum(fore, dark, at: V(0, -0.166, 0), radius: 0.021, length: 0.024, sides: 12)
            // Hand: a palm and three hooked fingers.
            mesh.block(hand, gunmetal, at: V(0, -0.016, 0), radii: V(0.022, 0.017, 0.018), square: 1.6, rings: 8, sides: 14)
            for turn: Float in [0, 2.3, -2.3] {
                let d = V(cos(turn), 0, sin(turn) * z)
                let a = d * 0.015 + V(0, -0.028, 0), b = d * 0.028 + V(0, -0.052, 0), c = d * 0.014 + V(0, -0.078, 0)
                mesh.rod(hand, steel, from: a, to: b, radius: 0.0085, sides: 6)
                mesh.rod(hand, steel, from: b, to: c, radius: 0.008, end: 0.006, sides: 6)
            }

            let thigh: Bone = near ? .thighL : .thighR, shin: Bone = near ? .calfL : .calfR
            let shoe: Bone = near ? .footL : .footR
            // Hip ball and thigh.
            mesh.ball(thigh, dark, radii: V(repeating: 0.041), rings: 10, sides: 16)
            mesh.lathe(
                thigh, shell,
                profile: [(-0.2, 0.0001), (-0.2, 0.029), (-0.19, 0.035), (-0.07, 0.045), (-0.04, 0.041), (-0.033, 0.034), (-0.033, 0.0001)],
                squash: 0.96, sides: 16)
            mesh.drum(thigh, accent, at: V(0, -0.182, 0), radius: 0.0372, length: 0.01, squash: 0.96, sides: 16)
            // Knee: a drum across with a bolt, a guard in front, a shin that flares to the boot.
            mesh.drum(shin, dark, at: V(0, 0, -0.04), rot: alongZ, radius: 0.035, length: 0.08, sides: 16)
            mesh.drum(shin, steel, at: V(0, 0, z * 0.04), rot: out, radius: 0.017, length: 0.007, sides: 6)
            RobotHardware.casing(&mesh,shin,housing,at:V(0.027,-0.004,0),radii:V(0.020,0.036,0.030))
            mesh.lathe(
                shin, shell,
                profile: [(-0.198, 0.0001), (-0.198, 0.036), (-0.188, 0.043), (-0.16, 0.043), (-0.06, 0.031), (-0.04, 0.027), (-0.04, 0.0001)],
                squash: 0.95, sides: 16)
            // Boot: an ankle ball, an upper, a toe cap and a sole.
            mesh.ball(shoe, dark, radii: V(repeating: 0.029), rings: 8, sides: 14)
            mesh.block(shoe, shell, at: V(0.022, -0.052, 0), radii: V(0.076, 0.034, 0.041), square: 1.9, rings: 10, sides: 20)
            mesh.block(shoe, shell, at: V(-0.006, -0.034, 0), radii: V(0.042, 0.032, 0.037), square: 1.7, rings: 8, sides: 16)
            mesh.block(shoe, gunmetal, at: V(0.088, -0.056, 0), radii: V(0.034, 0.03, 0.0425), square: 1.7, rings: 8, sides: 16)
            mesh.block(shoe, accent, at: V(0.05, -0.046, 0), radii: V(0.009, 0.029, 0.0425), square: 1.6, rings: 6, sides: 14)
            mesh.block(shoe, rubber, at: V(0.034, -0.083, 0), radii: V(0.092, 0.014, 0.045), square: 2.4, rings: 6, sides: 20)
        }
    
        hardware(&mesh, metal: gunmetal, seal: rubber, steel: steel, orange: accent)
        RobotHardware.fittings(&mesh,page:paint+2,dark:rubber,orange:accent)
        buildIndividuality(&mesh, page: paint + 1)
    }

    /// Recessed bearings and wiring stay on the rotating housings. Shafts
    /// continue through the clearances between the caps and the shell.
    private func hardware(
        _ mesh: inout Skin, metal: Paint, seal: Paint, steel: Paint, orange: Paint
    ) {
        let forward = rz(-.pi / 2)
        let pin = V(0.079, 0.213, 0)
        mesh.hoop(.trunk, metal, at: pin, rot: forward, radius: 0.028, thick: 0.003, sides: 28)
        mesh.hoop(.trunk, steel, at: pin + V(0.001, 0, 0), rot: forward, radius: 0.024, thick: 0.001, sides: 28)
        for k in 0..<5 {
            let y = Float(k) * 0.0145 + 0.044
            mesh.hoop(.trunk, (k == 0 || k == 4) ? metal : seal, at: V(0, y, 0),
                radius: 0.049, thick: 0.0024, sides: 16, around: 5)
        }
        for sign: Float in [-1, 1] {
            let side = rx(sign * .pi / 2)
            let ear = V(-0.014, 0.066, sign * 0.086)
            mesh.hoop(.head, steel, at: ear, rot: side, radius: 0.034, thick: 0.002, sides: 30)
            mesh.drum(.head, seal, at: ear + V(0, 0, sign * 0.006), rot: side, radius: 0.008,
                length: 0.002, sides: 6)
            for k in 0..<8 {
                let theta = Float(k) * .pi / 4
                let p = ear + V(cos(theta) * 0.035, sin(theta) * 0.035, sign * 0.002)
                mesh.drum(.head, metal, at: p, rot: side, radius: 0.0025, length: 0.002, sides: 6)
            }
            // Small intake slots, behind the head pivot.
            for k in 0..<4 {
                let y = 0.061 + Float(k) * 0.009
                mesh.rod(.head, seal, from: V(-0.102, y, sign * 0.011), to: V(-0.096, y, sign * 0.032),
                    radius: 0.002, rounded: false, sides: 6)
            }

            let upper: Bone = sign > 0 ? .armL : .armR
            let fore: Bone = sign > 0 ? .elbowL : .elbowR
            let thigh: Bone = sign > 0 ? .thighL : .thighR
            let shin: Bone = sign > 0 ? .calfL : .calfR
            let shoe: Bone = sign > 0 ? .footL : .footR
            // An inner shaft continues through each bend. Without it,
            // rotating a housing around its axle exposes the background.
            mesh.drum(upper, steel, at: V(0,-0.163,0), radius: 0.018, length: 0.148)
            mesh.drum(fore, metal, at: V(0,-0.046,0), radius: 0.017, length: 0.046)
            mesh.drum(thigh, steel, at: V(0,-0.225,0), radius: 0.021, length: 0.216)
            mesh.drum(shin, metal, at: V(0,-0.232,0), radius: 0.0175, length: 0.228)
            mesh.drum(shin, seal, at: V(0,-0.204,0), radius: 0.031, length: 0.013, squash: 0.94, sides: 22)
            mesh.hoop(shin, steel, at: V(0,-0.19,0), radius: 0.0406, thick: 0.0025)
            mesh.hoop(thigh, metal, at: V(0,-0.070,0), radius: 0.044, thick: 0.0025)
            mesh.hoop(fore, steel, at: V(0,-0.136,0), radius: 0.035, thick: 0.002)
            for (bone, z, size) in [(shin, Float(0.047), Float(0.017)), (fore, 0.038, 0.013)] {
                let hub = V(0,0,z * sign)
                mesh.hoop(bone, metal, at: hub - V(0,0,sign * 0.006), rot: side,
                    radius: size * 1.42, thick: 0.0035, sides: 16, around: 6)
                mesh.drum(bone, seal, at: hub, rot: side, radius: size * 0.53, length: 0.0015, sides: 6)
                mesh.drum(bone, steel, at: hub + V(0,0,sign * 0.0016), rot: side, radius: size * 0.26,
                    length: 0.001, sides: 6)
            }
            // A recessed slot along each shank with a braided signal lead.
            let a = V(-0.012,-0.059,sign * 0.027)
            let b = V(-0.012,-0.171,sign * 0.039)
            mesh.rod(shin, seal, from: a, to: b, radius: 0.0065, sides: 8)
            mesh.rod(shin, orange, from: a + V(0,0,sign * 0.005), to: b + V(0,0,sign * 0.005),
                radius: 0.002, sides: 6)
            for k in 1..<6 {
                let p = a + (b - a) * (Float(k) / 6)
                mesh.box(shin, metal, at: p + V(0, 0, sign * 0.0056), size: V(0.014,0.003,0.004))
            }
            for i in 0..<7 {
                let x = -0.027 + Float(i) * 0.020
                mesh.box(shoe, metal, at: V(x,-0.087,sign * 0.043), size: V(0.009,0.009,0.003), rot: rz(-0.12))
            }
        }
    }

    /// What its turns need: sparks, smoke, a beam of light, a finger, two tubes for the neck.
    private func props(_ mesh: inout Skin, paint: Int) {
        func ink(_ i: Ink, gloss: Float = 0, glow: Float = 0) -> Paint {
            Self.inks.paint(i.rawValue, on: paint, gloss: gloss, glow: glow)
        }
        let steel = ink(.steel, gloss: 0.8), dark = ink(.dark, gloss: 0.3), gunmetal = ink(.gunmetal, gloss: 0.55)
        for bone in Part.sparks {
            mesh.volume(bone, .spark, at: .zero, radii: V(0.012, 0.042, 0.012))
            mesh.volume(bone, .spark, at: V(0.013, -0.035, 0.003), radii: V(0.005, 0.014, 0.005))
        }
        for bone in Part.puffs {
            mesh.volume(bone, .vapor, at: .zero, radii: V(0.052,0.060,0.052))
            mesh.volume(bone, .vapor, at: V(0.012, 0.029, 0.024), radii: V(repeating: 0.038))
            mesh.volume(bone, .vapor, at: V(-0.023, 0.012, -0.024), radii: V(repeating: 0.029))
        }
        // The emitter sits at the origin. Its plane widens to one unit
        // across at the far end, where the read head sweeps across it.
        mesh.volume(Part.beam, .scanner, at: V(0.5,0,0), radii: V(0.5,0.010,0.5))
        // The finger, from the wrist.
        mesh.rod(Part.digit, steel, from: V(0, -0.03, 0), to: V(0, -0.16, 0), radius: 0.0115, sides: 8)
        for y: Float in [-0.088, -0.124] {
            mesh.hoop(Part.digit, dark, at: V(0, y, 0), radius: 0.011, thick: 0.004, sides: 8, around: 4)
        }
        // The neck's two tubes: one upward from its foot, one downward from its top.
        mesh.drum(Part.tubeA, gunmetal, radius: 0.0235, length: 1, sides: 12)
        mesh.drum(Part.tubeB, steel, at: V(0, -1, 0), radius: 0.017, length: 1, sides: 12)
    }

    var grade: Grade {
        Grade(rim: V4(0.07, 0.1, 0.13, 1), light: V4(2.6, 1.3, 1.8, 1), tone: V4(1.05, 1.06, 0, 1))
    }

    // MARK: Every frame

    /// What a turn asks of the lamps and the face, already weighed by how
    /// much of the body the turn has. Left alone, everything is as usual.
    private struct Lamps {
        /// How far each eye is open (1 as usual) and how wide it is.
        var openL: Float = 1, openR: Float = 1, wide: Float = 1
        /// The other faces, 0...1. Going to one of them is a blink into it.
        var glad: Float = 0, alarm: Float = 0, cross: Float = 0
        /// Brightness: 1 as usual, 0 out.
        var eyes: Float = 1, ears: Float = 1, mast: Float = 1, core: Float = 1, beacon: Float = 1
        /// The meter shows `level` instead of the battery, by `metered`.
        var level: Float = 0, metered: Float = 0
        /// The mast bent forward (radians) on top of its own swaying.
        var droop: Float = 0
        /// The eyes moved round the visor (radians, toward the near side) and up.
        var glance: Float = 0, raise: Float = 0
        /// The whole figure lifted, after everything else: a hop.
        var hop: Float = 0
    }

    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        defer { finishIndividuality(&sk, m) }
        var lamps = Lamps()
        if let take = Take(m), take.w > 0 {
            switch take.name {
            case "headspin": headspin(&sk, take, &lamps)
            case "wave": wave(&sk, take, &lamps)
            case "powerdown": powerdown(&sk, take, &lamps)
            case "dance": dance(&sk, take, &lamps)
            case "alarm": alarm(&sk, take, &lamps)
            case "fault": fault(&sk, take, &lamps)
            case "scan": scan(&sk, take, &lamps)
            case "finger": finger(&sk, take, &lamps)
            case "periscope": periscope(&sk, take, &lamps)
            default: break
            }
        }
        lights(&sk, m, lamps)
        if lamps.hop != 0 { sk.moveAll(by: V(0, lamps.hop, 0)) }
    }

    /// What is always there: eyes that blink, lamps that pulse, an antenna that sways.
    private func lights(_ sk: inout Skeleton, _ m: LiveMotion, _ lamps: Lamps) {
        let t = Float(m.seconds)
        // A blink now and then, never on a regular beat.
        let slot = floor(t / 3.1), into = t - slot * 3.1
        let when = 0.4 + 2.2 * Self.noise(slot)
        let blink = 1 - 0.94 * ease(1 - abs(into - when) / 0.09)
        let other = max(lamps.glad, lamps.alarm, lamps.cross)
        let usual = sat(1 - 2 * other)
        if let face = Self.model {
            // The ball is larger than the code robot's visor: turn about it less.
            let k = 0.071 / face.radius
            let turn = face.turn(lamps.glance * k, lamps.raise * k)
            for (i, (eye, open)) in [(Part.eyeL, lamps.openL), (Part.eyeR, lamps.openR)].enumerated() {
                sk.attach(
                    eye, to: .head, at: face.centre + turn * (face.eyes[i] - face.centre), rot: turn,
                    scale: V(1, max(0, blink * open * usual), lamps.wide))
                sk.glow(eye, lamps.eyes)
            }
        } else {
            for (eye, z, open) in [(Part.eyeL, Float(1), lamps.openL), (Part.eyeR, Float(-1), lamps.openR)] {
                let around = Face.eyeAround * z + lamps.glance, up = Face.eyeUp + lamps.raise
                sk.attach(
                    eye, to: .head, at: Face.on(around, up), rot: Face.axes(around, up),
                    scale: V(1, max(0, blink * open * usual), lamps.wide))
                sk.glow(eye, lamps.eyes)
            }
        }
        let line = Self.model?.line ?? V(0, Face.eyeLine, 0)
        for (face, amount) in [(Part.glad, lamps.glad), (Part.alarm, lamps.alarm), (Part.cross, lamps.cross)]
        where amount > 0.5 {
            sk.attach(face, to: .head, at: line, scale: V(1, sat(2 * amount - 1), 1))
            sk.glow(face, lamps.eyes * (face == Part.alarm ? lamps.beacon : 1))
        }
        sk.attach(Part.ears, to: .head)
        sk.glow(Part.ears, lamps.ears * (0.92 + 0.08 * sin(t * 5.3)))
        // The mast leans back from the way it is going and nods with every jolt.
        let lag = -0.5 * Float(m.lean) - 0.1 * sat(Float(m.speed) / 2) + 0.25 * Float(m.wobble) - 0.04 * Float(m.vertical)
        let sway = 0.05 * sin(t * 2.3) + 0.03 * sin(t * 3.7 + 1)
        sk.attach(Part.antenna, to: .head, at: Face.antennaAt, rot: rz(0.3 + lag + sway - lamps.droop) * rx(0.6 * sway))
        sk.glow(Part.antenna, lamps.mast * (0.86 + 0.2 * sin(t * 2.6)))
        // A slow heartbeat in the chest, and what is left in the battery.
        let beat = pow(0.5 + 0.5 * sin(t * 2.1), 3)
        sk.attach(Part.core, to: .trunk)
        sk.glow(Part.core, lamps.core * (0.78 + 0.22 * beat))
        let charge = mixf(1 - 0.85 * sat(Float(m.tired)), lamps.level, lamps.metered)
        if Self.model != nil {
            sk.attach(Part.meter, to: .trunk, at: Self.modelMeter, scale: V(1, 1, max(0, charge)))
        } else {
            sk.attach(Part.meter, to: .trunk, at: V(0, Self.meterFoot, 0), scale: V(1, max(0, charge), 1))
        }
        sk.glow(Part.meter, lamps.core)
    }

    /// A number from 0 to 1 that stays the same for one whole number.
    private static func noise(_ n: Float) -> Float {
        let x = sin(n * 12.9898 + 4.1) * 43758.5453
        return x - floor(x)
    }

    // MARK: The way a machine moves

    /// From 0 to 1 the way a servo gets there: quickly, past the mark, back,
    /// and with a shiver as it locks. `after` is the seconds since it set
    /// off and `takes` how long it is until it is quite still; it is on the
    /// mark after a fifth of that.
    private static func servo(_ after: Float, _ takes: Float) -> Float {
        guard after > 0 else { return 0 }
        guard after < takes else { return 1 }
        let x = after / takes
        let ring = exp(-7.5 * x) * (cos(11 * x) + 0.68 * sin(11 * x))
        let shiver = 0.03 * exp(-pow((x - 0.6) / 0.17, 2)) * sin(after * 88)
        return 1 - (ring - shiver) * (1 - ease((x - 0.8) / 0.2))
    }

    /// A value driven from mark to mark: at each time it sets off for the
    /// value given with it.
    private static func drive(_ t: Float, from start: Float = 0, _ marks: [(at: Float, to: Float)], takes: Float = 0.45) -> Float {
        var v = start
        for mark in marks {
            if t <= mark.at { break }
            v += (mark.to - v) * servo(t - mark.at, takes)
        }
        return v
    }

    /// What is left of a knock `after` seconds later: a swing that dies away.
    private static func ring(_ after: Float, rate: Float, decay: Float) -> Float {
        after > 0 ? exp(-decay * after) * sin(rate * after) : 0
    }

    /// 1 at a moment and 0 `half` a span either side of it.
    private static func bump(_ t: Float, at: Float, half: Float) -> Float { ease(1 - abs(t - at) / half) }

    /// Part of a turn: none of it at 0, all of it at 1.
    private static func part(_ r: Rotation, _ w: Float) -> Rotation {
        w >= 1 ? r : Rotation(simd_slerp(simd_quatf(angle: 0, axis: up3), simd_quatf(r), sat(w)))
    }

    private static let upper: [Bone] = [.trunk, .neck, .head, .armL, .armR, .elbowL, .elbowR, .handL, .handR]
    private static let aboveKnees: [Bone] = upper + [.pelvis, .thighL, .thighR]
    private static let upperArm: Float = 0.166, foreArm: Float = 0.161

    /// Axes for a segment that lies along `along` and hinges on `pin`.
    private static func frame(_ along: V, _ pin: V) -> Rotation {
        let y = -simd_normalize(along)
        var z = pin - simd_dot(pin, y) * y
        z = simd_length_squared(z) > 1e-10 ? simd_normalize(z) : front3
        return Rotation(columns: (simd_cross(y, z), y, z))
    }

    /// Two segments from `a` to `b` with a real hinge between them: the pin
    /// of the joint lies across the plane they bend in, so an elbow or a
    /// knee looks like one from every side. The joint goes toward `pole`.
    /// Returns where the far end comes to.
    @discardableResult
    private static func hinge(
        _ sk: inout Skeleton, _ first: Bone, _ second: Bone, from a: V, to b: V, pole: V, knee: Bool = false,
        pinToward: V? = nil
    ) -> V {
        let l1 = sk.rests[first.rawValue], l2 = sk.rests[second.rawValue]
        guard l1 > 0.0001, l2 > 0.0001 else { return b }
        var delta = b - a
        var d = simd_length(delta)
        if d < 0.0001 { delta = V(0, -0.0001, 0); d = 0.0001 }
        let axis = delta / d
        let full = l1 + l2, soft = 0.035 * full, firm = full - soft
        let reach = d > firm ? firm + soft * (1 - exp((firm - d) / soft)) : d
        let span = min(full - 0.00001, max(abs(l1 - l2) + 0.00001, reach))
        let along = (l1 * l1 - l2 * l2 + span * span) / (2 * span)
        let out = sqrt(max(0, l1 * l1 - along * along))
        var across = pole - simd_dot(pole, axis) * axis
        if simd_length_squared(across) < 1e-8 {
            across = abs(axis.x) < 0.9 ? V(knee ? 1 : -1, 0, 0) : up3
            across -= simd_dot(across, axis) * axis
        }
        across = simd_normalize(across)
        let joint = a + axis * along + across * out
        let end = a + axis * span
        var pin = simd_cross(across, axis) * (knee ? -1 : 1)
        // A pin that works both ways: the joint may pass through straight without turning over.
        if let pinToward, simd_dot(pin, pinToward) < 0 { pin = -pin }
        sk.put(first, at: a, rot: frame(joint - a, pin))
        sk.put(second, at: joint, rot: frame(end - joint, pin))
        return end
    }

    /// One arm taken somewhere, by `w`: `hand` is where the wrist goes, from
    /// the shoulder, and `elbow` the way the elbow points, both in the
    /// body's axes. `wrist` turns the hand on the forearm.
    private func arm(
        _ sk: inout Skeleton, near: Bool, hand: V, elbow: V, w: Float, wrist: Rotation = eye3, pinToward: V? = nil
    ) {
        let upper: Bone = near ? .armL : .armR, fore: Bone = near ? .elbowL : .elbowR
        let palm: Bone = near ? .handL : .handR
        let shoulder = sk.origin(upper)
        let goal = mix3(sk.origin(palm), shoulder + hand, w)
        let was = sk.origin(fore) - shoulder
        let pole = mix3(simd_length_squared(was) > 1e-8 ? simd_normalize(was) : V(-1, 0, 0), elbow, w)
        let end = Self.hinge(&sk, upper, fore, from: shoulder, to: goal, pole: pole, pinToward: pinToward)
        sk.put(palm, at: end, rot: sk.turn(fore) * Self.part(wrist, w))
    }

    /// The same by angles, for an arm worked in the plane across the body:
    /// the upper arm `lift` out from hanging and the forearm `fore` from
    /// hanging too (so half a turn is straight up), a little `ahead`.
    private func crank(
        _ sk: inout Skeleton, near: Bool, lift: Float, fore: Float, ahead: Float = 0.12, w: Float, wrist: Rotation = eye3
    ) {
        let z: Float = near ? 1 : -1
        let u = V(ahead * sin(lift), -cos(lift), sin(lift) * z)
        let f = V(ahead, -cos(fore), sin(fore) * z)
        // The inside of the arm is what the viewer sees of it, whichever way the forearm goes.
        arm(
            &sk, near: near, hand: u * Self.upperArm + simd_normalize(f) * Self.foreArm, elbow: u, w: w,
            wrist: wrist, pinToward: V(-z, 0, 0.3))
    }

    /// The hips and all above them shifted, the feet staying where they are.
    private func settle(_ sk: inout Skeleton, by shift: V) {
        // A fully unloaded servo inherits the live gait. Otherwise a fresh
        // full-length hinge solve would flex the knees even for zero shift,
        // then snap to the resting leg on the next unassisted frame.
        let load = ease(simd_length(shift) / 0.035)
        guard load > 0 else { return }
        for near in [true, false] {
            let thigh: Bone = near ? .thighL : .thighR, shin: Bone = near ? .calfL : .calfR
            let foot: Bone = near ? .footL : .footR
            let hip = sk.origin(thigh) + shift
            let pole = sk.origin(shin) - sk.origin(thigh) + V(1.5, 0, 0) * simd_length(shift)
            let original = sk.origin(shin)
            let ankle = sk.origin(foot)
            Self.hinge(&sk, thigh, shin, from: hip, to: ankle, pole: pole, knee: true)
            let knee = mix3(original + shift * 0.5, sk.origin(shin), load)
            // Keep the pin perpendicular to the flexion plane through the
            // handoff, with the same allowance for extension as Biped.
            let pin = simd_cross(ankle - hip, knee - hip)
            let axis = simd_length_squared(pin) > 1e-10 ? simd_normalize(pin) : front3
            func fit(_ bone: Bone, _ top: V, _ end: V) {
                let span = simd_length(end - top) / max(0.0001, sk.rests[bone.rawValue])
                sk.put(bone, at: top, rot: Self.frame(end - top, axis), scale: V(1, span, 1))
            }
            fit(thigh, hip, knee)
            fit(shin, knee, ankle)
        }
        sk.move(Self.upper + [.pelvis], by: shift)
    }

    // MARK: The head goes all the way round

    private func headspin(_ sk: inout Skeleton, _ take: Take, _ lamps: inout Lamps) {
        let w = take.w, t = take.t
        let side: Float = sk.toViewer.z >= 0 ? 1 : -1
        // Back a little first, then four quarter turns, each one a click.
        let first: Float = 0.55, every: Float = 0.5
        var angle = -0.32 * Self.servo(t - 0.1, 0.42)
        var kick: Float = 0, whip: Float = 0
        for k in 0..<4 {
            let at = first + Float(k) * every
            angle += (.pi / 2 + (k == 0 ? 0.32 : 0)) * Self.servo(t - at, 0.46)
            kick += Self.ring(t - at, rate: 24, decay: 9)
            whip += Self.ring(t - at - 0.03, rate: 27, decay: 6)
        }
        if angle > .pi { angle -= 2 * .pi }
        // The shoulders take the kick of each click the other way.
        let up = sk.turn(.trunk).columns.1
        sk.move(Self.upper, turn: rot(up, 0.07 * side * kick * w), about: sk.origin(.trunk))
        sk.swivel(.head, rot(sk.turn(.head).columns.1, -side * angle * w))
        lamps.droop = 0.5 * whip * w
        // A look at whoever is watching on the way past, and two blinks once it is home.
        let home = first + 4 * every
        let shut = max(Self.bump(t, at: first + 0.33, half: 0.09), Self.bump(t, at: home + 0.1, half: 0.08), Self.bump(t, at: home + 0.34, half: 0.08))
        lamps.openL = 1 - 0.95 * shut * w
        lamps.openR = lamps.openL
        lamps.wide = 1 + 0.25 * w * ease((t - first) / 0.1) * ease((home - 0.2 - t) / 0.2)
    }

    // MARK: A stiff wave

    private func wave(_ sk: inout Skeleton, _ take: Take, _ lamps: inout Lamps) {
        let w = take.w, t = take.t
        // Up in two moves: the upper arm out, then the forearm up.
        let swings = max(4, Int((take.length - 1.75) / 0.27))
        let done = 0.95 + Float(swings) * 0.27
        let lift = Self.drive(t, [(0.3, 1.25), (done + 0.22, 0)], takes: 0.5)
        var fore = Self.drive(t, [(0.52, Float.pi), (done, 0)], takes: 0.5)
        // Tick, tock: from one stop to the other.
        var rock: Float = 0, before: Float = 0
        for k in 0...swings {
            let step: Float = (k == 0 || k == swings ? 1 : 2) * (k % 2 == 0 ? 1 : -1)
            rock += step * Self.servo(t - 0.95 - Float(k) * 0.27, 0.34)
            before += step * Self.servo(t - 0.07 - 0.95 - Float(k) * 0.27, 0.34)
        }
        fore += 0.5 * rock
        crank(&sk, near: true, lift: lift, fore: fore, w: w, wrist: rz(1.1 * (rock - before)))
        sk.swivel(.head, rot(sk.toViewer, 0.1 * rock * w))
        let glad = ease((t - 0.35) / 0.3) * ease((done + 0.15 - t) / 0.3)
        lamps.glad = glad * w
    }

    /// A part let go: it falls to its stop, bounces there and lies still.
    private static func drop(_ after: Float, _ takes: Float) -> Float {
        guard after > 0 else { return 0 }
        guard after < takes else { return 1 }
        let x = after / takes
        if x < 0.4 { return (x / 0.4) * (x / 0.4) }
        let s = (x - 0.4) / 0.6
        return 1 - 0.22 * exp(-4.5 * s) * abs(sin(9.4 * s)) * (1 - ease((s - 0.75) / 0.25))
    }

    /// A lamp coming on the way a tube does: no, no, yes.
    private static func flicker(_ after: Float) -> Float {
        guard after > 0 else { return 0 }
        func on(_ at: Float) -> Float { ease((after - at) / 0.03) }
        return on(0) - on(0.07) + on(0.15) - on(0.21) + on(0.31)
    }

    // MARK: Out of power, and back

    private func powerdown(_ sk: inout Skeleton, _ take: Take, _ lamps: inout Lamps) {
        let w = take.w, t = take.t
        let boot = take.length - 3.15
        // Down as each joint lets go: the head, the waist, the knees. Up
        // again under power, the other way round.
        let nod = Self.drop(t - 0.75, 0.7) * (1 - Self.servo(t - boot - 1.85, 0.5))
        let fold = Self.drop(t - 1.0, 0.8) * (1 - Self.servo(t - boot - 1.5, 0.55))
        let sag = Self.drop(t - 1.2, 0.6) * (1 - Self.servo(t - boot - 1.2, 0.5))
        let jolt = Self.ring(t - boot, rate: 30, decay: 8)
        sk.move(Self.upper, turn: rz(-(0.52 * fold + 0.05 * jolt) * w), about: sk.origin(.trunk))
        sk.swivel(.head, rz(-0.62 * nod * w))
        // The arms hang from the shoulders and swing until they are still.
        let swing = 0.55 * Self.ring(t - 1.05, rate: 6.7, decay: 1.5) + 0.22 * Self.ring(t - boot, rate: 6.7, decay: 2.2)
        for near in [true, false] {
            let a = swing * (near ? 1 : -0.8)
            arm(&sk, near: near, hand: V(0.02 + 0.3 * sin(a), -0.3 * cos(a), 0), elbow: V(-1, 0, 0), w: w * fold)
        }
        settle(&sk, by: V(-0.05 * fold, -0.042 * sag, 0) * w)

        // The lamps go out one after another and come back in the order a machine starts in.
        let core = (1 - ease((t - 0.4) / 1.0)) + Self.flicker(t - boot)
        let ears = (1 - ease((t - 0.6) / 0.7)) + Self.flicker(t - boot - 0.95)
        let eyes = (1 - ease((t - 0.5) / 0.9)) + Self.flicker(t - boot - 1.15)
        let lids = (1 - ease((t - 0.45) / 0.8)) + Self.servo(t - boot - 1.6, 0.4)
        let mast = (1 - ease((t - 0.9) / 0.5)) + ease((t - boot - 1.85) / 0.1)
        // Standing by: the lamp on the mast winks.
        let asleep = ease((t - 1.7) / 0.3) * (1 - ease((t - boot + 0.15) / 0.2))
        let wink = asleep * Self.bump(t.truncatingRemainder(dividingBy: 1.05), at: 0.5, half: 0.17)
        lamps.core = mixf(1, core, w)
        lamps.ears = mixf(1, ears, w)
        lamps.eyes = mixf(1, eyes, w)
        lamps.mast = mixf(1, mast + wink, w)
        lamps.openL = mixf(1, 0.2 + 0.8 * lids, w)
        lamps.openR = lamps.openL
        lamps.droop = w * (1.0 * Self.drop(t - 0.9, 0.6) * (1 - Self.servo(t - boot - 1.85, 0.5)) + 0.35 * Self.ring(t - boot - 1.9, rate: 24, decay: 6))
        // The meter runs down, and counts itself up again before it reads true.
        lamps.metered = w * ease((t - 0.4) / 0.9) * (1 - ease((t - (take.length - 0.95)) / 0.5))
        for k in 0..<4 { lamps.level += 0.25 * ease((t - boot - 0.25 - 0.17 * Float(k)) / 0.05) }
    }

    // MARK: The robot

    private func dance(_ sk: inout Skeleton, _ take: Take, _ lamps: inout Lamps) {
        let w = take.w, t = take.t
        let first: Float = 0.55, beat: Float = 0.46
        let beats = max(4, Int((take.length - first - 0.8) / beat))
        // What each beat asks for: each upper arm out from hanging, each
        // forearm round from hanging, the chest turned, the head tipped,
        // the hips across, the head nodded.
        typealias Step = (liftN: Float, foreN: Float, liftF: Float, foreF: Float, twist: Float, tip: Float, hips: Float, nod: Float)
        let up = Float.pi, out: Float = 1.45
        let steps: [Step] = [
            (out, up, out, 0, 0.3, -0.17, 1, 0), (out, 0, out, up, -0.3, 0.17, -1, 0),
            (out, up, out, 0, 0.3, -0.17, 1, 0), (out, 0, out, up, -0.3, 0.17, -1, 0),
            (out, up, out, up, 0, 0, 0, 0.22), (0.6, 2.3, 0.6, 2.3, 0, 0, 0, -0.26),
            (out, up, out, up, 0, 0, 0, 0.22), (0.6, 2.3, 0.6, 2.3, 0, 0, 0, -0.26),
        ]
        func value(_ pick: (Step) -> Float, late: Float = 0) -> Float {
            var marks = [(at: Float, to: Float)]()
            for k in 0..<beats { marks.append((first + Float(k) * beat + late, pick(steps[k % steps.count]))) }
            marks.append((first + Float(beats) * beat + late, 0))
            return Self.drive(t, marks, takes: beat)
        }
        // The forearm sets off a moment after the upper arm: one motor at a time.
        // The choreography gives both motor angles. Drive each axis
        // directly, keeping the hinge caps facing the same way when a
        // forearm swings through the fully extended position.
        func swing(_ sk: inout Skeleton, near: Bool, lift: Float, fore: Float) {
            let z: Float = near ? 1 : -1
            let upper: Bone = near ? .armL : .armR
            let lower: Bone = near ? .elbowL : .elbowR
            let palm: Bone = near ? .handL : .handR
            let pin = V(-z, 0, 0.12)
            let a = Self.frame(V(0.12 * sin(lift), -cos(lift), z * sin(lift)), pin)
            let b = Self.frame(V(0.12, -cos(fore), z * sin(fore)), pin)
            func blend(_ from: Rotation, _ to: Rotation) -> Rotation {
                w >= 1 ? to : Rotation(simd_slerp(simd_quatf(from), simd_quatf(to), w))
            }
            let p = blend(sk.turn(upper), a)
            let q = blend(sk.turn(lower), b)
            let shoulder = sk.origin(upper)
            let joint = shoulder - p.columns.1 * sk.rests[upper.rawValue]
            let wrist = joint - q.columns.1 * sk.rests[lower.rawValue]
            sk.put(upper, at: shoulder, rot: p)
            sk.put(lower, at: joint, rot: q)
            sk.put(palm, at: wrist, rot: blend(sk.turn(palm), b))
        }
        swing(&sk, near: true, lift: value { $0.liftN }, fore: value({ $0.foreN }, late: 0.06))
        swing(&sk, near: false, lift: value { $0.liftF }, fore: value({ $0.foreF }, late: 0.06))
        let twist = value { $0.twist }
        sk.move(Self.upper, turn: ry(twist * w), about: sk.origin(.trunk))
        // The head snaps the other way and tips.
        sk.swivel(.head, rot(sk.turn(.head).columns.1, -1.9 * value({ $0.twist }, late: 0.04) * w))
        sk.swivel(.head, rx(value({ $0.tip }, late: 0.04) * w) * rz(value { $0.nod } * w))
        var dip: Float = 0, pulse: Float = 0, whip: Float = 0
        for k in 0...beats {
            let at = first + Float(k) * beat
            dip += Self.bump(t, at: at + 0.06, half: 0.13)
            pulse += Self.bump(t, at: at + 0.04, half: 0.16)
            whip += Self.ring(t - at, rate: 26, decay: 7)
        }
        settle(&sk, by: V(0, -0.02 * dip, 0.032 * value { $0.hips }) * w)
        let on = ease((t - first + 0.1) / 0.2) * ease((first + Float(beats) * beat + 0.3 - t) / 0.25)
        lamps.glad = on * w
        lamps.ears = 1 + 0.5 * pulse * w
        lamps.core = 1 + 0.4 * pulse * w
        lamps.mast = 1 + 0.3 * pulse * w
        lamps.droop = 0.4 * whip * w
    }

    // MARK: Alarm

    private func alarm(_ sk: inout Skeleton, _ take: Take, _ lamps: inout Lamps) {
        let w = take.w, t = take.t
        let side = max(-1, min(1, 4 * sk.toViewer.z))
        // Off the ground with fright, and down again as anything falls.
        let off: Float = 0.14, speed: Float = 1.8, gravity: Float = 13.4
        let air = 2 * speed / gravity, since = t - off, landed = t - off - air
        let flying = since > 0 && landed < 0
        let height = flying ? speed * since - 0.5 * gravity * since * since : 0
        let tuck = flying ? 0.035 * sin(.pi * since / air) : 0
        let flinch = 0.035 * Self.bump(t, at: off - 0.04, half: 0.1)
        let give = 0.1 * Self.ring(landed, rate: 11, decay: 7)
        let calm = take.length - 1.1
        let on = ease((t - off + 0.03) / 0.08) * (1 - ease((t - calm) / 0.25))

        // The hands fly up, one ahead and one behind, and come down in two moves.
        let lift = Self.servo(t - off + 0.03, 0.64) * (1 - Self.servo(t - calm - 0.18, 0.58))
        let high = 1 - take.rise(calm - 0.25, calm + 0.03)
        let shake = 0.012 * sin(t * 71) * on
        sk.move(Self.upper, turn: rz(0.13 * on * w), about: sk.origin(.trunk))
        for near in [true, false] {
            let z: Float = near ? 1 : -1
            let flung = near == (side >= 0) ? V(0.2, 0.23 + shake, 0.05 * z) : V(-0.21, 0.2 - shake, 0.05 * z)
            let hand = mix3(V(0.17, -0.06, 0.01 * z), flung, high)
            let out = 1 - sat(w * lift)
            let clear = hand + V(0, 0, (0.27 * out + 0.134 * sin(.pi * high)) * z)
            let bend = V(flung.x < 0 ? -0.8 : 0.8, -0.55, 0.35 * z)
            arm(&sk, near: near, hand: clear, elbow: bend, w: w * lift, pinToward: front3)
        }
        // Who was that? One way, the other way.
        let yaw = Self.drive(t, [(0.62, 1.15), (1.18, -0.85), (calm - 0.2, 0)], takes: 0.4)
        sk.swivel(.head, rot(sk.turn(.head).columns.1, -side * yaw * w))
        settle(&sk, by: V(0, -(flinch + tuck + give), 0) * w)
        lamps.hop = (height + tuck) * w

        let flash = 0.5 + 0.5 * sin(t * 29)
        lamps.alarm = on * w
        lamps.beacon = 0.3 + 0.7 * flash * flash
        lamps.ears = mixf(1, 0.25 + 1.1 * (1 - flash), on * w)
        lamps.core = mixf(1, 0.3 + 1.0 * flash, on * w)
        // The mast stands on end, and goes slack when it is over.
        lamps.droop = w * (on * (0.3 + 0.07 * sin(t * 63)) + 0.4 * Self.ring(t - calm - 0.1, rate: 20, decay: 6))
    }

    // MARK: Something loose, and the cure for it

    /// A nervous value from -1 to 1: a new one every so often, snapped to.
    private static func twitch(_ t: Float, every: Float, salt: Float) -> Float {
        let n = floor(t / every), f = t / every - n
        let a = noise(n - 1 + salt) * 2 - 1, b = noise(n + salt) * 2 - 1
        return a + (b - a) * ease(f / 0.3)
    }

    private func fault(_ sk: inout Skeleton, _ take: Take, _ lamps: inout Lamps) {
        let w = take.w, t = take.t, salt = floor(take.seed * 40)
        // One thump cures it, or the first does not and a second does.
        let hits = take.seed > 0.45 ? 2 : 1, between: Float = 0.85
        let cure = take.length - 2.2, firstHit = cure - Float(hits - 1) * between
        let begins: Float = 0.45
        let broken = ease((t - begins) / 0.12) * (1 - ease((t - cure) / 0.05))

        // The far arm jerks about; the head twitches from side to side.
        let jerk = 0.5 + 0.5 * Self.twitch(t, every: 0.16, salt: salt + 3)
        crank(&sk, near: false, lift: 0.5 * jerk, fore: 0.3 + 1.5 * jerk, ahead: 0.3, w: w * broken)
        let head = sk.origin(.head), shoulder = sk.origin(.armL)
        // The near hand: out and back, in against the ear, and off it again.
        var strike: Float = 0, knock: Float = 0
        for k in 0..<hits {
            let at = firstHit + Float(k) * between, x = sat((t - at + 0.1) / 0.1)
            strike += x * x
            if t > at { strike -= 0.32 * (1 - exp(-14 * (t - at))) }
            if k < hits - 1 { strike -= 0.68 * ease((t - at - 0.3) / 0.3) }
            knock += (k == hits - 1 ? 1 : 0.75) * Self.ring(t - at, rate: 15, decay: 4.6)
        }
        let raised = Self.servo(t - firstHit + 0.62, 0.42) * (1 - Self.servo(t - cure - 0.95, 0.5))
        let back = head + V(0, 0.09, 0.35), onEar = head + V(0.015, 0.058, 0.168)
        arm(
            &sk, near: true, hand: mix3(back, onEar, strike) - shoulder, elbow: V(-0.25, -0.6, 1), w: w * raised,
            wrist: rx(0.5))
        // The head goes over with each thump and rings; the shoulders go a little with it.
        let tilt = 0.26 * Self.twitch(t, every: 0.13, salt: salt) * broken - 0.62 * knock
        sk.move(Self.upper, turn: rx(-0.1 * knock * w), about: sk.origin(.trunk))
        sk.swivel(.head, rx(tilt * w))
        sk.swivel(.head, rot(sk.turn(.head).columns.1, 0.3 * Self.twitch(t, every: 0.19, salt: salt + 9) * broken * w))

        // The face breaks up into crosses, goes blank at the thump, and comes back.
        let flick = sat(0.5 + 2.5 * (Self.twitch(t, every: 0.19, salt: salt + 5) + 0.3))
        lamps.cross = w * broken * max(flick, ease((t - begins - 0.9) / 0.2))
        lamps.eyes = mixf(1, t < cure ? 1 : Self.flicker(t - cure - 0.28), w)
        lamps.core = mixf(1, 0.35 + 0.65 * Self.noise(floor(t * 17) + salt), w * broken)
        lamps.ears = lamps.core
        lamps.droop = w * (0.25 * Self.twitch(t, every: 0.11, salt: salt + 7) * broken + 0.6 * knock)
        let relief = t - cure - 0.75
        lamps.wide = 1 + 0.3 * w * Self.bump(relief, at: 0.05, half: 0.3)
        lamps.glad = w * ease((relief - 0.3) / 0.2) * (1 - ease((relief - 1.0) / 0.25))

        // Sparks from the ears while it is broken, and a shower at every thump.
        let earAt = sk.point(.head, V(-0.014, 0.068, 0))
        let life: Float = 0.34, every: Float = 0.44
        for (k, bone) in Part.sparks.enumerated() {
            let kf = Float(k), z: Float = k % 2 == 0 ? 1 : -1
            var born = -Float.infinity, shower = false
            let start = begins + 0.05 + kf * every / 4
            if t > start { born = start + floor((min(t, cure - 0.15) - start) / every) * every }
            for h in 0..<hits where t > firstHit + Float(h) * between && firstHit + Float(h) * between > born {
                born = firstHit + Float(h) * between
                shower = true
            }
            let age = t - born
            guard age >= 0, age < life else { continue }
            let a = Self.noise(born * 37 + kf * 11 + salt), b = Self.noise(born * 53 + kf * 7 + salt + 3)
            let from = earAt + V(0, 0, (shower ? 1 : z) * 0.09)
            let speed =
                shower
                ? V(0.5 * (a - 0.5), 0.9 + 1.4 * b, 0.9 * (kf - 1.2))
                : V(0.6 * (a - 0.5), 0.7 + 1.2 * b, z * (0.45 + 0.9 * a))
            let at = from + speed * age + V(0, -0.5 * 13.4 * age * age, 0)
            let size = ease(age / 0.04) * (1 - ease((age - life * 0.5) / (life * 0.5))) * (shower ? 1.25 : 1)
            let velocity = speed - V(0, 13.4 * age, 0)
            let length = min(1.5, 0.45 + 0.36 * simd_length(velocity))
            sk.put(bone, at: at, rot: Skeleton.swing(from: up3, to: velocity), scale: V(1, length, 1) * (size * w))
        }
        // Smoke from the top of the head until it is cured.
        let crown = sk.point(.head, V(-0.03, 0.15, 0))
        for (k, bone) in Part.puffs.enumerated() {
            let kf = Float(k), lasts: Float = 1.15, start = begins + 0.45 + kf * lasts / 3
            guard t > start else { continue }
            let n = floor((min(t, cure) - start) / lasts)
            let x = (t - start - n * lasts) / lasts
            guard x < 1 else { continue }
            let drift = Self.noise(n * 5 + kf + salt) - 0.5
            let at = crown + V(0.03 * sin(4 * x + kf), 0.36 * x - 0.08 * x * x, 0.16 * drift * x + 0.02 * sin(6 * x + 2 * kf))
            let size = (0.4 + 0.85 * x) * ease(x / 0.12) * (1 - ease((x - 0.6) / 0.4))
            sk.put(bone, at: at, rot: ry(kf * 2.1 + x), scale: size * w)
        }
    }

    // MARK: Scanning whoever is watching

    private func scan(_ sk: inout Skeleton, _ take: Take, _ lamps: inout Lamps) {
        let w = take.w, t = take.t
        let on: Float = 0.8, off = take.length - 1.4
        // Down the viewer, a pause, and up again: the far edge of the beam is the line it draws.
        let p = (t - on) / (off - on)
        let sweep = ease(p / 0.44) - ease((p - 0.56) / 0.44)
        let stop = on + 0.44 * (off - on)
        let tilt = 0.34 - 1.06 * sweep + 0.02 * Self.ring(t - stop, rate: 40, decay: 9)
        let lit = ease((t - on) / 0.14) * (1 - ease((t - off) / 0.12))
        let busy = ease((t - 0.45) / 0.25) * (1 - ease((t - off - 0.05) / 0.2))
        // "Done": a nod.
        let nod = Self.drive(t, [(off + 0.5, 1), (off + 0.78, 0)], takes: 0.3)
        sk.move(Self.upper, turn: rz(-0.07 * busy * w), about: sk.origin(.trunk))
        sk.swivel(.head, rz((0.4 * tilt * busy - 0.3 * nod) * w))
        if lit > 0 {
            sk.attach(
                Part.beam, to: .head, at: Self.beamAt, rot: rz(0.6 * tilt),
                scale: V(0.92 * lit, 1, 0.84 * (0.25 + 0.75 * lit)) * w)
            sk.glow(Part.beam, 0.92 + 0.06 * sin(t * 16))
        }
        lamps.alarm = 0.66 * busy * w
        lamps.glad = w * ease((t - off - 0.4) / 0.2) * (1 - ease((t - take.length + 0.45) / 0.2))
        lamps.core = 1 + 0.4 * lit * w * sin(t * 12)
        lamps.droop = w * (0.3 * busy + 0.35 * Self.ring(t - off - 0.5, rate: 24, decay: 7))
    }

    // MARK: A rude gesture, carefully made

    private func finger(_ sk: inout Skeleton, _ take: Take, _ lamps: inout Lamps) {
        let w = take.w, t = take.t
        let over = take.length - 1.35
        // One motor at a time: the upper arm, the forearm, the wrist once
        // round, and then the finger.
        let jab = Self.bump(t, at: 2.02, half: 0.1) + Self.bump(t, at: 2.3, half: 0.1)
        let lift = Self.drive(t, [(0.3, 1.2), (over + 0.62, 0)], takes: 0.42) + 0.16 * jab
        let fore = Self.drive(t, [(0.6, Float.pi), (over + 0.36, 0)], takes: 0.42)
        let spin = 2 * Float.pi * Self.servo(t - 0.95, 0.55)
        let out = Self.servo(t - 1.5, 0.34) * (1 - ease((t - over) / 0.16))
        crank(&sk, near: true, lift: lift, fore: fore, w: w, wrist: ry(spin))
        sk.attach(Part.digit, to: .handL, scale: V(1, 0.19 + 0.81 * out, 1) * (sat(out * 10) * w))
        // Not amused: the lids come half down and the head goes over to one side.
        let flat = ease((t - 0.35) / 0.25) * (1 - ease((t - over - 0.25) / 0.3))
        sk.swivel(.head, rx(0.15 * Self.drive(t, [(0.4, 1), (over + 0.3, 0)], takes: 0.4) * w))
        lamps.openL = 1 - 0.64 * flat * w
        lamps.openR = lamps.openL
        lamps.wide = 1 + 0.32 * flat * w
        lamps.droop = 0.35 * w * (Self.ring(t - 1.5, rate: 26, decay: 7) + Self.ring(t - over, rate: 26, decay: 7))
    }

    // MARK: The neck comes out

    private func periscope(_ sk: inout Skeleton, _ take: Take, _ lamps: inout Lamps) {
        let w = take.w, t = take.t
        let side = max(-1, min(1, 4 * sk.toViewer.z))
        let top: Float = 0.32, downAt = take.length - 1.2
        // Up a tube at a time. Down all at once, the way things fall.
        var rise = 0.38 * Self.servo(t - 0.5, 0.42) + 0.62 * Self.servo(t - 0.9, 0.46) - 0.05 * Self.bump(t, at: 0.42, half: 0.12)
        let fall = sqrt(2 * top / 13.4), falling = t - downAt, landed = falling - fall
        if falling > 0 { rise = max(0, 1 - falling * falling / (fall * fall)) }
        let thud = Self.ring(landed, rate: 17, decay: 6)
        let h = (top * rise - 0.02 * thud) * w
        let foot = sk.point(.neck, V(0, -0.03, 0))
        sk.move([.head, .neck], by: sk.turn(.neck).columns.1 * h)
        // The head sways on its stalk, and looks one way and the other.
        let sway = 0.07 * (Self.ring(t - 0.9, rate: 13, decay: 3) + 0.6 * Self.ring(t - 1.5, rate: 13, decay: 3)) * sat(rise)
        sk.move([.head, .neck], turn: rz(sway * w), about: foot)
        let yaw = Self.drive(t, [(1.45, 1.25), (2.1, -1.0), (downAt - 0.5, 0)], takes: 0.42)
        sk.swivel(.head, rot(sk.turn(.head).columns.1, -side * yaw * w))
        let thick = sat((h - 0.04) / 0.04)
        sk.put(Part.tubeA, at: foot, rot: sk.turn(.neck), scale: V(thick, max(0.001, (h - 0.124) * 0.5 + 0.03), thick))
        sk.attach(Part.tubeB, to: .neck, at: V(0, -0.105, 0), scale: V(thick, max(0.001, h - 0.08), thick))
        // The body takes the weight of it coming home.
        settle(&sk, by: V(0, -0.04 * thud * w, 0))
        lamps.wide = 1 + 0.25 * sat(rise) * w
        let shut = max(Self.bump(landed, at: 0.28, half: 0.08), Self.bump(landed, at: 0.52, half: 0.08))
        lamps.openL = 1 - 0.95 * shut * w
        lamps.openR = lamps.openL
        lamps.droop = w * (0.3 * Self.ring(t - 0.5, rate: 25, decay: 7) + 0.3 * Self.ring(t - 0.9, rate: 25, decay: 7) + 0.6 * Self.ring(landed, rate: 22, decay: 5))
    }
}

extension Skeleton {
    /// How brightly a bone's surfaces show, lamps included: 0 is out.
    fileprivate mutating func glow(_ bone: Bone, _ gain: Float) { joints[bone.rawValue].origin.w = gain }
}

extension Skin {
    /// A closed cylinder with crisp ends, standing on `centre` along the y
    /// axis of `rot`: a joint, a bolt head (six sides), a collar.
    mutating func drum(
        _ bone: Bone, _ paint: Paint, at centre: V = .zero, rot: Rotation = eye3, radius: Float, length: Float,
        squash: Float = 1, sides: Int = 14
    ) {
        let b = min(radius, length) * 0.18
        lathe(
            bone, paint, at: centre, rot: rot,
            profile: [
                (0, 0.0001), (0, radius - b), (0, radius - b), (b, radius), (length - b, radius),
                (length, radius - b), (length, radius - b), (length, 0.0001),
            ], squash: squash, sides: sides)
    }

    /// A ring lying across the y axis of `rot`.
    fileprivate mutating func hoop(
        _ bone: Bone, _ paint: Paint, at centre: V = .zero, rot: Rotation = eye3, radius: Float, thick: Float,
        sides: Int = 20, around: Int = 8
    ) {
        var profile = [(y: Float, r: Float)]()
        for k in 0...around {
            let a = Float(k) / Float(around) * 2 * Float.pi
            profile.append((thick * sin(a), radius + thick * cos(a)))
        }
        lathe(bone, paint, at: centre, rot: rot, profile: profile, sides: sides)
    }
}

// MARK: - Personal prop work
extension RobotCast {
    private static let individualityColors = Swatches([
        0xD5DBE1, 0x315965, 0x51ABB6, 0x1F2832, 0x869098, 0xEEECE2, 0xDF8625, 0xB0F7CE,
    ])
    func pages() -> [CGImage] {
        // Tripo's robot's texture comes last (CastFigure.dress).
        individualityBasePages() + [Self.individualityColors.page()].compactMap { $0 } + RobotHardware.pages()
            + [CastFigure.whole(.robot)?.page].compactMap { $0 }
    }

    private func buildIndividuality(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(n, on: page, gloss: gloss) }
        let steel = ink(0, gloss: 0.82).finished(.metal)
        let backing = ink(4, gloss: 0.47).finished(.metal)
        let seal = ink(3).finished(.rubber)
        let grip = ink(1).finished(.rubber)
        let shell = ink(5, gloss: 0.53).finished(.enamel)
        let warning = ink(6, gloss: 0.48).finished(.enamel)
        let out = rx(.pi / 2)
        // The cover and the hinge share a pivot at the top of the inspection port.
        mesh.block(.prop23, backing, at: V(0, 0, -0.003), radii: V(0.036, 0.029, 0.009), square: 4)
        mesh.drum(.prop23, seal, rot: out, radius: 0.024, length: 0.008, sides: 24)
        mesh.hoop(.prop23, steel, at: V(0, 0, 0.007), rot: out, radius: 0.020, thick: 0.002)
        mesh.rod(.prop23, seal, from: V(-0.035, 0.028, 0.021), to: V(0.035, 0.028, 0.021), radius: 0.005)
        for sign: Float in [-1, 1] {
            let x = sign * 0.029
            mesh.rod(.prop23, backing, from: V(x, 0.021, 0), to: V(x, 0.028, 0.021), radius: 0.006)
            mesh.drum(.prop23, steel, at: V(x, -0.017, 0.003), rot: out, radius: 0.004, length: 0.003, sides: 6)
        }
        mesh.block(.prop20, shell, at: V(0, -0.028, 0.003), radii: V(0.036, 0.029, 0.006), square: 4)
        mesh.rod(.prop20, steel, from: V(-0.02, 0, 0), to: V(0.02, 0, 0), radius: 0.006)
        mesh.block(.prop20, warning, at: V(0, -0.055, -0.001), radii: V(0.012, 0.005, 0.009))
        for k in 0..<3 {
            let y = -0.017 - Float(k) * 0.010
            mesh.rod(.prop20, seal, from: V(-0.018, y, 0.009), to: V(0.018, y, 0.009), radius: 0.0023)
        }
        mesh.drum(.prop22, steel, rot: out, radius: 0.0165, length: 0.012, sides: 6)
        mesh.drum(.prop22, seal, at: V(0, 0, 0.012), rot: out, radius: 0.008, length: 0.001, sides: 6)
        mesh.rod(.prop22, warning, from: V(-0.002, 0, 0.013), to: V(0.012, 0, 0.013), radius: 0.0017)

        // The ratchet turns around its box end. Both its socket and its
        // far handle are open, so the bolt can be seen through the ring.
        mesh.lathe(.prop21, steel, rot: out, profile: [
            (-0.006, 0.017), (-0.006, 0.024), (-0.003, 0.026), (0.003, 0.026),
            (0.006, 0.024), (0.006, 0.017), (-0.006, 0.017)], sides: 28)
        mesh.hoop(.prop21, backing, at: V(0, 0, 0.006), rot: out, radius: 0.019, thick: 0.002)
        mesh.block(.prop21, steel, at: V(0, -0.069, 0), radii: V(0.009, 0.050, 0.0055), square: 3)
        mesh.block(.prop21, grip, at: V(0, -0.112, 0), radii: V(0.013, 0.040, 0.011), square: 2.6)
        for i in 0..<5 {
            let y = -0.083 - Float(i) * 0.014
            mesh.hoop(.prop21, i == 0 ? warning : seal, at: V(0, y, 0), radius: 0.011, thick: 0.0026)
        }
        mesh.hoop(.prop21, steel, at: V(0, -0.16, 0), rot: out, radius: 0.012, thick: 0.004)
    }

    private func finishIndividuality(_ sk: inout Skeleton, _ m: LiveMotion) {
        guard let a = Take(m), a.name == "service", a.w > 0.0005 else { return }
        let w = a.w, near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1
        let work = a.during(0.04, 0.95, soft: 0.10) * w
        let open = a.ramp(0.13, 0.25) * (1 - a.ramp(0.77, 0.87))
        let useTool = a.during(0.21, 0.795, soft: 0.09) * work
        sk.move([.head, .prop0, .prop1, .prop2, .prop3, .prop4, .prop5, .prop6],
                turn: rz(-0.30 * work), about: sk.origin(.head))

        // Build the port's axes from the actual forearm. The hinge follows
        // the housing all the way through the concluding finger test.
        let farArm: Bone = near ? .armR : .armL, fore: Bone = near ? .elbowR : .elbowL
        let farHand: Bone = near ? .handR : .handL
        let serviced = sk.origin(.trunk) + V(0.255, 0.155, -side * 0.064)
        arm(&sk, near: !near, hand: serviced - sk.origin(farArm), elbow: V(-0.10, -1, -0.15 * side),
            w: work, pinToward: front3)
        let axis = sk.turn(fore) * V(0, -side, 0)
        let tangent = simd_cross(V(0, 0, side), axis)
        let vertical = simd_length_squared(tangent) > 1e-10 ? simd_normalize(tangent) : up3
        let normal = simd_cross(axis, vertical)
        let basis = Rotation(columns: (axis, vertical, normal))
        let port = mix3(sk.origin(fore), sk.origin(farHand), 0.56) + normal * 0.026
        sk.put(.prop23, at: port, rot: basis, scale: work)
        let hinge = port + basis * V(0, 0.028, 0.021) * work
        sk.put(.prop20, at: hinge, rot: basis * rx(-2.05 * open), scale: work)

        // Three ratchet strokes. The nut advances only on the tightening
        // half of each stroke and stays put when the wrench returns.
        let turns = a.ramp(0.31, 0.71) * 3
        let stroke = 0.5 - 0.5 * cos(2 * .pi * turns)
        let socket = port + normal * (0.007 * work)
        let advance = floor(turns) + (turns - floor(turns) < 0.5 ? stroke : 1)
        sk.put(.prop22, at: socket, rot: basis * rz(advance * 0.98), scale: work)
        let lever = basis * rz(0.98 * stroke - 0.49)
        let head = socket + normal * (0.006 + 0.084 * (1 - useTool))
        let hand: Bone = near ? .handL : .handR
        let shoulder = sk.origin(near ? .armL : .armR)
        let grasp = head + lever * V(0, -0.112, 0)
        let wrist = grasp + V(-0.035, 0.016, side * 0.043)
        arm(&sk, near: near, hand: wrist - shoulder, elbow: V(-0.38, -1, side * 0.6),
            w: useTool, pinToward: front3)
        let p = sk.origin(hand)
        let finger = simd_distance_squared(grasp, p) > 1e-10 ? Skeleton.swing(from: -up3, to: grasp - p) : sk.turn(hand)
        let reach = simd_slerp(simd_quatf(sk.turn(hand)), simd_quatf(finger), useTool)
        sk.put(hand, at: p, rot: Rotation(reach))
        let handhold = sk.point(hand, V(0, -0.057, 0))
        let seated = mix3(handhold, grasp, useTool) - lever * V(0, -0.112 * useTool, 0)
        sk.put(.prop21, at: seated, rot: lever, scale: useTool)
        sk.glow(Part.core, 0.7 + 0.25 * a.ramp(0.74, 0.84))
        sk.glow(Part.meter, 0.7 + 0.25 * a.ramp(0.74, 0.84))
        // A final deliberate test flexes the serviced fingers without disturbing the tool.
        sk.swivel(!near ? .handL : .handR, rz(0.20 * sin(a.t * 14) * a.during(0.76, 0.87) * w))

    }
}
