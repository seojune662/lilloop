import CoreGraphics
import Foundation
import LoopCore
import simd

/// The mallard: what it has besides the rig it shares, and how each of its
/// turns (LoopCore/Antics/Mallard.swift) looks. See Cast.swift.
///
/// Its rig is `Avian`, which gives it a trunk, a neck, a head, two legs and
/// two wings cut from photographs. Here the trunk is kept and the rest is
/// made again: a neck in two parts and a skull that turn on one another, a
/// bill that opens, eyes that close, legs with webbed feet, the drake's
/// curled tail feathers, and wings that fold at the wrist.
struct MallardCast: CastMember {
    // MARK: The spare bones

    static let skull = Bone.prop0, jaw = Bone.prop1, lids = Bone.prop2, curl = Bone.prop3
    /// The wings, near and far: shoulder to wrist, and wrist to tip.
    static let arm: [Bone] = [.prop4, .prop6], hand: [Bone] = [.prop5, .prop7]
    /// What its turns need: marks for a quack, drops of water, a crumb.
    static let marks: [Bone] = [.prop8, .prop9, .prop10]
    static let drops: [Bone] = [.prop11, .prop12, .prop13, .prop14, .prop15, .prop16]
    static let crumb = Bone.prop17

    // MARK: The photograph's measures

    /// The side photograph as the rig reads it (the defaults of
    /// `Avian.Study`), and places measured on it enlarged three times.
    enum Plan {
        static let height: Float = 0.69, aspect: Float = 1.088
        static let hip = UV(0.464, 0.736), head = UV(0.712, 0.246)
        /// One pixel of that enlargement, in body heights.
        static let px: Float = 0.69 / 714
        /// A place on it, in the head's axes and in the trunk's.
        static func head(_ x: Float, _ y: Float) -> UV { UV(x - 553.2, 175.6 - y) * px }
        static func trunk(_ x: Float, _ y: Float) -> UV { UV(x - 360.5, 525.5 - y) * px }
        /// And back: where a point of the head or the trunk is on the page.
        static func page(head p: UV) -> UV { head + p / UV(aspect * height, -height) }
        static func page(trunk p: UV) -> UV { hip + p / UV(aspect * height, -height) }

        /// In the head's axes: the middle of the skull, where it turns on
        /// the neck, the eye, the hinge of the bill and its tip.
        static let brain = head(578, 76), atlas = head(549, 112)
        static let gape = head(654, 97), nib = head(772, 100)
        /// The skull's picture is drawn in a little from its outline, so
        /// the photograph's eye is this much further out from the middle.
        static let eye = brain + (head(614, 40) - brain) / 0.9
        /// In the trunk's axes: where the curled feathers and a wing are
        /// set on, and where the neck leaves it.
        static let rump = trunk(88, 436), wingRoot = V(0.10, 0.205, 0.095)
        static let neck: Float = 0.1483
    }

    func tune(_ study: inout Avian.Study) {
        // The trunk stops under the white collar: the neck is made in `build`.
        study.profile = [
            (0.006, 0.54, 0.68), (0.22, 0.394, 0.79), (0.469, 0.293, 0.803), (0.622, 0.336, 0.764),
            (0.765, 0.304, 0.647), (0.846, 0.345, 0.552),
        ]
    }

    // MARK: Paint

    /// Flat colours, in cells along the top of the first painted page.
    enum Ink: Int, CaseIterable {
        case eye, lid, bill, mandible, mouth, tongue, leg, claw, down, quill, slate, rump, crumb, crust, drop, mark
        var hex: Int {
            switch self {
            case .eye: 0x0B0908
            case .lid: 0x3F5E48
            case .bill: 0xDDB63A
            case .mandible: 0xC2962E
            case .mouth: 0x6E3029
            case .tongue: 0xC9645A
            case .leg: 0xE56F24
            case .claw: 0x4A3020
            case .down: 0xA59E93
            case .quill: 0xEEEBE4
            case .slate: 0xB1AAA0
            case .rump: 0x16171A
            case .crumb: 0xEBCB8E
            case .crust: 0xB6763A
            case .drop: 0x62B4EA
            case .mark: 0x34373C
            }
        }
        func paint(_ page: Int, gloss: Float = 0, glow: Float = 0, light: Float = 1) -> Paint {
            Paint(
                page, (Float(rawValue % 16) + 0.5) / 16, (Float(rawValue / 16) + 0.5) / 16, gloss: gloss, glow: glow,
                light: light)
        }
    }

    /// A picture on a painted page, in pixels of a page 512 across.
    struct Patch {
        let x, y, w, h: Float
        func at(_ u: Float, _ v: Float) -> UV { UV(x + u * w, y + v * h) / 512 }
        var rect: CGRect { CGRect(x: CGFloat(x), y: CGFloat(y), width: CGFloat(w), height: CGFloat(h)) }
        static let bill = Patch(x: 16, y: 80, w: 256, h: 96)
        static let quill = Patch(x: 16, y: 200, w: 128, h: 32)
        static let web = Patch(x: 16, y: 256, w: 128, h: 128)
    }

    private static func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(
            srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }

