import CoreGraphics
import Foundation
import LoopCore
import simd

/// The parrot, a scarlet macaw: what it has besides the rig it shares, and
/// how each of its turns (LoopCore/Antics/Parrot.swift) looks. See Cast.swift.
///
/// Its rig is `Avian`. The head, the legs and the feet the rig makes from
/// the photograph are taken away and made again here: a skull with the bare
/// face patch painted on it, a hooked bill in two parts that open, eyes
/// that blink and whose pupils pin, legs with scaly shanks, and feet with
/// two toes forward and two back that close on things. The tail is cut from
/// the trunk and made again as a chain that bends, with one long feather of
/// its own lying on it.
struct ParrotCast: CastMember {
    // MARK: Measures, in body heights

    /// In the head's own axes: x to the bill, y up, from the top of the neck.
    private enum Head {
        static let centre = V(0.068, 0.088, 0), radii = V(0.108, 0.082, 0.078)
        static let eye = V(0.112, 0.112, 0.0675)
        /// Where the upper and the lower part of the bill hinge.
        static let brow = V(0.150, 0.118, 0), jaw = V(0.108, 0.048, 0)
        static let tip = V(0.185, -0.025, 0)
        /// Where something held in the bill is.
        static let bite = V(0.168, 0.022, 0)
        static let iris: Float = 0.0112
    }

    /// In the trunk's axes, from the hips. The tail of the photograph runs
    /// back and a little down from the rump.
    private enum Tail {
        /// Where along the photograph each link begins, and the joint there.
        static let cuts: [Float] = [0.36, 0.30, 0.24, 0.18, 0.12, 0.07]
        static let bones: [Bone] = [.tail0, .tail1, .tail2, .tail3, .tail4, .tail5]
        static func joint(_ u: Float) -> V {
            let v = 0.975 - (u - 0.016) * 0.508
            return V((u - 0.63) * 1.0491, (0.739 - v) * 0.625, 0)
        }
        /// How far along the tail a joint is, from the rump.
        static func along(_ u: Float) -> Float { (0.40 - u) * 1.10 }
        /// The long feather: a chain of its own, lying on the rest.
        static let quill: [Bone] = [.tail6, .tail7, .tail8, .tail9, .tail10]
        static let link: Float = 0.1
        static let root = V(-0.236, -0.012, 0)
        static let slope: Float = 0.296
    }

    /// The two parts of a leg, as long as the rig makes them.
    private enum Leg {
        static let whole: Float = 0.625 * (0.919 - 0.739)
        static let thigh: Float = whole * 0.65, shank: Float = whole * 0.56
    }

    private enum Part {
        static let jaw = Bone.prop0, bill = Bone.prop1, lids = Bone.prop2, pupils = Bone.prop3, crest = Bone.prop4
        /// The toes of the near foot, forward and back, then the far foot's.
        static let toes: [Bone] = [.prop5, .prop6, .prop7, .prop8]
        // What the turns bring out.
        static let nut = Bone.prop9
        static let shells: [Bone] = [.prop10, .prop11, .prop12]
        static let notes: [Bone] = [.prop13, .prop14, .prop15]
        static let bubble = Bone.prop16, words = Bone.prop17
        static let curses: [Bone] = [.prop18, .prop19, .prop22]
        static let marks = Bone.prop20, feather = Bone.prop21
    }

    // MARK: Paint

    private static func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(
            srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }

    /// Flat colours on the page of parts, by number.
    private enum Ink: Int {
        case iris, pupil, ring, lid, claw, skin, mouth, tongue, jaw, plume, shell, kernel
        static let colors: [Int] = [
            0xF6E9AE, 0x0B0A0A, 0x3B3431, 0xEADFD9, 0x2B2725, 0x8E8782, 0x2A1E20, 0x7A6968, 0x2F2B29, 0xDA3B2B,
            0xE9D3A2, 0xF1DFB5,
        ]
    }

    private func ink(_ i: Ink, on page: Int, gloss: Float = 0, light: Float = 1) -> Paint {
        Paint(page, (Float(i.rawValue) * 40 + 28) / 512, 356 / 512, gloss: gloss, light: light)
    }

