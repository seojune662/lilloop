import CoreGraphics
import Foundation
import LoopCore
import simd

/// The ginger tabby cat: what it has besides the rig it shares, and how each of its
/// turns (LoopCore/Antics/Tabby.swift) looks. See Cast.swift.
///
/// Its rig is `Quadruped`. The photographs give it a coat; this file gives it
/// ears that are not flat, eyes that shut, a jaw that opens, whiskers, a nose,
/// toes, a bowl and what else its turns need.
struct TabbyCast: CastMember {
    // MARK: Measures

    /// The rig's own measures of this cat, which it keeps to itself.
    private enum Made {
        /// Body heights to one width of the side photograph.
        static let across: Float = 1.765 * 0.69
        /// Half the way from hip to shoulder.
        static let half: Float = 0.5 * (Kitten.shoulder.x - Kitten.hip.x) * across
        /// Where the tail leaves the back, from the middle of it.
        static let tail = (Kitten.tailRoot - (Kitten.hip + Kitten.shoulder) * 0.5) * UV(across, -0.69)
        /// Where each vertebra is along the back, from the middle of it.
        static let vertebrae: [Float] = {
            let n = Bone.cloth.count, rings = 73
            let pivot = (Kitten.hip.x + Kitten.shoulder.x) * 0.5
            var sum = [Float](repeating: 0, count: n), count = sum
            for ring in 0...rings {
                let x = mixf(Kitten.back.first!.0, Kitten.back.last!.0, Float(ring) / Float(rings))
                let i = min(n - 1, ring * n / (rings + 1))
                sum[i] += (x - pivot) * across
                count[i] += 1
            }
            return zip(sum, count).map { $0 / max(1, $1) }
        }()
    }

    /// The proportions of a young cat, in the side photograph's fractions
    /// (Quadruped.Study), from photographs of one at four months: legs as
    /// long as the grown cat's and slender, a back hardly longer than the
    /// cat is tall at the shoulder, the head close over the chest, and the
    /// whole tail. `tune` gives them to the rig; `Made` keeps them for the
    /// turns.
    /// With Tripo's kitten (TabbyModel) they are the model's own.
    fileprivate enum Kitten {
        private static let fit = TabbyModel.fit
        static let hip = fit.map { $0.study($0.hip) } ?? UV(0.40, 0.44)
        static let shoulder = fit.map { $0.study($0.shoulder) } ?? UV(0.675, 0.445)
        static let ear = fit.map { $0.study($0.head) } ?? UV(0.77, 0.32)
        private static let made: [Skin.Slice] = [
            (0.30, 0.27, 0.44), (0.341, 0.16, 0.58), (0.425, 0.13, 0.59), (0.563, 0.13, 0.67), (0.683, 0.13, 0.60),
            (0.735, 0.15, 0.55), (0.78, 0.22, 0.42),
        ]
        /// Only where the back begins and ends matters to the model: the
        /// vertebrae are spaced along it.
        static let back: [Skin.Slice] = fit.map { f in
            let a = f.study(x: f.back.rear), b = f.study(x: f.back.front)
            return made.map { (a + ($0.0 - 0.30) / 0.48 * (b - a), $0.1, $0.2) }
        } ?? made
        static let paws = fit.map { ($0.study($0.hindToe), $0.study($0.foreToe)) } ?? (UV(0.385, 0.947), UV(0.69, 0.947))
        /// The photographed tail, set on the shorter rump.
        static let tailRoot = fit.map { $0.study($0.tailRoot) } ?? UV(0.349, 0.313)
        static let tailGrowth: Float = 0.92
        static let tailRadius: Float = 0.034
        /// How high the middle of the back is, the cat lying on its side:
        /// its trunk is a little broader than the grown cat's (0.14), and
        /// its coat longer. The model's is broader still.
        static let lyingHeight: Float = fit.map { $0.width - 0.01 } ?? 0.15
        /// How high the middle of the back is, loafing: the belly's fur on
        /// the floor, pressed a little.
        static let loafHeight: Float = fit.map { $0.root.y - $0.bottom - 0.012 } ?? 0.156
    }

    /// Places on the head, in its own axes: x to the nose from where the
    /// neck meets the skull, y up, z to the near side.
    /// Measured on the photographs with the skull; see TabbyHead.
    private enum Head {
        static let nose = TabbyHead.nose
        static let hinge = TabbyHead.hinge
        static let lips = TabbyModel.fit?.lips ?? TabbyHead.lips
        static func eyeAxes(_ side: Float) -> Rotation { TabbyHead.eyeAxes(side) }
    }

    private enum Part {
        static let lidL = Bone.prop0, lidR = Bone.prop1, jaw = Bone.prop2
        static let bowl = Bone.prop3, food = Bone.prop4
        static let crumbs: [Bone] = [.prop5, .prop6, .prop7]
        static let zed: [Bone] = [.prop8, .prop9]
        static let mark = Bone.prop10
        static let cushion = Bone.prop11
    }

    // MARK: Paint

    private enum Ink: Int {
        case fur, stripe, cream, white, pink, nose, mouth, tongue
        case bean, lash, bowl, glaze, kibble, cushion, piping, dark
    }
    private static let palette = Swatches([
        0xDC8646, 0xA85A22, 0xF3DFC6, 0xFBF5EC, 0xD39384, 0xC9685C, 0x6E1F2B, 0xE58C92,
        0xE0A39B, 0x4A2A12, 0x3E7FB8, 0xF2F4F1, 0x8A5A2B, 0xB9475A, 0xF0D9A8, 0x2B1D12,
    ])
    private func ink(_ color: Ink, _ page: Int, gloss: Float = 0, light: Float = 1) -> Paint {
        Self.palette.paint(color.rawValue, on: page, gloss: gloss, light: light)
    }

    /// Where each picture is on the second page, as fractions of it.
    private enum Picture {
        static let side: Float = 256
        static func uv(_ x: Float, _ y: Float) -> UV { UV(x / side, y / side) }
        static let earIn = (from: uv(2, 2), to: uv(94, 94))
        static let earOut = (from: uv(102, 2), to: uv(158, 94))
        static let iris = (middle: uv(210, 46), half: uv(42, 42))
        static let zed = (from: uv(0, 100), to: uv(64, 164))
        static let mark = (from: uv(68, 100), to: uv(124, 156))
    }