    private static func shade(_ c: CGContext, _ stops: [(CGFloat, CGColor)], from a: CGPoint, to b: CGPoint) {
        guard
            let gradient = CGGradient(
                colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map(\.1) as CFArray,
                locations: stops.map(\.0))
        else { return }
        c.drawLinearGradient(gradient, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    /// One feather from its quill to its tip, shaded along its length.
    private static func feather(
        _ c: CGContext, from a: CGPoint, to b: CGPoint, width w: CGFloat, _ stops: [(CGFloat, Int)], edge: Int
    ) {
        let d = CGPoint(x: b.x - a.x, y: b.y - a.y)
        let length = max(0.001, hypot(d.x, d.y))
        let n = CGPoint(x: -d.y / length * w, y: d.x / length * w)
        func at(_ along: CGFloat, _ across: CGFloat) -> CGPoint {
            CGPoint(x: a.x + d.x * along + n.x * across, y: a.y + d.y * along + n.y * across)
        }
        let path = CGMutablePath()
        path.move(to: at(0, -0.3))
        path.addCurve(to: b, control1: at(0.4, -0.6), control2: at(0.97, -0.56))
        path.addCurve(to: at(0, 0.3), control1: at(0.97, 0.56), control2: at(0.4, 0.6))
        path.closeSubpath()
        c.saveGState()
        c.addPath(path)
        c.clip()
        shade(c, stops.map { ($0.0, rgb($0.1)) }, from: a, to: b)
        c.restoreGState()
        c.addPath(path)
        c.setStrokeColor(rgb(edge, 0.7))
        c.setLineWidth(1.6)
        c.strokePath()
        c.move(to: at(0.05, 0))
        c.addLine(to: at(0.9, 0))
        c.setStrokeColor(rgb(edge, 0.3))
        c.setLineWidth(1)
        c.strokePath()
    }

    /// Colours, bill, tail feather and foot.
    private static func partsPage() -> CGImage? {
        paintPage(width: 512, height: 512) { c in
            for ink in Ink.allCases {
                c.setFillColor(rgb(ink.hex))
                c.fill(CGRect(x: ink.rawValue % 16 * 32, y: ink.rawValue / 16 * 32, width: 32, height: 32))
            }
            // The bill from above, base to tip: olive at the face, yellow
            // along it, darker down the sides, with nostrils and the nail.
            let bill = Patch.bill.rect
            c.saveGState()
            c.clip(to: bill.insetBy(dx: -8, dy: -8))
            shade(
                c, [(0, rgb(0x9C9338)), (0.22, rgb(0xCDB03A)), (0.6, rgb(0xE3BD3A)), (1, rgb(0xE0B23A))],
                from: CGPoint(x: bill.minX, y: 0), to: CGPoint(x: bill.maxX, y: 0))
            shade(
                c,
                [
                    (0, rgb(0x5A3D10, 0.5)), (0.3, rgb(0x5A3D10, 0)), (0.42, rgb(0xFFF6C8, 0.28)),
                    (0.58, rgb(0xFFF6C8, 0.28)), (0.7, rgb(0x5A3D10, 0)), (1, rgb(0x5A3D10, 0.5)),
                ], from: CGPoint(x: 0, y: bill.minY), to: CGPoint(x: 0, y: bill.maxY))
            c.setFillColor(rgb(0x2E2416, 0.92))
            for side: CGFloat in [-1, 1] {
                c.fillEllipse(in: CGRect(x: bill.minX + 62, y: bill.midY + side * 19 - 5, width: 22, height: 10))
            }
            c.setFillColor(rgb(0x2A2118))
            c.fillEllipse(in: CGRect(x: bill.maxX - 40, y: bill.midY - 17, width: 44, height: 34))
            c.setFillColor(rgb(0x4D4A1E, 0.8))
            c.fill(CGRect(x: bill.minX - 8, y: bill.minY - 8, width: 14, height: bill.height + 16))
            c.restoreGState()
            // A tail feather, quill to tip.
            let quill = Patch.quill.rect
            c.saveGState()
            c.clip(to: quill.insetBy(dx: -6, dy: -6))
            shade(
                c, [(0, rgb(0x6F6A64)), (0.3, rgb(0xCFCAC2)), (0.6, rgb(0xF4F1EB)), (1, rgb(0xFFFFFF))],
                from: CGPoint(x: quill.minX, y: 0), to: CGPoint(x: quill.maxX, y: 0))
            shade(
                c, [(0, rgb(0x6B655C, 0.35)), (0.35, rgb(0x6B655C, 0)), (0.65, rgb(0x6B655C, 0)), (1, rgb(0x6B655C, 0.35))],
                from: CGPoint(x: 0, y: quill.minY), to: CGPoint(x: 0, y: quill.maxY))
            c.setStrokeColor(rgb(0x8A847B, 0.7))
            c.setLineWidth(1.5)
            c.move(to: CGPoint(x: quill.minX, y: quill.midY))
            c.addLine(to: CGPoint(x: quill.maxX - 8, y: quill.midY))
            c.strokePath()
            c.restoreGState()
            // A foot from above: the heel at the left, three toes and the
            // web between them. What is not painted is cut away.
            let web = Patch.web.rect
            func on(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: web.minX + x, y: web.minY + y) }
            let heel = on(14, 64), toes = [on(106, 14), on(122, 64), on(106, 114)]
            let skin = CGMutablePath()
            skin.move(to: on(8, 58))
            skin.addQuadCurve(to: toes[0], control: on(52, 40))
            skin.addQuadCurve(to: toes[1], control: on(103, 40))
            skin.addQuadCurve(to: toes[2], control: on(103, 88))
            skin.addQuadCurve(to: on(8, 70), control: on(52, 88))
            skin.closeSubpath()
            c.saveGState()
            c.addPath(skin)
            c.clip()
            shade(c, [(0, rgb(0xE36C22)), (0.5, rgb(0xF08A38)), (1, rgb(0xF6A04A))], from: heel, to: toes[1])
            c.setStrokeColor(rgb(0xC2541A, 0.35))
            c.setLineWidth(2)
            for k in 0..<7 {
                let f = CGFloat(k + 1) / 8
                c.move(to: heel)
                c.addLine(to: on(110, 14 + 100 * f))
            }
            c.strokePath()
            c.restoreGState()
            c.setLineCap(.round)
            for toe in toes {
                c.setStrokeColor(rgb(0xD9601C))
                c.setLineWidth(12)
                c.move(to: heel)
                c.addLine(to: toe)
                c.strokePath()
                c.setFillColor(rgb(0x4A3020))
                c.fillEllipse(in: CGRect(x: toe.x - 4, y: toe.y - 4, width: 9, height: 8))
            }
        }
    }

    /// Where the wing's pictures are on their page: the arm and the hand,
    /// from above and from below, each 256 square. In the arm's picture the
    /// shoulder is at `armRoot` and a pixel is `armUnit` body heights; in
    /// the hand's the wrist is at `handRoot`.
    enum Wing {
        static let armRoot = UV(16, 40), handRoot = UV(14, 42)
        static let armUnit: Float = 0.001, handUnit: Float = 0.00125
        /// From the shoulder to the wrist, and on to the tip.
        static let arm: Float = 0.22, hand: Float = 0.29
    }

    private static func wingPage() -> CGImage? {
        paintPage(width: 512, height: 512) { c in
            for under in [false, true] {
                c.saveGState()
                c.translateBy(x: 0, y: under ? 256 : 0)
                c.clip(to: CGRect(x: 0, y: 0, width: 256, height: 256))
                paintArm(c, under)
                c.restoreGState()
                c.saveGState()
                c.translateBy(x: 256, y: under ? 256 : 0)
                c.clip(to: CGRect(x: 0, y: 0, width: 256, height: 256))
                paintHand(c, under)
                c.restoreGState()
            }
        }
    }

    /// The inner wing: the blue patch between its two white bars, the grey
    /// coverts over it. From below it is pale.
    private static func paintArm(_ c: CGContext, _ under: Bool) {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        let edge = under ? 0x5F5A54 : 0x3F3A35
        for i in 0..<11 {
            let x = 24 + CGFloat(i) * 21
            let tip = p(x + 5, 204 - 0.5 * abs(CGFloat(i) - 5))
            if under {
                feather(c, from: p(x, 62), to: tip, width: 29, [(0, 0xB9B3AA), (0.7, 0xA29C93), (1, 0x7C766E)], edge: edge)
            } else if i < 2 {
                feather(c, from: p(x, 62), to: tip, width: 29, [(0, 0x80776C), (0.7, 0x756C62), (1, 0x8B8277)], edge: edge)
            } else {
                feather(
                    c, from: p(x, 62), to: tip, width: 29,
                    [
                        (0, 0x6F675E), (0.36, 0x6F675E), (0.42, 0x1B2C7C), (0.56, 0x2757C4), (0.68, 0x2A3FA6),
                        (0.78, 0x221F6E), (0.82, 0x0C0C10), (0.885, 0x0C0C10), (0.905, 0xF6F4EE), (1, 0xFFFFFF),
                    ], edge: edge)
            }
        }
        for i in 0..<12 {
            let x = 18 + CGFloat(i) * 19.5
            if under {
                feather(c, from: p(x, 44), to: p(x + 4, 128), width: 26, [(0, 0xE6E2DA), (1, 0xCFCAC1)], edge: 0x8F8A82)
            } else {
                feather(
                    c, from: p(x, 44), to: p(x + 4, 128), width: 26,
                    i < 2
                        ? [(0, 0x8A8176), (1, 0x7C7469)]
                        : [(0, 0x877E73), (0.66, 0x7A7167), (0.74, 0xF6F4EE), (0.86, 0xF6F4EE), (0.9, 0x0E0E12), (1, 0x0E0E12)],
                    edge: edge)
            }
        }
        for row in 0..<3 {
            let y = 74 - CGFloat(row) * 20, count = 13 + row
            for i in 0..<count {
                let x = 12 + (CGFloat(i) + (row % 2 == 0 ? 0 : 0.5)) * 232 / CGFloat(count)
                let tone = under ? [0xECE8E0, 0xD8D3CA] : row == 2 ? [0x7B7268, 0x837A6F] : [0x8B8277, 0x978E82]
                feather(
                    c, from: p(x, y - 26), to: p(x + 3, y + 14), width: 22, [(0, tone[0]), (1, tone[1])],
                    edge: under ? 0x97928A : 0x4C463F)
            }
        }
        // The arm itself, along the leading edge.
        c.setLineCap(.round)
        c.setStrokeColor(rgb(under ? 0xC4BFB6 : 0x70685E))
        c.setLineWidth(15)
        c.move(to: p(14, 36))
        c.addLine(to: p(238, 30))
        c.strokePath()
    }

    /// The outer wing: ten long quills fanned from the hand.
    private static func paintHand(_ c: CGContext, _ under: Bool) {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        let tips: [CGPoint] = [
            p(34, 170), p(58, 180), p(84, 184), p(110, 183), p(136, 178), p(161, 168), p(185, 153), p(207, 134),
            p(227, 110), p(244, 82),
        ]
        let edge = under ? 0x5A554F : 0x38332F
        for k in (0..<10).reversed() {
            let f = CGFloat(k) / 9
            let root = p(14 + 62 * f, 44 + 4 * f)
            feather(
                c, from: root, to: tips[k], width: 25,
                under ? [(0, 0xB4AEA5), (0.65, 0x9A948B), (1, 0x6F6A63)] : [(0, 0x776F65), (0.6, 0x6A6259), (1, 0x4B4540)],
                edge: edge)
        }
        for k in (0..<9).reversed() {
            let f = CGFloat(k) / 8
            let root = p(12 + 64 * f, 38 + 2 * f)
            let tip = tips[k + 1]
            let end = p(root.x + (tip.x - root.x) * 0.42, root.y + (tip.y - root.y) * 0.42)
            feather(
                c, from: root, to: end, width: 21, under ? [(0, 0xE4E0D8), (1, 0xCBC6BD)] : [(0, 0x6E665D), (1, 0x5F5850)],
                edge: under ? 0x8F8A82 : 0x3B3632)
        }
        c.setLineCap(.round)
        c.setStrokeColor(rgb(under ? 0xC4BFB6 : 0x6A6259))
        c.setLineWidth(14)
        c.move(to: p(13, 40))
        c.addLine(to: p(84, 44))
        c.strokePath()
    }

    private func individualityBasePages() -> [CGImage] { [Self.partsPage(), Self.wingPage()].compactMap { $0 } }

    // MARK: Making the parts

    /// A sheet of points given by a function of two numbers from 0 to 1,
    /// joined up around in the second when `around`. Its normals are taken
    /// from the sheet itself.
    private static func sheet(
        _ mesh: inout Skin, _ bone: Bone, _ paint: Paint, rows: Int, cols: Int, around: Bool = true,
        _ f: (Float, Float) -> (V, UV?)
    ) {
        let n = around ? cols : cols + 1
        var made = [(V, UV?)]()
        made.reserveCapacity((rows + 1) * n)
        for j in 0...rows {
            for i in 0..<n { made.append(f(Float(j) / Float(rows), Float(i) / Float(cols))) }
        }
        func at(_ j: Int, _ i: Int) -> V {
            let row = min(rows, max(0, j))
            let col = around ? (i + n) % n : min(n - 1, max(0, i))
            return made[row * n + col].0
        }
        var normals = [V](repeating: .zero, count: made.count)
        for j in 0...rows {
            for i in 0..<n {
                let c = simd_cross(at(j, i + 1) - at(j, i - 1), at(j + 1, i) - at(j - 1, i))
                if simd_length_squared(c) > 1e-16 { normals[j * n + i] = simd_normalize(c) }
            }
        }
        // Where the sheet closes to a point, the ring next to it says which way that faces.
        for j in [0, rows] {
            let next = j == 0 ? 1 : rows - 1
            var sum = V.zero
            for i in 0..<n { sum += normals[next * n + i] }
            for i in 0..<n where normals[j * n + i] == .zero { normals[j * n + i] = sum }
        }
        var triangles = [UInt32]()
        for j in 0..<rows {
            for i in 0..<(around ? n : n - 1) {
                let a = UInt32(j * n + i), b = UInt32(j * n + (i + 1) % n), step = UInt32(n)
                triangles += [a, b, a + step, b, b + step, a + step]
            }
        }
        mesh.add(
            bone, paint, points: made.indices.map { (p: made[$0].0, n: normals[$0], uv: made[$0].1) },
            triangles: triangles)
    }

    /// An egg: a ball whose picture is given point by point.
    private static func egg(
        _ mesh: inout Skin, _ bone: Bone, _ paint: Paint, at centre: V, radii: V, rot: Rotation = eye3, rows: Int = 8,
        cols: Int = 12, uv: ((V) -> UV)? = nil
    ) {
        sheet(&mesh, bone, paint, rows: rows, cols: cols) { u, v in
            let phi = (u - 0.5) * Float.pi, theta = v * 2 * Float.pi
            let unit = V(cos(theta) * cos(phi), sin(phi), sin(theta) * cos(phi))
            return (centre + rot * (unit * radii), uv?(unit))
        }
    }

    func build(_ mesh: inout Skin, paint: Int) {
        if BirdFigure.active(.mallard) {
            // Tripo's drake brings its own body (BirdFigure); the props are ours.
            buildProps(&mesh, paint)
            buildIndividuality(&mesh, page: paint + 2)
            buildBubbleReply(&mesh, page: paint + 2)
            return
        }
        mesh.remove([.head, .neck, .wingL, .wingR, .thighL, .thighR, .calfL, .calfR, .footL, .footR])
        BirdSilhouette.closeTrunkFront(&mesh)
        BirdSilhouette.shape(&mesh, actor: .mallard)
        buildNeck(&mesh)
        buildSkull(&mesh, paint)
        buildCurl(&mesh, paint)
        buildLegs(&mesh, paint)
        buildWings(&mesh, paint + 1)
        Plumage.chest(&mesh, center: UV(0.79, 0.72), scale: UV(1.45, 1.42), sourceV: 0.32...0.77, mirrored: -1)
        Plumage.contour(&mesh, bones: [.trunk], density: 2700, length: 0.020,
                        width: 0.007, lift: 0.0010, salt: 97)
        Plumage.contour(&mesh, bones: Set(Self.arm + Self.hand), density: 4200,
                        length: 0.033, width: 0.011, lift: 0.0026,
                        flow: V(0.5, -0.8, 0), salt: 101) { _, _ in true }
        Plumage.contour(&mesh, bones: [.earL], density: 5200, length: 0.012,
                        width: 0.004, lift: 0.0008, flow: V(-0.2, -1, 0), salt: 103)
        Plumage.contour(&mesh, bones: [.neck], density: 4200, length: 0.012,
                        width: 0.0045, lift: 0.0008, flow: V(0, 1, 0), salt: 105)
        buildProps(&mesh, paint)
    
        buildIndividuality(&mesh, page: paint + 2)
        buildBubbleReply(&mesh, page: paint + 2)
    }

    /// The green cervical volume follows both the head joint and the
    /// separately turning skull. Its tapered ends disappear inside the
    /// head and chest; the white collar is feather color, never a flat cuff.
    private func buildNeck(_ mesh: inout Skin) {
        let photo = mesh[0]
        Self.sheet(&mesh, .earL, Paint(mesh.textile.swatches.count-1, 0, 0).finished(.photograph), rows: 40, cols: 40) { u, v in
            let a = v * 2 * Float.pi, c = cos(a), s = sin(a)
            let cap = sqrt(sat(min(u, 1 - u) * 23 + 0.03))
            let waist = (0.057 + 0.005 * ease(u) - 0.003 * sin(.pi * u))
                * mixf(1, 0.78, ease((u - 0.72) / 0.25))
            let r = waist * cap
            let curve = 0.023 * sin(.pi * u) - 0.005 * sin(2 * .pi * u)
            let p = V(c * r + curve, 0.009 - u * 0.142, s * r * 0.94)
            return (p, UV(v,u))
        }
        // From the shoulder up to the collar, along the bone (which is laid downwards).
        let length: Float = 0.100
        let chest = Plan.trunk(590, 300)
        Self.sheet(&mesh, .neck, Paint(0, 0, 0).finished(.photograph), rows: 24, cols: 32) { u, v in
            let a = v * 2 * Float.pi
            let cap = sqrt(sat(min(u, 1 - u) * 10 + 0.02))
            let r = (mixf(0.078, 0.060, u) - 0.003 * sin(.pi*u)) * cap
            let p = V(cos(a) * r - 0.010 * sin(.pi*u), -length * (u * 1.10 - 0.06), sin(a) * r * 0.97)
            return (p, photo.fabric(Plan.page(trunk: chest + UV(cos(a) * 0.022, (u - 0.5) * 0.05))))
        }
    }

    /// Join the chest to the brown feathers below the white collar, rather
    /// than running a second full-width brown tube up inside the green neck.
    private func blendNeck(_ sk: inout Skeleton) {
        let shoulder = (UV(0.67, 0.456) - Plan.hip) * UV(Plan.aspect * Plan.height, -Plan.height)
        let from = sk.point(.trunk, V(shoulder.x, shoulder.y, 0))
        let collar = Plan.head(541, 246) - UV(0, 0.008)
        let to = sk.point(.head, V(collar.x, collar.y, 0)), delta = to - from
        if simd_length_squared(delta) > 0.00001 {
            sk.put(.neck, at: from, rot: Skeleton.swing(from: V(0, -1, 0), to: delta),
                   scale: V(1, simd_length(delta) / 0.100, 1))
        } else { sk.hide(.neck) }
        let upper = Plan.head(550, 126) - Plan.atlas
        let base = to
        let tip = sk.point(Self.skull, V(upper.x, upper.y, 0)), throat = tip - base
        if simd_length_squared(throat) > 0.00001 {
            sk.put(.earL, at: base, rot: Skeleton.swing(from: V(0, -1, 0), to: throat),
                   scale: V(1, simd_length(throat) / 0.124, 1))
        } else { sk.hide(.earL) }
    }

    /// The skull, cut to the photograph and as wide as a duck's is; the
    /// eyes and their lids; and the bill in its two halves.
    private func buildSkull(_ mesh: inout Skin, _ paint: Int) {
        let photo = mesh[0]
        let centre = Plan.brain, origin = Plan.atlas
        let radii = V(0.087, 0.0705, 0.058)
        let cols = 28, rows = 12
        var reach = [Float]()
        for i in 0..<cols {
            let a = Float(i) / Float(cols) * 2 * Float.pi
            let dir = UV(cos(a), sin(a))
            let limit = 1 / simd_length(dir / UV(radii.x, radii.y))
            var r: Float = 0.02
            while r < limit, photo.alpha(Plan.page(head: centre + dir * (r + 0.004))) > 128 { r += 0.002 }
            reach.append(min(limit, r))
        }
        let front = Plan.head(646, 0).x
        Self.sheet(&mesh, Self.skull, Paint(0, 0, 0, gloss: 0.42), rows: rows, cols: cols) { u, v in
            let i = Int((v * Float(cols)).rounded()) % cols
            let a = v * 2 * Float.pi
            let lat = (u - 0.5) * Float.pi
            let r = reach[i] * pow(max(0, cos(lat)), 0.8)
            let flat = UV(cos(a), sin(a)) * r
            // Narrower toward the bill than at the cheeks.
            let wide = radii.z * (1 - 0.2 * ease(flat.x / radii.x))
            let at = centre + flat
            let shown = UV(min(front, centre.x + flat.x * 0.9), centre.y + flat.y * 0.9)
            return (V(at.x - origin.x, at.y - origin.y, wide * sin(lat)), Plan.page(head: shown))
        }
        // Eyes: dark and wet, set into the head and only a little proud of it.
        let eye = Plan.eye - origin
        let socket = Plan.eye - centre
        let spoke = Int((atan2(socket.y, socket.x) / (2 * Float.pi) * Float(cols)).rounded() + Float(cols)) % cols
        let inward = acos(min(1, pow(simd_length(socket) / reach[spoke], 1.25)))
        let deep = radii.z * (1 - 0.2 * ease(socket.x / radii.x)) * sin(inward) - 0.0015
        for side: Float in [-1, 1] {
            mesh.ball(
                Self.skull, Ink.eye.paint(paint, gloss: 1), at: V(eye.x, eye.y, side * deep),
                radii: V(0.0112, 0.0112, 0.0075), rings: 6, sides: 10)
            mesh.ball(
                Self.lids, Ink.lid.paint(paint, gloss: 0.15), at: V(0, 0, side * deep), radii: V(0.0132, 0.0132, 0.0092),
                rings: 6, sides: 10)
        }
        // The bill. Its lower edge lies along the gape; the top comes down
        // from the forehead in a hollow curve to a broad flat tip.
        let gape = Plan.gape - origin
        let run = Plan.nib - Plan.gape
        let length = simd_length(run)
        let along = run / length, across = UV(-along.y, along.x)
        func breadth(_ t: Float) -> Float {
            (0.027 + 0.007 * ease(t * 1.4)) * sqrt(max(0, 1 - pow(max(0, (t - 0.8) / 0.2), 2)))
        }
        func tipped(_ t: Float) -> Float { sqrt(max(0, 1 - pow(max(0, (t - 0.86) / 0.14), 2))) }
        Self.sheet(&mesh, Self.skull, Paint(paint, 0, 0, gloss: 0.6), rows: 12, cols: 14) { u, v in
            let t = -0.1 + 1.1 * u
            let a = v * 2 * Float.pi
            let c = cos(a), s = sin(a)
            let rise = s >= 0 ? (0.0055 + 0.037 * pow(1 - sat(t), 1.7)) * tipped(t) : 0.0025
            let flat = gape + along * (t * length) + across * (s * rise + 0.001)
            let picture = Patch.bill.at(sat(t), s >= 0 ? a / Float.pi : 2 - a / Float.pi)
            return (V(flat.x, flat.y, c * breadth(max(0, t))), picture)
        }
        Self.sheet(&mesh, Self.jaw, Ink.mandible.paint(paint, gloss: 0.45), rows: 10, cols: 12) { u, v in
            let t = -0.06 + 1.0 * u
            let a = v * 2 * Float.pi
            let c = cos(a), s = sin(a)
            let drop = s >= 0 ? 0.002 : (0.0115 - 0.006 * sat(t)) * tipped(t + 0.05)
            let flat = along * (t * length) + across * (s * drop - 0.001)
            return (V(flat.x, flat.y, c * breadth(max(0, t + 0.05)) * 0.9), nil)
        }
        // What shows between them when it opens.
        let middle = along * (0.46 * length)
        mesh.ball(
            Self.skull, Ink.mouth.paint(paint), at: V(gape.x + middle.x, gape.y + middle.y - 0.001, 0),
            radii: V(0.42 * length, 0.0022, 0.024), rot: rz(atan2(along.y, along.x)), rings: 4, sides: 10)
        mesh.ball(
            Self.jaw, Ink.tongue.paint(paint, gloss: 0.3), at: V(middle.x * 0.9, middle.y * 0.9 + 0.0005, 0),
            radii: V(0.36 * length, 0.003, 0.017), rot: rz(atan2(along.y, along.x)), rings: 4, sides: 10)
    }

    /// The front of the breast. The trunk the rig lofts ends in a blunt
    /// edge there; this closes it into a round one, with the side
    /// photograph carried round it as on the trunk.
    private func buildBreast(_ mesh: inout Skin) {
        let side = mesh[0]
        let rows = 16, cols = 22
        let from: Float = 0.60, to: Float = 0.858
        var rings = [(x: Float, mid: Float, half: Float, deep: Float)]()
        for j in 0...rows {
            let u = Float(j) / Float(rows)
            let x = mixf(from, min(0.846, to), u)
            // The same limits as the trunk has there, drawn in to the outline.
            let t = sat((x - 0.622) / (0.765 - 0.622)), k = sat((x - 0.765) / (0.846 - 0.765))
            var low = x < 0.765 ? mixf(0.336, 0.304, t) : mixf(0.304, 0.345, k)
            var high = x < 0.765 ? mixf(0.764, 0.647, t) : mixf(0.647, 0.552, k)
            let step = 1 / side.size.y
            while low + step < high, side.alpha(UV(x, low)) < 64 { low += step }
            while high - step > low, side.alpha(UV(x, high)) < 64 { high -= step }
            let half = (high - low) * 0.5
            rings.append((x, (low + high) * 0.5, half, min(0.157, half * Plan.height * 0.92)))
        }
        let base = UInt32(mesh.vertices.count)
        var bounds = mesh.regions[Bone.trunk.rawValue]
        var points = [V]()
        for j in 0...rows {
            let u = Float(j) / Float(rows)
            let ring = rings[j]
            // It leaves the trunk a little proud of it and rounds over to a point.
            let round = sqrt(max(0, 1 - pow(u, 2.6)))
            let swell = 1.012 + 0.03 * sin(u * Float.pi)
            let ahead = (mixf(from, to, u) - Plan.hip.x) * Plan.aspect * Plan.height
            for i in 0..<cols {
                let a = Float(i) / Float(cols) * 2 * Float.pi
                let c = cos(a), s = sin(a)
                let tall = ring.half * (0.3 + 0.7 * round) * swell
                let y = -(ring.mid + c * tall - Plan.hip.y) * Plan.height
                points.append(V(ahead, y, s * ring.deep * round * swell))
            }
        }
        for j in 0...rows {
            let ring = rings[j]
            for i in 0..<cols {
                let p = points[j * cols + i]
                let before = points[max(0, j - 1) * cols + i], after = points[min(rows, j + 1) * cols + i]
                let left = points[j * cols + (i + cols - 1) % cols], right = points[j * cols + (i + 1) % cols]
                var n = simd_cross(right - left, after - before)
                n = simd_length_squared(n) > 1e-16 ? simd_normalize(n) : right3
                if simd_dot(n, p - V(0.1, 0.19, 0)) < 0 { n = -n }
                bounds.add(p)
                let a = Float(i) / Float(cols) * 2 * Float.pi
                let onSide = side.tex(UV(min(ring.x, 0.838), ring.mid + cos(a) * ring.half * 0.9))
                mesh.vertices.append(
                    MeshPoint(point: V4(p, Float(Bone.trunk.rawValue)), normal: V4(n, 1), uv: V4(onSide.x, onSide.y, -1, -1)))
                if j < rows {
                    let a = base + UInt32(j * cols + i), b = base + UInt32(j * cols + (i + 1) % cols), step = UInt32(cols)
                    mesh.indices += [a, b, a + step, b, b + step, a + step]
                }
            }
        }
        mesh.regions[Bone.trunk.rawValue] = bounds
    }

    /// The two black feathers that curl up and forward over the drake's
    /// tail, on a bone of their own so that they can trail behind it.
    private func buildCurl(_ mesh: inout Skin, _ paint: Int) {
        for side: Float in [-1, 1] {
            Self.sheet(&mesh, Self.curl, Ink.rump.paint(paint, gloss: 0.5), rows: 10, cols: 7) { u, v in
                // Back from the rump, up, and forward again.
                let round = -Float.pi * 0.62 - u * 1.12 * Float.pi
                let out = UV(cos(round), sin(round))
                let middle = UV(0.004, 0.02) + out * (0.02 + 0.004 * u)
                let a = v * 2 * Float.pi
                let thick: Float = (0.0105 - 0.0075 * u) * sqrt(sat(u * 9 + 0.05))
                let flat = middle + out * (cos(a) * thick)
                return (V(flat.x, flat.y, side * (0.009 + 0.01 * u) + sin(a) * thick), nil)
            }
        }
    }

    /// What its turns bring out: a dash for a quack, a drop, a crumb.
    private func buildProps(_ mesh: inout Skin, _ paint: Int) {
        for bone in Self.marks {
            mesh.rod(bone, Ink.mark.paint(paint), from: V(0, -0.028, 0), to: V(0, 0.028, 0), radius: 0.0095, sides: 8)
        }
        for bone in Self.drops {
            // A tear, its point behind it (up, until it is turned to its flight).
            mesh.lathe(
                bone, Ink.drop.paint(paint, gloss: 0.9),
                profile: [(-0.022, 0.0001), (-0.017, 0.012), (-0.006, 0.019), (0.006, 0.016), (0.03, 0.0001)], sides: 10)
        }
        mesh.ball(Self.crumb, Ink.crumb.paint(paint), radii: V(0.036, 0.027, 0.03), rings: 6, sides: 10)
        mesh.ball(
            Self.crumb, Ink.crust.paint(paint, gloss: 0.1), at: V(0, 0.012, 0), radii: V(0.034, 0.02, 0.028), rings: 5,
            sides: 10)
    }

    /// Legs and webbed feet, on the rig's own bones.
    private func buildLegs(_ mesh: inout Skin, _ paint: Int) {
        let belly = Plan.trunk(400, 540)
        let orange = Ink.leg.paint(paint, gloss: 0.22)
        for near in [false, true] {
            let thigh: Bone = near ? .thighL : .thighR, calf: Bone = near ? .calfL : .calfR
            let foot: Bone = near ? .footL : .footR
            // Feathered where it leaves the belly, bare below.
            Self.sheet(&mesh, thigh, Paint(0, 0, 0), rows: 6, cols: 10) { u, v in
                let a = v * 2 * Float.pi
                let r = mixf(0.036, 0.015, u) * sqrt(sat(min(u, 1 - u) * 8 + 0.03))
                return (
                    V(cos(a) * r, 0.01 - 0.066 * u, sin(a) * r),
                    Plan.page(trunk: belly + UV(cos(a) * 0.03, 0.02 - u * 0.03))
                )
            }
            mesh.rod(thigh, orange, from: V(0, -0.04, 0), to: V(0, -0.0866, 0), radius: 0.0125, sides: 8)
            mesh.ball(calf, orange, radii: V(0.0145, 0.014, 0.0135), rings: 5, sides: 8)
            mesh.rod(calf, orange, from: .zero, to: V(0, -0.0746, 0), radius: 0.012, end: 0.0105, sides: 8)
            for k in 0..<7 {
                let y = -0.011 - Float(k) * 0.008
                mesh.lathe(calf, Ink.leg.paint(paint, gloss: 0.12, light: 0.88),
                           at: V(0, y, 0), profile: [(-0.0007, 0.0118), (0.0007, 0.0124)], sides: 10)
            }
            // The foot: heel at the ankle, toes ahead, the web between.
            mesh.ball(foot, orange, at: V(0.002, -0.004, 0), radii: V(0.016, 0.013, 0.014), rings: 5, sides: 8)
            let unit: Float = 0.00094
            for top in [true, false] {
                Self.sheet(&mesh, foot, Paint(paint, 0, 0, gloss: 0.18, light: top ? 1 : 0.8), rows: 4, cols: 4, around: false) {
                    u, v in
                    let x = (u * 128 - 14) * unit, z = (v - 0.5) * 128 * unit
                    return (V(x, -0.0115 + (top ? 0.0035 : -0.003) - 0.02 * x * x, z), Patch.web.at(u, v))
                }
            }
            for toe in [V(0.092, -0.0105, -0.047), V(0.107, -0.0105, 0), V(0.092, -0.0105, 0.047)] {
                mesh.rod(foot, orange, from: V(0.004, -0.008, 0), to: toe, radius: 0.0095, end: 0.0068, sides: 7)
                let out = simd_normalize(V(toe.x, 0, toe.z))
                mesh.rod(foot, Ink.claw.paint(paint, gloss: 0.3), from: toe + V(0, 0.001, 0),
                         to: toe + out * 0.008 + V(0, -0.0008, 0), radius: 0.0028, end: 0.0006, sides: 6)
            }
            mesh.rod(
                foot, orange, from: V(-0.004, -0.008, 0), to: V(-0.02, -0.013, 0), radius: 0.007, end: 0.004, sides: 6)
        }
    }

    /// Two panels to a wing, each painted above and below and a little
    /// arched. In its bone a panel has the span along x, the leading edge
    /// toward y and its upper side toward z.
    private func buildWings(_ mesh: inout Skin, _ page: Int) {
        for side in 0..<2 {
            for outer in [false, true] {
                let root = outer ? Wing.handRoot : Wing.armRoot
                let unit = outer ? Wing.handUnit : Wing.armUnit
                for under in [false, true] {
                    let corner = UV(outer ? 256 : 0, under ? 256 : 0)
                    Self.sheet(
                        &mesh, outer ? Self.hand[side] : Self.arm[side], Paint(page, 0, 0, gloss: under ? 0.05 : 0.14),
                        rows: 6, cols: 8, around: false
                    ) { u, v in
                        let at = UV(1 + v * 254, 1 + u * 254)
                        let x = (at.x - root.x) * unit, y = (root.y - at.y) * unit
                        let chord = sat(-y / 0.18)
                        let arch = -0.03 * chord * chord - (outer ? 0.02 * pow(sat(x / Wing.hand), 2) : 0)
                        let z = arch + (under ? -0.0025 : 0.0025) - (outer ? 0.004 : 0)
                        return (V(x, y, z), (corner + at) / 512)
                    }
                }
            }
        }
    }

    // MARK: Every frame

    static let gravity: Float = 13.4

    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        defer { BirdFigure.finish(&sk, m, actor: .mallard, holds: modelWings(sk)) }
        defer { blendNeck(&sk) }
        defer { finishBubbleReply(&sk, m) }
        defer { finishIndividuality(&sk, m) }
        var manner = Manner(m)
        var after = Aftermath()
        var weight: Float = 0
        if let take = Take(m), take.w > 0.0005 {
            weight = take.w
            var carriage = Carriage()
            var turn = manner
            let tail = Plan.trunk(18, 488)
            let rest = Rest(hip: sk.origin(.trunk), tail: sk.point(.trunk, V(tail.x, tail.y, 0)), toViewer: sk.toViewer)
            let side = rest.toViewer.z
            switch take.name {
            case "flap": flap(&carriage, &turn, take, side)
            case "nap": nap(&carriage, &turn, take, side)
            case "scold": scold(&carriage, &turn, &after, take)
            case "shake": shake(&carriage, &turn, &after, take, rest)
            case "march": march(&carriage, &turn, &after, take)
            case "dabble": dabble(&carriage, &turn, &after, take, rest)
            case "crumb": crumb(&carriage, &turn, &after, take, rest)
            case "hiss": hiss(&carriage, &turn, &after, take)
            case "moon": moon(&carriage, &turn, &after, take, rest)
            default: break
            }
            manner = Manner.between(manner, turn, weight)
            carry(&sk, carriage.scaled(weight))
        }
        dress(&sk, manner, m)
        guard weight > 0 else { return }
        if after.hop != .zero { sk.moveAll(by: after.hop * weight) }
        if after.spin != 0 { sk.moveAll(turn: ry(after.spin * weight)) }
        if let quack = after.quack { sound(&sk, age: quack.age, size: quack.loud * weight) }
        for drop in after.drops {
            sk.put(
                Self.drops[drop.slot % Self.drops.count], at: drop.at, rot: Skeleton.swing(from: up3, to: -drop.going),
                scale: drop.size * weight)
        }
        if let crumb = after.crumb {
            // Between the halves of the bill once it has been caught.
            let hold = Plan.gape + (Plan.nib - Plan.gape) * 0.72 - Plan.atlas
            let bill = sk.point(Self.skull, V(hold.x, hold.y - 0.004, 0))
            sk.put(
                Self.crumb, at: mix3(crumb.at, bill, crumb.held), rot: rz(crumb.spin),
                scale: crumb.size * weight)
        }
    }