    /// The page of parts: the head with its bare face, the bill, feathers,
    /// a nut, and flat colours.
    private static func parts() -> CGImage? {
        paintPage(width: 512, height: 512) { c in
            let space = CGColorSpace(name: CGColorSpace.sRGB)!
            var seed: UInt32 = 20_261_218
            func chance() -> CGFloat {
                seed = seed &* 1_664_525 &+ 1_013_904_223
                return CGFloat(seed >> 8) / CGFloat(1 << 24)
            }
            func shade(_ r: CGRect, _ colors: [CGColor], _ stops: [CGFloat], across: Bool = false) {
                guard let g = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: stops) else { return }
                c.saveGState()
                c.clip(to: r)
                c.drawLinearGradient(
                    g, start: r.origin, end: across ? CGPoint(x: r.maxX, y: r.minY) : CGPoint(x: r.minX, y: r.maxY),
                    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
                c.restoreGState()
            }
            /// Small feathers lying one over the next, their tips to the left.
            func plumage(_ r: CGRect, count: Int) {
                c.saveGState()
                c.clip(to: r)
                c.setLineCap(.round)
                for _ in 0..<count {
                    let p = CGPoint(x: r.minX + chance() * r.width, y: r.minY + chance() * r.height)
                    let size = 4 + 5 * chance()
                    let dark = chance() < 0.62
                    c.setStrokeColor(dark ? rgb(0x7E120E, 0.42) : rgb(0xFF7650, 0.30))
                    c.setLineWidth(dark ? 1.8 : 1.4)
                    c.addArc(center: p, radius: size, startAngle: .pi * 0.62, endAngle: .pi * 1.38, clockwise: false)
                    c.strokePath()
                }
                c.restoreGState()
            }
            func smooth(_ points: [CGPoint]) {
                func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
                c.move(to: mid(points[points.count - 1], points[0]))
                for i in 0..<points.count {
                    c.addQuadCurve(to: mid(points[i], points[(i + 1) % points.count]), control: points[i])
                }
                c.closePath()
            }

            // The head, seen from its side: crown lit, nape and chin darker.
            let head = CGRect(x: 0, y: 0, width: 256, height: 256)
            shade(head, [rgb(0xDF3D2B), rgb(0xCB3026), rgb(0xA01E19)], [0.08, 0.5, 0.95])
            plumage(head, count: 900)
            func spot(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: 128 + 112 * x, y: 128 - 112 * y) }
            let patch = [
                spot(1.06, 0.52), spot(0.80, 0.50), spot(0.48, 0.60), spot(0.16, 0.47), spot(0.0, 0.15),
                spot(-0.04, -0.22), spot(0.07, -0.58), spot(0.32, -0.76), spot(0.75, -0.66), spot(1.06, -0.60),
            ]
            c.saveGState()
            smooth(patch)
            c.clip()
            shade(head, [rgb(0xF4EBE5), rgb(0xE9DCD4), rgb(0xCDBBB2)], [0.2, 0.55, 0.9])
            // Rows of tiny red feathers across the bare skin.
            c.setLineCap(.round)
            c.setStrokeColor(rgb(0xB9463E, 0.7))
            c.setLineWidth(1.3)
            for row in 0..<5 {
                let y = CGFloat(row)
                c.setLineDash(phase: y * 2, lengths: [2.5, 4])
                c.move(to: spot(0.92, 0.10 - 0.13 * y))
                c.addQuadCurve(to: spot(0.06 + 0.02 * y, 0.04 - 0.15 * y), control: spot(0.45, -0.08 - 0.17 * y))
                c.strokePath()
            }
            c.setLineDash(phase: 0, lengths: [])
            c.restoreGState()
            // The feathers come a little way over the edge of the skin.
            c.setStrokeColor(rgb(0xC12C22, 0.9))
            c.setLineWidth(2.2)
            smooth(patch)
            c.strokePath()

            // The upper bill, from its root (left) to the hook, the ridge on top.
            let bill = CGRect(x: 264, y: 0, width: 128, height: 96)
            shade(
                bill, [rgb(0xF4EAD2), rgb(0xEFE0C0), rgb(0xD9C6A2), rgb(0x8C8072), rgb(0x4B443F)],
                [0, 0.35, 0.62, 0.84, 1], across: true)
            shade(bill, [rgb(0xFFFFFF, 0.22), rgb(0xFFFFFF, 0), rgb(0x5A4630, 0.30)], [0, 0.4, 1])
            c.saveGState(); c.clip(to: bill)
            // Fine keratin growth lines follow the sheath. Their contrast
            // stays below the broad form supplied by the three-dimensional bill.
            for i in 0..<48 {
                let x = CGFloat(268 + i * 3)
                c.setStrokeColor(rgb(i % 3 == 0 ? 0x7F725D : 0xFFF2D6, 0.085))
                c.setLineWidth(i % 3 == 0 ? 0.45 : 0.30)
                c.move(to: CGPoint(x: x, y: 4))
                c.addQuadCurve(to: CGPoint(x: x + 8, y: 92), control: CGPoint(x: x - 5, y: 48))
                c.strokePath()
            }
            c.restoreGState()
            c.setFillColor(rgb(0x2A2523, 0.92))
            c.fillEllipse(in: CGRect(x: 250, y: 62, width: 64, height: 56))

            // A tail feather from its quill (left): the shaft along the top
            // and the bottom of the strip, the edge of the vane in the middle.
            func feather(_ r: CGRect, _ colors: [CGColor], _ stops: [CGFloat], shaft: Int) {
                shade(r, colors, stops, across: true)
                shade(r, [rgb(0x000000, 0), rgb(0x000000, 0.045), rgb(0x000000, 0)], [0.1, 0.5, 0.9])
                c.saveGState()
                c.clip(to: r)
                c.setStrokeColor(rgb(0x000000, 0.12))
                c.setLineWidth(1)
                var x = r.minX - 20
                while x < r.maxX {
                    c.move(to: CGPoint(x: x, y: r.minY))
                    c.addLine(to: CGPoint(x: x + 14, y: r.midY))
                    c.addLine(to: CGPoint(x: x, y: r.maxY))
                    c.strokePath()
                    x += 5
                }
                c.restoreGState()
                c.setFillColor(rgb(shaft))
                c.fill(CGRect(x: r.minX, y: r.minY, width: r.width, height: 4))
                c.fill(CGRect(x: r.minX, y: r.maxY - 4, width: r.width, height: 4))
            }
            feather(
                CGRect(x: 264, y: 104, width: 248, height: 48),
                [rgb(0xB3261F), rgb(0xDB3A2B), rgb(0xD63629), rgb(0x3565BC), rgb(0x27488F)], [0, 0.3, 0.66, 0.80, 1],
                shaft: 0x7A1512)
            feather(
                CGRect(x: 264, y: 160, width: 248, height: 48), [rgb(0x234C96), rgb(0x3A6CC4), rgb(0x2A4F9C)],
                [0, 0.5, 1], shaft: 0x1A2F5C)

            // Plain plumage, for the throat and the legs.
            let plume = CGRect(x: 264, y: 216, width: 112, height: 112)
            shade(plume, [rgb(0xBE2C22), rgb(0xA3211B), rgb(0x861814)], [0, 0.55, 1])
            plumage(plume, count: 120)

            // A walnut.
            let nut = CGRect(x: 392, y: 216, width: 120, height: 112)
            shade(nut, [rgb(0xC99A5E), rgb(0xA97A44), rgb(0x7E5830)], [0, 0.5, 1])
            c.saveGState()
            c.clip(to: nut)
            c.setStrokeColor(rgb(0x6A4722, 0.55))
            c.setLineWidth(2)
            for i in 0..<9 {
                let y = nut.minY + CGFloat(i) * 13 + 4
                c.move(to: CGPoint(x: nut.minX, y: y))
                c.addCurve(
                    to: CGPoint(x: nut.maxX, y: y + 6), control1: CGPoint(x: nut.minX + 40, y: y - 9),
                    control2: CGPoint(x: nut.minX + 80, y: y + 12))
                c.strokePath()
            }
            c.setStrokeColor(rgb(0x5A3A1A, 0.8))
            c.setLineWidth(3)
            c.move(to: CGPoint(x: nut.midX, y: nut.minY))
            c.addLine(to: CGPoint(x: nut.midX, y: nut.maxY))
            c.strokePath()
            c.restoreGState()

            for (i, color) in Ink.colors.enumerated() {
                c.setFillColor(rgb(color))
                c.fill(CGRect(x: 8 + CGFloat(i) * 40, y: 336, width: 40, height: 40))
            }
        }
    }

    /// The page of flat pictures: notes of music, a speech bubble and what
    /// is said in it, the marks of a squawk.
    private static func symbols() -> CGImage? {
        paintPage(width: 512, height: 256) { c in
            let white = rgb(0xFFFFFF), dark = rgb(0x26242A)
            func line(_ points: [CGPoint], _ width: CGFloat) -> CGPath {
                let path = CGMutablePath()
                path.addLines(between: points)
                return path.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 4)
            }
            /// Filled shapes with an edge round all of them together.
            func draw(_ shapes: [CGPath], _ color: CGColor, edge: CGColor, width: CGFloat) {
                c.setLineJoin(.round)
                c.setStrokeColor(edge)
                c.setFillColor(edge)
                c.setLineWidth(width)
                for shape in shapes {
                    c.addPath(shape)
                    c.drawPath(using: .fillStroke)
                }
                c.setFillColor(color)
                for shape in shapes {
                    c.addPath(shape)
                    c.fillPath()
                }
            }
            func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
            func note(_ x: CGFloat, _ color: CGColor, pair: Bool) {
                func head(_ cx: CGFloat, _ cy: CGFloat) -> CGPath {
                    var t = CGAffineTransform(translationX: cx, y: cy).rotated(by: -0.35)
                    return CGPath(ellipseIn: CGRect(x: -10, y: -7.5, width: 20, height: 15), transform: &t)
                }
                var shapes = [CGPath]()
                if pair {
                    shapes += [head(x + 18, 48), head(x + 43, 43)]
                    shapes.append(line([at(x + 26, 46), at(x + 26, 16)], 5))
                    shapes.append(line([at(x + 51, 41), at(x + 51, 11)], 5))
                    shapes.append(line([at(x + 26, 17), at(x + 51, 12)], 9))
                } else {
                    shapes.append(head(x + 24, 47))
                    shapes.append(line([at(x + 32, 45), at(x + 32, 13)], 5))
                    let flag = CGMutablePath()
                    flag.move(to: at(x + 32, 13))
                    flag.addQuadCurve(to: at(x + 47, 32), control: at(x + 49, 17))
                    shapes.append(flag.copy(strokingWithWidth: 6, lineCap: .round, lineJoin: .round, miterLimit: 4))
                }
                draw(shapes, color, edge: dark, width: 5)
            }
            note(0, rgb(0x4C8DF5), pair: false)
            note(64, rgb(0xFF5A40), pair: true)
            note(128, rgb(0xFFCB2E), pair: false)

            // Words better not written out.
            let red = rgb(0xC9261B)
            draw(
                [
                    line([at(216, 10), at(211, 54)], 7), line([at(236, 10), at(231, 54)], 7),
                    line([at(202, 24), at(246, 24)], 7), line([at(200, 41), at(244, 41)], 7),
                ], red, edge: white, width: 2)
            let ring = CGMutablePath()
            ring.addArc(center: at(288, 33), radius: 19, startAngle: 0.9, endAngle: 0.9 + 5.3, clockwise: false)
            let hook = CGMutablePath()
            hook.move(to: at(297, 25))
            hook.addLine(to: at(297, 37))
            hook.addQuadCurve(to: at(307, 33), control: at(304, 43))
            draw(
                [
                    ring.copy(strokingWithWidth: 6, lineCap: .round, lineJoin: .round, miterLimit: 4),
                    hook.copy(strokingWithWidth: 6, lineCap: .round, lineJoin: .round, miterLimit: 4),
                    CGPath(ellipseIn: CGRect(x: 279, y: 24, width: 17, height: 17), transform: nil)
                        .copy(strokingWithWidth: 6, lineCap: .round, lineJoin: .round, miterLimit: 4),
                ], red, edge: white, width: 2)
            draw(
                [line([at(352, 11), at(352, 36)], 10), CGPath(ellipseIn: CGRect(x: 346, y: 45, width: 12, height: 12), transform: nil)],
                red, edge: white, width: 2)

            // A squawk: strokes flying out of the bill, which is at the left.
            draw(
                [
                    line([at(412, 48), at(488, 48)], 9), line([at(410, 30), at(472, 8)], 9),
                    line([at(410, 66), at(472, 88)], 9),
                ], rgb(0xFFC52E), edge: dark, width: 5)

            // The bubble, its point at the bottom, and plain talk for it.
            let body = CGPath(
                roundedRect: CGRect(x: 10, y: 82, width: 236, height: 124), cornerWidth: 36, cornerHeight: 36,
                transform: nil)
            let point = CGMutablePath()
            point.move(to: at(104, 198))
            point.addLine(to: at(124, 247))
            point.addLine(to: at(150, 198))
            point.closeSubpath()
            draw([body, point], white, edge: dark, width: 9)
            c.setStrokeColor(dark)
            c.setLineWidth(7)
            c.setLineCap(.round)
            for row in 0..<3 {
                let y = 126 + CGFloat(row) * 34
                let end: CGFloat = row == 2 ? 380 : 440
                var x: CGFloat = 284
                var up = true
                c.move(to: at(x, y))
                while x < end {
                    c.addQuadCurve(to: at(x + 22, y), control: at(x + 11, y + (up ? -12 : 12)))
                    x += 22
                    up.toggle()
                }
                c.strokePath()
            }
        }
    }

    private func individualityBasePages() -> [CGImage] { [Self.parts(), Self.symbols()].compactMap { $0 } }

    // MARK: Building

    func tune(_ study: inout Avian.Study) {
        // The trunk ends at the rump: a point inside the root of the tail,
        // which is made again in `build` as a chain.
        study.profile = [
            (0.33, 0.70, 0.72), (0.406, 0.455, 0.799), (0.6, 0.19, 0.821), (0.789, 0.126, 0.683),
            (0.884, 0.208, 0.437),
        ]
    }

    /// A tube through rings, each a centre and two half axes across it,
    /// owned by a bone and given in that bone's axes. A ring may belong to
    /// another bone than the one before: the skin between them stretches,
    /// which is how a feather bends. `strip` is a picture laid along it,
    /// from its first ring to its last and from the side of `a` round to
    /// the side opposite.
    private func tube(
        _ mesh: inout Skin, _ paint: Paint, _ rings: [(bone: Bone, c: V, a: V, b: V)],
        strip: (from: UV, to: UV)? = nil, sides: Int = 10
    ) {
        guard rings.count >= 2 else { return }
        let page = mesh[paint.page]
        let base = UInt32(mesh.vertices.count)
        let n = UInt32(sides)
        func place(_ j: Int, _ i: Int) -> V {
            let angle = Float(i) / Float(sides) * 2 * Float.pi
            return rings[j].c + rings[j].a * cos(angle) + rings[j].b * sin(angle)
        }
        for j in 0..<rings.count {
            let ring = rings[j]
            var bounds = mesh.regions[ring.bone.rawValue]
            for i in 0..<sides {
                let angle = Float(i) / Float(sides) * 2 * Float.pi
                let p = place(j, i)
                let round = ring.b * cos(angle) - ring.a * sin(angle)
                let along = place(min(rings.count - 1, j + 1), i) - place(max(0, j - 1), i)
                var normal = simd_cross(round, along)
                let out = p - ring.c
                if simd_length_squared(normal) < 1e-14 { normal = simd_length_squared(out) > 1e-14 ? out : up3 }
                if simd_dot(normal, out) < 0 { normal = -normal }
                var uv = paint.at
                if let strip {
                    let t = Float(j) / Float(rings.count - 1)
                    uv = UV(mixf(strip.from.x, strip.to.x, t), mixf(strip.from.y, strip.to.y, (1 - cos(angle)) / 2))
                }
                let at = page.tex(uv)
                bounds.add(p)
                mesh.vertices.append(
                    MeshPoint(
                        point: V4(p, Float(ring.bone.rawValue)), normal: V4(simd_normalize(normal), paint.light),
                        uv: V4(at.x, at.y, -1, paint.finish)))
                if j < rings.count - 1 {
                    let a = base + UInt32(j) * n + UInt32(i), b = base + UInt32(j) * n + UInt32((i + 1) % sides)
                    mesh.indices.append(contentsOf: [a, b, a + n, b, b + n, a + n])
                }
            }
            mesh.regions[ring.bone.rawValue] = bounds
        }
    }

    /// A curved, tapering tube in one bone's x–y plane, through `spine`
    /// (each a point, how thick it is in that plane and how wide across).
    private func horn(
        _ mesh: inout Skin, _ bone: Bone, _ paint: Paint, spine: [(x: Float, y: Float, thick: Float, wide: Float)],
        from origin: V = .zero, turn: Rotation = eye3, strip: (from: UV, to: UV)? = nil, sides: Int = 12
    ) {
        var rings = [(bone: Bone, c: V, a: V, b: V)]()
        for (i, s) in spine.enumerated() {
            let before = spine[max(0, i - 1)], after = spine[min(spine.count - 1, i + 1)]
            var along = UV(after.x - before.x, after.y - before.y)
            along = simd_length_squared(along) > 1e-12 ? simd_normalize(along) : UV(1, 0)
            // The outer side of the bend is to the left of the way along.
            let across = V(-along.y, along.x, 0)
            rings.append((bone, turn * (V(s.x, s.y, 0) - origin), turn * across * s.thick, turn * front3 * s.wide))
        }
        tube(&mesh, paint, rings, strip: strip, sides: sides)
    }

    func build(_ mesh: inout Skin, paint: Int) {
        if BirdFigure.active(.parrot) {
            // Tripo's macaw brings its own body (BirdFigure); the props are ours.
            buildProps(&mesh, paint)
            buildIndividuality(&mesh, page: paint + 2)
            return
        }
        mesh.remove([.head, .neck, .thighL, .thighR, .calfL, .calfR, .footL, .footR])
        let mantle=mesh.textile.swatches.count-3
        Plumage.collar(&mesh,page:mantle,length:0.1215,rootRadius:0.083,tipRadius:0.067) { a,t in
            UV(0.50+abs(sin(a))*0.45,0.29+0.15*t)
        }
        buildHead(&mesh, paint)
        buildLegs(&mesh, paint)
        Plumage.chest(&mesh, page: 0, center: UV(0.82, 0.65), scale: UV(0.12, 0.75))
        BirdMantle.dress(&mesh,actor:.parrot,center:V(0.025,0.17,0),radii:V(0.15,0.24,0.11))
        // Keep every triangle across a tail joint on its original page;
        // blending atlas pages across a mixed-bone ring exposes a root line.
        buildTail(&mesh, paint)
        Plumage.seal(&mesh,bones:Set([Bone.trunk]+Bone.tail),source:0,filled:mantle+1)
        BirdMantle.foldedWings(&mesh,actor:.parrot)
        Plumage.contour(&mesh, bones: [.trunk, .neck], density: 2900,
                        length: 0.028, width: 0.011, lift: 0.002, salt: 107)
        Plumage.contour(&mesh, bones: [.head], density: 4000, length: 0.006,
                        width: 0.0027, lift: 0.0006, salt: 109) { p, n in
            p.x < 0.092 && n.y > -0.5
        }
        buildProps(&mesh, paint)
    
        buildIndividuality(&mesh, page: paint + 2)
    }

    private func buildProps(_ mesh: inout Skin, _ page: Int) {
        let flat = page + 1
        func cell(_ x: Float, _ y: Float, _ w: Float, _ h: Float) -> (from: UV, to: UV) {
            (UV(x / 512, y / 256), UV((x + w) / 512, (y + h) / 256))
        }
        for (i, bone) in Part.notes.enumerated() {
            let r = cell(Float(i) * 64 + 1, 1, 62, 62)
            mesh.card(bone, page: flat, from: r.from, to: r.to, size: UV(0.14, 0.14), glow: 1)
        }
        for (i, bone) in Part.curses.enumerated() {
            let r = cell(193 + Float(i) * 64, 1, 62, 62)
            mesh.card(bone, page: flat, from: r.from, to: r.to, size: UV(0.125, 0.125), glow: 1)
        }
        let marks = cell(402, 1, 92, 94)
        mesh.card(Part.marks, page: flat, from: marks.from, to: marks.to, at: V(0.07, 0, 0), size: UV(0.17, 0.17), glow: 1)
        // The bubble stands on its point, and grows out of it.
        let bubble = cell(1, 73, 254, 181)
        mesh.card(Part.bubble, page: flat, from: bubble.from, to: bubble.to, at: V(0, 0.178, 0), size: UV(0.5, 0.356), glow: 1)
        let words = cell(266, 104, 196, 112)
        mesh.card(Part.words, page: flat, from: words.from, to: words.to, at: V(0, 0.215, 0), size: UV(0.385, 0.22), glow: 1)

        // A walnut, and the pieces of its shell.
        mesh.ball(
            Part.nut, Paint(page, 452 / 512, 272 / 512, gloss: 0.2), radii: V(0.043, 0.039, 0.041),
            patch: UV(52 / 512, 48 / 512), rings: 10, sides: 16)
        for bone in Part.shells {
            mesh.ball(bone, ink(.shell, on: page), radii: V(0.026, 0.010, 0.020), rings: 6, sides: 10)
            mesh.ball(bone, Paint(page, 452 / 512, 300 / 512), at: V(0, -0.004, 0), radii: V(0.024, 0.009, 0.018), rings: 6, sides: 10)
        }
        // A small feather come loose.
        var rings = [(bone: Bone, c: V, a: V, b: V)]()
        for k in 0...8 {
            let t = Float(k) / 8
            let wide = 0.002 + 0.02 * pow(sin(.pi * min(1, 0.06 + t)), 0.7)
            rings.append((Part.feather, V((t - 0.5) * 0.15, 0.012 * sin(.pi * t), 0), V(0, 0.003, 0), V(0, 0, wide)))
        }
        tube(&mesh, Paint(page, 0, 0), rings, strip: (UV(268 / 512, 106 / 512), UV(420 / 512, 150 / 512)), sides: 8)
    }

    private func buildTail(_ mesh: inout Skin, _ page: Int) {
        // The tail of the photograph, as before, but each stretch of it on
        // a bone of its own. Its root stays with the trunk.
        let rows = 46
        let first: Float = 0.016, last: Float = 0.43
        var bands = [Bone]()
        for j in 0...rows {
            let u = mixf(first, last, Float(j) / Float(rows))
            let link = Tail.cuts.lastIndex { u < $0 }
            bands.append(link.map { Tail.bones[$0] } ?? .trunk)
        }
        mesh.loft(
            .trunk, 0, xy(0.63, 0.739), 0.625,
            [(first, 0.844, 0.99), (0.184, 0.701, 0.986), (0.406, 0.455, 0.799), (last, 0.42, 0.80)], across: true,
            depth: 0.92, maxDepth: 0.157, rows: rows, sides: 24, bands: bands)

        // The long feather: red to a blue end, flat, wider in the middle.
        var rings = [(bone: Bone, c: V, a: V, b: V)]()
        let steps = 25
        let length = Tail.link * Float(Tail.quill.count)
        for k in 0...steps {
            let t = Float(k) / Float(steps)
            let s = t * length
            let link = min(Tail.quill.count - 1, Int(s / Tail.link + 0.0001))
            let wide = 0.004 + 0.016 * pow(sin(.pi * min(1, 0.08 + t * 0.98)), 0.6) * (1 - 0.35 * t)
            let size: Float = k == steps ? 0.05 : 1
            rings.append((
                Tail.quill[link], V(-(s - Float(link) * Tail.link), 0, 0), V(0, 0.0055 * size, 0),
                V(0, 0, wide * size)
            ))
        }
        tube(
            &mesh, Paint(page, 0, 0), rings, strip: (UV(268 / 512, 106 / 512), UV(508 / 512, 150 / 512)), sides: 10)
    }

    private func buildHead(_ mesh: inout Skin, _ page: Int) {
        // The throat first, then the skull with the face painted on it.
        BirdFaceStudy.head(&mesh, page: page + 3, center: Head.centre, radii: Head.radii,
                           eyes: [Head.eye, Head.eye * V(1, 1, -1)])
        mesh.ball(.head, ink(.mouth, on: page), at: V(0.132, 0.058, 0), radii: V(0.030, 0.026, 0.030))

        // The upper bill: out of the forehead, forward and down to a hook.
        let upper: [(x: Float, y: Float, thick: Float, wide: Float)] = [
            (0.138, 0.092, 0.040, 0.043), (0.158, 0.084, 0.045, 0.046), (0.176, 0.069, 0.040, 0.041),
            (0.189, 0.049, 0.031, 0.033), (0.195, 0.027, 0.022, 0.024), (0.194, 0.005, 0.013, 0.015),
            (0.189, -0.014, 0.006, 0.007), (0.185, -0.025, 0.0006, 0.0008),
        ]
        horn(
            &mesh, Part.bill, Paint(page, 0, 0, gloss: 0.16),
            spine: BirdSilhouette.bill(upper.map { V4($0.x, $0.y, $0.thick, $0.wide) })
                .map { ($0.x, $0.y, $0.z, $0.w) }, from: Head.brow,
            strip: (UV(272 / 512, 6 / 512), UV(386 / 512, 90 / 512)), sides: 28)
        // The lower: a dark scoop that shuts inside the hook.
        let lower: [(x: Float, y: Float, thick: Float, wide: Float)] = [
            (0.100, 0.036, 0.020, 0.032), (0.120, 0.026, 0.024, 0.034), (0.140, 0.020, 0.022, 0.030),
            (0.156, 0.022, 0.015, 0.022), (0.165, 0.031, 0.008, 0.012), (0.168, 0.040, 0.0006, 0.0008),
        ]
        horn(&mesh, Part.jaw, ink(.jaw, on: page, gloss: 0.13),
             spine: BirdSilhouette.bill(lower.map { V4($0.x, $0.y, $0.thick, $0.wide) })
                .map { ($0.x, $0.y, $0.z, $0.w) }, from: Head.jaw, sides: 24)
        mesh.ball(Part.jaw, ink(.tongue, on: page, gloss: 0.3), at: V(0.030, 0.000, 0), radii: V(0.020, 0.008, 0.012))

        // The eyes, on the skin: a dark rim, a pale iris, and on bones of
        // their own the pupils, which change size, and the lids.
        for side: Float in [1, -1] {
            let at = Head.eye * V(1, 1, side)
            let out = simd_normalize((at - Head.centre) / (Head.radii * Head.radii))
            let face = BirdFaceStudy.frame(out)
            let r = Head.iris
            mesh.ball(
                .head, ink(.ring, on: page), at: at - out * 0.004, radii: V(r + 0.0015, r + 0.0010, 0.0035), rot: face,
                rings: 10, sides: 24)
            mesh.ball(
                .head, Paint(page + 4, 0.5, 0.5, gloss: 0.28), at: at - out * 0.002,
                radii: V(r, r * 0.91, 0.0056), rot: face, patch: UV(0.49, 0.49), rings: 14, sides: 24)
            BirdFaceStudy.rim(&mesh, paint: ink(.lid, on: page), at: at, out: out, radius: r * 0.96, width: 0.0012)
            mesh.ball(
                Part.pupils, ink(.pupil, on: page, gloss: 0.30), at: V(0, 0, at.z) + out * 0.0029,
                radii: V(0.0048, 0.0048, 0.0014), rot: face, rings: 10, sides: 20)
            let lid = r + 0.0045
            mesh.ball(
                Part.lids, ink(.lid, on: page), at: V(0, -lid, at.z) + out * 0.0013,
                radii: V(r + 0.0025, lid, 0.0038), rot: face, rings: 12, sides: 24)
            let nostril = V(0.153, 0.114, side * 0.029) - Head.brow
            let noseFrame = BirdFaceStudy.frame(simd_normalize(V(0.12, 0.40, side)))
            mesh.ball(Part.bill, ink(.mouth, on: page), at: nostril,
                      radii: V(0.0037, 0.0020, 0.0008), rot: noseFrame, rings: 6, sides: 12)
        }

        // Feathers of the crown and the nape, which stand up when it is
        // roused. Drawn in toward the middle of the skull they are inside it.
        let crest = Paint(page, 0.25, 0.09)
        for row in 0..<3 {
            for k in -2...2 {
                let lift = 0.50 + 0.40 * Float(row), aside = 0.36 * Float(k) + (row == 1 ? 0.18 : 0)
                let way = simd_normalize(V(-cos(lift) * cos(aside) - 0.25, sin(lift), sin(aside) * 0.9))
                let foot = way * Head.radii * 0.80
                let tip = way * Head.radii * (1.14 + 0.035 * Float(row)) + V(-0.010, 0.003, 0)
                mesh.rod(Part.crest, crest, from: foot, to: tip, radius: 0.008, end: 0.0016, squash: 0.40, sides: 8)
            }
        }
    }

    private func buildLegs(_ mesh: inout Skin, _ page: Int) {
        let skin = ink(.skin, on: page), claw = ink(.claw, on: page, gloss: 0.5)
        let plume = Paint(page, 320 / 512, 290 / 512)
        for near in [true, false] {
            let thigh: Bone = near ? .thighL : .thighR, shank: Bone = near ? .calfL : .calfR
            let foot: Bone = near ? .footL : .footR
            // Feathered to the joint, bare and scaly below it.
            mesh.shaft(thigh, 0, xy(0.63, 0.739), xy(0.6317, 0.8416), Leg.thigh, 0.032, 0.023, radius: 0.03)
            mesh.ball(thigh, plume, at: V(0, -Leg.thigh + 0.008, 0), radii: V(0.023, 0.022, 0.022), patch: UV(0.06, 0.06))
            mesh.rod(shank, skin, from: V(0, 0.004, 0), to: V(0, -Leg.shank, 0), radius: 0.0135, end: 0.0125)
            // The rig's contact clearance is 0.024. Give that clearance a
            // real plantar pad while retaining every foot and toe transform.
            mesh.ball(foot, skin, at: V(0, -0.010, 0), radii: V(0.017, 0.014, 0.015), rings: 10, sides: 16)
            // Two toes forward and two back, each arched, ending in a claw.
            let toes: [(bone: Bone, yaw: Float, size: Float)] = [
                (Part.toes[near ? 0 : 2], 0.24, 1), (Part.toes[near ? 0 : 2], -0.20, 0.92),
                (Part.toes[near ? 1 : 3], .pi - 0.34, 0.80), (Part.toes[near ? 1 : 3], .pi + 0.30, 0.66),
            ]
            for toe in toes {
                let k = toe.size
                let turn = ry(-toe.yaw)
                horn(
                    &mesh, toe.bone, skin,
                    spine: [
                        (-0.004 * k, 0.000, 0.0080, 0.0080), (0.020 * k, 0.0025, 0.0082, 0.0080),
                        (0.042 * k, -0.001, 0.0072, 0.0070), (0.058 * k, -0.0055, 0.0062, 0.0060),
                        (0.064 * k, -0.0065, 0.0040, 0.0040),
                    ], turn: turn, sides: 8)
                horn(
                    &mesh, toe.bone, claw,
                    spine: [
                        (0.058 * k, -0.0050, 0.0048, 0.0040), (0.068 * k, -0.0055, 0.0040, 0.0032),
                        (0.076 * k, -0.0085, 0.0022, 0.0018), (0.079 * k, -0.0115, 0.0004, 0.0004),
                    ], turn: turn, sides: 6)
            }
        }
    }

    // MARK: Small life, and what a turn changes of it

    /// What the parts made here are doing, besides following the body.
    private struct Extras {
        /// The lower bill dropped and the upper raised, in radians.
        var jaw: Float = 0, bill: Float = 0
        /// From open (0) to shut (1), and the size of the pupils.
        var lid: Float = 0, pupil: Float = 1
        /// The feathers of the crown, from flat to raised.
        var crest: Float = 0
        /// How far each foot's toes are closed, near and far.
        var grip = UV(0, 0)
        /// Bend of the tail per body height of its length, up and to the
        /// near side, and how much of its own swaying is left.
        var curl: Float = 0, sweep: Float = 0, sway: Float = 1

        func mixed(_ b: Extras, _ t: Float) -> Extras {
            var x = self
            x.jaw = mixf(jaw, b.jaw, t); x.bill = mixf(bill, b.bill, t)
            x.lid = mixf(lid, b.lid, t); x.pupil = mixf(pupil, b.pupil, t)
            x.crest = mixf(crest, b.crest, t)
            x.grip = mix2(grip, b.grip, t)
            x.curl = mixf(curl, b.curl, t); x.sweep = mixf(sweep, b.sweep, t); x.sway = mixf(sway, b.sway, t)
            return x
        }
    }

    /// A number from 0 up to 1 that depends on nothing but `n`.
    private func hash(_ n: Float) -> Float {
        let x = sin(n * 127.1 + 311.7) * 43758.547
        return x - floor(x)
    }

    private func idle(_ m: LiveMotion) -> Extras {
        var x = Extras()
        let t = Float(m.seconds), tired = Float(m.tired), alert = Float(m.alert)
        // A blink every few seconds, now and then two together.
        let every: Float = 3.4
        let n = floor(t / every)
        let since = t - n * every - 0.95 - 2.2 * hash(n)
        let twice = hash(n + 0.5) < 0.3 ? since - 0.26 : -1
        func shut(_ s: Float) -> Float { s > 0 && s < 0.17 ? sin(.pi * s / 0.17) : 0 }
        x.lid = max(max(shut(since), shut(twice)), 0.42 * ease((tired - 0.5) / 0.4))
        // The pupils breathe, and pin when something has its attention.
        let pin = ease((alert - 0.55) / 0.3)
        x.pupil = 1 + 0.10 * sin(0.83 * t) - pin * (0.22 + 0.2 * sin(8.5 * t))
        x.crest = 0.22 * pin
        // Feet in the air close.
        let aloft = Float(max(m.lift, m.air))
        x.grip = UV(repeating: 0.75 * aloft)
        return x
    }

    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        defer { BirdFigure.finish(&sk, m, actor: .parrot) }
        defer { BirdMantle.settleWings(&sk,actor:.parrot) }
        defer { finishIndividuality(&sk, m) }
        var x = idle(m)
        if let take = Take(m), take.w > 0.0005 {
            var mine = x
            switch take.name {
            case "dance": dance(&sk, take, &mine)
            case "nut": nut(&sk, take, &mine)
            case "squawk": squawk(&sk, take, &mine)
            case "talk": speak(&sk, take, &mine, rude: false)
            case "swear": speak(&sk, take, &mine, rude: true)
            case "display": display(&sk, take, &mine)
            case "doze": doze(&sk, take, &mine)
            case "preen": preen(&sk, take, &mine)
            case "nod": nod(&sk, take, &mine)
            default: break
            }
            x = x.mixed(mine, take.w)
        }
        dress(&sk, m, x)
    }

    // MARK: Moving the body

    private static let upper: [Bone] = [.trunk, .neck, .head, .wingL, .wingR]

    /// 1 when the side the viewer sees is the near one, -1 when the far.
    private func shown(_ sk: Skeleton) -> Float { sk.toViewer.z >= -0.001 ? 1 : -1 }

    /// What one foot does while the other, or neither, stands: how far it
    /// is from where it stood, how far turned, and its hip moved with it.
    private struct Step {
        var by = V.zero
        var turn: Float = 0
        var hip = V.zero
    }

    /// One leg again, as the rig makes it, from a hip to a foot.
    private func leg(_ sk: inout Skeleton, near: Bool, hip: V, foot: V, turn: Float) {
        let thigh: Bone = near ? .thighL : .thighR, shank: Bone = near ? .calfL : .calfR
        let end: Bone = near ? .footL : .footR
        let gain = sk.brightness(thigh)
        let a = UV(hip.x, hip.y), b = UV(foot.x, foot.y)
        let knee = Skeleton.hinge(a, b, Leg.thigh, Leg.shank, -1)
        sk.length(thigh, a, knee, hip.z, Leg.thigh, gain: gain)
        sk.length(shank, knee, b, foot.z, Leg.shank, gain: gain)
        sk.put(end, at: foot, rot: sk.turn(end) * rz(turn))
    }

    /// Shifts and turns the body over its feet, and bends the legs to
    /// suit. A foot that is not lifted stays where it stands.
    private func settle(
        _ sk: inout Skeleton, shift: V = .zero, turn: Rotation = eye3, near: Step = Step(), far: Step = Step()
    ) {
        let hips = sk.origin(.trunk)
        let feet = (sk.origin(.footL), sk.origin(.footR))
        sk.move(Self.upper + [.thighL, .thighR], by: shift, turn: turn, about: hips)
        leg(&sk, near: true, hip: sk.origin(.thighL) + near.hip, foot: feet.0 + near.by, turn: near.turn)
        leg(&sk, near: false, hip: sk.origin(.thighR) + far.hip, foot: feet.1 + far.by, turn: far.turn)
    }

    /// Shifts the head and turns it, about the body's axes (`turn`) and
    /// about its own (`own`). The neck follows.
    private func crane(_ sk: inout Skeleton, by shift: V = .zero, turn: Rotation = eye3, own: Rotation = eye3) {
        let at = sk.origin(.head) + shift
        sk.put(.head, at: at, rot: turn * sk.turn(.head) * own)
        sk.lay(.neck, from: sk.origin(.neck), to: at, stretched: true)
    }

    /// Brings the head toward a place and a way of facing, by `weight`.
    private func aim(_ sk: inout Skeleton, at place: V, rot: Rotation, weight: Float) {
        let turn = simd_slerp(simd_quatf(sk.turn(.head)), simd_quatf(rot), sat(weight))
        let at = mix3(sk.origin(.head), place, sat(weight))
        sk.put(.head, at: at, rot: Rotation(turn))
        sk.lay(.neck, from: sk.origin(.neck), to: at, stretched: true)
    }

    /// The wings as the rig opens them in flight: how far out, and where
    /// in the beat (0 is the top of the upstroke).
    private func flap(_ sk: inout Skeleton, open: Float, phase: Float, floorAngle: Float? = nil) {
        guard open > 0.001 else { return }
        let shoulder = sk.origin(.neck)
        for near in [true, false] {
            let bone: Bone = near ? .wingL : .wingR
            let sign: Float = near ? 1 : -1
            let before = (simd_length(sk.basis(bone).columns.0) - 0.06) / 0.94
            let out = max(open, before)
            let tilt = sign * (0.709 - 0.452 * cos(phase) * out)
            let raw = 1.3 - out * (0.935 + 0.768 * cos(phase))
            // A grounded startle has no room for the full flight downstroke.
            // A soft limit keeps the long primaries above the supporting feet.
            let angle = floorAngle.map { $0 - log(1 + exp(12 * ($0 - raw))) / 12 } ?? raw
            let at = V(shoulder.x, shoulder.y, sign * (0.065 + 0.06 * out))
            sk.put(bone, at: at, rot: rz(angle) * rx(tilt) * ry(sign * 0.247), scale: 0.06 + 0.94 * out)
        }
    }

    /// The wings held out flat to either side, for whoever is in front.
    private func spread(_ sk: inout Skeleton, open k: Float, raise: Float) {
        guard k > 0.001 else { return }
        let shoulder = sk.origin(.neck)
        for near in [true, false] {
            let bone: Bone = near ? .wingL : .wingR
            let sign: Float = near ? 1 : -1
            let goal = ry(sign * .pi / 2) * rz(0.42 - raise)
            let turn = simd_slerp(simd_quatf(sk.turn(bone)), simd_quatf(goal), ease(k))
            let size = mixf(simd_length(sk.basis(bone).columns.0), 1, k)
            let at = mix3(sk.origin(bone), shoulder + V(-0.01, -0.01, sign * 0.075), k)
            sk.put(bone, at: at, rot: Rotation(turn), scale: size)
        }
    }

    /// A flat picture, facing whoever watches, in front of the body.
    private func show(
        _ sk: inout Skeleton, _ bone: Bone, at place: V, size: Float, tilt: Float = 0, ahead: Float = 0.3,
        flip: Float = 1
    ) {
        guard size > 0.001 else { return }
        sk.put(bone, at: place + sk.toViewer * ahead, rot: sk.facingViewer * rz(tilt), scale: V(flip * size, size, size))
    }

    /// Where a thing thrown is after `time`: it flies, bounces on the
    /// ground, each time lower, and lies still. It turns over as it flies
    /// and comes down flat.
    private func thrown(from start: V, speed: V, after time: Float, floor: Float = 0.012) -> (at: V, spin: Float) {
        let gravity: Float = 13.4
        var p = start, v = speed, left = max(0, time), spin: Float = 0
        for hop in 0..<4 {
            let drop = max(0, p.y - floor)
            let flight = (v.y + sqrt(v.y * v.y + 2 * gravity * drop)) / gravity
            let turns: Float = hop == 0 ? 3 : 1
            if left < flight {
                p += V(v.x * left, v.y * left - 0.5 * gravity * left * left, v.z * left)
                return (p, spin + .pi * turns * left / flight)
            }
            p = V(p.x + v.x * flight, floor, p.z + v.z * flight)
            spin += .pi * turns
            left -= flight
            v = V(v.x * 0.5, (gravity * flight - v.y) * 0.36, v.z * 0.5)
            if v.y < 0.3 { break }
        }
        return (p, spin)
    }

    // MARK: The turns

    /// Head-banging to music nobody else hears, a foot in the air.
    private func dance(_ sk: inout Skeleton, _ take: Take, _ x: inout Extras) {
        let every: Float = 0.44 + 0.08 * take.seed
        // It warms up, and winds down before the end.
        let on = take.rise(0.1, 0.7) * (1 - take.rise(take.length - 0.75, take.length - 0.2))
        let a = take.w * on
        let beat = take.beat(every, from: 0.1)
        // Down hard on the beat, up again more slowly.
        let bang = pow(sin(.pi * pow(beat.part, 0.72)), 2)
        // A foot comes up for two beats, then the other.
        let bars = (Float(beat.index) + beat.part) / 2
        let q = bars - floor(bars)
        let nearUp = Int(bars) % 2 == 0
        let up = pow(sin(.pi * q), 2)
        let lean: Float = (nearUp ? -1 : 1) * sin(.pi * q)
        let anchor = sk.origin(.head)
        let lifted = Step(by: V(0.03, 0.09, 0) * (up * a), turn: -0.5 * up * a)
        settle(
            &sk, shift: V(0, -0.04 * bang, 0) * a, turn: rx(0.14 * lean * a) * rz(-0.2 * bang * a),
            near: nearUp ? lifted : Step(), far: nearUp ? Step() : lifted)
        sk.move([.neck, .head], turn: rz(-0.45 * bang * a), about: sk.origin(.neck))
        crane(&sk, by: V(0, 0.035 * (1 - bang) * a, 0), own: rz(-0.6 * bang * a))
        x.crest = on * (0.45 + 0.55 * bang)
        x.jaw = 0.3 * bang * on
        x.curl = 2.2 * (bang - 0.35) * on
        x.sway = 1 - 0.6 * on
        x.grip = nearUp ? UV(0.9 * up * on, 0) : UV(0, 0.9 * up * on)
        x.pupil = 1 - 0.3 * on

        // Notes of music drift up from behind its head.
        let life: Float = 1.7, gap: Float = 0.62
        let cycle = gap * Float(Part.notes.count)
        for (k, bone) in Part.notes.enumerated() {
            let since = take.t - 0.55 - gap * Float(k)
            guard since >= 0 else { continue }
            let n = floor(since / cycle)
            let age = since - n * cycle
            guard age < life, take.t - age + life < take.length - 0.1 else { continue }
            let size = ease(age / 0.18) * ease((life - age) / 0.45) * take.w
            let which = n * 3 + Float(k)
            let drift = 0.05 * sin(3.1 * age + 6 * hash(which))
            let place = anchor + V(-0.10 - 0.08 * hash(which + 0.3) + drift, 0.21 + 0.27 * age, 0)
            show(&sk, bone, at: place, size: size, tilt: 0.3 * sin(4 * age + Float(k)))
        }
    }

    /// A nut picked up in one foot, held to the bill and cracked.
    private func nut(_ sk: inout Skeleton, _ take: Take, _ x: inout Extras) {
        let w = take.w, t = take.t
        let side = shown(sk)
        let near = side > 0
        let foot: Bone = near ? .footL : .footR
        // The bites; the last one cracks it.
        let bites: [Float] = [1.5, 2.05, 2.65]
        let crack = bites[2]
        let up = take.rise(0.4, 1.1) * (1 - take.rise(crack + 0.3, crack + 0.85))
        let bow = take.rise(0.25, 1.1) * (1 - take.rise(crack + 0.25, crack + 0.8))
        var gape: Float = 0, jolt: Float = 0, twist: Float = 0
        for at in bites {
            gape += ease((t - at + 0.34) / 0.2) * (1 - ease((t - at + 0.05) / 0.05))
            if t > at { jolt += exp(-13 * (t - at)) * sin(34 * (t - at)) }
            twist += ease((t - at - 0.1) / 0.25)
        }
        let hips = sk.origin(.trunk)
        let stood = sk.origin(foot)
        let palm: Float = 2.2
        let raised = hips + V(0.272, 0.090, side * 0.035)
        let k = up * w
        var path = mix3(stood, raised, k) - stood
        path.x += 0.03 * sin(.pi * up) * w
        let lifted = Step(by: path, turn: palm * k, hip: V(0.158, 0.062, 0) * k)
        settle(
            &sk, shift: V(-0.012, -0.006, 0) * k, turn: rz(-0.05 * k), near: near ? lifted : Step(),
            far: near ? Step() : lifted)
        let inFoot = sk.point(foot, V(0.004, -0.05, 0))
        // The head comes down to where the nut is held up.
        let held = raised + rz(palm) * V(0.004, -0.05, 0)
        let pitch: Float = -0.95
        let bite = held + V(-0.015, 0.03 + 0.022 * gape + 0.012 * jolt, 0)
        aim(&sk, at: bite - rz(pitch) * Head.bite, rot: rz(pitch), weight: bow * w)
        // Then up and back, to get it down.
        let gulp = take.span(crack + 0.75, crack + 1.55, soft: 0.25)
        crane(&sk, by: V(0, 0.02, 0) * (gulp * w), own: rz(0.5 * gulp * w))

        let appear = take.rise(0.42, 0.72)
        let cracked = take.rise(crack, crack + 0.07)
        let carry = take.rise(crack + 0.02, crack + 0.22)
        let gone = take.rise(crack + 1.0, crack + 1.4)
        let size = appear * (1 - 0.45 * cracked) * (1 - gone) * w
        if size > 0.001 {
            let inBill = sk.point(.head, Head.bite + V(-0.006, -0.012, 0))
            var at = mix3(inFoot, inBill, carry)
            // The walnut starts on the supporting plane before the toes
            // lift it. Its birth scale must not put its underside below it.
            let turn = sk.turn(foot) * rz(1.3 * twist)
            let down = V(turn.columns.0.y, turn.columns.1.y, turn.columns.2.y)
            let support = simd_length(down * V(0.043, 0.039, 0.041))
            at.y = max(at.y, 0.003 + support * size)
            sk.put(Part.nut, at: at, rot: turn, scale: size)
        }
        let chew = 0.2 * gulp * (0.5 - 0.5 * cos(2 * .pi * 4 * (t - crack - 0.75)))
        x.jaw = 0.1 * bow + 0.55 * gape + 0.22 * carry * (1 - gone) + chew
        x.bill = 0.16 * gape
        x.pupil = 1 - 0.4 * bow
        x.lid = max(x.lid, 0.6 * gulp)
        x.crest = 0.3 * gape
        let hold = 0.55 * ease(up / 0.4)
        x.grip = near ? UV(hold, 0) : UV(0, hold)
        // Pleased with itself afterwards.
        let wag = take.span(crack + 1.55, crack + 2.5, soft: 0.2)
        x.curl = 1.5 * wag * sin(2 * .pi * 2.6 * (t - crack - 1.55))
        x.sway = 1 - 0.5 * bow

        // The pieces of shell fly, bounce and lie there for a while.
        let since = t - crack
        guard since >= 0 else { return }
        let lasts = ease(since / 0.05) * (1 - take.rise(take.length - 1.0, take.length - 0.45)) * w
        let speeds: [V] = [V(0.75, 1.3, 0.5 * side), V(-0.4, 1.7, 0.3 * side), V(0.3, 0.7, 0.9 * side)]
        for (i, bone) in Part.shells.enumerated() where lasts > 0.001 {
            let fly = thrown(from: held, speed: speeds[i], after: since)
            let turn = rz(fly.spin) * rx(0.5 * Float(i)), scale = lasts * (1 - 0.15 * Float(i))
            let row = V(turn.columns.0.y, turn.columns.1.y, turn.columns.2.y)
            let reach = max(simd_length(row * V(0.026, 0.010, 0.020)),
                            0.004 * row.y + simd_length(row * V(0.024, 0.009, 0.018)))
            var at = fly.at
            at.y = max(at.y, 0.002 + reach * scale)
            sk.put(bone, at: at, rot: turn, scale: scale)
        }
    }

    /// Poked: a flinch, a hop with the wings thrown open and a squawk,
    /// then a hard look at whoever did it.
    private func squawk(_ sk: inout Skeleton, _ take: Take, _ x: inout Extras) {
        let w = take.w, t = take.t
        let side = shown(sk)
        let off: Float = 0.17, speed: Float = 1.9, gravity: Float = 13.4
        let air = 2 * speed / gravity
        let land = off + air
        var height: Float = 0
        if t < 0.1 {
            height = -0.035 * ease(t / 0.1)
        } else if t < off {
            let s = (t - 0.1) / (off - 0.1)
            height = -0.035 * (1 - s * s)
        } else if t < land {
            let s = t - off
            height = speed * s - 0.5 * gravity * s * s
        } else {
            // The legs give under it, and take it up again.
            let s = (t - land) / 0.07
            height = -0.05 * s * exp(1 - s)
        }
        let aloft: Float = t > off && t < land ? sin(.pi * (t - off) / air) : 0
        let open = take.rise(0.07, 0.2) * (1 - take.rise(0.62, 0.98))
        flap(&sk, open: open * w, phase: 2 * .pi * (t - 0.08) / 0.27, floorAngle: 0.30)
        // Its feathers settle with a shake.
        let ruffle: Float = t > 1.0 ? exp(-3.5 * (t - 1.0)) * sin(2 * .pi * 9 * (t - 1.0)) : 0
        let feet = Step(by: V(0, max(0, height) - 0.014 * aloft, 0) * w)
        settle(
            &sk, shift: V(0, height, 0) * w, turn: rx(0.07 * ruffle * w) * rz(0.16 * open * w), near: feet, far: feet)
        let gape = take.rise(0.06, 0.16) * (1 - take.rise(0.55, 0.85))
        let glare = take.span(0.95, 2.15, soft: 0.3)
        crane(
            &sk, by: V(-0.01, 0.02, 0) * (gape * w), turn: ry(-side * 0.95 * glare * w), own: rz(0.4 * gape * w))
        x.jaw = 0.8 * gape
        x.bill = 0.3 * gape
        x.crest = take.rise(0.03, 0.14) * (1 - take.rise(1.6, 2.3))
        x.pupil = 0.5
        x.grip = UV(repeating: 0.5 * aloft)
        x.curl = 2 * open + 1.5 * ruffle
        x.sweep = 2 * ruffle

        let burst = take.rise(0.1, 0.2) * (1 - take.rise(0.55, 0.78)) * w
        if burst > 0.001 {
            let way = sk.turn(.head).columns.0
            let across = simd_dot(way, sk.toScreenRight)
            let flip: Float = across >= 0 ? 1 : -1
            show(
                &sk, Part.marks, at: sk.point(.head, V(0.24, 0.0, 0)), size: burst * (0.8 + 0.4 * take.rise(0.1, 0.6)),
                tilt: flip * atan2(way.y, abs(across)), ahead: 0.2, flip: flip)
        }
    }

    /// Turned to whoever watches, it says its piece: plain talk, or what
    /// had better not be written out.
    private func speak(_ sk: inout Skeleton, _ take: Take, _ x: inout Extras, rude: Bool) {
        let w = take.w, t = take.t
        let from: Float = rude ? 0.45 : 0.7
        let until: Float = rude ? 2.35 : 2.9
        let anchor = sk.origin(.head)
        // The bill opens on each word.
        let words: [Float] = rude ? [0.62, 0.9, 1.18, 1.6, 1.9] : [0.75, 1.08, 1.4, 1.85, 2.2, 2.5]
        var said: Float = 0
        for at in words {
            let s = (t - at) / 0.24
            if s > 0 && s < 1 { said += pow(sin(.pi * s), 2) }
        }
        let on = take.rise(from - 0.3, from) * (1 - take.rise(until, until + 0.3))
        if rude {
            // Drawn up tall, wings off its sides, every word thrown at them.
            flap(&sk, open: 0.2 * on * w, phase: 2.4)
            settle(&sk, shift: V(0, 0.012 * on - 0.01 * said, 0) * w, turn: rz(-0.1 * said * w))
            crane(&sk, by: V(0, 0.015 * on, 0) * w, own: rz(-0.3 * said * w))
            // And a turn of the head away, to finish.
            let huff = take.span(until + 0.25, take.length - 0.2, soft: 0.18)
            crane(&sk, turn: ry(0.9 * huff * w), own: rz(0.25 * huff * w))
            x.lid = max(x.lid, huff)
            x.crest = max(on, 0.6 * huff)
            x.pupil = 0.5
            x.jaw = 0.6 * said
            x.bill = 0.2 * said
        } else {
            let tilt = 0.3 * take.rise(0.25, 0.6) - 0.6 * take.rise(until + 0.2, until + 0.55)
            settle(&sk, shift: V(0, -0.012 * said, 0) * w)
            crane(&sk, by: V(0, 0.014 * said, 0) * w, own: rx(tilt * w) * rz(0.12 * said * w))
            x.crest = 0.35 * on + 0.3 * said
            x.jaw = 0.5 * said
            x.bill = 0.14 * said
        }
        let age = t - from
        guard age > 0 else { return }
        let away = 1 - take.rise(until, until + 0.28)
        let pop = (1 - exp(-10 * age) * cos(15 * age)) * away * w
        let shake: Float = rude ? 0.06 * sin(55 * t) * on : 0.03 * sin(2.6 * t)
        let point = anchor + V(0, 0.19 + 0.012 * sin(3.1 * t), 0)
        show(&sk, Part.bubble, at: point, size: pop, tilt: shake, ahead: 0.3)
        if rude {
            for (i, bone) in Part.curses.enumerated() {
                let born = t - words[i]
                guard born > 0 else { continue }
                let size = (1 - exp(-12 * born) * cos(18 * born)) * away * w
                let place = point + V(0, 0.215, 0) + sk.toScreenRight * (Float(i - 1) * 0.128)
                show(&sk, bone, at: place, size: size, tilt: shake + 0.12 * Float(i - 1), ahead: 0.34)
            }
        } else {
            show(&sk, Part.words, at: point, size: pop, tilt: shake, ahead: 0.34)
        }
    }

    /// Wings out to both sides and held there, turning a little to and
    /// fro so that nothing of the colours is missed.
    private func display(_ sk: inout Skeleton, _ take: Take, _ x: inout Extras) {
        let w = take.w, t = take.t
        let open = take.rise(0.45, 1.0) * (1 - take.rise(take.length - 0.85, take.length - 0.3))
        // They overshoot coming out, and tremble held.
        let since = max(0, t - 0.5)
        let spring = 0.14 * exp(-5 * since) * sin(13 * since)
        let hold = take.rise(1.0, 1.4) * (1 - take.rise(take.length - 1.25, take.length - 0.85))
        let wave = sin(2 * .pi * (t - 1.2) / 2.6)
        spread(&sk, open: open * w, raise: spring + 0.035 * sin(9 * t) * hold)
        settle(
            &sk, shift: V(0, 0.018 * open, 0) * w,
            turn: rx(0.16 * wave * hold * w) * ry(0.3 * wave * hold * w) * rz(0.1 * open * w))
        crane(&sk, by: V(0, 0.02 * open, 0) * w, turn: ry(-0.55 * wave * hold * w), own: rz(0.2 * open * w))
        let call = take.span(1.25, 1.9, soft: 0.15)
        x.crest = open
        x.jaw = 0.6 * call
        x.bill = 0.2 * call
        x.pupil = 1 - 0.45 * open
        x.sweep = -3 * wave * hold
        x.sway = 1 - 0.5 * open
    }

    /// Tired: fluffed up on one foot, the head sunk between the
    /// shoulders, the bill grinding. Once it starts awake.
    private func doze(_ sk: inout Skeleton, _ take: Take, _ x: inout Extras) {
        let w = take.w, t = take.t
        let side = shown(sk)
        let near = side > 0
        let down = take.rise(0.2, 1.6) * (1 - take.rise(take.length - 1.0, take.length - 0.3))
        let breath = sin(2 * .pi * t / 2.6)
        let start = take.length * 0.58
        let jerk: Float = t > start ? exp(-3.2 * (t - start)) * ease((t - start) / 0.12) : 0
        let sink = down * (1 - 0.8 * jerk)
        let k = down * w
        let tucked = take.rise(0.9, 1.9) * (1 - take.rise(take.length - 1.15, take.length - 0.5))
        let lifted = Step(by: V(0.012, 0.07, 0) * (tucked * w), turn: -0.5 * tucked * w)
        settle(
            &sk, shift: V(-0.008, -0.026 - 0.004 * breath, 0) * k, turn: rz(0.05 * k), near: near ? lifted : Step(),
            far: near ? Step() : lifted)
        // Fluffed: every feather a little on end.
        let puff = V(1 + 0.05 * k, 1 + (0.08 + 0.015 * breath) * k, 1 + 0.1 * k)
        sk.put(.trunk, at: sk.origin(.trunk), rot: sk.turn(.trunk), scale: puff)
        crane(
            &sk, by: V(-0.045, -0.03, 0) * (sink * w) + V(0, 0.03, 0) * (jerk * w), turn: ry(-side * 0.5 * sink * w),
            own: rz((0.3 * jerk - 0.25 * sink) * w))
        x.lid = max(x.lid, sink)
        let burst = pow(max(0, sin(2 * .pi * t / 1.9 - 1)), 2) * down * (1 - jerk)
        x.jaw = 0.05 * down + 0.07 * burst * (0.5 + 0.5 * sin(38 * t))
        x.crest = 0.35 * down + 0.5 * jerk
        x.grip = near ? UV(0.8 * tucked, 0) : UV(0, 0.8 * tucked)
        x.curl = -0.5 * down
        x.sway = 1 - 0.7 * down
    }

    /// The head goes round over the shoulder and the bill into the
    /// feathers of the back. One comes loose, and is watched all the way
    /// down.
    private func preen(_ sk: inout Skeleton, _ take: Take, _ x: inout Extras) {
        let w = take.w, t = take.t
        let side = shown(sk)
        let loose: Float = 3.3
        let reach = take.rise(0.15, 0.85) * (1 - take.rise(2.75, 3.25))
        let work = take.span(0.9, 2.7, soft: 0.2)
        let slide = sin(2 * .pi * (t - 0.9) / 1.3)
        let nibble = 0.5 + 0.5 * sin(2 * .pi * 7 * t)
        let k = reach * w
        let rest = sk.point(.head, Head.bite + V(0.02, -0.012, 0))
        flap(&sk, open: 0.16 * k, phase: 2.6)
        // Afterwards the whole of it shakes out.
        let rouse: Float = t > 4.5 ? exp(-3.5 * (t - 4.5)) * sin(2 * .pi * 9 * (t - 4.5)) : 0
        settle(&sk, turn: rx((side * 0.06 * reach + 0.07 * rouse) * w) * rz(0.04 * k))
        let shoulder = sk.origin(.neck)
        let place = shoulder + V(-0.03 - 0.03 * slide * work, 0.085, side * 0.08)
        aim(&sk, at: place, rot: ry(-side * 2.75) * rz(-0.55 - 0.12 * nibble * work), weight: k)
        let free = t - loose
        // Its eyes go down with the feather.
        let watch = take.span(loose + 0.1, loose + 1.5, soft: 0.25)
        crane(&sk, own: rz(-0.5 * watch * w))
        x.jaw = 0.3 * nibble * work + 0.12 * take.span(2.6, loose, soft: 0.1)
        x.crest = 0.4 * work + 0.6 * take.span(4.45, 5.2, soft: 0.2)
        x.lid = max(x.lid, 0.5 * work)
        x.curl = 1.5 * rouse
        x.sweep = 2 * rouse

        let size = take.rise(2.55, 2.8) * (1 - take.rise(take.length - 0.6, take.length - 0.2)) * w
        guard size > 0.001 else { return }
        if free < 0 {
            sk.put(
                Part.feather, at: sk.point(.head, Head.bite + V(0.02, -0.012, 0)), rot: sk.turn(.head) * rz(-0.9),
                scale: size)
        } else {
            // It falls as a feather does: slowly, rocking from side to side.
            let rate: Float = 0.27
            let fall = min(free, max(0, rest.y - 0.014) / rate)
            let lying = ease((free - fall) / 0.25)
            let sway = sin(5 * fall)
            let at = V(rest.x + 0.07 * sway + 0.04 * fall, rest.y - rate * fall + 0.012 * (1 - cos(10 * fall)), rest.z + side * 0.12 * ease(fall / 0.4))
            let rock = (-0.9 * (1 - ease(fall / 0.3)) + 0.7 * cos(5 * fall) * ease(fall / 0.3)) * (1 - lying)
            sk.put(Part.feather, at: at, rot: rz(rock), scale: size)
        }
    }

    /// Poked and pleased: a look with the head on one side, and three
    /// quick nods.
    private func nod(_ sk: inout Skeleton, _ take: Take, _ x: inout Extras) {
        let w = take.w, t = take.t
        let tilt = 0.45 * take.span(0.2, 0.95, soft: 0.2) - 0.35 * take.span(2.0, 2.7, soft: 0.2)
        var dip: Float = 0
        for i in 0..<3 {
            let s = (t - 1.0 - 0.3 * Float(i)) / 0.3
            if s > 0 && s < 1 { dip += pow(sin(.pi * s), 2) }
        }
        settle(&sk, shift: V(0, -0.02 * dip, 0) * w, turn: rz(-0.12 * dip * w))
        crane(&sk, by: V(0, -0.05 * dip, 0) * w, own: rx(tilt * w) * rz(-0.5 * dip * w))
        x.crest = 0.3 + 0.5 * dip
        x.pupil = 0.7 + 0.25 * sin(9 * t)
        x.jaw = 0.25 * dip
    }

    /// Hangs everything made here on the body as it now is.
    private func dress(_ sk: inout Skeleton, _ m: LiveMotion, _ x: Extras) {
        sk.attach(Part.bill, to: .head, at: Head.brow, rot: rz(x.bill))
        sk.attach(Part.jaw, to: .head, at: Head.jaw, rot: rz(-x.jaw))
        sk.attach(Part.pupils, to: .head, at: V(Head.eye.x, Head.eye.y, 0), scale: V(x.pupil, x.pupil, 1))
        sk.attach(
            Part.lids, to: .head, at: V(Head.eye.x, Head.eye.y + Head.iris + 0.0045, 0),
            scale: V(1, max(0.001, x.lid), 1))
        sk.attach(
            Part.crest, to: .head, at: Head.centre, rot: rz(-0.25 * (1 - x.crest)),
            scale: V(repeating: 0.5 + 0.5 * x.crest))
        for near in [true, false] {
            let foot: Bone = near ? .footL : .footR
            let grip = near ? x.grip.x : x.grip.y
            sk.attach(Part.toes[near ? 0 : 2], to: foot, at: V(0.008, -0.006, 0), rot: rz(-1.25 * grip))
            sk.attach(Part.toes[near ? 1 : 3], to: foot, at: V(-0.008, -0.006, 0), rot: rz(1.25 * grip))
        }
        tail(&sk, m, x)
    }

    /// The tail follows the rump and lags behind it: each link bends a
    /// little further than the one before, later.
    private func tail(_ sk: inout Skeleton, _ m: LiveMotion, _ x: Extras) {
        let d = Drive(m, run: 2.91)
        let trunk = sk.turn(.trunk), hips = sk.origin(.trunk)
        let grounded = (1 - d.air) * (1 - d.lift)
        /// Bend per body height at a place along the tail: up, and to the near side.
        func bend(_ a: Float, lag: Float) -> UV {
            let own = x.sway
            var up = own * (0.10 * sin(1.3 * d.t + 1 - 3 * a - lag) + 0.06 * d.breath)
            var aside = own * 0.22 * sin(0.9 * d.t - 2.5 * a - lag)
            up += 0.55 * d.pace * grounded * cos(2 * d.phase - 0.9 - 5 * a - lag)
            aside += 0.95 * d.pace * grounded * sin(d.phase - 0.7 - 4 * a - lag)
            up -= 0.9 * d.stretch * d.air * (1 - d.lift)
            up += 0.5 * d.lift * sin(d.flutter - 6 * a - lag)
            aside += 1.2 * d.wobble
            return UV(up + x.curl, aside + x.sweep)
        }
        // The photographed tail, link by link from the rump.
        func chain(raise: Float, place: Bool, _ sk: inout Skeleton) -> V {
            var turn = trunk
            var joint = hips + trunk * Tail.joint(Tail.cuts[0])
            var lowest = joint
            for (k, bone) in Tail.bones.enumerated() {
                let u = Tail.cuts[k]
                let next = k + 1 < Tail.cuts.count ? Tail.cuts[k + 1] : 0.016
                let span = (u - next) * 1.10
                let b = bend(Tail.along(u), lag: 0) * span
                turn = turn * rz(-(b.x + raise * span)) * ry(b.y)
                let rest = Tail.joint(u)
                if place { sk.put(bone, at: joint - turn * rest, rot: turn) }
                joint += turn * (Tail.joint(next) - rest)
                if joint.y < lowest.y { lowest = joint }
            }
            return lowest
        }
        func quillPoints(_ raise: Float) -> [V] {
            var turn = trunk * rz(Tail.slope)
            var at = hips + trunk * Tail.root
            var points = [at]
            for k in 0..<Tail.quill.count {
                let b = bend(0.04 + Tail.link * Float(k), lag: 0.35) * Tail.link * 1.15
                turn = turn * rz(-(b.x + raise * Tail.link)) * ry(b.y)
                at += turn * V(-Tail.link, 0, 0)
                points.append(at)
            }
            return points
        }
        // Constrain every link, including the longer independent feather;
        // the middle of a curled tail can be lower than either endpoint.
        // During a startle the broad photographed vane needs extra room
        // below its spine as the legs absorb the landing.
        let startleRoom = Take(m).map { $0.name == "squawk" ? 0.065 * $0.w : 0 } ?? 0
        var raise: Float = 0
        for _ in 0..<4 {
            let low = min(chain(raise: raise, place: false, &sk).y,
                          (quillPoints(raise).map(\.y).min() ?? 0.02) - 0.006)
            raise += grounded * max(0, 0.018 + startleRoom - low) / 0.12
        }
        _ = chain(raise: raise, place: true, &sk)

        // The long feather, the same way, a little later and a little further.
        let points = quillPoints(raise)
        let roll = trunk * rz(Tail.slope)
        for (k, bone) in Tail.quill.enumerated() {
            let way = points[k + 1] - points[k]
            let level = Skeleton.swing(from: roll * V(-1, 0, 0), to: way) * roll
            sk.put(bone, at: points[k], rot: level)
        }
    }

    var grade: Grade {
        var g = Grade()
        g.rim = V4(0.11, 0.09, 0.07, 1)
        g.light = V4(1.5, 1, 1.1, 1)
        g.tone = V4(1.05, 1.14, 0.25, 1.03)
        return g
    }
    func direct(_ m: inout LiveMotion) { directIndividuality(&m) }
}