    private static func pictures() -> CGImage? {
        func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
            CGColor(
                srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: alpha)
        }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        func shade(_ colors: [Int], _ stops: [CGFloat]) -> CGGradient {
            CGGradient(colorsSpace: space, colors: colors.map { rgb($0) } as CFArray, locations: stops)!
        }
        return paintPage(width: 256, height: 256) { c in
            // The hollow of an ear: skin in the middle, fur round the rim,
            // pale hairs across it from the front edge (the right, here).
            c.setFillColor(rgb(0xDC8646))
            c.fill(CGRect(x: 0, y: 0, width: 96, height: 96))
            c.saveGState()
            let hollow = CGMutablePath()
            hollow.move(to: CGPoint(x: 12, y: 96))
            hollow.addLine(to: CGPoint(x: 12, y: 44))
            hollow.addCurve(
                to: CGPoint(x: 48, y: 12), control1: CGPoint(x: 12, y: 24), control2: CGPoint(x: 30, y: 12))
            hollow.addCurve(
                to: CGPoint(x: 84, y: 44), control1: CGPoint(x: 66, y: 12), control2: CGPoint(x: 84, y: 24))
            hollow.addLine(to: CGPoint(x: 84, y: 96))
            hollow.closeSubpath()
            c.addPath(hollow)
            c.clip()
            c.drawLinearGradient(
                shade([0xE3A896, 0xD08C7E, 0x8E4A40], [0, 0.45, 1]), start: CGPoint(x: 48, y: 12),
                end: CGPoint(x: 48, y: 96), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            c.restoreGState()
            c.setLineCap(.round)
            for (k, y) in [86, 74, 62, 50].enumerated() {
                c.setStrokeColor(rgb(0xF8E8D2, 0.9))
                c.setLineWidth(CGFloat(4 - k / 2))
                c.move(to: CGPoint(x: 84 - k * 5, y: y))
                c.addQuadCurve(to: CGPoint(x: 44 - k * 2, y: y - 22), control: CGPoint(x: 62, y: y - 4))
                c.strokePath()
            }
            // The back of an ear: the coat, darker to the tip.
            c.saveGState()
            c.clip(to: CGRect(x: 100, y: 0, width: 60, height: 96))
            c.drawLinearGradient(
                shade([0x9A4F1D, 0xC97434, 0xDC8646], [0, 0.4, 1]), start: CGPoint(x: 130, y: 0),
                end: CGPoint(x: 130, y: 96), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            c.restoreGState()
            // An eye: green going to gold at the pupil, which is upright.
            c.setFillColor(rgb(0x2A2110))
            c.fill(CGRect(x: 164, y: 0, width: 92, height: 92))
            c.saveGState()
            c.addEllipse(in: CGRect(x: 170, y: 6, width: 80, height: 80))
            c.clip()
            c.drawRadialGradient(
                shade([0xE9DB6C, 0xA4AE63, 0x697F45, 0x354025], [0, 0.42, 0.8, 1]),
                startCenter: CGPoint(x: 210, y: 46), startRadius: 4, endCenter: CGPoint(x: 210, y: 46),
                endRadius: 41, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            c.restoreGState()
            c.setFillColor(rgb(0x0D0A07))
            c.fillEllipse(in: CGRect(x: 211, y: 13, width: 20, height: 66))
            c.setFillColor(rgb(0xFFFFFF))
            c.fillEllipse(in: CGRect(x: 206, y: 20, width: 14, height: 14))
            // The letter of someone asleep.
            c.setLineJoin(.round)
            for (width, color) in [(15, 0xFFFFFF), (8, 0x55618C)] {
                c.setStrokeColor(rgb(color))
                c.setLineWidth(CGFloat(width))
                c.move(to: CGPoint(x: 15, y: 115))
                c.addLine(to: CGPoint(x: 49, y: 115))
                c.addLine(to: CGPoint(x: 15, y: 149))
                c.addLine(to: CGPoint(x: 49, y: 149))
                c.strokePath()
            }
            // What is under a tail.
            c.setStrokeColor(rgb(0x7A3B2E))
            c.setLineWidth(6)
            for k in 0..<3 {
                let a = CGFloat(k) * .pi / 3 + 0.26
                c.move(to: CGPoint(x: 96 + 19 * cos(a), y: 128 + 19 * sin(a)))
                c.addLine(to: CGPoint(x: 96 - 19 * cos(a), y: 128 - 19 * sin(a)))
                c.strokePath()
            }
        }
    }

    private func individualityBasePages() -> [CGImage] { [Self.palette.page(), Self.pictures()].compactMap { $0 } }

    var grade: Grade {
        Grade(
            rim: V4(0.085, 0.066, 0.042, 1.15), light: V4(1.25, 1.1, 1.25, 1),
            tone: V4(1.02, 1.0, 0.04, 1.01))
    }

    // MARK: Making

    func tune(_ study: inout Quadruped.Study) {
        // The face from the front, put where the profile has its eyes: the
        // two photographs disagree, and eyes made in the round sit on both.
        study.near = Skin.Face(1, 0.823, 0.1818, 0.335, 0.335)
        study.hip = Kitten.hip; study.shoulder = Kitten.shoulder; study.ear = Kitten.ear
        study.back = Kitten.back; study.paws = Kitten.paws
        study.tailRoot = Kitten.tailRoot; study.tailGrowth = Kitten.tailGrowth; study.tailRadius = Kitten.tailRadius
        if let fit = TabbyModel.fit {
            // Tripo's kitten brings its own legs and tail.
            study.fore = fit.fore; study.hind = fit.hind
            study.spread = fit.spread; study.ankles = fit.ankles
            study.tail = fit.tailLine; study.tailGrowth = 1
            // Its rump is deep under the hip joint: sitting, the joint stays
            // higher than the rig's own cat keeps it.
            study.seat = 0.25
            // Its long hind legs fold high at the hock in a swing unless
            // the paw trails back as a real cat's does.
            study.pawTrail = 0.85
        }
    }

    /// A sheet of points, `across` by `along`, lit on both sides.
    private func sheet(
        _ mesh: inout Skin, _ bone: Bone, _ paint: Paint, across: Int, along: Int,
        _ place: (Float, Float) -> (p: V, uv: UV?)
    ) {
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        func at(_ j: Int, _ i: Int) -> V {
            place(Float(min(across, max(0, i))) / Float(across), Float(min(along, max(0, j))) / Float(along)).p
        }
        for j in 0...along {
            for i in 0...across {
                let here = place(Float(i) / Float(across), Float(j) / Float(along))
                var n = simd_cross(at(j, i + 1) - at(j, i - 1), at(j + 1, i) - at(j - 1, i))
                if simd_length_squared(n) < 1e-16 { n = front3 }
                points.append((here.p, n, here.uv))
                if j < along && i < across {
                    let a = UInt32(j * (across + 1) + i), b = a + 1, c = a + UInt32(across + 1), d = c + 1
                    triangles += [a, b, c, b, d, c]
                }
            }
        }
        mesh.add(bone, paint, points: points, triangles: triangles)
    }

    func build(_ mesh: inout Skin, paint: Int) {
        if let model = TabbyModel.shared, TabbyModel.page != nil {
            buildModel(&mesh, model, paint: paint)
            return
        }
        let flat = paint, drawn = paint + 1
        TabbyHead.skull(&mesh, page: paint + 3, side: paint + 7)
        mesh.remove([.earL, .earR])
        // The hollows are read off the front study graded to the pink of
        // the skin under the hairs: the photograph's are lit from behind
        // and read grey on the model.
        let hollow = paint + 8 < mesh.textile.swatches.count ? paint + 8 : nil
        if !FelinePortrait.pinna(&mesh, actor: .tabby, page: paint + 3, side: 1, hollow: hollow)
            || !FelinePortrait.pinna(&mesh, actor: .tabby, page: paint + 3, side: -1, hollow: hollow)
        { ears(&mesh, drawn) }
        face(&mesh, flat, drawn)
        FelinePortrait.paws(&mesh, actor: .tabby, page: paint + 6)
        // The tail ends in a point, not a stump.
        mesh.rod(
            .tail11, ink(.stripe, flat), from: V(0, -0.0316, 0), to: V(0, -0.066, 0), radius: 0.0155, end: 0.006,
            sides: 9)
        things(&mesh, flat, drawn)
    
        buildIndividuality(&mesh, page: paint + 2)
        QuadrupedFinish.limbs(&mesh, actor: .tabby, page: paint + 6)
        QuadrupedFinish.settleBelly(&mesh, actor: .tabby)
        QuadrupedFinish.compact(&mesh)
        AnimalKeepsakes.recordPaws(mesh, actor: .tabby)
        AnimalContact.record(mesh, actor: .tabby,
            bones: Set(Self.limbs.flatMap { [$0.upper, $0.lower, $0.end, $0.paw] } + [.head, Part.jaw]))
    }

    /// Tripo's kitten, whole, on the rig: the props of its turns are ours.
    /// Pages: the palette, the drawn pictures, the colours of its own
    /// things, then the model's texture (`pages`).
    private func buildModel(_ mesh: inout Skin, _ model: RiggedModel, paint: Int) {
        things(&mesh, paint, paint + 1)
        buildIndividuality(&mesh, page: paint + 2)
        if let fit = TabbyModel.fit {
            glints(&mesh, fit, paint)
            lids(&mesh, fit, page: paint + 3)
            whiskers(&mesh, fit, paint)
            mouth(&mesh, fit, paint)
        }
        mesh.bind(model, page: paint + 3, follow: TabbyModel.follow(model), place: TabbyModel.place(model))
        AnimalKeepsakes.recordPaws(mesh, actor: .tabby)
        AnimalContact.record(mesh, actor: .tabby,
            bones: Set(Self.limbs.flatMap { [$0.upper, $0.lower, $0.end, $0.paw] } + [.head, Part.jaw]))
    }

    /// Lids for the model's painted eyes: a fold of the fur over each, a
    /// dark line along its edge, on the dome of the eye. Each hangs from
    /// the top of its eye and is drawn down over it (`dress`); open, it is
    /// nothing. It starts a little above the eye, its top edge and corners
    /// sunk into the fur of the brow, so no rim of it shows: only the fur
    /// coming down and the line where it shuts.
    private func lids(_ mesh: inout Skin, _ fit: TabbyModel.Fit, page: Int) {
        let r = fit.eyeSize, dome = 3.6 * r
        for (bone, side) in [(Part.lidL, Float(1)), (Part.lidR, Float(-1))] {
            let fur = side > 0 ? fit.lidL : fit.lidR
            let first = mesh.vertices.count
            sheet(&mesh, bone, Paint(page, fur.x, fur.y), across: 14, along: 12) { u, v in
                // Shut, the edge is the curve of a closed cat's eye: low in
                // the middle, up at the corners.
                let across = 2 * u - 1
                let x = across * 1.18 * r, y = r * (0.3 - v * (2.4 - 0.5 * across * across))
                let below = y + 1.05 * r
                let sunk = 0.005 * max(0, 1 - v / 0.2) + 0.004 * max(0, abs(across) - 0.75) / 0.25
                let z = 0.005 + 0.006 * v + sqrt(max(0, dome * dome - x * x - below * below)) - dome - sunk
                // Fur, a darker fold of it, and the dark line where it shuts.
                return (V(x, y, z), v > 0.86 ? fit.lash : v > 0.62 ? fit.stripe : fur)
            }
            // Drawn as the model is (Kinetic.metal: a bound model's points),
            // so the fold of fur is lit as the fur round it. The sheet's own
            // normals face into the head; out, they take the light the fur
            // round them takes.
            for k in first..<mesh.vertices.count {
                mesh.vertices[k].uv.z = -0.25
                mesh.vertices[k].uv.w = -1
                let n = mesh.vertices[k].normal
                mesh.vertices[k].normal = V4(-n.x, -n.y, -n.z, n.w)
            }
        }
    }

    /// A window caught in each eye, up and toward the light, as the cat
    /// made in code has (TabbyHead.eye): the model's painted eyes sit in a
    /// shallow dish, so the light alone makes no clear highlight in them.
    /// The lids, shut, lie over it.
    private func glints(_ mesh: inout Skin, _ fit: TabbyModel.Fit, _ flat: Int) {
        let glint = Self.palette.paint(Ink.white.rawValue, on: flat, glow: 0.7)
        let r = fit.eyeSize
        for side: Float in [1, -1] {
            let axes = fit.lid(side).axes, eye = side > 0 ? fit.eyeL : fit.eyeR
            let at = eye + axes * V(-0.26 * side * r, 0.3 * r, 0.0025)
            mesh.ball(.head, glint, at: at - fit.head, radii: V(0.085, 0.07, 0.02) * r, rot: axes, rings: 4, sides: 10)
        }
    }

    /// Fine whiskers from the pads of the muzzle, five a side in a fan:
    /// out to the side and a little ahead, the upper ones level, the lower
    /// ones down, each curving forward toward its tip. Tripo's own hung
    /// like a beard and were as thick as the fur (prep.py folds them away).
    private func whiskers(_ mesh: inout Skin, _ fit: TabbyModel.Fit, _ flat: Int) {
        guard let padL = fit.padL, let padR = fit.padR else { return }
        let white = ink(.white, flat, light: 1.05)
        for (pad, side) in [(padL, Float(1)), (padR, Float(-1))] {
            for k in 0..<5 {
                let f = Float(k) / 4
                // Rows from the top of the pad down; the lower ones shorter.
                let root = pad - fit.head + V(-0.003 * f, 0.007 - 0.014 * f, 0)
                var way = simd_normalize(V(0.34 - 0.1 * f, 0.16 - 0.5 * f, side))
                let length = (0.125 - 0.022 * f) / 3
                var at = root
                for part in 0..<3 {
                    let r0 = 0.00072 * (1 - Float(part) / 3.4), r1 = 0.00072 * (1 - Float(part + 1) / 3.4)
                    let to = at + way * length
                    mesh.rod(.head, white, from: at, to: to, radius: r0, end: r1, rounded: false, sides: 5)
                    at = to
                    // Each bends ahead, and droops a little at the end.
                    way = simd_normalize(way + V(0.16, -0.05 - 0.05 * f, 0))
                }
            }
        }
    }

    /// The inside of the mouth, out of sight until the jaw drops: the roof
    /// and two small fangs on the head; the floor, the tongue and the lower
    /// fangs on the jaw (Part.jaw, hung at the model's hinge by `dress`).
    private func mouth(_ mesh: inout Skin, _ fit: TabbyModel.Fit, _ flat: Int) {
        guard let hinge = fit.hinge, let gape = fit.gape, let corner = fit.corner else { return }
        // The parting runs round the muzzle from corner to corner: the
        // inside fills all of its width (`corner.z` is half of it, `gape.z`
        // its middle across), short of the skin when the mouth is shut.
        let wide = 0.6 * corner.z, mid = V(0, 0, gape.z)
        let dark = ink(.mouth, flat, light: 1.6), tongue = ink(.tongue, flat, gloss: 0.3)
        let tooth = ink(.white, flat, gloss: 0.4)
        let front = V(gape.x, gape.y, 0) + mid
        func onHead(_ p: V) -> V { p - fit.head }
        func onJaw(_ p: V) -> V { p - hinge }
        mesh.ball(.head, dark, at: onHead(front + V(-0.03, 0.012, 0)), radii: V(0.028, 0.016, wide), rings: 8, sides: 16)
        mesh.ball(Part.jaw, dark, at: onJaw(front + V(-0.032, 0.018, 0)), radii: V(0.028, 0.02, wide), rings: 8, sides: 16)
        // The tongue lies on the floor of the mouth, just behind the lower lip.
        mesh.ball(Part.jaw, tongue, at: onJaw(front + V(-0.022, -0.0015, 0)), radii: V(0.016, 0.005, 0.45 * wide),
                  rings: 6, sides: 10)
        for z: Float in [-0.009, 0.009] {
            mesh.rod(.head, tooth, from: onHead(front + V(-0.012, 0.002, z)), to: onHead(front + V(-0.011, -0.007, z)),
                     radius: 0.0016, end: 0.0003, rounded: false, sides: 6)
            mesh.rod(Part.jaw, tooth, from: onJaw(front + V(-0.015, -0.006, z * 0.9)),
                     to: onJaw(front + V(-0.014, 0.002, z * 0.9)), radius: 0.0014, end: 0.0003, rounded: false, sides: 6)
        }
    }

    /// The model's ears stand where it has them on its skull. The rig's
    /// own turn of each (laid back in a run, thrown by a stop) is kept;
    /// its resting lean, made for the ears built in code, is not.
    private func placeEars(_ sk: inout Skeleton, _ fit: TabbyModel.Fit) {
        let skull = sk.turn(.head), at = sk.origin(.head)
        for (bone, side, base) in [(Bone.earL, Float(1), fit.earL), (Bone.earR, Float(-1), fit.earR)] {
            let rest = rz(0.068 * side) * rx(side * 0.2) * ry(-0.23 * side)
            let own = skull.transpose * sk.turn(bone) * rest.transpose
            sk.put(bone, at: at + skull * (base - fit.head), rot: skull * own)
        }
    }

    /// A sitting cat rests on its hocks: the long last part of each hind
    /// leg lies along the ground from the toes back under the rump, and the
    /// knee comes forward beside the belly. The rig's sit keeps that part
    /// standing, which leaves the model's knee up behind like a lump.
    private func sitOnHocks(_ sk: inout Skeleton, _ sit: Float) {
        let amount = ease(sit)
        guard amount > 0.001 else { return }
        let was = Cat(sk)
        var cat = was
        for (i, leg) in Self.limbs.enumerated() where !leg.fore {
            cat.ankles[i] = mixf(was.ankles[i], 1.42, amount)
            cat.poles[i] = V(1, 0.35, 0)
        }
        cat.level = 1
        pose(&sk, from: was, to: cat)
    }

    /// A cat on the move carries its head low, the eyes under the line of
    /// its back (photographs: about three quarters of the height at the
    /// withers); standing, a little lower than the model was made with it.
    /// Sitting, it holds it up.
    private func carryHead(_ sk: inout Skeleton, _ m: LiveMotion) {
        let moving = ease(Float(m.pace)) * (1 - ease(Float(m.air)))
        let low = (TabbyCarriage.standing + TabbyCarriage.walking * moving) * (1 - ease(Float(m.sit)))
        guard low > 0.0005 else { return }
        let was = Cat(sk)
        var cat = was
        // Lowered on a reaching neck, not pushed down into it: the head
        // goes forward as it goes down, so the skin of the nape is not
        // folded.
        cat.nod = V(TabbyCarriage.ahead * moving + TabbyCarriage.reach * low, -low, 0)
        cat.pitch = TabbyCarriage.nose * moving * (1 - ease(Float(m.sit)))
        pose(&sk, from: was, to: cat)
    }

    /// Two ears in the round, on the rig's own ear bones: a cupped
    /// triangle, skin inside, coat behind. They stand in the top of the
    /// skull, a little below where the rig turns them.
    private func ears(_ mesh: inout Skin, _ page: Int) {
        mesh.remove([.earL, .earR])
        for (bone, side) in [(Bone.earL, Float(1)), (Bone.earR, Float(-1))] {
            let open = ry(side * 0.98)
            func shell(_ u: Float, _ t: Float, _ grow: Float, _ back: Float) -> V {
                let x = 2 * u - 1
                let width = 0.05 * pow(1 - t, 0.7) * (1 - 0.1 * t) * grow
                let hollow = 0.02 * (1 - x * x) * pow(1 - t, 0.55) + back
                let p = V(-0.004 - 0.014 * t + x * width, 0.03 + 0.092 * t * (0.96 + 0.04 * grow), -side * hollow)
                return open * p
            }
            let inside = Picture.earIn, outside = Picture.earOut
            sheet(&mesh, bone, Paint(page, 0, 0), across: 8, along: 9) { u, t in
                (shell(u, t, 1, 0), mix2(UV(inside.from.x, inside.to.y), UV(inside.to.x, inside.from.y), 0) + UV(
                    (inside.to.x - inside.from.x) * (side > 0 ? u : 1 - u), -(inside.to.y - inside.from.y) * t))
            }
            sheet(&mesh, bone, Paint(page, 0, 0), across: 8, along: 9) { u, t in
                (shell(u, t, 1.09, 0.007), UV(
                    mixf(outside.from.x, outside.to.x, u), mixf(outside.to.y, outside.from.y, t)))
            }
        }
    }

    /// Eyes, lids, nose, whiskers and the lower jaw.
    private func face(_ mesh: inout Skin, _ flat: Int, _ drawn: Int) {
        for (lid, side) in [(Part.lidL, Float(1)), (Part.lidR, Float(-1))] {
            TabbyHead.eye(&mesh, page: flat + 3, pupil: ink(.dark, flat),
                          glint: Self.palette.paint(Ink.white.rawValue, on: flat, glow: 0.7), side: side)
            TabbyHead.lid(&mesh, page: flat + 3, bone: lid, side: side)
        }
        // The leather of the nose: a rounded wedge, wider above than below,
        // wet enough to catch the light.
        let grow = TabbyHead.grow
        mesh.ball(.head, ink(.nose, flat, gloss: 0.6), at: Head.nose, radii: V(0.0085, 0.0105, 0.0175) * 1.15,
                  rings: 8, sides: 14)
        // Whiskers: three a side from the pad of the muzzle, fanned so
        // that they show from the side as well as from the front.
        let white = ink(.white, flat, light: 1.05)
        for side: Float in [1, -1] {
            let root = TabbyHead.whiskers(side)
            for (k, way) in [V(0.42, 0.2, 0.7), V(0.36, -0.06, 0.78), V(0.2, -0.34, 0.72)].enumerated() {
                let d = simd_normalize(V(way.x, way.y, way.z * side))
                let from = root + V(-0.004 * Float(k), -0.006 * Float(k), 0) * grow
                mesh.rod(
                    .head, white, from: from, to: from + d * (0.125 - 0.012 * Float(k)) * grow, radius: 0.00050,
                    end: 0.00011, rounded: false, sides: 5)
            }
        }
        // The lower jaw, from its hinge forward: chin outside, mouth and
        // tongue on top of it, out of sight until it drops.
        // The chin wears the fur of the photographed chin, lit as the
        // rest of the coat is.
        // Grown with the head, and as short as its muzzle.
        let jaw = V(0.86, 1, 1) * grow
        let chin = Paint(flat + 4, 0.735, 0.715).finished(.photograph)
        mesh.ball(Part.jaw, chin, at: V(0.034, -0.007, 0) * jaw, radii: V(0.04, 0.012, 0.027) * jaw, rings: 10, sides: 14)
        mesh.ball(Part.jaw, ink(.mouth, flat), at: V(0.032, 0.002, 0) * jaw, radii: V(0.036, 0.011, 0.023) * jaw,
                  rings: 8, sides: 12)
        mesh.ball(
            Part.jaw, ink(.tongue, flat, gloss: 0.3), at: V(0.04, 0.007, 0) * jaw, radii: V(0.027, 0.0065, 0.014) * jaw,
            rings: 6, sides: 10)
    }

    /// Toes on every paw, and the pads under them.
    private func paws(_ mesh: inout Skin, _ flat: Int) {
        let bean = ink(.bean, flat)
        for paw in [Bone.handL, .handR, .footL, .footR] {
            for z: Float in [-0.012, 0.012] {
                mesh.rod(
                    paw, ink(.cream, flat, light: 0.8), from: V(0.064, -0.022, z), to: V(0.05, 0.016, z * 1.3),
                    radius: 0.0028, rounded: false, sides: 5)
            }
            mesh.ball(paw, bean, at: V(0.006, -0.0318, 0), radii: V(0.017, 0.004, 0.015), rings: 4, sides: 8)
            for z: Float in [-0.019, 0, 0.019] {
                mesh.ball(paw, bean, at: V(0.04 - abs(z) * 0.35, -0.0295, z), radii: V(0.009, 0.0045, 0.0075), rings: 4, sides: 8)
            }
        }
    }

    /// What its turns bring out.
    private func things(_ mesh: inout Skin, _ flat: Int, _ drawn: Int) {
        // A bowl, standing on the bone's origin.
        mesh.lathe(
            Part.bowl, ink(.bowl, flat, gloss: 0.5),
            profile: [(0, 0.0001), (0, 0.092), (0.012, 0.1), (0.07, 0.128), (0.078, 0.126), (0.078, 0.118)], sides: 20)
        mesh.lathe(
            Part.bowl, ink(.glaze, flat, gloss: 0.4),
            profile: [(0.078, 0.118), (0.05, 0.1), (0.026, 0.07), (0.022, 0.0001)], sides: 20)
        // What is in it: a heap that goes down as it is eaten.
        // Keep the same heap height while giving it a base inside the bowl.
        mesh.ball(Part.food, ink(.kibble, flat), at: V(0, 0.054, 0), radii: V(0.095, 0.054, 0.095), rings: 6, sides: 14)
        for (k, crumb) in Part.crumbs.enumerated() {
            mesh.ball(
                crumb, ink(.kibble, flat, light: 1 + 0.12 * Float(k)), radii: V(0.02, 0.016, 0.018), rings: 5, sides: 8)
        }
        for zed in Part.zed {
            mesh.card(zed, page: drawn, from: Picture.zed.from, to: Picture.zed.to, size: UV(0.2, 0.2))
        }
        mesh.card(Part.mark, page: drawn, from: Picture.mark.from, to: Picture.mark.to, size: UV(0.075, 0.075))
        // A cushion to tread on: a flattened ball with a seam round it.
        mesh.ball(Part.cushion, ink(.cushion, flat), at: V(0, 0.066, 0), radii: V(0.21, 0.066, 0.17), rings: 8, sides: 18)
        mesh.lathe(
            Part.cushion, ink(.piping, flat), at: V(0, 0.066, 0),
            profile: [(-0.007, 0.203), (0, 0.214), (0.007, 0.203)], squash: 0.81, sides: 18)
    }

    // MARK: Small life, always

    /// What the face and ears show this frame. Turns write to it.
    private struct Mien {
        /// From open (0) to shut (1), each eye.
        var lidL: Float = 0, lidR: Float = 0
        /// How far the jaw hangs, in radians.
        var jaw: Float = 0
        /// Ears tipped back and laid out sideways, in radians.
        var earsBack: Float = 0, earsFlat: Float = 0
        var earL: Float = 0, earR: Float = 0
        var lids: Float {
            get { max(lidL, lidR) }
            set { lidL = newValue; lidR = newValue }
        }
    }

    /// A short pulse now and then: 1 for a moment, 0 otherwise.
    private func now(_ t: Float, every period: Float, at phase: Float, for seconds: Float) -> Float {
        let x = t / period + phase
        let s = (x - floor(x)) * period
        return ease(s / (0.3 * seconds)) * ease((seconds - s) / (0.6 * seconds))
    }

    private func idle(_ m: LiveMotion) -> Mien {
        let t = Float(m.seconds)
        var mien = Mien()
        let blink = max(now(t, every: 4.3, at: 0.2, for: 0.22), now(t, every: 7.9, at: 0.55, for: 0.26))
        mien.lids = max(0.35 * Float(m.tired), blink)
        mien.earL = 0.5 * now(t, every: 6.1, at: 0.7, for: 0.3)
        mien.earR = 0.5 * now(t, every: 8.7, at: 0.35, for: 0.34)
        return mien
    }

    /// Hang the made parts of the face on the head, wherever a turn has left it.
    private func dress(_ sk: inout Skeleton, _ mien: Mien) {
        let skull = sk.turn(.head)
        for (bone, own, side) in [(Bone.earL, mien.earL, Float(1)), (Bone.earR, mien.earR, Float(-1))] {
            let back = mien.earsBack + own, flat = mien.earsFlat
            guard abs(back) > 0.0005 || abs(flat) > 0.0005 else { continue }
            sk.move([bone], turn: skull * rx(side * flat) * rz(back) * skull.transpose, about: sk.origin(bone))
        }
        for (bone, shut, side) in [(Part.lidL, mien.lidL, Float(1)), (Part.lidR, mien.lidR, Float(-1))] {
            if let fit = TabbyModel.fit, TabbyModel.page != nil {
                let lid = fit.lid(side), amount = sat(shut)
                sk.attach(bone, to: .head, at: lid.at, rot: lid.axes,
                          scale: amount > 0.02 ? V(1, amount, 1) : .zero)
                continue
            }
            FelinePortrait.poseLid(&sk, bone, at: TabbyHead.seat(side), axes: Head.eyeAxes(side), amount: shut,
                                   height: TabbyHead.eyeRadii.y)
        }
        let open = max(0, mien.jaw)
        if let fit = TabbyModel.fit, TabbyModel.page != nil, let hinge = fit.hinge {
            // The model's lower jaw is part of its skin: always in place,
            // turned about its hinge. Its jaw is long, so it turns less
            // than the drawn cat's for the same gape.
            sk.attach(Part.jaw, to: .head, at: hinge - fit.head, rot: rz(-TabbyCarriage.gape * open), scale: V(1, 1, 1))
        } else if open > 0.002 {
            let size = ease(open / 0.1)
            sk.attach(Part.jaw, to: .head, at: Head.hinge, rot: rz(-open), scale: V(repeating: size))
        }
    }

    // MARK: The body, posed again

    /// The four legs: near fore, far fore, near hind, far hind.
    private static let limbs: [(upper: Bone, lower: Bone, end: Bone, paw: Bone, fore: Bool)] = [
        (.armL, .elbowL, .wristL, .handL, true), (.armR, .elbowR, .wristR, .handR, true),
        (.thighL, .calfL, .shinL, .footL, false), (.thighR, .calfR, .shinR, .footR, false),
    ]

    /// The back as the rig bends it: one arc between hip and shoulder.
    private struct Trunk {
        /// The middle between hip and shoulder, the pitch of the line
        /// through them (nose up is positive) and how far the back arches.
        var root: UV, bank: Float, bend: Float
        /// The hips carried to the near side, the chest staying.
        var sway: Float = 0

        private func arc(_ x: Float) -> (p: UV, a: Float) {
            let limit = 1.12 * Made.half
            let inside = max(-limit, min(limit, x))
            let k = bend / Made.half
            var p =
                abs(k) < 0.0001
                ? UV(inside, -0.5 * k * inside * inside) : UV(sin(k * inside) / k, (cos(k * inside) - 1) / k)
            let a = -k * inside
            p += UV(cos(a), sin(a)) * (x - inside)
            return (p, a)
        }
        /// A place on the line of the back and which way it runs there.
        func line(_ x: Float) -> (at: UV, turn: Float) {
            let here = arc(x), sag = arc(Made.half).p.y
            return (root + turned(here.p - UV(0, sag), bank), bank + here.a)
        }
        func side(_ x: Float) -> Float { sway * (Made.half - x) / (2 * Made.half) }
        var yaw: Float { atan(sway / (2 * Made.half)) }
        func place(_ x: Float, _ y: Float) -> V {
            let l = line(x)
            let p = l.at + turned(UV(0, y), l.turn)
            return V(p.x, p.y, side(x))
        }
        var hip: V { place(-Made.half, 0) }
        var chest: V { place(Made.half, 0) }
    }

    /// What a turn may change about the body. It is read from what the rig
    /// made, so a turn that changes nothing leaves the rig's pose as it is.
    private struct Cat {
        var trunk: Trunk
        /// Each paw, the angle of the last part of its leg from straight
        /// down, and which way its knee or elbow points.
        var toes: [V], ankles: [Float], poles: [V]
        /// The head: carried further, and turned in its own axes.
        var nod = V.zero
        var pitch: Float = 0, yaw: Float = 0, tilt: Float = 0
        /// The way each link of the tail points, from root (0) to tip (1),
        /// and how much of the tail that has.
        var tail: ((Float) -> Rotation)?
        var tailWeight: Float = 0
        /// Fur on end: the tail's, and the coat's.
        var puff: Float = 0, swell: Float = 0
        /// How far the paws lie flat whatever the legs above them do.
        var level: Float = 0

        init(_ sk: Skeleton) {
            let hip = (sk.origin(.thighL) + sk.origin(.thighR)) * 0.5
            let chest = (sk.origin(.armL) + sk.origin(.armR)) * 0.5
            let a = sk.turn(.cloth0).columns.0, b = sk.turn(.cloth16).columns.0
            let mid = (hip + chest) * 0.5, d = chest - hip
            trunk = Trunk(
                root: UV(mid.x, mid.y), bank: atan2(d.y, d.x), bend: (atan2(a.y, a.x) - atan2(b.y, b.x)) / 2.24)
            toes = TabbyCast.limbs.map { sk.origin($0.paw) }
            ankles = TabbyCast.limbs.map {
                let d = sk.origin($0.paw) - sk.origin($0.end)
                return atan2(d.x, -d.y)
            }
            poles = TabbyCast.limbs.map { $0.fore ? V(-1, 0, 0) : V(1, 0, 0) }
        }
    }

    /// Where the head comes to when the chest has moved.
    private func head(_ sk: Skeleton, _ was: Cat, _ now: Cat) -> (chest: V, nape: V, skull: Rotation) {
        let x = Made.half
        let before = was.trunk.line(x).turn - was.trunk.bank, after = now.trunk.line(x).turn - now.trunk.bank
        let carry = now.trunk.bank - was.trunk.bank + 0.3 * (after - before)
        let chest = sk.origin(.neck) + now.trunk.place(x, 0) - was.trunk.place(x, 0)
        var nape = chest + rz(carry) * (sk.origin(.head) - sk.origin(.neck)) + now.nod
        // A neck is only so long.
        let rest = sk.rests[Bone.neck.rawValue]
        let n = nape - chest, l = simd_length(n)
        if rest > 0.001, l > 0.0001 { nape = chest + n / l * max(0.56 * rest, min(1.17 * rest, l)) }
        let skull = rz(0.48 * carry) * sk.turn(.head) * ry(-now.yaw) * rz(now.pitch) * rx(now.tilt)
        return (chest, nape, skull)
    }

    /// Bring the mouth to a point, the head pitched so.
    private func bring(_ cat: inout Cat, _ sk: Skeleton, _ was: Cat, mouth: V, pitch: Float, by k: Float) {
        var plain = cat
        plain.nod = .zero; plain.pitch = 0; plain.yaw = 0; plain.tilt = 0
        let now = head(sk, was, plain)
        let ahead = now.skull.columns.0
        cat.nod = (mouth - rz(pitch) * Head.lips - now.nape) * k
        cat.pitch = (pitch - atan2(ahead.y, ahead.x)) * k
    }

    private func layTail(
        _ sk: inout Skeleton, from root: V, carried: Float = 0, shape: ((Float) -> Rotation)?, weight: Float,
        puff: Float = 0
    ) {
        let link = simd_length(sk.origin(.tail1) - sk.origin(.tail0))
        var at = root
        for (i, bone) in Bone.tail.enumerated() {
            let t = Float(i) / 11
            var r = rz(carried * (1 - t)) * sk.turn(bone)
            if let shape, weight > 0.0005 {
                r = Rotation(simd_slerp(simd_quatf(r), simd_quatf(shape(t)), min(1, weight)))
            }
            let wide = 1 + puff * (0.55 + 0.75 * sin(.pi * min(1, t * 1.1)))
            sk.put(bone, at: at, rot: r, scale: V(wide, 1, wide))
            at += r * V(0, -link, 0)
        }
    }

    /// Write a changed body back to the bones, as changes to what is there.
    private func pose(_ sk: inout Skeleton, from was: Cat, to now: Cat) {
        let neck = head(sk, was, now)
        let nape = sk.origin(.head)
        let turn = neck.skull * sk.turn(.head).transpose
        let unyaw = ry(now.trunk.yaw - was.trunk.yaw)
        for (band, x) in zip(Bone.cloth + [.trunk], Made.vertebrae + [0]) {
            let a = was.trunk.line(x), b = now.trunk.line(x)
            let from = V(a.at.x, a.at.y, was.trunk.side(x)), to = V(b.at.x, b.at.y, now.trunk.side(x))
            sk.move([band], by: to - from, turn: rz(b.turn) * unyaw * rz(-a.turn), about: from)
            if now.swell > 0.0005, band != .trunk {
                let tall = simd_length(sk.basis(band).columns.1)
                sk.put(band, at: sk.origin(band), rot: sk.turn(band), scale: V(1, tall * (1 + now.swell), 1 + now.swell))
            }
        }
        for (i, leg) in Self.limbs.enumerated() {
            let x = leg.fore ? Made.half : -Made.half
            let carried = now.trunk.place(x, 0) - was.trunk.place(x, 0)
            let toe = now.toes[i], a = now.ankles[i]
            let changed =
                simd_length_squared(carried) + simd_length_squared(toe - was.toes[i]) + abs(a - was.ankles[i])
                + simd_length_squared(now.poles[i] - was.poles[i])
            guard changed > 1e-9 else { continue }
            let length = sk.rests[leg.end.rawValue]
            let down = V(sin(a), -cos(a), 0)
            let reach = sk.limb(
                leg.upper, leg.lower, from: sk.origin(leg.upper) + carried, to: toe - down * length, pole: now.poles[i])
            var last = toe - reach.end
            let l = simd_length(last)
            last = l > 0.0001 ? last / l : down
            sk.lay(leg.end, from: reach.end, to: reach.end + last * max(0.52 * length, min(1.2 * length, l)), stretched: true)
            let end = reach.end + last * max(0.52 * length, min(1.2 * length, l))
            sk.put(leg.paw, at: end, rot: rz((a - was.ankles[i]) * (1 - now.level)) * sk.turn(leg.paw))
        }
        if simd_length_squared(neck.nape - nape) > 1e-12 || abs(now.pitch) + abs(now.yaw) + abs(now.tilt) > 1e-6
            || simd_length_squared(neck.chest - sk.origin(.neck)) > 1e-12
        {
            sk.move([.head, .earL, .earR], by: neck.nape - nape, turn: turn, about: nape)
            sk.lay(.neck, from: neck.chest, to: neck.nape, stretched: true)
        }
        let pelvis = now.trunk.line(-Made.half).turn - was.trunk.line(-Made.half).turn
        let root = now.trunk.place(Made.tail.x, Made.tail.y) - was.trunk.place(Made.tail.x, Made.tail.y)
        if simd_length_squared(root) > 1e-12 || abs(pelvis) > 1e-6 || now.tailWeight > 0.0005 || now.puff > 0.0005 {
            layTail(
                &sk, from: sk.origin(.tail0) + root, carried: pelvis, shape: now.tail, weight: now.tailWeight,
                puff: now.puff)
        }
    }

    /// The side of the body the viewer sees: 1 when it faces right.
    private func viewer(_ sk: Skeleton) -> Float { sk.toViewer.z >= 0 ? 1 : -1 }

    /// The height of a hop that begins at `start` and lasts `time`.
    private func hop(_ t: Float, from start: Float, for time: Float) -> Float {
        let x = t - start
        return x > 0 && x < time ? 0.5 * 13.4 * x * (time - x) : 0
    }

    // MARK: Emptying the bowl

    private func feast(_ take: Take, _ was: Cat, _ cat: inout Cat, _ mien: inout Mien, _ sk: inout Skeleton) {
        let w = take.w, t = take.t, v = viewer(sk)
        let begin: Float = 1.05, end = take.length - 1.9
        let eaten = sat((t - begin) / max(0.5, end - begin))
        // The bowl is set down in front of it and is taken away empty.
        let size = w * take.rise(0.05, 0.4) * (1 - take.ending(0.5, 0.2))
        let bowl = V(0.53, 0, 0)
        let settle = 1 + 0.3 * sin(.pi * take.rise(0.1, 0.55))
        let heap = max(0.04, 1 - 0.96 * eaten)
        sk.put(Part.bowl, at: bowl, scale: V(1.12 * size, 1.12 * size * settle, 1.12 * size))
        sk.put(Part.food, at: bowl + V(0, 0.024, 0), scale: V(1.12 * size, 1.12 * size * heap, 1.12 * size))
        // Head down in it, rump up, bolting the food and gulping.
        let down = w * take.rise(0.5, 1.05) * (1 - take.ending(1.9, 1.45))
        cat.trunk.root += UV(0.04, -0.075) * down
        cat.trunk.bank -= 0.2 * down
        let chew = sin(2 * .pi * 3.3 * t)
        let gulp = now(t - begin, every: 1.45, at: 0.62, for: 0.42) * take.rise(begin, begin + 0.3)
        let mouth = bowl + V(-0.015, 0.034 + 0.09 * heap + 0.014 * abs(chew) + 0.07 * gulp, 0)
        bring(&cat, sk, was, mouth: mouth, pitch: -1.0 + 0.5 * gulp, by: down)
        // Then it looks up at whoever might fill it again, and says so.
        let asks = w * take.ending(1.6, 1.25) * (1 - take.ending(0.5, 0.25))
        let meow = take.ending(1.15, 1.0) * (1 - take.ending(0.8, 0.62))
        cat.yaw += 0.9 * v * asks
        cat.pitch += 0.14 * asks
        cat.nod += V(-0.01, 0.025, 0) * asks
        mien.jaw = down * (0.1 + 0.16 * abs(chew) + 0.2 * gulp) + asks * 0.5 * meow
        mien.lids = mixf(mien.lids, 0.5, down) * (1 - 0.9 * asks)
        mien.earsBack = -0.12 * w * take.span(0.1, 0.9, soft: 0.2) + 0.25 * down
        // The tail goes straight up and shivers.
        let time = t
        cat.tail = { p in rz(-.pi + 0.3 - 0.55 * p * p + 0.07 * sin(2 * .pi * 8 * time - 6 * p)) }
        cat.tailWeight = max(down, asks)
        // Crumbs fly out of it, fall, bounce once and lie there.
        for (k, crumb) in Part.crumbs.enumerated() {
            let start = begin + 0.5 + 0.95 * Float(k) + 0.3 * take.seed
            let x = t - start
            guard x > 0, start < end - 0.2 else { continue }
            let vx: Float = [-0.6, 0.42, -0.32][k], vz: Float = [0.5, -0.3, 0.75][k] * v
            let from = bowl + V(0, 0.1, 0)
            let vy: Float = 2.1, g: Float = 13.4, floor: Float = 0.016
            let first = (vy + sqrt(vy * vy + 2 * g * (from.y - floor))) / g
            var p = from
            if x < first {
                p += V(vx * x, vy * x - 0.5 * g * x * x, vz * x)
            } else {
                let y = x - first, back: Float = 0.8, second = 2 * back / g
                p = V(from.x + vx * first, floor, vz * first) + V(vx, 0, vz) * (0.45 * min(y, second))
                if y < second { p.y += back * y - 0.5 * g * y * y }
            }
            sk.put(crumb, at: p, rot: rz(-vx * 9 * min(x, first + 0.12)), scale: size * ease(x / 0.07))
        }
    }

    // MARK: Washing its face

    private func wash(_ take: Take, _ was: Cat, _ cat: inout Cat, _ mien: inout Mien, _ sk: inout Skeleton) {
        let w = take.w, t = take.t
        let up = w * take.rise(0.6, 1.05) * (1 - take.ending(1.0, 0.55))
        let licking = take.span(1.0, 2.35, soft: 0.2)
        let washing = take.rise(2.35, 2.7) * (1 - take.ending(1.15, 0.9))
        let lick = sin(2 * .pi * 3.2 * t)
        let c = 2 * .pi * (t - 2.35) / 0.8
        // The head comes down to the paw and pushes into each stroke.
        cat.nod = V(0.01, -0.05 + 0.01 * lick * licking, 0) * up
        cat.pitch = up * (-0.42 + washing * (0.16 + 0.1 * cos(c)))
        cat.tilt = up * washing * 0.28
        let frame = head(sk, was, cat)
        // Licked in front of the mouth, then drawn from behind the ear
        // over the eye to the nose, round and round.
        let licked = V(0.212, -0.04 + 0.012 * lick, 0.022)
        let stroke = V(0.105 + 0.085 * sin(c), 0.05 + 0.062 * cos(c), 0.088 - 0.022 * sin(c))
        cat.toes[0] = mix3(cat.toes[0], frame.nape + frame.skull * mix3(licked, stroke, washing), up)
        cat.ankles[0] += (2.7 - cat.ankles[0]) * up
        cat.poles[0] = mix3(cat.poles[0], V(0.25, -1, 0.3), up)
        mien.jaw = up * licking * (0.2 + 0.08 * lick)
        mien.lidL = mixf(mien.lidL, 1, up * max(0.45 * licking, washing))
        mien.lidR = mixf(mien.lidR, 0.6, up * max(licking, washing))
        mien.earL += 0.7 * up * washing * sat(0.5 + 0.5 * cos(c + 0.5))
        cat.tail = laidRound(t)
        cat.tailWeight = w * take.rise(0.2, 0.9) * (1 - take.ending(0.7, 0.3))
    }

    // MARK: Stretching and yawning

    private func stretch(_ take: Take, _ was: Cat, _ cat: inout Cat, _ mien: inout Mien, _ sk: inout Skeleton) {
        let w = take.w, t = take.t, v = viewer(sk)
        // Front down and rump up first, then one hind leg drawn out behind.
        let bow = w * take.rise(0.3, 1.1) * (1 - take.rise(2.5, 3.1))
        let trail = w * take.rise(2.9, 3.5) * (1 - take.ending(1.0, 0.45))
        let quiver = sin(2 * .pi * 11 * t)
        cat.trunk.root += UV(0.045, -0.103) * bow + UV(0.085, 0.012) * trail
        cat.trunk.bank += -0.52 * bow + 0.1 * trail
        cat.trunk.bend += (-0.3 + 0.012 * quiver) * bow - 0.14 * trail
        for i in 0..<2 {
            // The forepaws walk out, one and then the other, and back.
            let start = 0.3 + 0.2 * Float(i), back = 2.5 + 0.2 * Float(i)
            let step = take.rise(start, start + 0.32), home = take.rise(back, back + 0.32)
            cat.toes[i].x += (0.3 - 0.03 * Float(i)) * w * step * (1 - home)
            cat.toes[i].y += 0.05 * w * (sin(.pi * step) + sin(.pi * home))
            cat.ankles[i] += (1.3 - cat.ankles[i]) * bow
            // Follow the foreleg's bend plane through the shoulder rather
            // than projecting a pole that can become parallel to the reach.
            let shoulder = sk.origin(Self.limbs[i].upper)
                + cat.trunk.place(Made.half, 0) - was.trunk.place(Made.half, 0)
            let down = V(sin(cat.ankles[i]), -cos(cat.ankles[i]), 0)
            let wrist = cat.toes[i] - down * sk.rests[Self.limbs[i].end.rawValue]
            let sideAxis = sk.turn(.trunk).columns.2
            let bend = simd_cross(wrist - shoulder, sideAxis)
            cat.poles[i] = simd_length_squared(bend) > 1e-8
                ? simd_normalize(bend) + sideAxis * (i == 0 ? 0.012 : -0.012) : V(-1, 0.1, 0)
        }
        let hind = v > 0 ? 2 : 3
        cat.toes[hind] += V(-0.3, 0.1 + 0.006 * quiver, 0) * trail
        cat.ankles[hind] += (-1.15 - cat.ankles[hind]) * trail
        let yawn = w * take.span(0.9, 2.5, soft: 0.5)
        cat.nod = V(-0.04, 0.085, 0) * bow + V(0.03, -0.02, 0) * trail
        cat.pitch = 0.5 * bow + 0.35 * yawn - 0.1 * trail
        mien.jaw = 0.95 * yawn
        mien.lids = mixf(mien.lids, 1, max(yawn, 0.6 * bow, 0.5 * trail))
        mien.earsBack = 0.5 * yawn
        mien.earsFlat = 0.4 * yawn
        cat.tail = { p in rz(-2.1 - 1.7 * p) }
        cat.tailWeight = max(bow, 0.6 * trail)
    }

    // MARK: Loafing and nodding off

    private func loaf(_ take: Take, _ was: Cat, _ cat: inout Cat, _ mien: inout Mien, _ sk: inout Skeleton) {
        let w = take.w, t = take.t, v = viewer(sk)
        let folding = take.rise(0.2, 1.2), rising = take.ending(0.85, 0.2)
        let fold = w * folding * (1 - rising)
        let asleep = take.rise(1.6, 3.0) * (1 - take.ending(1.5, 1.2))
        let breath = sin(2 * .pi * 0.42 * t)
        cat.trunk.root.y += (Kitten.loafHeight + 0.006 * breath - cat.trunk.root.y) * fold
        cat.trunk.bend += 0.2 * fold
        cat.level = fold
        // Paws tucked under the chest, hocks on the ground.
        let lift = 0.03 * w * (sin(.pi * folding) + sin(.pi * rising))
        for i in 0..<4 {
            let fore = i < 2
            cat.toes[i].x += (fore ? -0.045 : 0.1) * fold
            cat.toes[i].y += lift
            cat.ankles[i] += ((fore ? -1.2 : 1.35) - cat.ankles[i]) * fold
            cat.poles[i] = mix3(cat.poles[i], fore ? V(-1, 0.35, 0) : V(1, 0.45, 0), fold)
        }
        // The head sinks, and comes up again with a start.
        let cycle = max(0, t - 2.2) / 2.6
        let part = cycle - floor(cycle)
        let sink = asleep * (part < 0.84 ? ease(part / 0.84) : 1 - ease((part - 0.84) / 0.16))
        cat.nod = V(-0.035, -0.02 - 0.03 * sink, 0) * fold
        cat.pitch = -0.4 * sink * fold
        mien.lids = mixf(mien.lids, 0.55 + 0.45 * sink, fold * asleep)
        mien.earsFlat = 0.3 * fold * asleep
        let time = t
        cat.tail = { p in
            let round = 2.7 * sat((p - 0.25) / 0.75)
            return Skeleton.swing(
                from: V(0, -1, 0), to: V(-cos(round), -1.3 * sat(1 - p / 0.4), v * sin(round) + 0.001))
                * rz(0.1 * p * sin(1.3 * time))
        }
        cat.tailWeight = fold
        // What it breathes out floats up and thins away.
        let frame = head(sk, was, cat)
        for (k, zed) in Part.zed.enumerated() {
            let since = t - 2.2 - 1.3 * Float(k)
            guard since > 0 else { continue }
            let u = since / 2.6 - floor(since / 2.6)
            let size = w * asleep * ease(u / 0.2) * (1 - ease((u - 0.6) / 0.4)) * (0.55 + 0.45 * u)
            let at = frame.nape + V(0.1 + 0.16 * u + 0.03 * sin(5 * u), 0.14 + 0.44 * u, 0.2 * v)
            sk.put(zed, at: at, rot: sk.facingViewer * rz(0.25 * sin(4 * u)), scale: size)
        }
    }

    // MARK: Startled, with its fur on end

    private func puff(_ take: Take, _ was: Cat, _ cat: inout Cat, _ mien: inout Mien, _ sk: inout Skeleton) -> V {
        let w = take.w, t = take.t, v = viewer(sk)
        let up = w * take.rise(0.06, 0.28) * (1 - take.ending(0.95, 0.4))
        let fluffed = w * take.rise(0.06, 0.22) * (1 - take.ending(0.45, 0.1))
        let flinch = w * take.span(0, 0.14, soft: 0.07)
        cat.trunk.root.y += -0.05 * flinch + 0.04 * up
        cat.trunk.bend += 0.95 * up
        cat.swell = 0.09 * fluffed
        cat.puff = 1.7 * fluffed
        let time = t
        cat.tail = { p in rz(-.pi + 0.1 - 0.25 * p + 0.05 * sin(2 * .pi * 13 * time - 4 * p)) }
        cat.tailWeight = fluffed
        cat.nod = V(-0.035, -0.06, 0) * up
        cat.yaw = 0.75 * v * up
        cat.pitch = -0.12 * up
        mien.lids = mien.lids * (1 - up)
        mien.earsFlat = 1.0 * up
        mien.earsBack = 0.45 * up
        mien.jaw = 0.5 * w * take.span(0.5, take.length - 1.0, soft: 0.2)
        // Straight up off all four feet, then two stiff little hops.
        let height = hop(t, from: 0.12, for: 0.4) + hop(t, from: 0.95, for: 0.17) + hop(t, from: 1.3, for: 0.17)
        return V(0, w * height, 0)
    }

    // MARK: On its back, belly up

    private func flop(
        _ take: Take, _ was: Cat, _ cat: inout Cat, _ mien: inout Mien, _ sk: inout Skeleton
    ) -> (shift: V, roll: Float, over: Float) {
        let w = take.w, t = take.t, v = viewer(sk)
        let down = w * take.rise(0, 0.5) * (1 - take.ending(0.5, 0.1))
        let over = w * take.rise(0.3, 1.0) * (1 - take.ending(1.05, 0.4))
        let wriggle = sin(2 * .pi * 1.5 * t)
        cat.trunk.root.y += (0.2 - cat.trunk.root.y) * down
        cat.trunk.bend += (-0.12 + 0.05 * wriggle) * over
        // Legs folded loosely over the belly, the forepaws treading air.
        let chest = cat.trunk.chest, hip = cat.trunk.hip
        for i in 0..<4 {
            let fore = i < 2, side: Float = i % 2 == 0 ? 1 : -1
            let paddle = sin(2 * .pi * 2.1 * t + (i % 2 == 0 ? 0 : .pi))
            let to =
                fore
                ? chest + V(0.07 + 0.02 * paddle, -0.19 + 0.035 * paddle, 0.06 * side)
                : hip + V(0.13 + 0.03 * paddle, -0.2, 0.085 * side)
            cat.toes[i] = mix3(cat.toes[i], to, over)
            cat.ankles[i] += ((fore ? 0.9 : 0.8) - cat.ankles[i]) * over
        }
        // The model's whiskers hang long: its head rests less low, or they
        // go through the floor.
        let model = TabbyModel.page != nil
        cat.nod = V(0.02, model ? -0.2 : -0.13, 0) * over
        cat.pitch = (model ? 0.15 : 0.25) * over
        mien.lids = mixf(mien.lids, 0.7, over)
        mien.jaw = 0.12 * over
        let roll = -v * (2.3 + 0.16 * wriggle) * over
        return (V(0, (0.18 - cat.trunk.root.y) * over, 0), roll, over)
    }

    /// A folded paw meets the shelf during the roll. Rebend just that leg,
    /// keeping its horizontal contact and leaving the belly and other legs alone.
    private func settleFlopPaws(_ sk: inout Skeleton) {
        for leg in Self.limbs {
            let axes = sk.basis(leg.paw), turn = sk.turn(leg.paw)
            let scale = V(simd_length(axes.columns.0), simd_length(axes.columns.1), simd_length(axes.columns.2))
            let root = sk.origin(leg.upper), knee = sk.origin(leg.lower), ankle = sk.origin(leg.end)
            let lengths = (simd_distance(root, knee), simd_distance(knee, ankle))
            var pole = knee - (root + ankle) * 0.5
            if simd_length_squared(pole) < 1e-8 { pole = V(leg.fore ? -1 : 1, 0.2, 0) }
            for _ in 0..<3 {
                let low = AnimalContact.minimum(sk, actor: .tabby, bones: [leg.end, leg.paw])
                let rootLow = AnimalContact.minimum(sk, actor: .tabby, bones: [leg.upper])
                let lift = max(0, 0.002 - low), tuck = max(0, 0.002 - rootLow)
                if lift < 0.0001, tuck < 0.0001 { break }
                let target = sk.origin(leg.paw) + V(0, lift, 0)
                let offset = sk.origin(leg.paw) - sk.origin(leg.end)
                let joint = target - offset
                let start = sk.origin(leg.upper) + V(0, tuck, 0)
                let reach = sk.limb(leg.upper, leg.lower, from: start, to: joint, pole: pole, lengths: lengths)
                sk.lay(leg.upper, from: start, to: reach.joint, stretched: true)
                sk.lay(leg.lower, from: reach.joint, to: joint, stretched: true)
                sk.lay(leg.end, from: joint, to: target, stretched: true)
                sk.put(leg.paw, at: target, rot: turn, scale: scale)
            }
            AnimalContact.clearJoint(&sk, actor: .tabby, upper: leg.upper, lower: leg.lower, end: leg.end)
        }
    }

    // MARK: Turning its back

    private func snub(_ take: Take, _ cat: inout Cat, _ mien: inout Mien, _ sk: inout Skeleton) -> (
        spin: Float, high: Float, hmph: Float
    ) {
        let w = take.w, t = take.t, v = viewer(sk)
        let away = w * take.rise(0.15, 0.9) * (1 - take.ending(0.8, 0.15))
        let high = w * take.rise(0.7, 1.15) * (1 - take.ending(0.95, 0.6))
        let hmph = take.rise(1.9, 2.15) * (1 - take.ending(1.0, 0.8))
        let flick = now(t, every: 0.9, at: 0.3, for: 0.3) * take.rise(1.3, 1.5)
        cat.tail = { p in rz(-.pi + 0.08 + 0.3 * p * p + 0.5 * p * flick) }
        cat.tailWeight = high
        cat.nod = V(0, 0.03, 0) * away
        cat.pitch = 0.3 * hmph * away
        mien.lids = mixf(mien.lids, 0.5 + 0.5 * hmph, away)
        mien.earsBack = 0.3 * hmph * away
        return (v * 1.2 * away, high, hmph)
    }

    // MARK: Asking for more

    /// The tail laid round on the ground beside it, as it sits.
    private func laidRound(_ time: Float) -> (Float) -> Rotation {
        { p in
            Skeleton.swing(from: V(0, -1, 0), to: V(-cos(2.2 * p), -1.1 * sat(1 - p / 0.35), sin(2.2 * p)))
                * rz(0.12 * p * sin(1.7 * time))
        }
    }

    private func beg(_ take: Take, _ was: Cat, _ cat: inout Cat, _ mien: inout Mien, _ sk: inout Skeleton) {
        let w = take.w, t = take.t
        // Sitting up to whoever touched it, one paw beside its head, beckoning.
        let up = w * take.rise(0.5, 0.9) * (1 - take.ending(0.85, 0.45))
        let wave = sin(2 * .pi * 2.3 * t)
        let chest = cat.trunk.chest
        cat.toes[0] = mix3(cat.toes[0], V(chest.x + 0.1 + 0.03 * wave, chest.y + 0.2, 0.21), up)
        cat.ankles[0] += (2.3 + 0.55 * wave - cat.ankles[0]) * up
        cat.poles[0] = mix3(cat.poles[0], V(0, -1, 0.6), up)
        // And it says so, twice.
        let meow = max(take.span(1.0, 1.55, soft: 0.15), take.span(2.1, 2.75, soft: 0.15)) * (1 - take.ending(0.7, 0.5))
        mien.jaw = 0.55 * w * meow
        cat.pitch = up * (0.1 + 0.12 * meow)
        cat.tilt = up * 0.2 * sin(2 * .pi * 0.55 * t)
        cat.nod = V(0, 0.015 * meow, 0) * up
        mien.lids = mien.lids * (1 - up)
        mien.earsBack = -0.15 * up
        cat.tail = laidRound(t)
        cat.tailWeight = w * take.rise(0.2, 0.9) * (1 - take.ending(0.7, 0.3))
    }

    // MARK: Treading a cushion

    private func knead(_ take: Take, _ was: Cat, _ cat: inout Cat, _ mien: inout Mien, _ sk: inout Skeleton) {
        let w = take.w, t = take.t
        let size = w * take.rise(0.05, 0.45) * (1 - take.ending(0.4, 0.12))
        let on = w * take.rise(0.3, 0.9) * (1 - take.ending(1.0, 0.5))
        let working = take.rise(0.95, 1.4) * (1 - take.ending(1.3, 1.0))
        let push = sin(2 * .pi * 1.7 * t)
        // The cushion gives under whichever paw is pressing.
        sk.put(Part.cushion, at: V(0.25, 0, 0), scale: V(size, size * (1 - 0.22 * working * abs(push)), size))
        for i in 0..<2 {
            let mine = max(0, i == 0 ? push : -push) * working, other = max(0, i == 0 ? -push : push) * working
            let start = 0.3 + 0.2 * Float(i), end = 0.95 - 0.2 * Float(i)
            let step = take.rise(start, start + 0.3), off = take.ending(end, end - 0.3)
            let k = w * step * (1 - off)
            cat.toes[i].y += 0.108 * k + (0.055 * other - 0.03 * mine) * on + 0.05 * w * (sin(.pi * step) + sin(.pi * off))
            cat.toes[i].x += 0.035 * k
            cat.ankles[i] += 0.35 * other * on
        }
        cat.trunk.root += UV(0.02, -0.022 - 0.012 * abs(push) * working) * on
        cat.trunk.bank -= 0.09 * on
        cat.trunk.bend += 0.1 * on
        cat.nod = V(0.02, -0.05 + 0.003 * sin(2 * .pi * 23 * t), 0) * on
        cat.pitch = (-0.32 + 0.05 * push * working) * on
        mien.lids = mixf(mien.lids, 0.94, on * take.rise(0.8, 1.6))
        mien.earsFlat = 0.3 * on
        let time = t
        cat.tail = { p in rz(-.pi + 0.3 - 0.95 * p * p + 0.16 * sin(1.6 * time - 2 * p)) }
        cat.tailWeight = on
    }

    // MARK: After its own tail

    private enum Chase {
        static let from: Float = 0.3, spin: Float = 2.9, fall: Float = 4.0
        /// How many times round it has been.
        static func turns(_ t: Float) -> Float {
            let x = sat((t - from) / spin)
            return 3 * x * x * x * (x * (6 * x - 15) + 10)
        }
    }

    private func chase(
        _ take: Take, _ was: Cat, _ cat: inout Cat, _ mien: inout Mien, _ sk: inout Skeleton
    ) -> (shift: V, roll: Float, spin: Float) {
        let w = take.w, t = take.t, v = viewer(sk)
        // Bent round after it, snapping, faster and faster.
        let going = w * take.rise(0.15, 0.6) * (1 - take.rise(2.95, 3.35))
        cat.trunk.sway += 0.07 * v * going
        cat.yaw = 0.95 * v * going
        cat.nod = V(-0.02, -0.03, 0) * going
        mien.jaw = 0.4 * going * max(0, sin(2 * .pi * 2.3 * t))
        mien.lids = mien.lids * (1 - going)
        let time = t
        cat.tail = { p in
            Skeleton.swing(from: V(0, -1, 0), to: V(-cos(2.5 * p), 0.12, v * sin(2.5 * p) + 0.001))
                * rz(0.25 * p * sin(2 * .pi * 3 * time - 4 * p))
        }
        cat.tailWeight = going
        // Then the room goes on turning without it.
        let dizzy = w * take.rise(3.1, 3.45) * (1 - take.ending(0.9, 0.5))
        let reel = sin(2 * .pi * 1.5 * t), round = cos(2 * .pi * 1.5 * t)
        cat.trunk.bank += 0.05 * dizzy * reel
        cat.tilt = 0.3 * dizzy * reel
        cat.pitch = 0.16 * dizzy * round
        mien.lids = mixf(mien.lids, 0.62, dizzy)
        // And it goes over sideways, all four legs out, and lies there.
        let since = t - Chase.fall
        var drop: Float = 0
        if since > 0 {
            let x = since - 0.34
            drop = x < 0 ? (since / 0.34) * (since / 0.34) : 1 - 0.07 * exp(-9 * x) * abs(sin(15 * x))
        }
        let lying = w * drop * (1 - take.ending(0.9, 0.35))
        let lean = 0.1 * dizzy * (0.5 + 0.5 * reel) * (1 - drop)
        cat.nod += V(0, -0.06, 0) * lying
        for i in [v > 0 ? 1 : 0, v > 0 ? 3 : 2] {
            // The legs it lands on fold in under it.
            cat.toes[i] += V(0, 0.1, 0.05 * v) * lying
        }
        mien.lids = mixf(mien.lids, 1, lying)
        mien.jaw = max(mien.jaw, 0.28 * lying)
        // It keeps its head a little up off the floor, its big ears clear.
        cat.tilt += 0.5 * v * lying
        let turn = 2 * .pi * Chase.turns(t)
        let spin = v * w * atan2(sin(turn), cos(turn))
        // Laid on its side the trunk rests on its own half breadth.
        return (V(0, (Kitten.lyingHeight - cat.trunk.root.y) * lying, 0), -v * (1.45 * lying + lean), spin)
    }

    // MARK: Every frame

    func direct(_ m: inout LiveMotion) {
        guard let take = Take(m) else { return }
        let w = take.w
        switch take.name {
        case "wash", "beg":
            let seated = w * take.rise(0, 0.55) * (1 - take.ending(0.6, 0.15))
            m.sit = max(m.sit, CGFloat(seated))
        case "chase":
            // It scurries round on the spot.
            let scurry = w * take.rise(Chase.from, Chase.from + 0.3) * (1 - take.rise(2.9, 3.25))
            m.pace = max(m.pace, CGFloat(scurry))
            m.stride += CGFloat(2.4 * Chase.turns(take.t))
        case "snub":
            // It steps round on the spot, and round again to come back.
            let out = take.rise(0.15, 0.9), back = take.ending(0.8, 0.15)
            m.pace = max(m.pace, CGFloat(w * 4 * (out * (1 - out) + back * (1 - back))))
            m.stride += CGFloat(1.1 * (out - back))
        default: break
        }
    }

    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        defer { finishIndividuality(&sk, m) }
        if let fit = TabbyModel.fit, TabbyModel.page != nil {
            placeEars(&sk, fit)
            sitOnHocks(&sk, Float(m.sit))
            carryHead(&sk, m)
        }
        var mien = idle(m)
        if let take = Take(m), take.w > 0.001 {
            let was = Cat(sk)
            var cat = was
            var shift = V.zero, roll: Float = 0, spin: Float = 0
            var flopped: Float = 0, snubbed: (high: Float, hmph: Float)?
            switch take.name {
            case "feast": feast(take, was, &cat, &mien, &sk)
            case "wash": wash(take, was, &cat, &mien, &sk)
            case "stretch": stretch(take, was, &cat, &mien, &sk)
            case "loaf": loaf(take, was, &cat, &mien, &sk)
            case "beg": beg(take, was, &cat, &mien, &sk)
            case "knead": knead(take, was, &cat, &mien, &sk)
            case "chase": (shift, roll, spin) = chase(take, was, &cat, &mien, &sk)
            case "puff": shift = puff(take, was, &cat, &mien, &sk)
            case "flop":
                let lying = flop(take, was, &cat, &mien, &sk)
                (shift, roll, flopped) = (lying.shift, lying.roll, lying.over)
            case "snub":
                let turned = snub(take, &cat, &mien, &sk)
                spin = turned.spin
                snubbed = (turned.high, turned.hmph)
            default: break
            }
            pose(&sk, from: was, to: cat)
            if take.name == "stretch" {
                for leg in Self.limbs where leg.fore {
                    AnimalContact.clearJoint(&sk, actor: .tabby, upper: leg.upper, lower: leg.lower, end: leg.end)
                }
            }
            if shift != .zero || roll != 0 || spin != 0 {
                sk.moveAll(by: shift, turn: ry(spin) * rx(roll), about: V(cat.trunk.root.x, cat.trunk.root.y, 0))
            }
            if take.name == "chase", abs(roll) > 0.0005 {
                // As the cat stands back up, let the lowest pad take its
                // weight before the sideways roll carries it under the floor.
                var contact: Float = 0
                for leg in Self.limbs {
                    let toe = sk.point(leg.paw, V(0.04, -0.0295, 0))
                    contact = min(contact, sk.origin(leg.paw).y - 0.034, toe.y - 0.0045)
                }
                if contact < 0 { sk.moveAll(by: V(0, -contact, 0)) }
                // The photographed pad samples miss a sideways toe edge.
                // Fold only that contacting leg after the existing transfer.
                settleFlopPaws(&sk)
            }
            if flopped > 0.0005 {
                settleFlopPaws(&sk)
                // The head stays the right way up to look at whoever did it,
                // and the tail lies along the ground with its end beating.
                sk.move([.head, .earL, .earR], turn: rx(-0.7 * roll), about: sk.origin(.head))
                let time = take.t
                // The model's tail leaves the rump lower down and is thick
                // with fur: it starts out along the floor, not down to it.
                let drop: Float = TabbyModel.page != nil ? 0.2 : 0.9
                layTail(
                    &sk, from: sk.origin(.tail0),
                    shape: { p in
                        let beat = 0.5 * sat((p - 0.55) / 0.45) * max(0, sin(2 * .pi * 1.1 * time - 2 * p))
                        return Skeleton.swing(from: V(0, -1, 0), to: V(-1, -drop * sat(1 - p / 0.3) + beat, 0))
                    }, weight: flopped)
            }
            if let snubbed {
                // It looks back over its shoulder first, and then will not.
                sk.move([.head, .earL, .earR], turn: ry(-spin * (0.85 - 0.6 * snubbed.hmph)), about: sk.origin(.head))
                if snubbed.high > 0.001 {
                    sk.attach(
                        Part.mark, to: .cloth0, at: V(-0.412, 0.03, 0), rot: ry(-.pi / 2),
                        scale: V(repeating: snubbed.high))
                }
            }
        }
        dress(&sk, mien)
        if Take(m)?.name == "chase" {
            let low = AnimalContact.minimum(sk, actor: .tabby, bones: [.head, Part.jaw])
            if low < 0.002 {
                sk.move([.head, .earL, .earR, Part.jaw, Part.lidL, Part.lidR], by: V(0, 0.002 - low, 0))
                sk.lay(.neck, from: sk.origin(.neck), to: sk.origin(.head), stretched: true)
            }
        }
    }
}

/// How far Tripo's kitten lowers its head, in body heights (`carryHead`).
enum TabbyCarriage {
    static let standing: Float = 0.095, walking: Float = 0.033, ahead: Float = 0.03
    /// How far ahead the head goes for each unit it is lowered.
    static let reach: Float = 0.4
    /// The nose a little down on the move.
    static let nose: Float = -0.12
    /// Radians the model's jaw turns per radian of the drawn cat's.
    static let gape: Float = 0.5
}

private extension Take {
    /// From 0 to 1 as the end comes: between `from` and `to` seconds before it.
    func ending(_ from: Float, _ to: Float) -> Float { ease((from - (length - t)) / max(0.0001, from - to)) }
}

// MARK: - Personal prop work
extension TabbyCast {
    private static let individualityColors = Swatches([
        0xE6C992, 0x426B73, 0x70AEB3, 0x628A41, 0xAC753E, 0xF3EFE0, 0x4D392C, 0xCF7861,
        0xB86B58, 0xD9947F, 0x894D45, 0xE6C5A3,
    ])
    func pages() -> [CGImage] {
        if let model = TabbyModel.page {
            return individualityBasePages() + [Self.individualityColors.page(), model].compactMap { $0 }
        }
        return individualityBasePages() + [Self.individualityColors.page()].compactMap { $0 } + FelinePortrait.pages(.tabby).enumerated().map { $0.offset < 2 ? TabbyHead.warmed($0.element) ?? $0.element : $0.element }
        + QuadrupedFinish.pages(.tabby)
        + [TabbyHead.sidePage(), TabbyHead.hollowPage()].compactMap { $0 } }
    /// Keep the face details together, including the lids and whiskers already fitted.
    private func individualityLook(_ sk: inout Skeleton, pitch: Float, yaw: Float = 0, w: Float) {
        sk.move(
            [.head, .earL, .earR, .prop0, .prop1, .prop2], turn: ry(yaw * w) * rz(pitch * w), about: sk.origin(.head))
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

        AnimalKeepsakes.yarn(&mesh, bone: .prop12, paints: (8...10).map { ink($0) })
        for bone in [Bone.prop13, .prop14, .prop15, .prop16, .prop17, .prop18] {
            AnimalKeepsakes.thread(&mesh, bone, ink(8).finished(.woven),
                points: [.zero, V(0, -0.10, 0)], radius: 0.00050)
        }

    }
    private func finishIndividuality(_ sk: inout Skeleton, _ m: LiveMotion) {
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        guard a.name == "yarn" else { return }
        let work = a.during(0.05, 0.94, soft: 0.10)
        let bat = a.during(0.18, 0.73) * (0.5 + 0.5 * sin(a.t * 6.8))
        let rolled = a.ramp(0.27, 0.72)
        let ball = V(0.43 + 0.25 * rolled, 0.075, side * 0.10)
        sk.put(.prop12, at: ball, rot: rz(-rolled * 4.8), scale: work * w)
        individualityLook(&sk, pitch: -0.34 * work, yaw: 0.08 * sin(a.t * 3) * work, w: w)
        let caught = a.during(0.37, 0.82)
        let dx: Float = -0.055 + 0.015 * bat
        let touch = ball + V(dx, sqrt(max(0, 0.074 * 0.074 - dx * dx)), 0)
        let loose = V(0.39 + 0.10 * bat, 0.035 + 0.12 * bat, side * 0.10)
        let followThread = max(caught, rolled)
        let paw = AnimalKeepsakes.paw(&sk, actor: .tabby, near: near,
            contact: mix3(touch, loose, followThread), lift: 0.055 * bat * (1 - followThread),
            amount: work * w, pitch: -0.6 * bat)
        let tail: [Bone] = [.prop13, .prop14, .prop15, .prop16, .prop17, .prop18]
        let tip = mix3(V(0.28, 0.008, side * 0.13), paw, caught)
        for i in 0..<6 {
            func point(_ f: Float) -> V {
                var p = mix3(ball - V(0.04, 0.04, 0) * work * w, tip, f)
                p.y = max(0.006, p.y - 0.085 * sin(.pi * f))
                p.z += 0.017 * sin(f * 6 * .pi + a.t * 2) * (1 - caught)
                return p
            }
            let p = point(Float(i) / 6), q = point(Float(i + 1) / 6)
            let delta = q - p
            let turn = simd_length_squared(delta) > 1e-12
                ? Rotation(simd_quatf(from: V(0, -1, 0), to: simd_normalize(delta))) : eye3
            sk.put(
                tail[i], at: p, rot: turn,
                scale: V(work * w, simd_length(q - p) / 0.10, work * w))
        }
        sk.move(Bone.tail, turn: ry(0.10 * sin(a.t * 4) * w * work), about: sk.origin(.tail0))

    }
}