    /// For Tripo's drake (BirdFigure): how far out each of the wings made
    /// here was put, how high and how folded, read back from their bones
    /// for the model's own wings.
    private func modelWings(_ sk: Skeleton) -> [BirdFigure.WingHold]? {
        guard BirdFigure.active(.mallard) else { return nil }
        let trunk = sk.turn(.trunk)
        return (0..<2).map { side in
            let arm = sk.basis(Self.arm[side]), size = simd_length(arm.columns.1)
            guard size > 0.001 else { return BirdFigure.WingHold() }
            let span = trunk.transpose * simd_normalize(arm.columns.0)
            let raise = asin(max(-1, min(1, span.y)))
            let bend = simd_dot(simd_normalize(arm.columns.0), sk.turn(Self.hand[side]).columns.0)
            let fold = acos(max(-1, min(1, bend))) / 2.5
            return BirdFigure.WingHold(open: size, raise: max(-1, min(1, (raise - 0.35) / 1.0)), fold: sat(fold))
        }
    }

    /// The body as the rig left it, before a turn has touched it.
    struct Rest {
        var hip: V, tail: V, toViewer: V
    }

    /// How a wing is held. Angles in radians.
    struct WingPose {
        /// From 0, folded away out of sight, to 1, there in full.
        var out: Float = 0
        /// The tip above the shoulder (down the flank is -π/2), swept
        /// back, and the leading edge turned up.
        var raise: Float = -1.45, sweep: Float = 0.1, twist: Float = 0
        /// How far the hand is folded back at the wrist, and how much of
        /// the arm's length is out.
        var fold: Float = 2.5, reach: Float = 0.4