// MARK: - Personal prop work
extension ParrotCast {
    private static let individualityColors = Swatches([
        0xE6C992, 0x426B73, 0x70AEB3, 0x628A41, 0xAC753E, 0xF3EFE0, 0x4D392C, 0xCF7861,
    ])
    func pages() -> [CGImage] { individualityBasePages() + [Self.individualityColors.page()].compactMap { $0 } + BirdFaceStudy.pages(.parrot) + BirdProps.pages() + BirdMantle.pages(.parrot) }
    /// Keep the face details together, including the lids and whiskers already fitted.
    private func individualityLook(_ sk: inout Skeleton, pitch: Float, yaw: Float = 0, w: Float) {
        sk.move(
            [.head, .earL, .earR, .prop0, .prop1, .prop2, .prop3, .prop4], turn: ry(yaw * w) * rz(pitch * w),
            about: sk.origin(.head))
    }
    private func buildIndividuality(_ mesh: inout Skin, page: Int) {
        func ink(_ n: Int, gloss: Float = 0) -> Paint { Self.individualityColors.paint(n, on: page, gloss: gloss) }

        // The perch is on an otherwise unused rig bone; hide it on ordinary frames.
        mesh.rod(.gear, ink(4), from: V(0, 0, 0), to: V(0, 0.415, 0), radius: 0.012)
        mesh.rod(.gear, ink(0), from: V(-0.12, 0.23, 0), to: V(0.12, 0.23, 0), radius: 0.019)
        mesh.rod(.gear, ink(4), from: V(0, 0.415, 0), to: V(-0.08, 0.415, 0), radius: 0.009)
        mesh.ball(.gear, ink(1), radii: V(0.085, 0.012, 0.065))
        BirdProps.bell(&mesh, .prop23)

    }
    private func finishIndividuality(_ sk: inout Skeleton, _ m: LiveMotion) {
        sk.hide(.gear)
        guard let a = Take(m), a.w > 0.0005 else { return }
        let w = a.w
        let near = sk.toViewer.z >= 0
        let side: Float = near ? 1 : -1

        guard a.name == "perchBell" || a.name == "billWipe" else { return }
        let work = a.during(0.04, 0.95, soft: 0.10)
        let stand = V(0.42, 0.012, side * 0.035)
        sk.put(.gear, at: stand, scale: work * w)
        if a.name == "perchBell" {
            let strike = a.during(0.18, 0.75)
            let since = max(0, a.t - 1.2)
            let ring = sin(since * 16) * exp(-since * 0.7) * strike
            sk.put(.prop23, at: stand + V(-0.08, 0.415, 0) * (work * w), rot: rz(0.42 * ring), scale: work * w)
            individualityLook(&sk, pitch: -0.12 * strike, yaw: 0.12 * sin(a.t * 4) * strike, w: w)
            // The hooked bill pulls the bell; a lifted foot counterbalances the reach.
            let foot: Bone = near ? .footL : .footR, thigh: Bone = near ? .thighL : .thighR,
                calf: Bone = near ? .calfL : .calfR
            let catchBell = a.during(0.57, 0.77)
            let goal = mix3(sk.origin(foot), stand + V(-0.08, 0.22, side * 0.025), catchBell * w)
            let got = sk.limb(thigh, calf, from: sk.origin(thigh), to: goal, pole: V(1, 0, 0))
            sk.put(foot, at: got.end, rot: rz(-0.3 * catchBell * w))
        } else {
            let wipe = a.during(0.22, 0.78)
            individualityLook(&sk, pitch: 0.05 * sin(a.t * 13) * wipe, w: w)
            sk.move(
                [.head, .neck, .prop0, .prop1, .prop2, .prop3, .prop4],
                by: V(0.032 * sin(a.t * 9) * wipe, 0, 0) * w)
            sk.swivel(near ? .wingL : .wingR, rx(-side * 0.18 * wipe * w))
        }

    }
    private func directIndividuality(_ m: inout LiveMotion) {
        guard let a = Take(m) else { return }

        guard a.name == "perchBell" || a.name == "billWipe" else { return }
        let active = a.during(0.14, 0.78) * a.w
        m.touch = max(m.touch, CGFloat(active))
        m.touchAt = CGPoint(x: cos(m.heading) * 0.35, y: a.name == "billWipe" ? 0.24 : 0.25)

    }
}