        static func between(_ a: WingPose, _ b: WingPose, _ f: Float) -> WingPose {
            var w = a
            w.out = mixf(a.out, b.out, f); w.raise = mixf(a.raise, b.raise, f); w.sweep = mixf(a.sweep, b.sweep, f)
            w.twist = mixf(a.twist, b.twist, f); w.fold = mixf(a.fold, b.fold, f); w.reach = mixf(a.reach, b.reach, f)
            return w
        }
    }

    /// What the parts made here are doing, over and above the rig's pose.
    struct Manner {
        /// The skull on the neck: bill up, turned to its far side, tilted.
        var nod: Float = 0, yaw: Float = 0, roll: Float = 0
        /// The bill open, and the eyes shut, from 0 to 1.
        var gape: Float = 0, shut: Float = 0
        /// The curled feathers: to the near side, and up.
        var curlSide: Float = 0, curlUp: Float = 0
        var wings = [WingPose(), WingPose()]

        /// The small life that is always there.
        init(_ m: LiveMotion) {
            let t = Float(m.seconds)
            // A blink now and then, never at even intervals.
            let every: Float = 3.4
            let n = floor(t / every)
            let begins = n * every + 1.6 + 1.5 * Self.chance(n)
            shut = Self.pulse((t - begins) / 0.17)
            shut = max(shut, 0.3 * ease((Float(m.tired) - 0.55) / 0.4))
            // The head is cocked to one side for a moment, as a bird looks at a thing.
            let spell: Float = 6.1
            let k = floor(t / spell)
            let since = t - (k * spell + 2.2 + 3 * Self.chance(k + 31))
            let cock = ease(since / 0.14) * (1 - ease((since - 0.9) / 0.25))
            roll = 0.24 * cock * (Self.chance(k + 7) < 0.5 ? -1 : 1)
            yaw = -0.3 * cock
            curlSide = 0.1 * sin(t * 1.9 + 0.7 * sin(t * 0.8))
        }

        static func between(_ a: Manner, _ b: Manner, _ f: Float) -> Manner {
            var out = a
            out.nod = mixf(a.nod, b.nod, f); out.yaw = mixf(a.yaw, b.yaw, f); out.roll = mixf(a.roll, b.roll, f)
            out.gape = mixf(a.gape, b.gape, f); out.shut = mixf(a.shut, b.shut, f)
            out.curlSide = mixf(a.curlSide, b.curlSide, f); out.curlUp = mixf(a.curlUp, b.curlUp, f)
            for i in 0..<2 { out.wings[i] = WingPose.between(a.wings[i], b.wings[i], f) }
            return out
        }

        /// From 0 up to 1 and back over one unit of time.
        static func pulse(_ x: Float) -> Float { x <= 0 || x >= 1 ? 0 : sin(x * Float.pi) * sin(x * Float.pi) }
        /// 1 between two moments, rising and falling over `soft`.
        static func window(_ x: Float, _ a: Float, _ b: Float, _ soft: Float) -> Float {
            ease((x - a) / soft) * ease((b - x) / soft)
        }
        /// At once up to 1 and then dying away: how knees give on landing.
        static func thump(_ x: Float, _ over: Float) -> Float { x <= 0 ? 0 : x / over * exp(1 - x / over) }
        /// A number from 0 to 1 that is always the same for the same count.
        static func chance(_ n: Float) -> Float {
            let x = sin(n * 12.9898 + 4.1) * 43758.5453
            return x - floor(x)
        }
    }

    /// What a turn asks of the body, over and above the rig's pose. All of
    /// it is nothing at rest, so a part of it is that much of the turn.
    struct Carriage {
        /// The hips moved, and the torso turned about them: breast up,
        /// rolled to the far side, turned to the far side.
        var shift = V.zero
        var pitch: Float = 0, roll: Float = 0, yaw: Float = 0
        /// The rear swung and rolled about the breast, which stays.
        var wag: Float = 0, shimmy: Float = 0
        /// The head moved from where the torso carries it, and turned in
        /// its own axes: about the neck, bill up, and tilted.
        var head = V.zero
        var headYaw: Float = 0, headPitch: Float = 0, headRoll: Float = 0
        /// Each ankle moved from where it stands; each heel raised, the
        /// toes left where they are; and each foot turned toes up after
        /// that, for one that is off the ground. Near, then far.
        var step = [V.zero, V.zero]
        var heel: [Float] = [0, 0]
        var toes: [Float] = [0, 0]
        /// Fold the sleeping bird's knees upward under its breast while
        /// the soles keep their support on the ground.
        var legTuck: Float = 0

        func scaled(_ f: Float) -> Carriage {
            var c = self
            c.shift *= f; c.pitch *= f; c.roll *= f; c.yaw *= f; c.wag *= f; c.shimmy *= f
            c.head *= f; c.headYaw *= f; c.headPitch *= f; c.headRoll *= f
            c.legTuck *= f
            for i in 0..<2 { c.step[i] *= f; c.heel[i] *= f; c.toes[i] *= f }
            return c
        }
    }

    /// What is done once everything has been hung on the body.
    struct Aftermath {
        /// The whole figure off the ground.
        var hop = V.zero
        /// The whole figure turned about where it stands, to its far side.
        var spin: Float = 0
        /// A quack: how long ago it began, and how loud.
        var quack: (age: Float, loud: Float)?
        /// Drops in the air: which of the six, where, and which way it is going.
        var drops = [(slot: Int, at: V, going: V, size: Float)]()
        /// The crumb: where it is in the air, how far the bill has it, and its size.
        var crumb: (at: V, held: Float, spin: Float, size: Float)?

        /// A drop thrown from `p` at `v`, `age` seconds ago. It falls as
        /// everything does and is gone where it meets the ground.
        mutating func drop(_ slot: Int, from p: V, at v: V, age: Float) {
            guard age > 0 else { return }
            let g = MallardCast.gravity
            let lands = (v.y + sqrt(v.y * v.y + 2 * g * max(0, p.y))) / g
            let size = ease(age / 0.05) * (1 - ease((age - lands + 0.04) / 0.05))
            guard size > 0.01 else { return }
            drops.append((slot, p + v * age + V(0, -0.5 * g * age * age, 0), v + V(0, -g * age, 0), size))
        }
    }

    /// Move the torso and the head as asked, lay the neck between them
    /// again, and stand the legs under the hips where the feet are.
    private func carry(_ sk: inout Skeleton, _ c: Carriage) {
        let hip = sk.origin(.trunk)
        let inTrunk = sk.turn(.trunk).transpose
        let shoulder = inTrunk * (sk.origin(.neck) - hip)
        let sockets = [inTrunk * (sk.origin(.thighL) - hip), inTrunk * (sk.origin(.thighR) - hip)]
        let ankles = [sk.origin(.footL), sk.origin(.footR)]
        let soles = [sk.turn(.footL), sk.turn(.footR)]
        sk.move([.trunk, .neck, .head], by: c.shift, turn: ry(c.yaw) * rz(c.pitch) * rx(c.roll), about: hip)
        if c.wag != 0 || c.shimmy != 0 {
            sk.move([.trunk], turn: ry(c.wag) * rx(c.shimmy), about: sk.point(.trunk, V(0.15, 0.08, 0)))
        }
        let own = ry(c.headYaw) * rz(c.headPitch) * rx(c.headRoll)
        sk.put(.head, at: sk.origin(.head) + c.head, rot: sk.turn(.head) * own)
        let from = sk.point(.trunk, shoulder)
        let along = sk.origin(.head) - from
        let length = simd_length(along)
        if length > 0.001 {
            sk.put(
                .neck, at: from, rot: Skeleton.swing(from: V(0, -1, 0), to: along), scale: V(1, length / Plan.neck, 1))
        }
        let back = sk.turn(.trunk) * V(-1, 0.15, 0)
        let thighs: [Bone] = [.thighL, .thighR], calves: [Bone] = [.calfL, .calfR], feet: [Bone] = [.footL, .footR]
        for i in 0..<2 {
            var ankle = ankles[i] + c.step[i]
            var turn = soles[i]
            if c.heel[i] != 0 {
                let lift = rz(-c.heel[i])
                let toe = ankle + turn * V(0.095, -0.0145, 0)
                ankle = toe + turn * (lift * V(-0.095, 0.0145, 0))
                turn = turn * lift
            }
            turn = turn * rz(c.toes[i])
            let tuck = c.legTuck, side: Float = i == 0 ? 1 : -1
            // The ordinary rearward hock pole points below the floor once
            // the hip is this low. Turn it outward and up as the duck sits;
            // the small sideways arc avoids an IK flip between the two folds.
            let pole = mix3(back, V(-0.2, 1, 0), tuck) + V(0, 0, side * 0.30 * sin(.pi * tuck))
            // Support the whole web and rounded toes, rather than placing
            // only the ankle at the floor. These bounds include their rims.
            let sole = 0.020 * abs(turn.columns.1.y) + 0.062 * abs(turn.columns.2.y)
                + 0.027 * max(0, turn.columns.0.y) + 0.115 * max(0, -turn.columns.0.y)
            ankle.y = mixf(ankle.y, max(ankle.y, sole + 0.002), tuck)
            let reach = sk.limb(thighs[i], calves[i], from: sk.point(.trunk, sockets[i]), to: ankle, pole: pole)
            sk.put(feet[i], at: reach.end, rot: turn)
        }
    }

    /// Hang everything made here on the rig's bones as they now are.
    private func dress(_ sk: inout Skeleton, _ a: Manner, _ m: LiveMotion) {
        let origin = Plan.atlas
        sk.attach(Self.skull, to: .head, at: V(origin.x, origin.y, 0), rot: ry(a.yaw) * rz(a.nod) * rx(a.roll))
        let gape = Plan.gape - origin
        sk.attach(Self.jaw, to: Self.skull, at: V(gape.x, gape.y, 0), rot: rz(-0.62 * sat(a.gape)))
        let eye = Plan.eye - origin
        let shut = sat(a.shut)
        let size = 0.8 + 0.2 * ease(shut * 4)
        sk.attach(Self.lids, to: Self.skull, at: V(eye.x, eye.y, 0), scale: V(size, shut, size))
        let rump = Plan.rump
        sk.attach(Self.curl, to: .trunk, at: V(rump.x, rump.y, 0), rot: ry(a.curlSide) * rz(-a.curlUp))

        // In the air the rig beats its own wings, which are no longer
        // there: read how far out it has them and beat these instead.
        let shown = simd_length(sk.basis(.wingL).columns.0)
        let aloft = ease(((shown - 0.06) / 0.94 - 0.2) / 0.5)
        var wings = a.wings
        if aloft > 0.001 {
            let beat = Float(m.flutter) * 2 * Float.pi
            for side in 0..<2 {
                let phase = beat - Float(side) * 0.3
                var flying = WingPose()
                flying.out = 1
                flying.raise = 0.35 + 1.0 * cos(phase)
                flying.sweep = 0.15 - 0.15 * sin(phase)
                flying.twist = 0.1 - 0.3 * sin(phase)
                flying.fold = 0.2 + 0.45 * max(0, sin(phase + 0.6))
                flying.reach = 1
                wings[side] = WingPose.between(wings[side], flying, aloft)
            }
        }
        for side in 0..<2 { place(&sk, wings[side], side) }
    }

    /// One wing on the trunk. The far one is the near one seen in a mirror.
    private func place(_ sk: inout Skeleton, _ w: WingPose, _ side: Int) {
        let size = ease(w.out * 2.5)
        guard size > 0.001 else { return }
        let mirror = Rotation(diagonal: V(1, 1, side == 0 ? 1 : -1))
        // Flat and straight out: the span to the side, the leading edge ahead, the upper side up.
        let flat = Rotation(columns: (V(0, 0, 1), V(1, 0, 0), V(0, 1, 0)))
        let arm = rx(-w.raise) * ry(-w.sweep) * rz(w.twist) * flat
        let hand = arm * rz(-w.fold)
        let root = Plan.wingRoot
        let wrist = root + arm * V(Wing.arm * w.reach * size, 0, 0)
        let trunk = sk.turn(.trunk), hip = sk.origin(.trunk)
        let gain: Float = side == 0 ? 1 : 0.84
        sk.set(
            Self.arm[side], hip + trunk * (mirror * root), rot: trunk * mirror * arm, scale: V(w.reach, 1, 1) * size,
            gain: gain)
        sk.set(
            Self.hand[side], hip + trunk * (mirror * wrist), rot: trunk * mirror * hand, scale: V(repeating: size),
            gain: gain)
    }

    /// Dashes thrown out from the bill, in the plane of the screen.
    private func sound(_ sk: inout Skeleton, age x: Float, size: Float) {
        let grown = ease(x / 0.06) * (1 - ease((x - 0.15) / 0.17)) * size
        guard grown > 0.01 else { return }
        let nib = Plan.nib - Plan.atlas
        let tip = sk.point(Self.skull, V(nib.x, nib.y, 0))
        let right = sk.toScreenRight, near = sk.toViewer
        var bill = sk.turn(Self.skull) * V(1, 0, 0)
        bill -= simd_dot(bill, near) * near
        let across = simd_dot(bill, right)
        // Seen bill on, they go up and out round the head instead of ahead.
        let frontal = 1 - sat(simd_length(bill))
        let middle = atan2(bill.y + 0.45, across)
        let travel = mixf(0.07, 0.17, frontal) + 0.09 * ease(x / 0.3)
        let spread = mixf(0.6, 1.0, frontal)
        for (i, bone) in Self.marks.enumerated() {
            let angle = middle + Float(i - 1) * spread
            let way = right * cos(angle) + up3 * sin(angle)
            let long: Float = i == 1 ? 1.25 : 1
            sk.put(
                bone, at: tip + way * travel + near * 0.03, rot: sk.facingViewer * rz(angle - Float.pi / 2),
                scale: V(grown, grown * long, grown))
        }
    }

    // MARK: The turns

    /// Up on its toes, wings out wide and beaten, and a shake to settle.
    private func flap(_ c: inout Carriage, _ a: inout Manner, _ take: Take, _ side: Float) {
        let t = take.t
        let done = take.length - 1.2
        let up = take.rise(0.3, 0.85) * (1 - take.rise(done, done + 0.5))
        let dip = Manner.pulse(t / 0.55)
        let open = take.rise(0.15, 0.7) * (1 - take.rise(done + 0.05, done + 0.55))
        let beating = take.rise(0.95, 1.25) * (1 - take.rise(done - 0.3, done))
        let rate: Float = 4.4 + 0.8 * take.seed
        let phase = max(0, t - 0.95) * rate * 2 * Float.pi
        for i in 0..<2 {
            // The far wing a little behind the near one.
            let p = phase - Float(i) * 0.35
            var wing = WingPose()
            wing.out = open
            wing.reach = mixf(0.4, 1, open)
            wing.raise = mixf(-1.45, mixf(1.0, 0.3 + 0.95 * cos(p), beating), open)
            wing.fold = mixf(2.5, 0.15 + 0.4 * beating * max(0, sin(p + 0.5)), open)
            wing.sweep = mixf(0.1, -0.3 - 0.2 * beating * sin(p), open)
            wing.twist = 0.3 * beating * sin(p) * open
            a.wings[i] = wing
        }
        // The breast comes up and round to the viewer; the body is thrown
        // up by each stroke down.
        c.pitch = 0.4 * up - 0.14 * dip + 0.05 * beating * sin(phase)
        c.yaw = -0.62 * side * up
        c.heel = [0.6 * up, 0.6 * up]
        c.shift = V(0.02 * up, 0.062 * up - 0.03 * dip - 0.012 * beating * cos(phase), 0)
        c.head = V(-0.02 * up, 0.025 * up, 0)
        a.nod = -0.3 * up + 0.12 * dip
        a.shut = max(a.shut, 0.6 * beating)
        a.curlUp = 0.3 * beating * sin(phase - 0.8)
        // Feathers shaken into place afterwards.
        let settle = Manner.window(t, done + 0.45, take.length - 0.1, 0.2)
        c.wag = 0.22 * settle * sin(t * 34)
        c.shimmy = 0.1 * settle * sin(t * 34 + 1)
        a.curlSide += 0.6 * settle * sin(t * 34 - 0.9)
    }

    /// Down on its belly, the bill turned back and tucked into the
    /// feathers of its back, asleep; an eye opens now and then.
    private func nap(_ c: inout Carriage, _ a: inout Manner, _ take: Take, _ side: Float) {
        let t = take.t
        let wake = take.length - 1.6
        let down = take.rise(0.2, 1.3) * (1 - take.rise(wake + 0.6, wake + 1.4))
        let tuck = take.rise(0.9, 2.2) * (1 - take.rise(wake + 0.15, wake + 1.0))
        var peek: Float = 0
        let asleep = t - 2.7
        if asleep > 0, t < wake - 0.2 {
            let every: Float = 2.6
            let n = floor(asleep / every)
            let at = n * every + 0.8 + 0.9 * Manner.chance(n + take.seed * 57)
            peek = Manner.window(asleep, at, at + 0.75, 0.16)
        }
        let shut = take.rise(1.8, 2.5) * (1 - take.rise(wake - 0.1, wake + 0.25))
        a.shut = max(a.shut, shut * (1 - 0.9 * peek))
        let breath = sin(t * 1.8)
        // Down onto its belly: Tripo's drake (BirdFigure) carries its own
        // lower than the one made here, and its folded legs under it.
        let settle = BirdFigure.belly(.mallard).map { $0 - 0.035 } ?? 0.128
        c.shift = V(-0.012 * down, (-settle + 0.004 * breath) * down, 0)
        c.pitch = -0.04 * down
        c.legTuck = down
        // Slide the flat feet under the breast before settling. A foot
        // directly under the low hip leaves no room for the folded hock.
        c.step[0].x = 0.035 * down
        c.step[1].x = 0.045 * down
        // Round by the viewer's side and down onto the back.
        c.head = V(-0.086 * tuck, -0.103 * tuck + 0.06 * sin(tuck * Float.pi) + 0.008 * peek, 0)
        c.headYaw = -2.95 * side * tuck
        a.nod = -0.62 * tuck + 0.16 * peek
        a.roll = 0
        a.yaw = 0
        a.curlUp = 0.12 * down * breath
    }

    /// An outraged quacking at whoever poked it: a start off the ground,
    /// wings set like hands on hips, a stamp, and a turn of the head away.
    private func scold(_ c: inout Carriage, _ a: inout Manner, _ after: inout Aftermath, _ take: Take) {
        let t = take.t
        // A start: down, off the ground and down again, the knees giving.
        let spring: Float = 1.25, leave: Float = 0.3
        let flight = 2 * spring / Self.gravity
        let air = t - leave
        var aloft: Float = 0
        if air > 0, air < flight {
            after.hop.y = spring * air - 0.5 * Self.gravity * air * air
            aloft = sin(Float.pi * air / flight)
        }
        let crouch = ease((t - 0.05) / 0.2) * (1 - ease((t - 0.24) / 0.07))
        let give = Manner.thump(air - flight, 0.07)
        c.shift.y = -0.035 * crouch - 0.03 * give
        c.toes = [-0.5 * aloft, -0.5 * aloft]

        let first: Float = 0.72, every: Float = 0.36
        let count = max(2, min(6, Int((take.length - first - 0.8) / every)))
        let last = first + Float(count - 1) * every, end = first + Float(count) * every
        var voice: Float = 0
        let n = Int(floor((t - first) / every))
        if t >= first, n < count {
            let x = t - first - Float(n) * every
            let loud: Float = n == 0 || n == count - 1 ? 1 : 0.72
            voice = loud * ease(x / 0.05) * (1 - ease((x - 0.12) / 0.17))
            after.quack = (x, loud)
        }
        let ranting = take.rise(0.5, 0.75) * (1 - take.rise(end, end + 0.3))
        let sway = sin((t - first) / every * Float.pi)
        a.gape = voice
        a.nod = 0.1 * ranting + 0.3 * voice
        a.roll = -0.22 * ranting * sway
        a.yaw = 0
        a.curlUp = 0.5 * voice
        c.head = V(0.02 * ranting + 0.03 * voice, 0.03 * ranting - 0.03 * voice, 0)
        c.pitch = -0.1 * ranting - 0.06 * voice
        c.roll = 0.09 * ranting * sway
        let akimbo = take.rise(0.3, 0.55) * (1 - take.rise(end + 0.05, end + 0.4))
        for i in 0..<2 {
            var wing = WingPose()
            wing.out = akimbo
            wing.reach = mixf(0.4, 0.8, akimbo)
            wing.raise = mixf(-1.45, -0.8 + 0.25 * voice + 0.5 * aloft, akimbo)
            wing.fold = mixf(2.5, 2.0 - 0.4 * voice, akimbo)
            wing.sweep = 0.1 + 0.15 * akimbo
            // Their upper sides to whoever is being told off.
            wing.twist = -1.1 * akimbo
            a.wings[i] = wing
        }
        // A foot comes down with the last word.
        c.step[0].y = 0.055 * Manner.pulse((t - (last - 0.24)) / 0.26)
        c.shift.y -= 0.02 * Manner.thump(t - last - 0.02, 0.06)
        // And it will not look at you.
        let huff = Manner.window(t, end + 0.1, take.length - 0.3, 0.2)
        a.yaw += 0.75 * huff
        a.nod += 0.28 * huff
        a.shut = max(a.shut, huff)
    }

    /// A shake that runs down it from the head to the tail, and the tail
    /// wagged until the water has flown off it.
    private func shake(_ c: inout Carriage, _ a: inout Manner, _ after: inout Aftermath, _ take: Take, _ rest: Rest) {
        let t = take.t
        let end = take.length - 0.55
        let head = Manner.window(t, 0.3, 1.05, 0.15)
        let back = Manner.window(t, 0.7, 1.5, 0.2)
        let tail = Manner.window(t, 1.25, end, 0.18)
        let brace = take.rise(0.05, 0.4) * (1 - take.rise(end, end + 0.4))
        a.yaw = 0.55 * head * sin(t * 52)
        a.roll = 0.4 * head * sin(t * 52 + 1.2)
        a.shut = max(a.shut, max(head, 0.7 * back))
        c.head = V(-0.02 * brace, -0.025 * brace, 0)
        c.shift = V(0, -0.02 * brace, 0)
        c.shimmy = 0.2 * back * sin(t * 46)
        c.roll = 0.05 * back * sin(t * 46 + 0.8)
        let beat = t * 2 * Float.pi * 6.5
        c.wag = 0.42 * tail * sin(beat)
        c.pitch = -0.13 * tail + 0.03 * tail * sin(beat * 2)
        a.curlSide = 0.9 * tail * sin(beat - 1.0)
        a.curlUp = 0.3 * tail
        // A drop leaves the tail at every other swing of it.
        let every: Float = 0.15, first: Float = 1.35
        let thrown = Int(max(0, (end - 0.1 - first) / every))
        for k in 0..<thrown {
            let r1 = Manner.chance(Float(k) * 3.1 + take.seed * 91)
            let r2 = Manner.chance(Float(k) * 7.7 + 13 + take.seed * 37)
            let v = V(-1.3 + 1.9 * r1, 1.9 + 1.2 * r2, k % 2 == 0 ? 0.7 : -0.7)
            after.drop(k, from: rest.tail + V(0, 0.03, 0), at: v, age: t - first - Float(k) * every)
        }
    }

    /// Marking time as on a parade ground: breast out, bill up, each foot
    /// brought up smartly and put down hard, a halt and a word of command.
    private func march(_ c: inout Carriage, _ a: inout Manner, _ after: inout Aftermath, _ take: Take) {
        let t = take.t
        let pace: Float = 0.4, first: Float = 0.55
        let steps = max(4, 2 * Int((take.length - first - 1.05) / (2 * pace)))
        let halt = first + Float(steps) * pace
        let proud = take.rise(0.1, 0.5) * (1 - take.rise(halt + 0.6, halt + 0.95))
        let marching = Manner.window(t, first - 0.1, halt, 0.14)
        let x = (t - first) / pace
        var landed: Float = 1
        if t >= first, t < halt {
            let n = Int(x)
            let u = x - Float(n)
            let foot = n % 2
            let up = ease(u / 0.3) * (1 - ease((u - 0.64) / 0.28))
            c.step[foot] = V(0.07 * up, 0.09 * up, 0)
            c.toes[foot] = 0.45 * up
            landed = (u < 0.92 ? u + 0.08 : u - 0.92) * pace
        } else if t >= halt {
            landed = t - halt + 0.08 * pace
        }
        // The weight goes over the foot that stands, and the tail the other way.
        let sway = sin(x * Float.pi)
        c.pitch = 0.2 * proud
        c.roll = 0.1 * marching * sway
        c.yaw = 0.14 * marching * sway
        c.wag = -0.22 * marching * sway
        // The first stamp has no preceding step to carry its impulse.
        // Bring that first thump in continuously, then keep the firm rhythm.
        let stamp = Manner.thump(landed, 0.045) * take.rise(first, first + 0.10)
        c.shift = V(0, 0.014 * marching * abs(sway) - 0.014 * marching * stamp, 0)
        c.head = V(-0.035 * proud + 0.028 * marching * sin(x * 2 * Float.pi - 1), 0.03 * proud, 0)
        a.nod = -0.1 * proud
        a.roll = 0
        a.yaw = 0
        a.shut = max(a.shut, 0.35 * proud)
        a.curlSide = 0.7 * marching * sin(x * Float.pi - 0.9)
        // Halt, and one word.
        let word = t - halt - 0.22
        if word > 0, word < 0.34 { after.quack = (word, 1) }
        let voice = ease(word / 0.05) * (1 - ease((word - 0.13) / 0.18))
        a.gape = voice
        a.nod += 0.2 * voice
        c.pitch += 0.06 * voice
    }

    /// Upended as on a pond: the head and neck go down past the edge, the
    /// tail stands straight up and the feet paddle at the air.
    private func dabble(_ c: inout Carriage, _ a: inout Manner, _ after: inout Aftermath, _ take: Take, _ rest: Rest) {
        let t = take.t
        let rights = take.length - 1.5
        let over = take.rise(0.55, 1.15) * (1 - take.rise(rights, rights + 0.6))
        let peer = Manner.window(t, 0.08, 0.8, 0.2) * (1 - over)
        // It rocks and bobs as a thing afloat does.
        let rock = 0.07 * sin(t * 5.3) + 0.03 * sin(t * 8.1)
        let afloat = 0.012 * sin(t * 4.1)
        c.pitch = (-1.3 + rock) * over - 0.2 * peer
        c.shift = V(0.04 * over, (0.02 + afloat) * over - 0.02 * peer, 0)
        c.head = V(-0.107 * over + 0.03 * peer, -0.158 * over - 0.04 * peer, 0)
        c.headPitch = -1.54 * over - 0.3 * peer
        a.nod = 0.5 * over
        a.roll = 0
        a.yaw = 0
        // Grubbing about down there, and swallowing once it is up again.
        let grub = over * max(0, sin(t * 17))
        let up = t - rights - 0.6
        let swallow = Manner.window(up, 0, 0.6, 0.12)
        a.gape = 0.35 * grub + 0.4 * swallow * max(0, sin(up * 30))
        a.nod += 0.35 * swallow
        let paddling = take.rise(0.85, 1.2) * (1 - take.rise(rights - 0.05, rights + 0.35))
        for i in 0..<2 {
            let stroke = t * 2 * Float.pi * 3.1 + Float(i) * Float.pi
            c.step[i] = V(-0.10 - 0.03 * cos(stroke), 0.20 + 0.05 * sin(stroke), 0) * paddling
            c.toes[i] = (1.9 + 0.5 * sin(stroke + 0.8)) * paddling
        }
        a.curlSide = 0.8 * over * sin(t * 19)
        // Water thrown up as the head goes under, and as it comes out.
        let surface = V(rest.hip.x + 0.3, 0.01, 0)
        for k in 0..<6 {
            let r = Manner.chance(Float(k) * 5.3 + take.seed * 71)
            let v = V(-0.5 + Float(k % 3) * 0.55 + 0.2 * r, 1.5 + 0.9 * r, k % 2 == 0 ? 0.4 : -0.4)
            after.drop(k, from: surface, at: v, age: t - (k < 3 ? 0.88 : rights + 0.3) - 0.03 * Float(k % 3))
        }
        let settle = Manner.window(t, rights + 0.95, take.length - 0.1, 0.15)
        c.wag = 0.25 * settle * sin(t * 36)
        c.shimmy = 0.08 * settle * sin(t * 36 + 1)
    }

    /// A crumb of bread comes over in an arc; the neck goes up for it,
    /// the bill snaps on it, and it is thrown back and swallowed.
    private func crumb(_ c: inout Carriage, _ a: inout Manner, _ after: inout Aftermath, _ take: Take, _ rest: Rest) {
        let t = take.t
        let g = Self.gravity
        let thrown: Float = 0.45, flight: Float = 0.72 + 0.1 * take.seed
        let caught = thrown + flight
        let from = V(1.3, 0.85 + 0.15 * take.seed, 0), to = rest.hip + V(0.41, 0.6, 0)
        let v = V((to.x - from.x) / flight, (to.y - from.y) / flight + 0.5 * g * flight, 0)
        let air = min(max(t - thrown, 0), flight)
        let ball = from + v * air + V(0, -0.5 * g * air * air, 0)
        // The bill follows it down, and the body stretches up to meet it.
        let eye = rest.hip + V(0.19, 0.42, 0)
        let sight = min(0.9, max(-0.25, atan2(ball.y - eye.y, ball.x - eye.x)))
        let watch = take.rise(thrown + 0.06, thrown + 0.28) * (1 - take.rise(caught + 0.75, caught + 1.15))
        let stretch = take.rise(caught - 0.3, caught - 0.03) * (1 - take.rise(caught + 0.5, caught + 0.95))
        let gulp = Manner.window(t, caught + 0.1, caught + 0.8, 0.14)
        let toss = 0.6 + 0.4 * sin((t - caught) * 21)
        a.nod = watch * (sight + 0.32 * gulp * toss)
        a.roll = 0
        a.yaw = 0
        a.gape = ease((t - caught + 0.24) / 0.14) * (1 - ease((t - caught + 0.01) / 0.05))
        a.gape += 0.3 * gulp * max(0, sin((t - caught) * 21 + 2))
        c.head = V(0.09, 0.035, 0) * stretch
        c.pitch = 0.18 * stretch
        c.heel = [0.35 * stretch, 0.35 * stretch]
        c.shift = V(0, 0.03 * stretch, 0)
        let size = ease((t - thrown) / 0.1) * (1 - ease((t - caught - 0.08) / 0.25))
        if size > 0.01 {
            after.crumb = (ball, ease((t - caught + 0.12) / 0.12), air * 9, size)
        }
        // Pleased with itself.
        let pleased = Manner.window(t, caught + 0.9, take.length - 0.1, 0.15)
        c.wag = 0.3 * pleased * sin(t * 36)
        c.shimmy = 0.08 * pleased * sin(t * 36 + 1)
        a.curlSide = 0.8 * pleased * sin(t * 36 - 0.9)
    }

    /// The neck out low like a snake, the bill open, two steps at whoever
    /// it was; then two steps back and its dignity again.
    private func hiss(_ c: inout Carriage, _ a: inout Manner, _ after: inout Aftermath, _ take: Take) {
        let t = take.t
        let back = take.length - 1.2
        let recoil = Manner.window(t, 0, 0.3, 0.12)
        let out = take.rise(0.22, 0.5) * (1 - take.rise(back, back + 0.45))
        // Near foot then far foot forward; far then near back again.
        let reach: Float = 0.2
        let a1 = take.rise(0.42, 0.6), a2 = take.rise(0.6, 0.78)
        let b1 = take.rise(back + 0.1, back + 0.32), b2 = take.rise(back + 0.32, back + 0.54)
        let near = reach * (a1 - b2), far = reach * (a2 - b1)
        c.step[0] = V(near, 0.045 * (sin(Float.pi * a1) + sin(Float.pi * b2)), 0)
        c.step[1] = V(far, 0.045 * (sin(Float.pi * a2) + sin(Float.pi * b1)), 0)
        c.shift = V((near + far) / 2 + 0.03 * out - 0.04 * recoil, -0.045 * out + 0.015 * recoil, 0)
        c.pitch = -0.28 * out + 0.12 * recoil
        let sway = sin(t * 12)
        c.head = V(0.128, -0.103, 0) * out + V(-0.05, 0.03, 0) * recoil + V(0, 0.012 * out * sway, 0)
        c.headPitch = -1.16 * out
        c.headYaw = 0.22 * out * sway
        a.nod = 1.3 * out
        a.roll = 0.25 * out * sway
        a.yaw = 0
        a.gape = out * (0.62 + 0.12 * sin(t * 31))
        a.curlUp = 0.5 * out
        for i in 0..<2 {
            var wing = WingPose()
            wing.out = out
            wing.reach = mixf(0.4, 0.75, out)
            wing.raise = mixf(-1.45, -0.85 + 0.08 * sin(t * 12 + Float(i)), out)
            wing.fold = mixf(2.5, 1.5, out)
            wing.sweep = mixf(0.1, 0.5, out)
            wing.twist = -0.4 * out
            a.wings[i] = wing
        }
        // The hiss itself, in short breaths.
        let breath = (t - 0.55).truncatingRemainder(dividingBy: 0.3)
        if t > 0.55, t < back { after.quack = (breath, 0.7) }
        let settle = Manner.window(t, take.length - 0.6, take.length - 0.1, 0.15)
        c.wag = 0.22 * settle * sin(t * 36)
        c.shimmy = 0.08 * settle * sin(t * 36 + 1)
    }

    /// Rude: its back turned on the viewer, the tail up and wagged at
    /// them, with a look over the shoulder to see how it is taken.
    private func moon(_ c: inout Carriage, _ a: inout Manner, _ after: inout Aftermath, _ take: Take, _ rest: Rest) {
        let t = take.t
        let back = take.length - 0.95
        let away = rest.toViewer
        let turned = take.rise(0.15, 0.85) * (1 - take.rise(back, back + 0.7))
        after.spin = atan2(away.z, -away.x) * 0.76 * turned
        // It shuffles round on its feet.
        let shuffling = Manner.window(t, 0.15, 0.85, 0.1) + Manner.window(t, back, back + 0.7, 0.1)
        for i in 0..<2 {
            c.step[i].y = 0.035 * shuffling * max(0, sin(t * 2 * Float.pi * 4 + Float(i) * Float.pi))
        }
        let show = Manner.window(t, 0.8, back + 0.05, 0.2)
        let beat = t * 2 * Float.pi * 5.2
        c.pitch = -0.3 * show
        c.shift = V(0, -0.02 * show, 0)
        c.wag = 0.5 * show * sin(beat)
        c.shimmy = 0.15 * show * sin(beat + 0.5)
        a.curlSide = 1.0 * show * sin(beat - 0.9)
        a.curlUp = 0.4 * show
        // Over the shoulder.
        c.headYaw = -1.9 * away.z * show
        c.head = V(-0.03, 0.02, 0) * show
        a.nod = 0.25 * show
        a.roll = 0
        a.yaw = 0
        a.shut = max(a.shut, 0.4 * show)
        let word = t - 1.45
        if word > 0, word < 0.34 { after.quack = (word, 0.9) }
        a.gape = ease(word / 0.05) * (1 - ease((word - 0.13) / 0.18))
    }
}

// MARK: - Personal prop work
extension MallardCast {
    private static let individualityColors = Swatches([
        0xE6C992, 0x426B73, 0x70AEB3, 0x628A41, 0xAC753E, 0xF3EFE0, 0x4D392C, 0xCF7861,
    ])
    func pages() -> [CGImage] { individualityBasePages() + [Self.individualityColors.page()].compactMap { $0 } + BirdProps.pages() + BirdMantle.drakeNeck() }
    /// Keep the face details together, including the lids and whiskers already fitted.
    private func individualityLook(_ sk: inout Skeleton, pitch: Float, yaw: Float = 0, w: Float) {
        sk.move([.head, .prop0, .prop1, .prop2], turn: ry(yaw * w) * rz(pitch * w), about: sk.origin(.head))
    }
    private func buildIndividuality(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(n, on: page, gloss: gloss) }

        BirdProps.reed(&mesh, .prop18)
        BirdProps.reed(&mesh, .prop19, secondary: true)
        BirdProps.reedLeaves(&mesh, .prop20)
        BirdProps.nest(&mesh, .prop21)

    }
    private func finishIndividuality(_ sk: inout Skeleton, _ m: LiveMotion) {
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        guard a.name == "reedNest" else { return }
        let work = a.during(0.04, 0.95, soft: 0.10)
        let bend = a.during(0.12, 0.46)
        let pull = a.ramp(0.30, 0.47), tuck = a.ramp(0.63, 0.78)
        individualityLook(&sk, pitch: -0.28 * bend, yaw: -side * 0.28 * tuck, w: w)
        let nib = Plan.nib - Plan.atlas
        let bill = sk.point(Self.skull, V(nib.x, nib.y - 0.006, 0))
        let root = V(0.40, 0.002, side * 0.04)
        let bundle = mix3(root + V(0, 0.09, 0), bill, pull)
        let nest = root + V(0, 0.027, 0)
        let held = mix3(bundle, nest, tuck)
        sk.put(.prop21, at: root, scale: work * w)
        let turn = rz(-1.46 * tuck + 0.10 * sin(a.t * 7) * pull * (1 - tuck))
        // The grip stays on the bill, then on the woven bowl, while the
        // same stalk turns from upright to lying across the nest.
        sk.put(.prop18, at: held - turn * V(0, 0.09 * work * w, 0), rot: turn, scale: work * w)
        sk.put(.prop19, at: held, rot: turn, scale: work * w)
        sk.put(.prop20, at: held, rot: turn * rz(0.035 * sin(a.t * 8) * (1 - tuck)), scale: work * w)
        // The near folded wing makes space for the nesting reed, then closes over it.
        let arm = near ? Self.arm[0] : Self.arm[1], hand = near ? Self.hand[0] : Self.hand[1]
        sk.move([arm, hand], turn: rx(side * 0.25 * a.during(0.57, 0.85) * w), about: sk.origin(arm))

    }
}

// MARK: - A gentle water-bubble reply
extension MallardCast {
    private static let replyBubbles: [Bone] = [.prop23, .cloth0, .cloth1]
    private func buildBubbleReply(_ mesh: inout Skin, page: Int) {
        let water = Self.individualityColors.paint(2, on: page, gloss: 0.8)
        let white = Self.individualityColors.paint(5, on: page, gloss: 0.8)
        mesh.ball(.prop22, Self.individualityColors.paint(1, on: page, gloss: 0.7),
                  radii: V(0.14, 0.004, 0.09), rings: 6, sides: 20)
        for bone in Self.replyBubbles {
            mesh.lathe(bone, water, rot: rx(.pi / 2), profile: (0...12).map { i in
                let a = Float(i) * .pi / 6
                return (y: 0.003 * sin(a), r: 0.033 + 0.003 * cos(a))
            }, sides: 24)
            mesh.ball(bone, white, at: V(-0.015, 0.024, 0.003), radii: V(0.008, 0.004, 0.003), rot: rz(0.6), rings: 5, sides: 8)
        }
    }

    private func finishBubbleReply(_ sk: inout Skeleton, _ m: LiveMotion) {
        for bone in Self.replyBubbles where !Bone.prop.contains(bone) { sk.hide(bone) }
        guard let a = Take(m), a.name == "bubbleReply" else { return }
        let w = a.w, work = a.during(0.06, 0.94, soft: 0.12), puff = a.during(0.18, 0.75)
        individualityLook(&sk, pitch: -0.10 * puff, yaw: 0.09 * sin(a.t * 4) * puff, w: w)
        let nib = Plan.nib - Plan.atlas, bill = sk.point(Self.skull, V(nib.x, nib.y, 0))
        sk.swivel(Self.jaw, rz(-0.10 * pow(max(0, sin(a.t * 6)), 2) * puff * w))
        sk.put(.prop22, at: V(0.29, 0.009, 0), scale: work * w)
        for (i, bone) in Self.replyBubbles.enumerated() {
            let age = a.t - 0.75 - Float(i) * 0.65
            guard age >= 0, age < 1.6 else { continue }
            let size = ease(age / 0.18) * (1 - ease((age - 1.15) / 0.45)) * w
            let at = bill + sk.toScreenRight * (0.035 + 0.09 * age) + V(0, 0.035 + 0.19 * age, 0)
            sk.put(bone, at: at, rot: sk.facingViewer * rz(0.15 * sin(age * 5)), scale: size)
        }
        let wave = a.during(0.62, 0.89) * w
        let i = sk.toViewer.z >= 0 ? 0 : 1, root = sk.origin(Self.arm[i])
        sk.move([Self.arm[i], Self.hand[i]], turn: rx((i == 0 ? 1 : -1) * 0.22 * wave * sin(a.t * 9)), about: root)
    }
}
