import CoreGraphics
import CoreText
import Foundation
import LoopCore
import simd

/// The football player: what it has besides the rig it shares, and how each
/// of its turns (LoopCore/Antics/Football.swift) looks. See Cast.swift.
///
/// Its rig is `Biped`. The ball is the bone `.ball`, carried in the far
/// arm (`armR`, `elbowR`, `handR`); `wristL` and `wristR` are its shoulder
/// pads. The helmet, the ball and both hands are made here in place of the
/// rig's photographed ones; the fingers are spare bones, so a hand can
/// open, grip, point and make a fist.
struct FootballCast: CastMember {
    let kit: SportsKit
    /// A white or pale jersey, drawn without the photographed fold relief.
    private let paleShirt: Bool
    /// The whole model's knuckles, when the kit is worn on it (FootballModel).
    private let modelKnuckles: (near: [V], far: [V])?

    init(kit: SportsKit = SportsKit()) {
        self.kit = kit
        paleShirt = simd_dot(tint(kit.colors(for: .football).shirt), V(0.299, 0.587, 0.114)) > 0.62
        modelKnuckles = FootballModel.uses(kit) ? FootballModel.knuckles : nil
    }

    private var colors: KitColors { kit.colors(for: .football) }
    private var jerseyNumber: String { String(min(99, max(0, kit.number))) }
    private var team: SportsTeam { kit.team(for: .football) ?? SportsTeam.all(for: .football)[0] }
    private var teamCode: String { String(team.id.dropFirst(4)) }
    private var teamName: String {
        team.name.uppercased()
    }

    // MARK: Paint

    /// One page of materials. Each is a column that runs from how it looks
    /// in the light, at the top, to how it looks in shade, at the bottom;
    /// `shaded` picks the height for every point from the way it faces.
    private enum Ink: Int, CaseIterable {
        case gold, bar, visor, skin, glove, palm, leather, lace, navy, white, water, bottle, cap, dust, rubber, glint
        case trim, shorts, socks, number, hair, primary, black, silver, red, midnight
        case lining, lip, eyeWhite, pupil

        var ends: (lit: Int, shade: Int) {
            switch self {
            case .gold: (0xFFC634, 0xB06A08)
            case .bar: (0x363C4A, 0x0B0D12)
            case .visor: (0x4A6498, 0x06080E)
            case .skin: (0x8A6249, 0x3A261C)
            case .glove: (0xFFFFFF, 0xAEB4C2)
            case .palm: (0x8E98AC, 0x4C5466)
            case .leather: (0xAA5E38, 0x472010)
            case .lace: (0xFFFDF4, 0xB9B3A4)
            case .navy: (0x3450B0, 0x121B48)
            case .white: (0xFFFFFF, 0xB4BAC6)
            case .water: (0xE8F8FF, 0x86C8F2)
            case .bottle: (0x49C46C, 0x176232)
            case .cap: (0xFF9A2A, 0xB24E06)
            case .dust: (0xE6DFD0, 0xA39C8C)
            case .rubber: (0x20242C, 0x08090C)
            case .glint: (0xD6E8FF, 0x5F86C4)
            case .trim, .shorts, .socks, .number, .hair: (0xFFFFFF, 0x909090)
            case .primary: (0xFFFFFF, 0x909090)
            case .black: (0x20262D, 0x06080A)
            case .silver: (0xC8CDD1, 0x6D767D)
            case .red: (0xC93445, 0x680E1D)
            case .midnight: (0x16314D, 0x071321)
            case .lining: (0x393E43, 0x171B20)
            case .lip: (0xA47765, 0x543C34)
            case .eyeWhite: (0xE8E5DC, 0x99968F)
            case .pupil: (0x40352A, 0x100F0D)
            }
        }
        func paint(_ page: Int, gloss: Float = 0, glow: Float = 0, light: Float = 1) -> Paint {
            Paint(page, (Float(rawValue) + 0.5) / Float(Ink.allCases.count), 0.5, gloss: gloss, glow: glow, light: light)
        }
    }

    /// The photographic rig supplies the silhouette, never a second team's
    /// clothing or a second skin tone. Every material uses this palette.
    private func ends(_ ink: Ink) -> (lit: Int, shade: Int) {
        let rgb: Int
        switch ink {
        case .gold: rgb = colors.helmet
        case .navy: rgb = colors.shirt
        case .skin: rgb = kit.tone.rgb
        case .trim: rgb = colors.trim
        case .shorts: rgb = colors.shorts
        case .socks: rgb = colors.socks
        case .number: rgb = colors.ink
        case .hair: rgb = 0x241C19
        case .primary: rgb = team.home.shirt
        default: return ink.ends
        }
        func scale(_ factor: Float) -> Int {
            let v = tint(rgb) * factor
            return Int(min(255, max(0, v.x * 255))) << 16
                | Int(min(255, max(0, v.y * 255))) << 8
                | Int(min(255, max(0, v.z * 255)))
        }
        // A white away jersey remains white in daylight; dark colours
        // retain their hue instead of being washed into the old navy.
        return (scale(1.035), scale(0.73))
    }

    func pages() -> [CGImage] {
        let cell = 24, height = 64
        let ramps = paintPage(width: cell * Ink.allCases.count, height: height) { c in
            for ink in Ink.allCases {
                let ramp = ends(ink)
                let a = tint(ramp.lit), b = tint(ramp.shade)
                for y in 0..<height {
                    // Most of a rounded thing is in the light; the shade
                    // gathers toward its underside.
                    let k = Float(y) / Float(height - 1)
                    let v = blend(a, b, k * k * (3 - 2 * k))
                    c.setFillColor(CGColor(srgbRed: CGFloat(v.x), green: CGFloat(v.y), blue: CGFloat(v.z), alpha: 1))
                    c.fill(CGRect(x: ink.rawValue * cell, y: y, width: cell, height: 1))
                }
            }
        }
        // A burst, for a knock on the helmet.
        let burst = paintPage(width: 96, height: 96) { c in
            func star(_ points: Int, _ outer: CGFloat, _ inner: CGFloat, _ turn: CGFloat, _ color: Int) {
                let v = tint(color)
                c.setFillColor(CGColor(srgbRed: CGFloat(v.x), green: CGFloat(v.y), blue: CGFloat(v.z), alpha: 1))
                c.beginPath()
                for i in 0..<(2 * points) {
                    let r = i % 2 == 0 ? outer : inner
                    let a = turn + CGFloat(i) * .pi / CGFloat(points)
                    let p = CGPoint(x: 48 + r * cos(a), y: 48 + r * sin(a))
                    if i == 0 { c.move(to: p) } else { c.addLine(to: p) }
                }
                c.closePath()
                c.fillPath()
            }
            star(8, 46, 22, 0.2, 0xF08A12)
            star(8, 39, 19, 0.2, 0xFFD83A)
            star(8, 24, 11, 0.2, 0xFFFBE0)
        }
        let pages = [ramps, burst, jersey(), numberPatch(), FootballMaterials.page(kit), FootballMaterials.face(kit.tone.rgb)]
        // The whole model's texture for this uniform comes last (FootballModel.swift).
        return (pages + [FootballModel.page(for: kit)]).compactMap { $0 }
    }

    /// A whole model keeps the rig's shoulders, which every throw and
    /// catch is measured from (its chest is drawn to them in
    /// FootballModel.place), and brings the rest of its build: the head as
    /// high above them as on the model, and their width.
    func tune(_ study: inout Biped.Study) {
        guard FootballModel.uses(kit), let model = FootballModel.shared, let fit = FootballModel.proportions(model)
        else { return }
        study.head.y = study.shoulder.y - (fit.head - fit.shoulder)
        study.shoulderSpan = fit.span
        // The chest of the uniform made in code is built leaning ahead of
        // its shoulders, and the rig tips it back by that much. The model's
        // chest stands over its hips as it was made: tipped back too, it
        // left its own neck and shoulder joints behind the head and the
        // arms, by a fiftieth of his height standing and three times that
        // on the move, and the neck was drawn out ahead to the head.
        if FootballModel.seated { study.chestLean = (0, 0) }
        // The model's own arms, which are shorter than the uniform made in
        // code has them: drawn out to that length, jointed where the
        // model's elbows are, only while a hand holds on, climbs or
        // touches, through every turn and while the ball is handled, since
        // every reach the simulation plays was measured for it. Hanging
        // loose at full length they reached the knees of this stocky body.
        if let own = FootballModel.arm(model) {
            study.arm = own
            study.gripArm = own * ((Biped.adultArm.x + Biped.adultArm.y) / (own.x + own.y))
            study.reachHandling = true
        }
    }

    /// Plain athletic typesetting, with no team's proprietary number set.
    private func number(_ c: CGContext, in rect: CGRect) {
        func color(_ rgb: Int) -> CGColor {
            let v = tint(rgb)
            return CGColor(srgbRed: CGFloat(v.x), green: CGFloat(v.y), blue: CGFloat(v.z), alpha: 1)
        }
        let font = CTFontCreateWithName("HelveticaNeue-CondensedBlack" as CFString, 160, nil)
        let string = NSAttributedString(string: jerseyNumber, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color(colors.ink),
        ])
        let line = CTLineCreateWithAttributedString(string)
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        let scale = min(rect.width / max(1, bounds.width), rect.height / max(1, bounds.height))
        c.saveGState()
        c.translateBy(x: rect.midX, y: rect.midY)
        c.scaleBy(x: scale, y: -scale)
        c.textPosition = CGPoint(x: -bounds.midX, y: -bounds.midY)
        c.setTextDrawingMode(.stroke)
        c.setLineJoin(.round)
        c.setLineWidth(3.3)
        c.setStrokeColor(color(colors.trim))
        CTLineDraw(line, c)
        c.setTextDrawingMode(.fill)
        c.textPosition = CGPoint(x: -bounds.midX, y: -bounds.midY)
        CTLineDraw(line, c)
        c.restoreGState()
    }

    private func numberPatch() -> CGImage? {
        paintPage(width: 128, height: 96) { c in
            let v = tint(colors.shirt)
            c.setFillColor(CGColor(srgbRed: CGFloat(v.x), green: CGFloat(v.y), blue: CGFloat(v.z), alpha: 1))
            c.fill(CGRect(x: 0, y: 0, width: 128, height: 96))
            FootballMaterials.weave(c)
            number(c, in: CGRect(x: 20, y: 16, width: 88, height: 64))
        }
    }

    /// The front of the jersey, as it is seen when the chest is turned to
    /// the viewer: the photographs have it only from an angle, with the
    /// ball and an arm across the number.
    private func jersey() -> CGImage? {
        let w: CGFloat = 384, h: CGFloat = 512
        return paintPage(width: Int(w), height: Int(h)) { c in
            func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
                let v = tint(hex)
                return CGColor(srgbRed: CGFloat(v.x), green: CGFloat(v.y), blue: CGFloat(v.z), alpha: alpha)
            }
            func cloth(_ gain: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
                let v = tint(colors.shirt)
                return CGColor(srgbRed: min(1, CGFloat(v.x) * gain), green: min(1, CGFloat(v.y) * gain),
                               blue: min(1, CGFloat(v.z) * gain), alpha: alpha)
            }
            func wash(_ stops: [(CGFloat, CGColor)], from a: CGPoint, to b: CGPoint) {
                guard
                    let g = CGGradient(
                        colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map(\.1) as CFArray,
                        locations: stops.map(\.0))
                else { return }
                c.drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            func fill(_ points: [(CGFloat, CGFloat)], _ paint: CGColor) {
                c.setFillColor(paint)
                c.beginPath()
                c.addLines(between: points.map { CGPoint(x: $0.0 * w, y: $0.1 * h) })
                c.closePath()
                c.fillPath()
            }
            // The cloth: lighter over the pads, darker down the flanks.
            wash(
                [(0, cloth(1.035)), (0.16, cloth(1)), (0.62, cloth(0.96)), (1, cloth(0.87))],
                from: .zero, to: CGPoint(x: 0, y: h))
            wash(
                [(0, color(0x101820, 0.12)), (0.2, color(0x101820, 0)), (0.8, color(0x101820, 0)), (1, color(0x101820, 0.12))],
                from: .zero, to: CGPoint(x: w, y: 0))
            // Folds over the stomach.
            c.setLineCap(.round)
            for (x0, y0, x1, y1, a) in [
                (0.2, 0.7, 0.44, 0.76, 0.22), (0.8, 0.68, 0.58, 0.75, 0.2), (0.26, 0.8, 0.5, 0.84, 0.18),
                (0.74, 0.79, 0.54, 0.85, 0.16),
            ] as [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)] {
                c.setStrokeColor(color(0x101820, a * 0.36))
                c.setLineWidth(5)
                c.move(to: CGPoint(x: x0 * w, y: y0 * h))
                c.addQuadCurve(to: CGPoint(x: x1 * w, y: y1 * h), control: CGPoint(x: (x0 + x1) / 2 * w, y: (y0 - 0.02) * h))
                c.strokePath()
            }
            FootballMaterials.weave(c)
            // The jersey ends in its own stitched hem. The independently
            // moving trousers never belong in this texture projection.
            c.setStrokeColor(cloth(0.78, 0.35)); c.setLineWidth(1.2)
            for y: CGFloat in [0.965, 0.975] {
                c.move(to: CGPoint(x: 0, y: y * h)); c.addLine(to: CGPoint(x: w, y: y * h))
            }
            c.strokePath()
            // The neck, the collar around it and the mark under it.
            fill([(0.33, 0), (0.67, 0), (0.5, 0.1)], color(colors.trim))
            fill([(0.37, 0), (0.63, 0), (0.5, 0.075)], color(kit.tone.rgb))
            // The number.
            // Plain typesetting identifies the chosen team without using
            // its crest, custom wordmark, sponsors or league shield.
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: teamName, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica-Bold" as CFString, 16, nil),
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color(colors.ink),
            ]))
            let lineWidth = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
            c.saveGState()
            c.translateBy(x: (w - lineWidth) / 2, y: h * 0.205)
            c.scaleBy(x: 1, y: -1)
            c.textPosition = .zero
            CTLineDraw(line, c)
            c.restoreGState()
            number(c, in: CGRect(x: w * 0.23, y: h * 0.24, width: w * 0.54, height: h * 0.40))
            // The number is in the same light as the cloth it is on.
            wash(
                [(0, color(0x101820, 0)), (0.42, color(0x101820, 0)), (0.62, color(0x101820, 0.09))],
                from: .zero, to: CGPoint(x: 0, y: h))
        }
    }

    /// Adds what `make` adds, and then gives each of its points the tone
    /// of its material that suits the way it faces: lit from `light`, in the
    /// bone's own axes, by as much as `depth` (0 is flat, 1 the whole ramp),
    /// and darker all over by `bias`.
    private func shaded(
        _ mesh: inout Skin, _ page: Int, depth: Float = 1, light: V = up3, bias: Float = 0,
        _ make: (inout Skin) -> Void
    ) {
        let first = mesh.vertices.count
        make(&mesh)
        let sheet = mesh[page]
        for i in first..<mesh.vertices.count {
            let n = mesh.vertices[i].normal
            let shade = 0.5 - 0.5 * simd_dot(V(n.x, n.y, n.z), light) + bias
            let y = 0.06 + 0.88 * sat(0.5 + (shade - 0.5) * depth)
            mesh.vertices[i].uv.y = sheet.uvOrigin.y + y * sheet.uvScale.y
        }
    }

    // MARK: Shapes

    /// Part of an ellipsoid whose poles are at its sides (±z): `rows` from
    /// one side to the other between the latitudes `across`, each running
    /// around between the two angles `around` gives for it (0 is ahead,
    /// a quarter turn is up). Nothing goes below `floor`.
    private func dome(
        _ mesh: inout Skin, _ bone: Bone, _ paint: Paint, side: Float, out: Float, across: ClosedRange<Float>,
        rows: Int, columns: Int, floor: Float = -.infinity,
        around: (Float) -> (Float, Float)
    ) {
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        for j in 0...rows {
            let b = across.lowerBound + (across.upperBound - across.lowerBound) * Float(j) / Float(rows)
            let (a0, a1) = around(b)
            for i in 0...columns {
                let a = a0 + (a1 - a0) * Float(i) / Float(columns)
                let ray = V(cos(b) * cos(a), cos(b) * sin(a), sin(b))
                let n = Pad.squareness(ray)
                var p = Pad.point(ray, side: side, out: out)
                p.y = max(p.y, floor)
                points.append((p, Pad.outward(Pad.squared(ray, n), n) / (Pad.radii + V(repeating: out)), nil))
                if j < rows, i < columns {
                    let q = UInt32(j * (columns + 1) + i), r = q + UInt32(columns + 1)
                    triangles += [q, q + 1, r, q + 1, r + 1, r]
                }
            }
        }
        mesh.add(bone, paint, points: points, triangles: triangles)
    }

    /// An open patch of surface: `rows` by `columns` points from `point`,
    /// with normals measured from the patch and turned to agree with
    /// `outward` at each point.
    private func sheet(
        _ mesh: inout Skin, _ bone: Bone, _ paint: Paint, rows: Int, columns: Int,
        outward: (V) -> V, point: (Float, Float) -> V
    ) {
        var grid = [V]()
        for j in 0...rows { for i in 0...columns { grid.append(point(Float(j) / Float(rows), Float(i) / Float(columns))) } }
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        let stride = columns + 1
        for j in 0...rows {
            for i in 0...columns {
                let du = grid[j * stride + min(columns, i + 1)] - grid[j * stride + max(0, i - 1)]
                let dv = grid[min(rows, j + 1) * stride + i] - grid[max(0, j - 1) * stride + i]
                var n = simd_cross(du, dv)
                let p = grid[j * stride + i]
                if simd_dot(n, outward(p)) < 0 { n = -n }
                points.append((p, n, nil))
                if j < rows, i < columns {
                    let a = UInt32(j * stride + i), b = a + UInt32(stride)
                    triangles += [a, a + 1, b, a + 1, b + 1, b]
                }
            }
        }
        mesh.add(bone, paint, points: points, triangles: triangles)
    }

    /// A round bar bent through a row of points: a facemask, a strap.
    private func tube(_ mesh: inout Skin, _ bone: Bone, _ paint: Paint, through path: [V], radius: Float, sides: Int = 6) {
        guard path.count >= 2 else { return }
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        var across = V.zero
        for (j, p) in path.enumerated() {
            let along = simd_normalize(path[min(path.count - 1, j + 1)] - path[max(0, j - 1)])
            // Carry the last ring's axes on to this one, so the bar does not twist.
            var u = j == 0 ? simd_cross(along, abs(along.y) < 0.9 ? up3 : right3) : across - simd_dot(across, along) * along
            if simd_length_squared(u) < 1e-10 { u = simd_cross(along, right3) }
            u = simd_normalize(u)
            across = u
            let v = simd_cross(along, u)
            for i in 0..<sides {
                let a = Float(i) / Float(sides) * 2 * .pi
                let n = u * cos(a) + v * sin(a)
                points.append((p + n * radius, n, nil))
                if j < path.count - 1 {
                    let q = UInt32(j * sides + i), r = UInt32(j * sides + (i + 1) % sides), s = UInt32(sides)
                    triangles += [q, r, q + s, r, r + s, q + s]
                }
            }
        }
        mesh.add(bone, paint, points: points, triangles: triangles)
    }

    // MARK: Building

    /// The spare bones, by what they carry.
    enum Spare {
        /// Index, middle, the last two together, thumb: near hand, then far.
        static let fingersL: [Bone] = [.prop0, .prop1, .prop2, .prop3]
        static let fingersR: [Bone] = [.prop4, .prop5, .prop6, .prop7]
        static let bottle = Bone.prop8
        static let drops: [Bone] = [.prop9, .prop10, .prop11, .prop12]
        static let burst = Bone.prop13
        static let dust: [Bone] = [.prop14, .prop15, .prop16]
        /// A dark edge behind the fist and behind its middle finger.
        static let rim: [Bone] = [.prop17, .prop18]
        static let elbowL: [Bone] = [.tail0, .tail1, .tail2]
        static let elbowR: [Bone] = [.tail3, .tail4, .tail5]
    }

    /// The middle of the helmet and its size, in the head's own axes.
    /// The cap of a shoulder pad: a rounded box that sits over the point of
    /// the shoulder, level with the yoke on the trunk. It turns a little
    /// with the arm. Stripes and numbers are printed on this same surface.
    private enum Pad {
        /// Real pads under a stretched jersey: a flat top level with the
        /// yoke, a square outer edge and a cup that hangs over the arm
        /// (photographs of game and practice kit, front, three-quarter
        /// and back). The top is far squarer than the underside.
        static let radii = V(0.062, 0.050, 0.057)
        static let square: Float = 3.4
        static func centre(_ side: Float) -> V { V(0.011, 0.004, side * 0.009) }
        /// How square the box is toward a direction: flat on top and on
        /// the outer face, rounder underneath where the sleeve leaves it.
        static func squareness(_ d: V) -> Float {
            mixf(2.35, 4.2, ease((d.y + 0.35) / 0.8))
        }
        /// A point of the cap toward a direction, in the pad bone's axes,
        /// pushed `out` along it.
        static func point(_ d: V, side: Float, out: Float = 0) -> V {
            centre(side) + squared(d, squareness(d)) * (radii + V(repeating: out))
        }
        /// A direction, pushed out from the ball to the rounded box.
        static func squared(_ d: V, _ n: Float) -> V {
            n == 2 ? d : d * pow(pow(abs(d.x), n) + pow(abs(d.y), n) + pow(abs(d.z), n), -1 / n)
        }
        /// The way the box faces at that direction, before its radii.
        static func outward(_ d: V, _ n: Float) -> V {
            func part(_ v: Float) -> Float { v < 0 ? -pow(-v, n - 1) : pow(v, n - 1) }
            return n == 2 ? d : V(part(d.x), part(d.y), part(d.z))
        }
    }

    /// Where the jersey closes round the neck, above the hips.
    private enum Collar {
        static let top: Float = 0.324
    }

    /// The sleeve on the upper arm, from the shoulder down.
    private enum Sleeve {
        /// Game sleeves are short and cut close: they leave the pad's cup
        /// and close round the arm just under it.
        static let hem: Float = 0.083
        static let profile: [(Float, Float)] = [(-0.025, 0.001), (-0.01, 0.041), (0.015, 0.0478), (0.045, 0.0462),
                                                (0.068, 0.0428), (hem, 0.0402)]
    }

    enum Helmet {
        // Animation contact measures stay fixed while the visible moulding
        // is refined independently by FootballHelmetShape.
        static let centre = V(0.012, 0.058, 0)
        static let radii = V(0.092, 0.085, 0.081)
        static let brow: Float = 0.25, cheek: Float = 0.66
    }

    // Striping is drawn afresh on these small curved surfaces. It describes
    // the uniform's colour layout, never a team crest, horn, wing or bolt.
    // Bills: https://www.buffalobills.com/photos/photos-buffalo-bills-uniforms-through-the-years
    // Colts: https://www.colts.com/news/colts-to-unveil-new-rivalries-uniforms-on-aug-25
    // 49ers: https://www.49ers.com/news/49ers-unveil-classic-updates-to-standard-home-and-away-uniforms
    // Browns: https://www.clevelandbrowns.com/news/75uniform-launch
    // https://www.clevelandbrowns.com/news/browns-return-the-white-facemask-beginning-with-the-2024-season
    // Bengals: https://www.bengals.com/video/new-stripes-details-of-the-bengals-new-uniforms
    // Jets: https://www.newyorkjets.com/news/jets-launch-new-uniforms-legacy-collection-2024
    // Lions: https://uniforms.detroitlions.com/ (the primary pants are stripe-less)
    // Dolphins: https://www.miamidolphins.com/news/uniforms-historically-modern
    // Broncos: https://www.denverbroncos.com/news/broncos-unveil-new-uniforms-with-announcement-of-mile-high-collection
    // Titans: https://www.tennesseetitans.com/news/titans-unveil-new-uniforms-logo-to-represent-the-next-chapter-of-franchise-history
    private func bands(_ inks: [Ink], width: Float) -> [(from: Float, to: Float, ink: Ink)] {
        let span = Float(inks.count) * width
        return inks.enumerated().map { i, ink in
            let from = Float(i) * width - span / 2
            return (from, from + width, ink)
        }
    }

    private var helmetBands: [(from: Float, to: Float, ink: Ink)] {
        switch teamCode {
        case "buf": bands([.primary, .white, .trim, .white, .primary], width: 0.055)
        case "cle", "gb", "dal", "sf": bands([.primary, .white, .primary], width: 0.075)
        case "mia": bands([.trim, .primary, .primary, .trim], width: 0.055)
        case "det": bands([.primary, .white, .primary], width: 0.075)
        case "car": bands([.black, .trim, .trim, .black], width: 0.045)
        case "ind": bands([.primary], width: 0.14)
        case "lv": bands([.black], width: 0.14)
        case "nyg": bands([.red], width: 0.12)
        case "pit", "was": bands([.trim], width: 0.15)
        case "no": bands([.black, .white, .black], width: 0.06)
        case "ne": bands([.trim, .white, .primary, .white, .trim], width: 0.045)
        case "ten": bands([.midnight, .white, .trim, .white, .primary, .midnight], width: 0.038)
        // The other primary shells have no continuous centre stripe.
        // Their side emblems are deliberately absent.
        default: []
        }
    }

    private var maskInk: Ink {
        switch teamCode {
        case "cle", "kc", "mia", "nyj", "ten": .white
        case "det", "lac", "lar", "was": .primary
        case "ne": .trim
        case "ari", "buf", "dal", "gb", "ind", "lv", "nyg", "sf": .silver
        default: .black
        }
    }

    private var sleeveBands: [Ink] {
        let contrast: Ink = kit.away ? .primary : .white
        return switch teamCode {
        case "buf": [contrast, .trim, contrast]
        case "chi": [kit.away ? .primary : .trim, kit.away ? .trim : .white, kit.away ? .primary : .trim]
        case "cle": kit.away ? [.primary, .trim, .primary, .trim, .primary] : [.trim, .white, .trim, .white, .trim]
        case "dal": [contrast, contrast]
        case "det": kit.away ? [.primary, .silver, .primary] : [.silver, .white, .silver]
        case "gb": kit.away ? [.primary, .trim, .primary] : [.trim, .white, .trim]
        case "ind", "nyj": [contrast, contrast]
        case "kc": [contrast, .trim, contrast]
        case "min": [contrast, .trim, contrast]
        case "ne": [.trim, contrast, .trim]
        case "pit": kit.away ? [.primary, .trim, .primary, .trim, .primary] : [.trim, .white, .trim, .white, .trim]
        case "sf": [contrast, contrast, contrast]
        case "ten": [.midnight, .white, .trim, .white, .primary, .midnight]
        case "was": kit.away ? [.primary, .trim, .primary] : [.trim, .white, .trim]
        default: []
        }
    }

    private var pantsBands: [Ink] {
        switch teamCode {
        case "buf": [.primary, .white, .trim, .white, .primary]
        case "chi": [kit.away ? .white : .primary, .trim, kit.away ? .white : .primary]
        case "cle": [.trim, .primary, .trim]
        case "cin": [.black, .trim, .trim, .black]
        case "dal", "gb", "sf": [.primary, .white, .primary]
        case "ind": [.primary, .shorts, .primary]
        case "kc": [.trim, kit.away ? .white : .primary, .trim]
        case "lv", "pit": [.black]
        case "lar", "nyj": [.primary]
        case "mia": [.trim, .primary, .trim]
        case "min": [.primary, .trim, .primary]
        case "ne": [.trim, .white, .trim]
        case "no": [.black]
        case "nyg": [.primary, .white, .red]
        case "phi": [.black, .silver, .primary]
        case "sea": [.trim]
        case "tb": [.black, .primary, .black]
        case "ten": [.midnight, .white, .trim, .white, .primary, .midnight]
        case "was": [.primary, .trim, .primary]
        default: []
        }
    }

    func build(_ mesh: inout Skin, paint: Int) {
        if let model = FootballModel.shared, FootballModel.uses(kit) {
            // One whole model on the rig in place of everything below; the
            // ball and the props stay ours.
            mesh.remove(Set(Bone.allCases))
            ball(&mesh, paint)
            props(&mesh, paint)
            AthleteTailoring.compact(&mesh)
            let rest = Biped(.football, kit: kit).pose(LiveMotion(), view: .wall)
            if let place = FootballModel.place(model, rest: rest) {
                mesh.bind(FootballModel.shouldered(FootballModel.helmeted(model)), page: mesh.textile.swatches.count - 1,
                          follow: FootballModel.follow(model), place: place, finish: FootballModel.finish)
            }
            return
        }
        mesh.remove([.head, .neck, .ball, .handL, .handR, .trunk, .pelvis, .thighL, .thighR, .armL, .armR, .elbowL, .elbowR,
                     .wristL, .wristR, .calfL, .calfR, .footL, .footR])
        recolorRig(&mesh, paint)
        let firstVertex = mesh.vertices.count, firstIndex = mesh.indices.count
        let rows = 96, sides = 64
        // More rows where the pads turn over into the collar and where
        // the cloth bunches above the belt.
        func height(_ v: Float) -> Float { mixf(Collar.top, -0.028, v - 0.45 / (2 * .pi) * sin(2 * .pi * v)) }
        FootballMaterials.surface(&mesh, .trunk, fabric(paint, .jersey), rows: rows, sides: sides,
                                  material: .jersey) { v, u in
            torso(height(v), u * 2 * .pi)
        }
        // The hollow of each fold is a little darker than its crest.
        for k in firstVertex..<mesh.vertices.count {
            let j = (k - firstVertex) / (sides + 1), i = (k - firstVertex) % (sides + 1)
            let fold = jerseyFold(height(Float(j) / Float(rows)), Float(i) / Float(sides) * 2 * .pi)
            mesh.vertices[k].normal.w *= 1 + 26 * min(0, fold)
        }
        jerseySurfaces(&mesh, paint, firstVertex: firstVertex, firstIndex: firstIndex)
        neckline(&mesh, paint)
        anatomy(&mesh, paint)
        trousers(&mesh, paint)
        uniformDetails(&mesh, paint)
        shoulderNumbers(&mesh, paint)
        helmet(&mesh, paint)
        ball(&mesh, paint)
        hand(&mesh, paint, near: true)
        hand(&mesh, paint, near: false)
        props(&mesh, paint)
        AthleteTailoring.bindWaist(&mesh)
        AthleteTailoring.bindHips(&mesh)
        bindSeam(&mesh)
        AthleteTailoring.compact(&mesh)
    }

    /// The two legs of the trousers meet in a flat centre seam above the
    /// crotch. Hold that seam with the hips, so it stays closed when the
    /// knees spread or one leg swings; the cloth beside it gives instead.
    private func bindSeam(_ mesh: inout Skin) {
        for (side, rings) in [(Float(1), AthleteTailoring.hipL), (-1, AthleteTailoring.hipR)] {
            let index = Dictionary(uniqueKeysWithValues: rings.enumerated().map { (Float($0.element.rawValue), $0.offset) })
            for i in mesh.vertices.indices {
                let p = mesh.vertices[i].point
                guard let ring = index[p.w], p.z * side < 0 else { continue }
                let seam = ease((abs(p.z) - 0.046) / 0.012) * (1 - ease((-p.y - 0.020) / 0.030))
                let held = max(ring, Int((3 * seam).rounded()))
                mesh.vertices[i].point.w = Float(rings[held].rawValue)
            }
        }
    }

    /// The jersey is stretched over shoulder pads that are one broad yoke
    /// with the chest plate, narrows over the ribs and is tucked in at the
    /// waist. The cross section is squarer over the pads than at the belt.
    private func torso(_ y: Float, _ a: Float, out: Float = 0) -> V {
        // Game photographs, front, side and back: the pads give a flat,
        // nearly level top from the collar to a square outer edge, and the
        // jersey falls from them almost straight to the waist; it is no
        // narrower at the belt than the hips below it.
        let front = AthleteTailoring.profile([(-0.028, 0.063), (0.03, 0.066), (0.07, 0.074), (0.12, 0.081),
            (0.185, 0.093), (0.235, 0.100), (0.268, 0.098), (0.293, 0.088), (0.308, 0.068), (0.318, 0.049),
            (Collar.top, 0.036)], y)
        // Behind, the pads make one flat plate from cup to cup.
        let back = AthleteTailoring.profile([(-0.028, 0.065), (0.03, 0.067), (0.08, 0.071), (0.15, 0.078),
            (0.22, 0.089), (0.262, 0.092), (0.290, 0.083), (0.306, 0.064), (0.318, 0.047), (Collar.top, 0.036)], y)
        let width = AthleteTailoring.profile([(-0.028, 0.080), (0.03, 0.083), (0.06, 0.089), (0.11, 0.096),
            (0.17, 0.106), (0.215, 0.125), (0.25, 0.143), (0.278, 0.150), (0.298, 0.149), (0.310, 0.136),
            (0.318, 0.108), (0.3225, 0.072), (Collar.top, 0.038)], y)
        let c = cos(a), s = sin(a), frontWeight = pow(max(0, c), 3)
        // Rounded at the belt and the collar, a square box over the pads.
        let n = 2 + 1.5 * AthleteTailoring.bump(y - 0.268, 0.06)
        let round = pow(pow(abs(c), n) + pow(abs(s), n), -1 / n)
        let waist = AthleteTailoring.bump(y - 0.052 - 0.012 * s - 0.006 * cos(2 * a), 0.012)
        let pull = AthleteTailoring.bump(y - 0.135 - 0.07 * abs(s), 0.012) * pow(abs(s), 5)
        let scapula = AthleteTailoring.bump(y - 0.205 + 0.025 * cos(2 * a), 0.015) * pow(max(0, -c), 2)
        // The chest plate ends in a soft edge; the cloth falls in under it.
        let plate = AthleteTailoring.bump(y - 0.196, 0.016) * frontWeight
        // A shallow channel down the breastbone and down the spine.
        let centre = AthleteTailoring.bump(s, 0.16) * AthleteTailoring.bump(y - 0.215, 0.085)
        // Under the waistband the tucked-in cloth lies flat inside the trousers.
        // The trunk leans forward over the hips, so the back hem swings out
        // further than the front and is taken in more.
        let tucked = (0.009 + 0.012 * max(0, -c)) * (1 - ease((y - 0.010) / 0.030)) + 0.012 * (1 - ease((y + 0.020) / 0.020))
        // Above the waistband the tucked jersey blouses out over the belt.
        let blouse = 0.0042 * AthleteTailoring.bump(y - 0.060, 0.015) * (0.7 + 0.3 * abs(s))
        let fold = 0.0026 * waist - 0.0020 * pull + 0.0014 * scapula + 0.0022 * plate - 0.0024 * centre + jerseyFold(y, a)
            - tucked + blouse
        let x = 0.006 + 0.17 * y + (c >= 0 ? front : back) * c * round
        return V(x + (fold + out) * c, y, (width * round + fold + out) * s)
    }

    /// Where the jersey bunches, outward positive: soft rolls above the belt
    /// where it is pushed up out of the trousers, small gathers into the
    /// waistband, and faint drag lines from each armpit across the ribs.
    private func jerseyFold(_ y: Float, _ a: Float) -> Float {
        let s = sin(a), bump = AthleteTailoring.bump
        func window(_ x: Float, _ a: Float, _ b: Float, _ c: Float, _ d: Float) -> Float {
            ease((x - a) / (b - a)) * (1 - ease((x - c) / (d - c)))
        }
        // Broad crests and narrow creases that wander up and down, deeper
        // at the sides where the cloth gathers than over the belly.
        let wave = y - 0.006 * sin(2 * a + 0.7) - 0.004 * sin(5 * a + 2.1) - 0.003 * sin(7 * a + 0.4)
        let crease = 2 * pow(abs(cos(.pi * wave / 0.022)), 0.6) - 1
        let depth = (0.45 + 0.55 * abs(s)) * (0.6 + 0.4 * sin(3 * a + 1.1 + 40 * y))
        // The trousers come up to about 0.045 on the trunk.
        let rolls = crease * depth * window(y, 0.042, 0.054, 0.080, 0.114)
        let gathers = sin(9 * a + 2 * sin(3 * a)) * (1 - ease((y - 0.044) / 0.026)) * ease((y - 0.026) / 0.008)
        let turn = min(abs(a), 2 * .pi - abs(a))
        let away = min(turn, .pi - turn)
        let drag = sin(2 * .pi * (y - 0.16 * away) / 0.024) * window(away, 0.55, 0.85, 1.45, 1.62)
            * bump(y - 0.17, 0.05) * pow(abs(s), 2)
        return 0.0034 * rolls + 0.0013 * gathers + 0.0013 * drag
    }

    private func neckline(_ mesh: inout Skin, _ page: Int) {
        func edge(_ v: Float, _ a: Float) -> V {
            let front = pow(max(0, cos(a)), 6)
            let r = mixf(0.044, 0.035, v) + 0.00035 * cos(72 * a) * sin(v * .pi)
            let y = mixf(Collar.top - 0.010, Collar.top + 0.003, v) - 0.010 * front
            return V(0.006 + 0.17 * y + r * cos(a), y, r * sin(a))
        }
        FootballMaterials.surface(&mesh, .trunk, Ink.navy.paint(page, gloss: sheen(.jersey)).finished(.woven), rows: 10, sides: 64) { v, u in
            edge(v, u * 2 * .pi)
        }
        var path = [V]()
        for i in 0...64 { path.append(edge(0.82, Float(i) / 64 * 2 * .pi)) }
        tube(&mesh, .trunk, Ink.trim.paint(page).finished(.woven), through: path, radius: 0.0010, sides: 6)
    }

    /// One leg of the trousers, in its thigh's axes; `side` is +1 for the
    /// near leg, whose inside is toward -z. Like a real pair, each leg is
    /// cut wide at the top: it covers half of the front and the seat and
    /// meets the other leg on the centre seam, and only below the crotch
    /// does it close into a tube round the thigh.
    private func trouserPoint(_ y: Float, _ a: Float, side: Float, out: Float = 0) -> V {
        let thigh = thighPoint(y, a, out: out)
        let w = ease((y + 0.026) / 0.10)
        guard w < 1 else { return thigh }
        let c = cos(a), s = sin(a)
        let inward = s * side < 0
        // The top edge tucks in just under the belt. Over the hip the cloth
        // runs nearly straight down to the knee, with no riding-breeches
        // flare (frontal game photographs).
        let front = AthleteTailoring.profile([(-0.026, 0.0815), (-0.012, 0.0825), (0.0, 0.080), (0.03, 0.072), (0.074, 0.064)], y)
        let back = AthleteTailoring.profile([(-0.026, 0.0595), (-0.012, 0.068), (0.0, 0.074), (0.03, 0.076), (0.074, 0.068)], y)
        let outer = AthleteTailoring.profile([(-0.026, 0.0290), (-0.012, 0.0318), (0.03, 0.0378), (0.074, 0.0425)], y)
        // Full to the seam, where the panel is cut off flat; round over the hip.
        let n: Float = 2.4
        func power(_ v: Float) -> Float { v < 0 ? -pow(-v, 2 / n) : pow(v, 2 / n) }
        var panel = V(((c > 0 ? front : back) + out) * power(c), -y, ((inward ? 0.095 : outer) + out) * power(s))
        // The two legs overlap a little at the seam, so it never opens.
        let seam: Float = 0.0595 + out
        if inward { panel.z = side > 0 ? max(panel.z, -seam) : min(panel.z, seam) }
        return mix3(panel, thigh, w)
    }

    private func thighPoint(_ y: Float, _ a: Float, out: Float = 0) -> V {
        // As thick at mid-thigh as before, but no longer swelling just
        // under the hip; it keeps its thickness further toward the knee.
        let r = AthleteTailoring.profile([(-0.026, 0.0450), (-0.005, 0.0528), (0.035, 0.0562),
            (0.083, 0.0566), (0.13, 0.0538), (0.18, 0.0490), (0.212, 0.0456), (0.238, 0.0436)], y)
        let c = cos(a), s = sin(a)
        func window(_ x: Float, _ a: Float, _ b: Float, _ c: Float, _ d: Float) -> Float {
            ease((x - a) / (b - a)) * (1 - ease((x - c) / (d - c)))
        }
        // A thigh pad high on the front: a shallow plate with its own
        // edges, as it shows through tight pants. The hamstring behind
        // and the knee pad under the cloth at the bottom.
        let turn = atan2(s, c)
        let across = window(turn, -1.05, -0.78, 0.78, 1.05)
        let plate = window(y, 0.040, 0.062, 0.150, 0.170) * across
        let quad = 0.0042 * plate + 0.0016 * AthleteTailoring.bump(y - 0.100, 0.058) * pow(max(0, c), 2)
        let ham = 0.0022 * AthleteTailoring.bump(y - 0.085, 0.07) * pow(max(0, -c), 2)
        let knee = window(y, 0.196, 0.214, 0.252, 0.27) * window(turn, -1.15, -0.8, 0.8, 1.15)
        let pad = 0.0052 * knee * (0.75 + 0.25 * c)
        let edge = 0.0009 * AthleteTailoring.bump(y - 0.163, 0.005) * across
            - 0.0007 * AthleteTailoring.bump(y - 0.192, 0.006) * pow(max(0, c), 2)
        let hip = 0.0015 * AthleteTailoring.bump(y - 0.035 + 0.024 * s, 0.010)
        // Tight cloth gathers in a few soft rolls behind the knee.
        let back = pow(max(0, -c), 2) * window(y, 0.188, 0.200, 0.226, 0.236)
        let rolls = 0.0008 * back * sin(2 * .pi * (y - 0.188 + 0.006 * sin(3 * a + 0.8)) / 0.019)
        let fold = edge - hip + rolls
        return V((r + quad + ham + pad + fold + out) * c, -y, (r * 0.885 + fold + out) * s)
    }

    private func trousers(_ mesh: inout Skin, _ page: Int) {
        // High in the waist, and far enough forward to take the jersey in.
        func seat(_ y: Float, _ a: Float, out: Float = 0) -> V {
            // The waistband turns in under the jersey just above the belt.
            let r = max(0.001, AthleteTailoring.profile([(-0.060, 0.004), (-0.051, 0.036),
                (-0.028, 0.068), (0.012, 0.0745), (0.034, 0.0700), (0.041, 0.0688), (0.046, 0.062), (0.050, 0.054)], y)) + out
            // Below the waistband the legs cover it; it only fills between
            // them, as a narrow gusset rather than a round seat.
            let inside = r * mixf(0.7, 1, ease((y - 0.010) / 0.020))
            let across = mixf(0.92, 1.22, ease((y + 0.050) / 0.030))
            return V(0.004 + 0.20 * max(0, y + 0.010) + inside * cos(a), y, inside * across * sin(a))
        }
        FootballMaterials.surface(&mesh, .pelvis, fabric(page, .trousers), rows: 28, sides: 48, material: .trousers) { v, u in
            seat(mixf(0.050, -0.073, v), u * 2 * Float.pi)
        }
        // A narrow belt in the colour of the pants, a shade darker, as
        // game pants have it; the jersey blouses over most of it.
        shaded(&mesh, page, depth: 0.5) { m in
            FootballMaterials.surface(&m, .pelvis, Ink.shorts.paint(page, gloss: 0.10, light: 0.72), rows: 4, sides: 48) { v, u in
                let lift = 0.0013 * sin(v * .pi)
                return seat(mixf(0.037, 0.027, v), u * 2 * Float.pi, out: 0.0008 + lift)
            }
        }
        for near in [true, false] {
            // The four upper rings are the four hip frames. Subdividing
            // between different rigid frames would make a stepped fold;
            // connecting the rings interpolates one continuous cloth skin.
            // The rest of the leg is finer, in the same surface, so that
            // the shading runs on across the change of spacing.
            let top = 3, below = 44
            func height(_ v: Float) -> Float {
                let row = v * Float(top + below)
                return row <= Float(top) ? mixf(-0.026, 0.052, row / Float(top))
                    : mixf(0.052, 0.238, (row - Float(top)) / Float(below))
            }
            let first = mesh.vertices.count
            FootballMaterials.surface(&mesh, near ? .thighL : .thighR, fabric(page, .trousers),
                rows: top + below, sides: 40, texture: { v, u in
                    FootballMaterials.uv(.trousers, UV(u, (height(v) + 0.026) / 0.267))
                }) { v, u in
                    trouserPoint(height(v), u * 2 * .pi, side: near ? 1 : -1)
                }
            // Each pad sits in a stitched pocket; its seam shows as a soft
            // dark line round the plate, as on game pants.
            for k in first..<mesh.vertices.count {
                let j = (k - first) / 41, i = (k - first) % 41
                let a = Float(i % 40) / 40 * 2 * .pi
                mesh.vertices[k].normal.w *= 1 - 0.15 * padSeam(height(Float(j) / Float(top + below)), a)
            }
        }
    }

    /// Where `thighPoint` raises its thigh and knee plates, 1 on the edge
    /// of either and 0 well inside or outside it.
    private func padSeam(_ y: Float, _ a: Float) -> Float {
        func window(_ x: Float, _ a: Float, _ b: Float, _ c: Float, _ d: Float) -> Float {
            ease((x - a) / (b - a)) * (1 - ease((x - c) / (d - c)))
        }
        let turn = atan2(sin(a), cos(a))
        let plate = window(y, 0.040, 0.062, 0.150, 0.170) * window(turn, -1.05, -0.78, 0.78, 1.05)
        let knee = window(y, 0.196, 0.214, 0.252, 0.27) * window(turn, -1.15, -0.8, 0.8, 1.15)
        return pow(max(4 * plate * (1 - plate), 4 * knee * (1 - knee)), 2.5)
    }

    private func material(_ vertex: inout MeshPoint, _ ink: Ink, _ mesh: Skin, _ page: Int) {
        let kind: FootballMaterials.Kind?
        switch ink {
        case .navy: kind = .jersey
        case .shorts: kind = .trousers
        case .skin: kind = .skin
        case .socks: kind = .sock
        case .white: kind = .whiteCloth
        case .rubber: kind = .rubber
        case .leather: kind = .leather
        case .glove: kind = .glove
        default: kind = nil
        }
        if let kind {
            let point = vertex.point
            let u = 0.5 + atan2(point.z, point.x) / (2 * .pi)
            let v = sat(0.1 - point.y / 0.35)
            let p = mesh[page + 4].tex(FootballMaterials.uv(kind, UV(u, v)))
            let cloth = [.jersey, .trousers, .sock, .whiteCloth].contains(kind)
            vertex.uv = V4(p.x, p.y, cloth ? Paint.Material.woven.rawValue : kind == .skin ? Paint.Material.skin.rawValue : -1,
                           sheen(kind))
            vertex.normal.w = 1
            return
        }
        let shade = sat(0.5 - 0.46 * vertex.normal.y)
        let p = mesh[page].tex(UV((Float(ink.rawValue) + 0.5) / Float(Ink.allCases.count), 0.06 + 0.88 * shade))
        vertex.uv = V4(p.x, p.y, -1, ink == .rubber ? 0.12 : 0)
        vertex.normal.w = 1
    }

    /// How much each cloth shines. Spandex trousers catch a long highlight
    /// down each thigh; a mesh jersey only a little; cotton hardly at all.
    /// Anything from 0.32 up is drawn without the photographed fold relief:
    /// on a white or pale jersey those folds print as grey smudges, where
    /// game photographs show clean cloth with a soft sheen.
    private func sheen(_ kind: FootballMaterials.Kind) -> Float {
        switch kind {
        case .trousers: 0.33
        case .jersey: paleShirt ? 0.33 : 0.22
        case .sock: 0.08
        case .skin: 0.26
        case .rubber, .glove: 0.12
        case .leather: 0.18
        default: 0.025
        }
    }

    private func fabric(_ page: Int, _ kind: FootballMaterials.Kind, gloss: Float? = nil) -> Paint {
        let uv = FootballMaterials.uv(kind, UV(repeating: 0.5))
        let paint = Paint(page + 4, uv.x, uv.y, gloss: gloss ?? sheen(kind))
        if kind == .skin { return paint.finished(.skin) }
        return [.jersey, .trousers, .sock, .whiteCloth].contains(kind) ? paint.finished(.woven) : paint
    }

    private func textureInk(_ mesh: inout Skin, from first: Int, _ ink: Ink, _ page: Int) {
        let sheet = mesh[page]
        for i in first..<mesh.vertices.count {
            let column = Int((mesh.vertices[i].uv.x - sheet.uvOrigin.x) / sheet.uvScale.x * Float(Ink.allCases.count))
            guard column == ink.rawValue else { continue }
            var vertex = mesh.vertices[i]
            material(&vertex, ink, mesh, page)
            mesh.vertices[i] = vertex
        }
    }

    private func contour(_ x: Float, _ keys: [(Float, Float)]) -> Float {
        guard let first = keys.first, let last = keys.last else { return 0 }
        if x <= first.0 { return first.1 }
        if x >= last.0 { return last.1 }
        for i in 1..<keys.count where x <= keys[i].0 {
            return mixf(keys[i - 1].1, keys[i].1, ease((x - keys[i - 1].0) / (keys[i].0 - keys[i - 1].0)))
        }
        return last.1
    }

    private func segment(_ mesh: inout Skin, _ bone: Bone, _ page: Int, _ kind: FootballMaterials.Kind,
                         profile: [(Float, Float)], depth: Float = 1, muscle: Float = 0) {
        let first = profile.first!.0, last = profile.last!.0
        FootballMaterials.surface(&mesh, bone, fabric(page, kind),
                                  rows: 32, sides: 32, material: kind) { v, u in
            let y = mixf(first, last, v), a = u * 2 * .pi
            let radius = contour(y, profile)
            let belly = sin(v * .pi)
            let anatomical = 1 + muscle * belly * (0.6 * cos(a) + 0.25 * cos(2 * a))
            let fold = kind == .jersey ? 0.0005 * sin(a * 5 + y * 190) * belly : 0
            return V((radius * anatomical + fold) * cos(a), -y,
                     (radius * (1 - muscle * 0.15 * belly) + fold) * depth * sin(a))
        }
    }

    /// Every replacement uses the rig's original joint origin and segment
    /// length. Contact, fingers, carrying and the aimed pass keep their IK.
    private func anatomy(_ mesh: inout Skin, _ page: Int) {
        for near in [false, true] {
            let upper: Bone = near ? .armL : .armR, lower: Bone = near ? .elbowL : .elbowR
            let pad: Bone = near ? .wristL : .wristR
            // A short sleeve, tight under the pad, and a strong bare arm.
            segment(&mesh, upper, page, .jersey, profile: Sleeve.profile, depth: 1.02)
            bareArm(&mesh, page, near: near)
            FootballMaterials.surface(&mesh, pad, fabric(page, .jersey), rows: 36, sides: 48, material: .jersey) { v, u in
                let phi = (v - 0.5) * .pi, a = u * 2 * .pi
                return Pad.point(V(cos(a) * cos(phi), sin(phi), sin(a) * cos(phi)), side: near ? 1 : -1)
            }
            // A double-stitched sleeve hem. Shoulder printing and seams
            // live on the cap itself, without a separate hovering tube.
            let hem = contour(Sleeve.hem, Sleeve.profile)
            shaded(&mesh, page, depth: 0.45) { m in
                m.lathe(upper, Ink.navy.paint(page), rot: rx(.pi),
                        profile: [(Sleeve.hem - 0.005, hem - 0.0045), (Sleeve.hem - 0.001, hem - 0.0043),
                                  (Sleeve.hem + 0.001, hem - 0.0062)],
                        squash: 1.02, sides: 32)
            }

            let calf: Bone = near ? .calfL : .calfR
            // The trousers close over the knee pad and end under it. A
            // rounded knee keeps the leg whole when it folds.
            // The knee pad: a broad oval plate over the kneecap.
            func kneePlate(_ y: Float, _ a: Float) -> Float {
                let turn = atan2(sin(a), cos(a))
                return ease((y + 0.05) / 0.02) * (1 - ease((y - 0.016) / 0.018))
                    * ease((turn + 1.15) / 0.35) * (1 - ease((turn - 0.8) / 0.35))
            }
            let firstCalf = mesh.vertices.count
            FootballMaterials.surface(&mesh, calf, fabric(page, .trousers), rows: 24, sides: 36, material: .trousers) { v, u in
                let y = mixf(-0.034, 0.040, v), a = u * 2 * Float.pi
                let r = AthleteTailoring.profile([(-0.034, 0.004), (-0.027, 0.024), (-0.012, 0.0372), (0.006, 0.0398),
                                                  (0.022, 0.0384), (0.034, 0.0364), (0.040, 0.0348)], y)
                let pad = 0.0052 * kneePlate(y, a) * (0.75 + 0.25 * cos(a))
                return V((r + pad) * cos(a), -y, (r + 0.3 * pad) * 0.93 * sin(a))
            }
            for k in firstCalf..<mesh.vertices.count {
                let j = (k - firstCalf) / 37, i = (k - firstCalf) % 37
                let w = kneePlate(mixf(-0.034, 0.040, Float(j) / 24), Float(i % 36) / 36 * 2 * .pi)
                mesh.vertices[k].normal.w *= 1 - 0.15 * pow(4 * w * (1 - w), 2.5)
            }
            segment(&mesh, calf, page, .sock,
                    profile: [(0.030, 0.0322), (0.050, 0.0345), (0.076, 0.0356), (0.102, 0.0336),
                              (0.135, 0.0283), (0.163, 0.0246)], depth: 0.94, muscle: -0.13)
            segment(&mesh, calf, page, .whiteCloth,
                    profile: [(0.161, 0.0246), (0.181, 0.0229), (0.211, 0.0218), (0.239, 0.0215)], depth: 0.94)
            cleat(&mesh, near ? .footL : .footR, page)
        }
    }

    /// One bare arm from under the sleeve to the wristband, as a single
    /// surface: biceps and triceps, the bony elbow, and a forearm whose
    /// muscle near the elbow is broad across and whose wrist is broad from
    /// thumb to little finger. Rows round the elbow hang on its three ring
    /// joints, so the arm bends without a seam. Creases and the shadow
    /// under the sleeve are a little darker.
    private func bareArm(_ mesh: inout Skin, _ page: Int, near: Bool) {
        let upper: Bone = near ? .armL : .armR, lower: Bone = near ? .elbowL : .elbowR
        let rings = near ? Spare.elbowL : Spare.elbowR
        let side: Float = near ? 1 : -1, elbow: Float = 0.166, sides = 40
        func joint(_ s: Float) -> (Bone, Float) {
            if s <= 0.1435 { return (upper, 0) }
            if s <= 0.1585 { return (rings[0], 0.151) }
            if s <= 0.1735 { return (rings[1], elbow) }
            if s <= 0.1885 { return (rings[2], 0.181) }
            return (lower, elbow)
        }
        // Front to back, then across, along the arm. Measured against the
        // pads in frontal game photographs: a running back's upper arm is
        // about a sixth of the pad width across, his wrist under a tenth.
        // A quarterback's forearm is as broad below the elbow as his upper
        // arm: the muscle there is a clear belly, not a taper.
        let deep: [(Float, Float)] = [(0.062, 0.0382), (0.092, 0.0390), (0.118, 0.0366), (0.142, 0.0310), (0.166, 0.0262),
            (0.190, 0.0284), (0.215, 0.0300), (0.245, 0.0281), (0.275, 0.0244), (0.300, 0.0212), (0.320, 0.0194), (0.336, 0.0186)]
        let wide: [(Float, Float)] = [(0.062, 0.0360), (0.092, 0.0350), (0.118, 0.0330), (0.142, 0.0301), (0.166, 0.0306),
            (0.190, 0.0324), (0.215, 0.0318), (0.245, 0.0275), (0.275, 0.0225), (0.300, 0.0188), (0.320, 0.0172), (0.336, 0.0166)]
        func window(_ s: Float, _ a: Float, _ b: Float, _ c: Float, _ d: Float) -> Float {
            ease((s - a) / (b - a)) * (1 - ease((s - c) / (d - c)))
        }
        func shape(_ s: Float, _ a: Float) -> (p: V, dark: Float) {
            func lobe(_ toward: Float, _ power: Float) -> Float { pow(max(0, cos(a - toward)), power) }
            let bump = AthleteTailoring.bump
            var d: Float = 0
            d += 0.0046 * bump(s - 0.104, 0.030) * lobe(0, 2)
            d += 0.0034 * bump(s - 0.088, 0.030) * lobe(side * (.pi - 0.45), 2)
            d += 0.0024 * bump(s - 0.080, 0.026) * lobe(-side * (.pi - 0.6), 2)
            d -= 0.0020 * bump(s - 0.146, 0.016) * lobe(.pi, 3)
            let lateralGroove = bump(s - 0.120, 0.020) * lobe(side * 1.75, 6)
            let medialGroove = bump(s - 0.112, 0.030) * lobe(-side * 1.6, 6)
            d -= 0.0014 * lateralGroove + 0.0016 * medialGroove
            let point = bump(s - 0.170, 0.010) * lobe(.pi, 6)
            d += 0.0026 * point
            d += 0.0018 * bump(s - 0.160, 0.010) * lobe(-side * 1.75, 6)
            let fossa = bump(s - 0.172, 0.011) * lobe(-side * 0.2, 3)
            d -= 0.0022 * fossa
            // The muscle on the thumb side starts above the elbow.
            d += 0.0042 * window(s, 0.130, 0.190, 0.205, 0.285) * lobe(side * 0.85, 2)
            d += 0.0029 * window(s, 0.165, 0.215, 0.225, 0.300) * lobe(-side * 0.95, 2)
            // Inside the sleeve the arm stays clear of the cloth.
            d *= ease((s - 0.081) / 0.014)
            let close = s > 0.336 ? mixf(1, 0.45, ease((s - 0.336) / 0.006)) : 1
            let p = V((contour(s, deep) + d) * cos(a) * close, -s, (contour(s, wide) + d) * sin(a) * close)
            // Skin is not one flat colour: the inside of the arm is paler,
            // the outside of the forearm more weathered, the elbow rougher.
            let inner = lobe(-side * .pi / 2, 1.5), outer = lobe(side * .pi / 2, 1.5) * ease((s - 0.17) / 0.04)
            let dark = 0.6 * (1 - ease((s - 0.080) / 0.010)) + 0.5 * (lateralGroove + medialGroove) + 0.6 * fossa
                + 0.4 * ease((s - 0.308) / 0.012) + 0.22 * outer + 0.35 * point - 0.16 * inner
            return (p, min(1, max(-0.2, dark)))
        }
        var rows = [Float]()
        var s: Float = 0.062
        while s < 0.3355 { rows.append(s); s += 0.0042 }
        rows += [0.336, 0.3395, 0.342]
        let columns = sides + 1
        var grid = [(p: V, dark: Float)]()
        for s in rows { for i in 0...sides { grid.append(shape(s, Float(i % sides) / Float(sides) * 2 * .pi)) } }
        let first = UInt32(mesh.vertices.count), paint = fabric(page, .skin)
        for (j, s) in rows.enumerated() {
            let (bone, origin) = joint(s)
            var points = [(p: V, n: V, uv: UV?)]()
            for i in 0...sides {
                let left = i == 0 ? sides - 1 : i - 1, right = i == sides ? 1 : i + 1
                let du = grid[j * columns + right].p - grid[j * columns + left].p
                let dv = grid[min(rows.count - 1, j + 1) * columns + i].p - grid[max(0, j - 1) * columns + i].p
                let q = grid[j * columns + i]
                points.append((q.p + V(0, origin, 0), simd_cross(du, dv),
                               FootballMaterials.uv(.skin, UV(Float(i) / Float(sides), (s - 0.062) / 0.28))))
            }
            let start = mesh.vertices.count
            mesh.add(bone, paint, points: points, triangles: [])
            for i in 0...sides { mesh.vertices[start + i].normal.w *= 1 - 0.30 * grid[j * columns + i].dark }
        }
        for j in 0..<(rows.count - 1) { for i in 0..<sides {
            let a = first + UInt32(j * columns + i), b = a + 1, c = a + UInt32(columns), e = c + 1
            mesh.indices += [a, b, c, b, e, c]
        } }
    }

    private func cleat(_ mesh: inout Skin, _ bone: Bone, _ page: Int) {
        let firstVertex = mesh.vertices.count
        // A mid-cut cleat as worn in game photographs: a firm heel counter
        // rising to a padded collar round the ankle, a laced instep and a
        // full, rounded toe box with a little spring, on a thin plate.
        let top: [(Float, Float)] = [(-0.047, -0.040), (-0.043, -0.014), (-0.033, 0.006), (-0.014, 0.015),
                                     (0.012, 0.012), (0.034, -0.004), (0.066, -0.0235), (0.102, -0.0345),
                                     (0.138, -0.0405), (0.160, -0.0440), (0.174, -0.0480), (0.182, -0.0530),
                                     (0.186, -0.0625)]
        let widths: [(Float, Float)] = [(-0.047, 0.005), (-0.042, 0.021), (-0.024, 0.028), (0.0, 0.030),
                                        (0.03, 0.032), (0.07, 0.036), (0.11, 0.0385), (0.145, 0.0355),
                                        (0.168, 0.027), (0.180, 0.017), (0.186, 0.004)]
        func under(_ x: Float) -> Float { -0.072 + 0.006 * ease((x - 0.11) / 0.076) }
        func power(_ v: Float, _ e: Float) -> Float { v < 0 ? -pow(-v, e) : pow(v, e) }
        // Round over the foot, nearly flat where it meets the plate.
        func upper(_ x: Float, _ a: Float, out: Float = 0) -> V {
            let high = contour(x, top) + out, low = under(x), c = cos(a), s = sin(a)
            let y = (high + low) / 2 + (high - low) / 2 * (c >= 0 ? c : power(c, 0.5))
            return V(x, y, (contour(x, widths) + out) * (c >= 0 ? s : power(s, 0.42)))
        }
        FootballMaterials.surface(&mesh, bone, fabric(page, .glove, gloss: 0.14), rows: 44, sides: 36, material: .glove) { v, u in
            upper(mixf(-0.047, 0.186, v), u * 2 * .pi)
        }
        shaded(&mesh, page, depth: 0.4) { m in
            let rubber = Ink.rubber.paint(page, gloss: 0.18)
            FootballMaterials.surface(&m, bone, rubber, rows: 40, sides: 20) { v, u in
                let x = mixf(-0.049, 0.188, v), a = u * 2 * .pi
                let w = contour(min(0.186, max(-0.047, x)), widths) * 0.97
                return V(x, under(x) - 0.0016 + 0.0026 * power(cos(a), 0.6), w * power(sin(a), 0.45))
            }
            // One line of the team's second colour above the plate.
            for side: Float in [-1, 1] {
                let line = (0...22).map { i -> V in
                    let x = mixf(-0.040, 0.176, Float(i) / 22)
                    return V(x, under(x) + 0.0085, side * (contour(x, widths) * 0.985 + 0.0004))
                }
                tube(&m, bone, Ink.trim.paint(page), through: line, radius: 0.0016, sides: 6)
            }
            // The heel counter: a small moulded cup, a shade greyer and
            // shinier than the upper, and the padded collar round the ankle
            // in the upper's own colour.
            sheet(&m, bone, Ink.glove.paint(page, gloss: 0.34, light: 0.9), rows: 10, columns: 24,
                  outward: { p in V(p.x + 0.02, p.y + 0.03, p.z) }) { v, u in
                let x = mixf(-0.0476, -0.024, v)
                let reach = mixf(0.30, 0.0, ease((x + 0.043) / 0.019))
                return upper(x, mixf(.pi / 2 - reach, 1.5 * .pi + reach, u), out: 0.0006)
            }
            let collar = (0...32).map { i -> V in
                let a = Float(i) / 32 * 2 * .pi
                let x = -0.013 + 0.023 * cos(a)
                return V(x, contour(x, top) - 0.0032 + 0.0012 * cos(a), 0.0250 * sin(a))
            }
            tube(&m, bone, Ink.glove.paint(page, gloss: 0.1, light: 0.94), through: collar, radius: 0.0029, sides: 8)
            // The tongue stands a little proud, and the laces cross it.
            let tongue = (0...10).map { i -> V in
                let x = mixf(0.004, 0.074, Float(i) / 10)
                return V(x, contour(x, top) + 0.0012, 0)
            }
            tube(&m, bone, Ink.glove.paint(page), through: tongue, radius: 0.0052, sides: 8)
            for i in 0..<5 {
                let x = 0.018 + Float(i) * 0.0125, y = contour(x, top) + 0.0048
                let reach = contour(x, widths) * 0.50
                tube(&m, bone, Ink.lace.paint(page), through: [V(x - 0.004, y - 0.004, -reach), V(x, y, 0),
                     V(x + 0.004, y - 0.004, reach)], radius: 0.0014, sides: 6)
            }
            // Studs finish at the original contact plane used by the rig.
            for x: Float in [-0.020, 0.036, 0.108, 0.150] {
                for side: Float in [-1, 1] {
                    let from = under(x) - 0.0038, to: Float = -0.081
                    m.ball(bone, rubber, at: V(x, (from + to) / 2, side * contour(x, widths) * 0.62),
                           radii: V(0.0055, (from - to) / 2 + 0.0008, 0.0046), rings: 5, sides: 8)
                }
            }
        }
        // Keep an adult athlete's shoe proportions. The sole remains on
        // y = -0.081 and still includes the rig's toe-roll contact point.
        var bounds = Region()
        for i in firstVertex..<mesh.vertices.count {
            mesh.vertices[i].point.x *= 0.70
            mesh.vertices[i].point.z *= 0.80
            let n = mesh.vertices[i].normal
            let normal = simd_normalize(V(n.x / 0.70, n.y, n.z / 0.80))
            mesh.vertices[i].normal = V4(normal, n.w)
            let p = mesh.vertices[i].point
            bounds.add(V(p.x, p.y, p.z))
        }
        mesh.regions[bone.rawValue] = bounds
    }

    /// Repaint the measured limbs too. Sampling their original photographs
    /// would leave blue sleeves, white trousers and brown skin in away kits.
    private func recolorRig(_ mesh: inout Skin, _ page: Int) {
        var materials = [Ink]()
        materials.reserveCapacity(mesh.vertices.count)
        for i in mesh.vertices.indices {
            var vertex = mesh.vertices[i]
            let bone = Bone(rawValue: Int(vertex.point.w)) ?? .trunk
            let ink: Ink
            switch bone {
            case .neck, .elbowL, .elbowR: ink = .skin
            case .armL, .armR:
                ink = vertex.point.y < -0.104 ? .skin : .navy
            case .wristL, .wristR: ink = .navy
            case .pelvis: ink = vertex.point.y > 0.027 ? .navy : .shorts
            case .thighL, .thighR: ink = .shorts
            case .calfL, .calfR: ink = vertex.point.y < -0.16 ? .white : .socks
            case .footL, .footR: ink = vertex.point.y < -0.052 ? .rubber : .white
            default: ink = .navy
            }
            materials.append(ink)
            material(&vertex, ink, mesh, page)
            mesh.vertices[i] = vertex
        }
        // Clip triangles at the actual cloth edge. This keeps sleeves and
        // sock cuffs smooth and prevents interpolation across atlas columns.
        let originalIndices = mesh.indices
        var indices = [UInt32]()
        indices.reserveCapacity(originalIndices.count)
        func clipped(_ polygon: [MeshPoint], at cut: Float, above: Bool) -> [MeshPoint] {
            var result = [MeshPoint]()
            guard var previous = polygon.last else { return [] }
            var wasInside = above ? previous.point.y >= cut : previous.point.y <= cut
            for current in polygon {
                let inside = above ? current.point.y >= cut : current.point.y <= cut
                if inside != wasInside {
                    let t = (cut - previous.point.y) / (current.point.y - previous.point.y)
                    var edge = previous
                    edge.point += (current.point - previous.point) * t
                    edge.normal += (current.normal - previous.normal) * t
                    result.append(edge)
                }
                if inside { result.append(current) }
                previous = current
                wasInside = inside
            }
            return result
        }
        for start in stride(from: 0, to: originalIndices.count, by: 3) {
            let ids = (0..<3).map { Int(originalIndices[start + $0]) }
            let inks = ids.map { materials[$0] }
            guard inks[0] != inks[1] || inks[0] != inks[2] else {
                indices.append(contentsOf: ids.map(UInt32.init))
                continue
            }
            let face = ids.map { mesh.vertices[$0] }
            let bone = Bone(rawValue: Int(face[0].point.w)) ?? .trunk
            let cut: Float
            let lower: Ink, upper: Ink
            switch bone {
            case .armL, .armR: cut = -0.104; lower = .skin; upper = .navy
            case .pelvis: cut = 0.027; lower = .shorts; upper = .navy
            case .calfL, .calfR: cut = -0.16; lower = .white; upper = .socks
            case .footL, .footR: cut = -0.052; lower = .rubber; upper = .white
            default:
                indices.append(contentsOf: ids.map(UInt32.init))
                continue
            }
            for (above, ink) in [(false, lower), (true, upper)] {
                let polygon = clipped(face, at: cut, above: above)
                guard polygon.count >= 3 else { continue }
                let base = UInt32(mesh.vertices.count)
                for var vertex in polygon {
                    material(&vertex, ink, mesh, page)
                    mesh.vertices.append(vertex)
                }
                for corner in 1..<(polygon.count - 1) {
                    indices += [base, base + UInt32(corner), base + UInt32(corner + 1)]
                }
            }
        }
        mesh.indices = indices
    }

    /// The front and back have the same original block number. Duplicate
    /// triangle corners at material boundaries so atlas interpolation never
    /// drags a stripe of another material across the side seam.
    private func jerseySurfaces(_ mesh: inout Skin, _ page: Int, firstVertex: Int, firstIndex: Int) {
        let vertices = Array(mesh.vertices[firstVertex...])
        let triangles = Array(mesh.indices[firstIndex...])
        let bounds = mesh.regions[Bone.trunk.rawValue]
        let height = max(0.001, bounds.max.y - bounds.min.y)
        mesh.vertices.removeSubrange(firstVertex...)
        mesh.indices.removeSubrange(firstIndex...)
        for start in stride(from: 0, to: triangles.count, by: 3) {
            let face = (0..<3).map { vertices[Int(triangles[start + $0]) - firstVertex] }
            let facing = face.reduce(Float(0)) { $0 + $1.normal.x } / 3
            for var vertex in face {
                let gain = vertex.normal.w
                defer {
                    mesh.indices.append(UInt32(mesh.vertices.count))
                    vertex.normal.w *= gain
                    mesh.vertices.append(vertex)
                }
                if abs(facing) > 0.48 {
                    let u = 0.5 - vertex.point.z / 0.252 * (facing > 0 ? 1 : -1)
                    // The open collar is printed on the front only.
                    let v = max((bounds.max.y - vertex.point.y) / height, facing > 0 ? 0 : 0.105)
                    let uv = mesh[page + 2].tex(UV(sat(u), sat(v)))
                    vertex.uv = V4(uv.x, uv.y, Paint.Material.woven.rawValue, sheen(.jersey))
                    vertex.normal.w = 1
                } else {
                    material(&vertex, .navy, mesh, page)
                }
            }
        }
    }

    private func shoulderNumbers(_ mesh: inout Skin, _ page: Int) {
        // Print directly into the existing cap's triangles. There is no
        // second shell, card edge or depth gap to reveal when it turns.
        let cloth = mesh[page + 4], patch = mesh[page + 3]
        let original = mesh.indices
        var indices = [UInt32]()
        indices.reserveCapacity(original.count)
        for i in stride(from: 0, to: original.count, by: 3) {
            let ids = Array(original[i..<(i + 3)])
            let face = ids.map { mesh.vertices[Int($0)] }
            let bone = Int(face[0].point.w)
            guard bone == Bone.wristL.rawValue || bone == Bone.wristR.rawValue else { indices += ids; continue }
            let side: Float = bone == Bone.wristL.rawValue ? 1 : -1
            let plain = face.allSatisfy {
                let u = ($0.uv.x - cloth.uvOrigin.x) / cloth.uvScale.x
                let v = ($0.uv.y - cloth.uvOrigin.y) / cloth.uvScale.y
                return u >= 0 && u < 1 / Float(FootballMaterials.Kind.allCases.count) && v >= 0 && v <= 1
            }
            // Only the face that looks out to the side carries the number.
            guard plain, face.allSatisfy({ $0.normal.z * side > 0.62 }) else { indices += ids; continue }
            for var vertex in face {
                let uv = patch.tex(UV(sat(0.5 + side * (vertex.point.x - Pad.centre(side).x) / 0.094),
                                      sat(0.5 - (vertex.point.y + 0.004) / 0.060)))
                vertex.uv = V4(uv.x, uv.y, -1, 0.025)
                indices.append(UInt32(mesh.vertices.count)); mesh.vertices.append(vertex)
            }
        }
        mesh.indices = indices
    }

    private func uniformDetails(_ mesh: inout Skin, _ page: Int) {
        shaded(&mesh, page, depth: 0.7) { m in
            for near in [false, true] {
                let side: Float = near ? 1 : -1
                let upper: Bone = near ? .armL : .armR
                let pad: Bone = near ? .wristL : .wristR
                let inks = sleeveBands
                if ["ind", "nyj", "ne"].contains(teamCode) {
                    // These stripes run across the shoulder cap, rather
                    // than ringing the sleeve like Green Bay's cuffs.
                    for (i, ink) in inks.enumerated() {
                        let b = 0.28 + Float(i) * 0.20
                        dome(&m, pad, ink.paint(page), side: side, out: 0.0007,
                             across: (side > 0 ? b : -b - 0.105)...(side > 0 ? b + 0.105 : -b), rows: 4, columns: 36
                        ) { _ in (0.05, 3.1) }
                    }
                } else {
                    let step: Float = inks.count > 3 ? 0.008 : 0.012
                    let width: Float = inks.count > 3 ? 0.0052 : 0.007
                    for (i, ink) in inks.enumerated() {
                        let y = 0.056 + (Float(i) - Float(inks.count - 1) / 2) * step
                        let r = contour(y, Sleeve.profile) + 0.0011
                        m.lathe(upper, ink.paint(page), rot: rx(.pi),
                                profile: [(y - width / 2, r), (y + width / 2, r - 0.0005)], squash: 1.02, sides: 22)
                    }
                }
                let stripes = bands(pantsBands, width: pantsBands.count == 1 ? 0.28 : 0.095)
                for band in stripes {
                    pantStripe(&m, near ? .thighL : .thighR, band.ink.paint(page), side: side, across: band.from...band.to)
                }
                if teamCode == "cin" {
                    for a: Float in [0.65, 1.45, 2.25] {
                        dome(&m, pad, (kit.away ? Ink.black : .trim).paint(page), side: side, out: 0.0007,
                             across: (side > 0 ? 0.12 : -1.3)...(side > 0 ? 1.3 : -0.12),
                             rows: 10, columns: 3) { b in
                            let taper = max(0.015, 0.12 * (1 - abs(b) / 1.4))
                            let turn = a + 0.20 * abs(b)
                            return (turn - taper, turn + taper)
                        }
                    }
                }
            }
        }
    }

    /// A stripe follows the rounded outside of a padded trouser leg; it
    /// remains attached through knee bends instead of floating on a card.
    private func pantStripe(_ mesh: inout Skin, _ bone: Bone, _ paint: Paint, side: Float, across: ClosedRange<Float>) {
        let cuts: [Float] = [0.026, 0.052] + (1...30).map { mixf(0.052, 0.229, Float($0) / 30) }
        let rows = cuts.count - 1, columns = 4
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        for j in 0...rows {
            let y = cuts[j]
            for i in 0...columns {
                let a = mixf(across.lowerBound, across.upperBound, Float(i) / Float(columns))
                let angle = atan2(side * cos(a), sin(a))
                points.append((trouserPoint(y, angle, side: side, out: 0.00045), V(sin(a), 0, side * cos(a) / 0.885), nil))
                if j < rows, i < columns {
                    let q = UInt32(j * (columns + 1) + i), n = UInt32(columns + 1)
                    triangles += [q, q + 1, q + n, q + 1, q + n + 1, q + n]
                }
            }
        }
        mesh.add(bone, paint, points: points, triangles: triangles)
    }

    /// What a turn brings out.
    private func props(_ mesh: inout Skin, _ page: Int) {
        shaded(&mesh, page, depth: 0.8) { m in
            // A squeeze bottle, its spout at the top.
            m.lathe(
                Spare.bottle, Ink.bottle.paint(page, gloss: 0.35),
                profile: [(-0.06, 0.0001), (-0.058, 0.021), (0.02, 0.022), (0.035, 0.017), (0.04, 0.0185)], sides: 10)
            m.lathe(
                Spare.bottle, Ink.cap.paint(page, gloss: 0.3),
                profile: [(0.04, 0.0195), (0.056, 0.0185), (0.062, 0.008), (0.088, 0.0055), (0.092, 0.0001)], sides: 10)
            for bone in Spare.dust {
                m.ball(bone, Ink.dust.paint(page), radii: V(0.042, 0.03, 0.042), rings: 5, sides: 8)
            }
        }
        for bone in Spare.drops {
            mesh.lathe(
                bone, Ink.water.paint(page, glow: 0.45),
                profile: [(-0.016, 0.0001), (-0.008, 0.008), (0.004, 0.0085), (0.014, 0.004), (0.02, 0.0001)], sides: 6)
        }
        mesh.card(Spare.burst, page: page + 1, size: UV(0.26, 0.26), glow: 0.6)
        // What goes behind the raised finger, so that a white glove shows on a white page.
        let dark = Ink.bar.paint(page)
        mesh.ball(Spare.rim[0], dark, at: V(0, -0.03, 0), radii: V(0.0335, 0.037, 0.005), rings: 5, sides: 12)
        mesh.rod(Spare.rim[1], dark, from: V(0, 0.004, 0), to: V(0, -0.047, 0), radius: 0.0128, squash: 0.45, sides: 8)
    }

    private func helmet(_ mesh: inout Skin, _ page: Int) {
        let shape = FootballHelmetShape()
        let metallic = ["car", "dal", "det", "lv", "ne", "no", "sf", "tb"].contains(teamCode)
        // A lacquered shell: in game photographs it carries a small, hard
        // window highlight and a clear reflection along its crown. Metallic
        // paint is the same lacquer over a deeper flake, so its body reads
        // darker than the colour chip and its highlights stand out.
        let gloss: Float = teamCode == "min" ? 0.24 : metallic ? 0.92 : 0.86
        let shell = Ink.gold.paint(page, gloss: gloss, light: metallic ? 0.93 : 1).finished(.enamel)
        let lining = fabric(page, .lining, gloss: 0.04).finished(.rubber)
        let mask = maskInk.paint(page, gloss: maskInk == .silver ? 0.34 : 0.30)
            .finished(maskInk == .silver ? .metal : .enamel)
        helmetFace(&mesh, page)
        shaded(&mesh, page, depth: 0.82, light: simd_normalize(V(0.3, 0.95, 0))) { m in
            shape.shell(&m, lining, inner: true)
            shape.shell(&m, shell)
            // Stripes lie under the same clear coat as the shell.
            for (from, to, ink) in helmetBands {
                shape.patch(&m, ink.paint(page, gloss: gloss).finished(.enamel), rows: 4, columns: 56,
                            offset: 0.00024, clipped: true) { v, u in
                    var q = shape.profileCoordinate(mixf(Helmet.brow + 0.03, 3.95, u), mixf(from, to, v))
                    q.y = max(q.y, shape.lower(q.x))
                    return q
                }
            }
        }
        // A rolled rubber edge reveals the shell's thickness at the open face
        // and the cut-up nape. The liner and face sit immediately behind it.
        let rim = (0...192).map { i -> V in
            let theta = (Float(i) / 192 - 0.5) * 2 * Float.pi
            return shape.point(theta, shape.lower(theta), offset: -0.0006)
        }
        tube(&mesh, .head, lining, through: rim, radius: 0.0015, sides: 7)
        for rear in [false, true] {
            shape.patch(&mesh, Ink.white.paint(page, gloss: 0.12).finished(.rubber), rows: 5, columns: 28,
                        offset: 0.00065) { v, u in
                let theta = (rear ? Float.pi : 0) + (u - 0.5) * (rear ? 0.72 : 0.65)
                let wrapped = atan2(sin(theta), cos(theta))
                return UV(wrapped, shape.lower(wrapped) + 0.013 + 0.061 * v)
            }
        }
        helmetHardware(&mesh, page)
        helmetDetails(&mesh, page)

        // A light, open cage leaves the eyes and nose visible. Its coated
        // rods terminate at the actual side clamps, rather than in midair.
        func hoop(_ y: Float, _ reach: Float, _ back: Float, _ wide: Float) -> [V] {
            (0...40).map { i in
                let a = (Float(i) / 40 - 0.5) * Float.pi
                return V(back + (reach - back) * cos(a), y + 0.0015 * cos(a), wide * sin(a))
            }
        }
        let hoops = [hoop(0.029, 0.132, 0.041, 0.078), hoop(-0.007, 0.129, 0.036, 0.076),
                     hoop(-0.024, 0.117, 0.035, 0.066)]
        shaded(&mesh, page, depth: 0.32) { m in
            for path in hoops { tube(&m, .head, mask, through: path, radius: 0.0033, sides: 10) }
            for i in [6, 34] { tube(&m, .head, mask, through: hoops.map { $0[i] }, radius: 0.0032, sides: 10) }
            for i in [15, 25] {
                tube(&m, .head, mask, through: [hoops[1][i], hoops[2][i]], radius: 0.0031, sides: 10)
            }
            for side: Float in [-1, 1] {
                let mount = shape.point(side * 1.10, -0.10, offset: 0.0018)
                let endpoint = hoops[0][side < 0 ? 0 : 40]
                tube(&m, .head, mask, through: [endpoint, mix3(endpoint, mount, 0.5) + V(0.004, 0, 0), mount],
                     radius: 0.0034, sides: 10)
                let brow = shape.point(side * 0.38, shape.lower(side * 0.38) + 0.025, offset: 0.0015)
                let point = hoops[0][side < 0 ? 11 : 29]
                tube(&m, .head, mask, through: [point, mix3(point, brow, 0.5) + V(0.006, 0, 0), brow],
                     radius: 0.0031, sides: 10)
            }
            // The top bar closes the cage under the brow of the shell,
            // between the two uprights, as on every game mask.
            let top = (0...24).map { i -> V in
                let theta = (Float(i) / 24 - 0.5) * 0.76
                return shape.point(theta, shape.lower(theta) + 0.025, offset: 0.0030)
            }
            tube(&m, .head, mask, through: top, radius: 0.0031, sides: 10)
        }
        // The clear forehead clip that holds the top bar to the shell.
        let clip = shape.point(0, shape.lower(0) + 0.034, offset: 0.0034)
        let facing = shape.normal(0, shape.lower(0) + 0.034)
        let across = V(0, 0, 1), along = simd_normalize(simd_cross(across, facing))
        mesh.ball(.head, Ink.silver.paint(page, gloss: 0.55, light: 0.9).finished(.enamel), at: clip,
                  radii: V(0.0068, 0.0110, 0.0024), rot: Rotation(columns: (along, across, facing)), rings: 8, sides: 14)
        chinstrap(&mesh, page)
        hair(&mesh, page)
    }

    private func helmetFace(_ mesh: inout Skin, _ page: Int) {
        let front: [(Float, Float)] = [(-0.027, 0.035), (-0.016, 0.063), (0.008, 0.078),
            (0.036, 0.080), (0.070, 0.079), (0.102, 0.060), (0.12, 0.019)]
        let back: [(Float, Float)] = [(-0.027, -0.016), (-0.008, -0.029), (0.04, -0.040), (0.10, -0.029), (0.12, 0.019)]
        let width: [(Float, Float)] = [(-0.027, 0.018), (-0.016, 0.029), (0.008, 0.043),
            (0.036, 0.050), (0.068, 0.052), (0.103, 0.045), (0.12, 0.001)]
        let firstFace = mesh.vertices.count
        // The whole opening is a little in the helmet's shade, which keeps a
        // light complexion from burning out to white on the nose and cheeks.
        let shade = 1 - 0.13 * simd_dot(tint(kit.tone.rgb), V(0.299, 0.587, 0.114))
        defer {
            // Inside the opening the brow of the shell and the jaw pads keep
            // the light off the forehead and temples; in game photographs
            // only the nose, cheekbones and mouth catch the sun.
            for i in firstFace..<mesh.vertices.count where mesh.vertices[i].point.w == Float(Bone.head.rawValue) {
                let p = mesh.vertices[i].point
                let brow = ease((p.y - 0.044) / 0.036)
                let turn = abs(atan2(p.z, p.x - 0.022))
                let temple = ease((turn - 0.80) / 0.55) * ease((p.y + 0.012) / 0.05)
                let chin = ease((-0.014 - p.y) / 0.03)
                mesh.vertices[i].normal.w *= shade * (1 - 0.34 * brow) * (1 - 0.28 * temple) * (1 - 0.20 * chin)
            }
        }
        FootballMaterials.surface(&mesh, .head, Paint(page + 5, 0.5, 0.5, gloss: 0.055).finished(.skin), rows: 72, sides: 88,
                                  texture: { v, u in UV(u, v) }) { v, u in
            // Preserve the portrait's eye, nose and lip registration while
            // modelling cheek planes, sockets and the underside of the jaw.
            let y = mixf(0.12, -0.023, v), a = (u - 0.5) * 2 * Float.pi
            let f = AthleteTailoring.profile(front, y), b = AthleteTailoring.profile(back, y)
            let eyes = exp(-pow((abs(a) - 0.411) / 0.21, 2))
            let socket = -0.0027 * exp(-pow((y - 0.057) / 0.009, 2)) * eyes
            let brow = 0.0018 * exp(-pow((y - 0.068) / 0.006, 2)) * eyes
            let cheek = 0.0021 * exp(-pow((y - 0.035) / 0.017, 2) - pow((abs(a) - 0.65) / 0.3, 2))
            let nose = 0.018 * exp(-pow((y - 0.032) / 0.012, 2) - pow(a / 0.20, 2))
            let bridge = 0.0075 * exp(-pow((y - 0.055) / 0.022, 2) - pow(a / 0.14, 2))
            let mouth = 0.0024 * exp(-pow((y - 0.009) / 0.007, 2) - pow(a / 0.33, 2))
            return V((f + b) / 2 + (f - b) / 2 * cos(a) + socket + brow + cheek + nose + bridge + mouth,
                     y, AthleteTailoring.profile(width, y) * sin(a))
        }
        // The submandibular plane turns with the head and overlaps the
        // cervical column. Looking up to follow a throw must not detach
        // the chin from the throat or reveal a flat cut across the jaw.
        FootballMaterials.surface(&mesh, .head, fabric(page, .skin, gloss: 0.045), rows: 16, sides: 40, material: .skin) { v, u in
            let a = (u - 0.5) * 2 * Float.pi, y = mixf(-0.022, -0.055, v)
            let centre = mixf(0.012, 0.002, v)
            let radius = cos(a) >= 0 ? mixf(0.031, 0.029, v) : mixf(0.026, 0.029, v)
            return V(centre + radius * cos(a), y, mixf(0.023, 0.028, v) * sin(a))
        }
        // A proper cervical taper replaces the much wider photographed
        // source shaft, which could protrude through the back of the jersey.
        let firstNeck = mesh.vertices.count
        FootballMaterials.surface(&mesh, .neck, fabric(page, .skin, gloss: 0.045), rows: 32, sides: 40, material: .skin) { v, u in
            let y = mixf(0.014, -0.113, v), a = (u - 0.5) * 2 * Float.pi
            let r = AthleteTailoring.profile([(-0.113, 0.038), (-0.08, 0.033), (-0.03, 0.030), (0.014, 0.028)], y)
            let tendon = 0.0010 * exp(-pow((abs(a) - 0.8 - 0.35 * v) / 0.23, 2)) * sin(v * .pi)
            return V((r + tendon) * cos(a), y, (r * 0.96 + tendon) * sin(a))
        }
        // Between the chin cup, the shell and the collar the throat and the
        // nape are in shade; lit, they read as a pale gap under the mask.
        for i in firstNeck..<mesh.vertices.count { mesh.vertices[i].normal.w *= 0.74 * shade }
    }

    private func helmetHardware(_ mesh: inout Skin, _ page: Int) {
        let shape = FootballHelmetShape()
        let dark = fabric(page, .lining, gloss: 0.05).finished(.rubber)
        let shell = Ink.gold.paint(page, gloss: 0.35).finished(.enamel)
        for vent in FootballHelmetShape.vents {
            // The shell itself sinks into each pocket. The dark floor and
            // the small rolled lip describe a real inset in grazing light.
            shape.patch(&mesh, dark, rows: 4, columns: 24, offset: 0.00018) { v, u in
                vent.coordinate(u, 0.05 + 0.72 * v)
            }
            let rim = (0...32).map { i -> V in
                let q = vent.coordinate(Float(i) / 32, 1.02)
                return shape.point(q.x, q.y, offset: 0.00016)
            }
            tube(&mesh, .head, shell, through: rim, radius: 0.00045, sides: 5)
        }
        for side: Float in [-1, 1] {
            let ear = UV(side * 1.60, -0.16)
            for inner in [false, true] {
                let path = (0...56).map { i -> V in
                    let a = Float(i) / 56 * 2 * Float.pi
                    let q = ear + UV(side * cos(a) * (inner ? 0.102 : 0.115), sin(a) * (inner ? 0.132 : 0.15))
                    return shape.point(q.x, q.y, offset: inner ? -0.0012 : 0.0003)
                }
                tube(&mesh, .head, inner ? dark : shell, through: path, radius: inner ? 0.0010 : 0.00125, sides: 7)
            }
            // An auricle is visible behind the ear opening, inside the
            // foam-lined port; it is not a dark disk glued onto the shell.
            let skin = fabric(page, .skin, gloss: 0.045)
            FootballMaterials.surface(&mesh, .head, skin, rows: 18, sides: 36) { v, u in
                let a = u * 2 * Float.pi, r = v
                let x = 0.004 + 0.0075 * r * cos(a)
                let y = 0.039 + 0.012 * r * sin(a)
                let helix = 0.0028 * exp(-pow((r - 0.80) / 0.12, 2))
                let hollow = 0.0017 * exp(-pow((r - 0.39) / 0.21, 2))
                return V(x, y, side * (0.062 + helix - hollow + 0.0006 * sin(a)))
            }
            mesh.ball(.head, dark, at: V(0.006, 0.037, side * 0.0622),
                      radii: V(0.0014, 0.0028, 0.00045), rings: 8, sides: 12)
            // Jaw pads nest against the cheek instead of hovering in the
            // mask opening. Their cloth covers are a quiet warm grey.
            mesh.ball(.head, dark, at: V(0.036, 0.003, side * 0.052),
                      radii: V(0.023, 0.025, 0.012), rings: 16, sides: 24)
            mesh.ball(.head, fabric(page, .whiteCloth).finished(.woven), at: V(0.043, 0.000, side * 0.050),
                      radii: V(0.016, 0.018, 0.008), rings: 14, sides: 22)
            for (theta, phi) in [(side * 1.10, Float(-0.10)), (side * 1.36, -0.40), (side * 1.25, 0.18)] {
                let normal = shape.normal(theta, phi), at = shape.point(theta, phi, offset: 0.0010)
                let tangent = simd_normalize(V(-normal.z, 0, normal.x))
                let up = simd_normalize(simd_cross(normal, tangent))
                let turn = Rotation(columns: (tangent, up, normal))
                mesh.ball(.head, dark, at: at, radii: V(0.0045, 0.0052, 0.0010), rot: turn, rings: 10, sides: 16)
                mesh.ball(.head, maskInk.paint(page, gloss: 0.24).finished(.enamel), at: at + normal * 0.0012,
                          radii: V(0.0036, 0.0041, 0.0008), rot: turn, rings: 10, sides: 16)
                mesh.ball(.head, Ink.silver.paint(page, gloss: 0.32).finished(.metal), at: at + normal * 0.0022,
                          radii: V(0.00145, 0.00145, 0.00055), rot: turn, rings: 10, sides: 14)
                tube(&mesh, .head, dark, through: [at + normal * 0.0029 - tangent * 0.0013,
                     at + normal * 0.0029 + tangent * 0.0013], radius: 0.0003, sides: 5)
            }
        }
    }

    private func chinstrap(_ mesh: inout Skin, _ page: Int) {
        let shape = FootballHelmetShape(), pad = fabric(page, .lining, gloss: 0.04).finished(.rubber)
        let white = Ink.white.paint(page, gloss: 0.08).finished(.rubber)
        // A shallow moulded cup touches the underside and sides of the chin.
        mesh.ball(.head, pad, at: V(0.079, -0.019, 0), radii: V(0.012, 0.011, 0.025), rings: 16, sides: 28)
        FootballMaterials.surface(&mesh, .head, white, rows: 12, sides: 32) { v, u in
            let a = u * 2 * Float.pi, y = mixf(-0.010, -0.031, v)
            let width = 0.025 * sin((0.18 + v * 0.68) * .pi)
            return V(0.080 + 0.010 * cos(a) * sin(v * .pi), y, width * sin(a))
        }
        for side: Float in [-1, 1] {
            let from = V(0.080, -0.019, side * 0.024)
            for upper in [false, true] {
                let q = UV(side * (upper ? 1.25 : 1.36), upper ? 0.18 : -0.40)
                let to = shape.point(q.x, q.y, offset: 0.0034)
                let path = (0...16).map { i -> V in
                    let t = Float(i) / 16
                    return mix3(from, to, t) + V(0.008, -0.003, side * 0.004) * sin(t * .pi)
                }
                FootballHelmetShape.strap(&mesh, white, through: path, width: upper ? 0.0048 : 0.0052)
            }
        }
        for side: Float in [-1, 1] {
            mesh.ball(.head, pad, at: V(0.090, -0.021, side * 0.007),
                      radii: V(0.0005, 0.0012, 0.0015), rings: 6, sides: 10)
        }
    }

    private func helmetDetails(_ mesh: inout Skin, _ page: Int) {
        let shape = FootballHelmetShape()
        if teamCode == "cin" {
            // These original tapered curves retain the tiger colour layout
            // without tracing the team's decal artwork.
            for side: Float in [-1, 1] {
                for (i, a) in [Float(0.73), 1.45, 2.20, 2.92, 3.58].enumerated() {
                    shape.patch(&mesh, Ink.black.paint(page, gloss: 0.34).finished(.enamel),
                                rows: 22, columns: 6, offset: 0.0003, clipped: true) { v, u in
                        let b = side * mixf(0.04, 1.28, v), progress = abs(b) / 1.28
                        let width = max(0.014, (i.isMultiple(of: 2) ? 0.13 : 0.10) * (1 - progress * 0.88))
                        let angle = a + sin(progress * .pi) * (i.isMultiple(of: 2) ? 0.17 : -0.13)
                        return shape.profileCoordinate(mixf(angle - width, angle + width, u), b)
                    }
                }
            }
        } else if teamCode == "den" {
            for row in 0..<7 {
                let a = 1.72 + Float(row) * 0.29
                for column in -1...1 {
                    let b = Float(column) * 0.10
                    let coords = [shape.profileCoordinate(a - 0.082, b - 0.034),
                                  shape.profileCoordinate(a - 0.082, b + 0.034), shape.profileCoordinate(a + 0.082, b)]
                    let points = coords.map { q in (p: shape.point(q.x, q.y, offset: 0.0003), n: shape.normal(q.x, q.y), uv: Optional<UV>.none) }
                    mesh.add(.head, Ink.primary.paint(page, gloss: 0.34).finished(.enamel), points: points, triangles: [0, 1, 2])
                }
            }
        }
    }

    /// Only hair below the helmet is visible; it never cuts through the shell.
    private func hair(_ mesh: inout Skin, _ page: Int) {
        guard kit.hair != .shaved else { return }
        shaded(&mesh, page, depth: 0.7) { m in
            let paint = Ink.hair.paint(page)
            switch kit.hair {
            case .cropped:
                m.ball(.head, paint, at: V(-0.049, -0.008, 0), radii: V(0.024, 0.012, 0.045), rings: 5, sides: 12)
            case .curls:
                for i in 0..<9 {
                    let a = Float(i) / 8 * .pi
                    m.ball(.head, paint, at: V(-0.054 - 0.012 * sin(a), -0.011, 0.052 * cos(a)),
                           radii: V(0.014, 0.014, 0.014), rings: 5, sides: 8)
                }
            case .tied:
                tube(&m, .head, paint, through: [V(-0.058, -0.006, 0), V(-0.086, -0.023, 0),
                                               V(-0.105, -0.059, 0), V(-0.111, -0.091, 0.009)], radius: 0.016, sides: 8)
                m.ball(.head, Ink.trim.paint(page), at: V(-0.085, -0.022, 0), radii: V(0.009, 0.010, 0.018), rings: 4, sides: 8)
            case .shaved: break
            }
        }
    }

    /// The outline of the ball along its length: two arcs that meet in a point.
    private func girth(_ y: Float) -> Float {
        let half: Float = 0.083, wide: Float = 0.05
        let arc = (half * half + wide * wide) / (2 * wide)
        return max(0.0001, sqrt(max(0, arc * arc - y * y)) - (arc - wide))
    }

    private func ball(_ mesh: inout Skin, _ page: Int) {
        // Its length lies along the bone's x, the nose a little up, as the rig carries it.
        let lie = rz(0.23 - .pi / 2)
        let half: Float = 0.083
        let firstVertex = mesh.vertices.count
        shaded(&mesh, page, depth: 0.85) { m in
            m.lathe(
                .ball, Ink.leather.paint(page, gloss: 0.3), rot: lie,
                profile: (0...28).map { i in
                    let y = (Float(i) / 14 - 1) * half
                    return (y, girth(y))
                }, sides: 32)
            for end: Float in [-1, 1] {
                m.lathe(
                    .ball, Ink.lace.paint(page, gloss: 0.2), rot: lie,
                    profile: [0.046, 0.050, 0.054, 0.058].map { (end * $0, girth($0) + ($0 > 0.047 && $0 < 0.057 ? 0.0016 : -0.001)) },
                    sides: 32)
            }
        }
        textureInk(&mesh, from: firstVertex, .leather, page)
        shaded(&mesh, page, depth: 0.30, bias: 0.32) { m in
            for a: Float in [-0.5, 1.1, 2.7, 4.25] {
                let path = (0...24).map { i -> V in
                    let y = (Float(i) / 12 - 1) * half * 0.94
                    let r = girth(y) + 0.0004
                    return lie * V(cos(a) * r, y, sin(a) * r)
                }
                tube(&m, .ball, Ink.leather.paint(page, gloss: 0.06), through: path, radius: 0.0006, sides: 6)
            }
        }
        // The laces, on the side that shows and a little toward the top.
        let seam = lie * ry(-0.5)
        let lace = Ink.lace.paint(page, gloss: 0.08)
        let rail = (0...20).map { i -> V in
            let y = mixf(-0.029, 0.029, Float(i) / 20)
            return seam * V(0, y, girth(y) + 0.0009)
        }
        tube(&mesh, .ball, lace, through: rail, radius: 0.0014, sides: 8)
        for i in -3...3 {
            let y = Float(i) * 0.0082
            let cross = (0...8).map { j -> V in
                let x = mixf(-0.0105, 0.0105, Float(j) / 8)
                let r = girth(y)
                return seam * V(x, y + 0.00035 * cos(Float(j) / 8 * 2 * .pi), sqrt(max(0, r * r - x * x)) + 0.0012)
            }
            tube(&mesh, .ball, lace, through: cross, radius: 0.00165, sides: 8)
        }
    }

    /// How long each finger is, where its knuckle is on the hand, and how thick.
    private enum Finger {
        static let knuckles: [V] = [V(0.0185, -0.052, 0), V(0.0062, -0.055, 0), V(-0.0118, -0.052, 0), V(0.021, -0.017, 0)]
        static let radius: Float = 0.0057
    }

    private func hand(_ mesh: inout Skin, _ page: Int, near: Bool) {
        let bone: Bone = near ? .handL : .handR
        let spare = near ? Spare.fingersL : Spare.fingersR
        // The palm of the near hand faces the body, and so does the far one's.
        let palm: Float = near ? -1 : 1
        let firstVertex = mesh.vertices.count
        let glove = Ink.glove.paint(page), tack = Ink.palm.paint(page)
        shaded(&mesh, page, depth: 0.5) { m in
            m.lathe(
                bone, Ink.navy.paint(page), at: V(0, 0.016, 0), rot: rx(.pi),
                profile: [(0, 0.0198), (0.004, 0.0221), (0.02, 0.0225), (0.024, 0.0206)], squash: 0.9, sides: 28)
            m.ball(bone, glove, at: V(0, -0.03, 0), radii: V(0.0245, 0.0295, 0.0112), rings: 12, sides: 22)
            m.ball(bone, tack, at: V(0, -0.031, palm * 0.0040), radii: V(0.0212, 0.0248, 0.0094), rings: 10, sides: 20)
            m.ball(bone, glove, at: V(0.017, -0.026, -palm * 0.003), radii: V(0.0085, 0.018, 0.0100), rings: 10, sides: 18)
            for x: Float in [-0.015, 0.015] {
                tube(&m, bone, tack, through: [V(x, -0.016, -palm * 0.0099), V(x, -0.030, -palm * 0.0116),
                     V(x * 0.8, -0.046, -palm * 0.0099)], radius: 0.0006, sides: 6)
            }
            func finger(_ bone: Bone, at root: V, length: Float, thick: Float) {
                let first = length * 0.52, second = length - first - thick * 0.6
                m.lathe(
                    bone, glove, at: root, rot: rx(.pi),
                    profile: [(-thick, 0.0001), (-thick * 0.55, thick * 0.8), (0, thick), (first, thick * 0.97)], sides: 10)
                let bent = V(0, -cos(0.62), palm * sin(0.62))
                m.lathe(
                    bone, glove, at: root + V(0, -first, 0), rot: Skeleton.swing(from: up3, to: bent),
                    profile: [
                        (-thick * 0.3, thick * 0.9), (0, thick * 0.97), (second, thick * 0.88),
                        (second + thick * 0.55, thick * 0.6), (second + thick * 0.85, 0.0001),
                    ], sides: 10)
                m.ball(bone, glove, at: root + V(0, -first * 0.48, -palm * thick * 0.35),
                       radii: V(thick * 0.94, first * 0.34, thick * 0.72), rings: 7, sides: 10)
            }
            finger(spare[0], at: .zero, length: 0.044, thick: Finger.radius)
            finger(spare[1], at: .zero, length: 0.049, thick: Finger.radius)
            finger(spare[2], at: V(0.0058, 0, 0), length: 0.045, thick: Finger.radius * 0.96)
            finger(spare[2], at: V(-0.0068, 0.004, 0), length: 0.036, thick: Finger.radius * 0.9)
            // The thumb, out to the front of the hand.
            let out = simd_normalize(V(0.62, -0.72, palm * 0.3))
            m.lathe(
                spare[3], glove, rot: Skeleton.swing(from: up3, to: out),
                profile: [
                    (-0.009, 0.0001), (-0.005, 0.0075), (0, 0.0092), (0.026, 0.0082), (0.034, 0.0058), (0.037, 0.0001),
                ], sides: 10)
        }
        textureInk(&mesh, from: firstVertex, .glove, page)
    }

    // MARK: Hands

    /// How far each finger is curled, from straight (0) to shut (1), and
    /// how large the hand is drawn.
    struct Grip {
        var index: Float, middle: Float, rest: Float, thumb: Float
        var size: Float = 1
        /// How much of the dark edge behind the hand is shown.
        var rim: Float = 0
        static let loose = Grip(index: 0.28, middle: 0.34, rest: 0.42, thumb: 0.72)
        static let open = Grip(index: 0.04, middle: 0.02, rest: 0.06, thumb: 0)
        static let fist = Grip(index: 1, middle: 1, rest: 1, thumb: 1)
        static let hold = Grip(index: 0.62, middle: 0.66, rest: 0.7, thumb: 0.45)
        static let point = Grip(index: 0, middle: 1, rest: 1, thumb: 0.9)
        static let rude = Grip(index: 1, middle: 0, rest: 1, thumb: 1)
        func toward(_ other: Grip, _ f: Float) -> Grip {
            Grip(
                index: mixf(index, other.index, f), middle: mixf(middle, other.middle, f),
                rest: mixf(rest, other.rest, f), thumb: mixf(thumb, other.thumb, f), size: mixf(size, other.size, f),
                rim: mixf(rim, other.rim, f))
        }
    }

    /// Hangs the fingers on a hand, wherever it has been put.
    private func fingers(_ sk: inout Skeleton, near: Bool, _ grip: Grip) {
        let hand: Bone = near ? .handL : .handR
        let spare = near ? Spare.fingersL : Spare.fingersR
        let palm: Float = near ? -1 : 1
        let curls = [grip.index, grip.middle, grip.rest]
        if grip.size != 1 { sk.put(hand, at: sk.origin(hand), rot: sk.turn(hand), scale: grip.size) }
        let size = V(repeating: grip.size)
        // The whole model's fingers are each one stiff piece, made half
        // closed round a ball: they turn at its own knuckles, from there
        // and less far, to open or close.
        let knuckles = modelKnuckles.map { near ? $0.near : $0.far }
        for (i, curl) in curls.enumerated() {
            let turn = knuckles == nil ? curl * 1.85 : 1.2 * (curl - 0.36)
            sk.attach(spare[i], to: hand, at: (knuckles?[i] ?? Finger.knuckles[i]) * grip.size, rot: rx(-palm * turn), scale: size)
        }
        if let knuckles, knuckles.count > 3 {
            // The model's thumb is made half in round a ball: it goes in
            // across the palm or out from there, about the hand's length.
            sk.attach(spare[3], to: hand, at: knuckles[3] * grip.size, rot: ry(-palm * (grip.thumb - 0.45)), scale: size)
        } else {
            sk.attach(
                spare[3], to: hand, at: (Finger.knuckles[3] + V(0, 0, palm * 0.004)) * grip.size,
                rot: ry(-palm * grip.thumb * 1.25) * rz(-grip.thumb * 0.35), scale: size)
        }
        if near, grip.rim > 0.001 {
            let behind = V(0, 0, palm * 0.009) * grip.size, scale = V(repeating: grip.size * grip.rim)
            sk.attach(Spare.rim[0], to: hand, at: behind, scale: scale)
            sk.attach(
                Spare.rim[1], to: hand, at: Finger.knuckles[1] * grip.size + behind,
                rot: rx(-palm * grip.middle * 1.85), scale: scale)
        }
    }

    // MARK: Timing and flight

    /// A place that is each of `keys` at its time and eases from one to the next.
    func track(_ t: Float, _ keys: [(Float, V)]) -> V {
        guard var last = keys.first else { return .zero }
        for key in keys.dropFirst() {
            if t < key.0 { return mix3(last.1, key.1, ease((t - last.0) / max(0.0001, key.0 - last.0))) }
            last = key
        }
        return last.1
    }
    /// The same for a number.
    func curve(_ t: Float, _ keys: [(Float, Float)]) -> Float {
        guard var last = keys.first else { return 0 }
        for key in keys.dropFirst() {
            if t < key.0 { return mixf(last.1, key.1, ease((t - last.0) / max(0.0001, key.0 - last.0))) }
            last = key
        }
        return last.1
    }
    /// A bump: up from `at` over `attack`, then away over `release`.
    func pulse(_ t: Float, _ at: Float, _ attack: Float = 0.08, _ release: Float = 0.2) -> Float {
        ease((t - at) / attack) * (1 - ease((t - at - attack) / release))
    }

    /// How long ago a turn began to be taken away, going by how much of
    /// the body it still has. LiveMotion lets go of a turn as a critically
    /// damped spring, at 15 a second, or 30 when the body is off its feet;
    /// this is that curve read the other way.
    func lettingGo(_ presence: Float, quickly: Bool) -> Float {
        guard presence < 1 else { return 0 }
        var low: Float = 0, high: Float = 12
        for _ in 0..<22 {
            let x = 0.5 * (low + high)
            if exp(-x) * (1 + x) > presence { low = x } else { high = x }
        }
        return 0.5 * (low + high) / (quickly ? 30 : 15)
    }

    /// Something thrown, under the gravity the simulation uses.
    struct Flight {
        static let gravity: Float = 13.4
        var from: V, velocity: V, start: Float
        func at(_ t: Float) -> V {
            let s = max(0, t - start)
            return from + velocity * s - V(0, 0.5 * Self.gravity * s * s, 0)
        }
        /// When it comes down to the height `y`.
        func down(to y: Float) -> Float {
            let v = velocity.y
            return start + (v + sqrt(max(0, v * v + 2 * Self.gravity * (from.y - y)))) / Self.gravity
        }
        /// How fast it is falling then.
        func fall(at t: Float) -> Float { Self.gravity * (t - start) - velocity.y }
    }

    // MARK: Moving the body

    static let chest: [Bone] = [
        .trunk, .neck, .head, .ball, .armL, .armR, .elbowL, .elbowR, .wristL, .wristR, .handL, .handR,
    ]
    static let hips: [Bone] = [.pelvis, .gear, .thighL, .thighR]
    static let above: [Bone] = chest + hips

    /// How the body stands at one moment of a turn, as changes to the way
    /// the rig has it: the hips moved; the chest tipped forward, turned and
    /// tipped to the near side about them; each ankle moved; each heel
    /// raised on its toes by an angle; the knees turned out.
    struct Stance {
        var hips = V.zero
        var lean: Float = 0, twist: Float = 0, tilt: Float = 0
        var near = V.zero, far = V.zero
        var nearHeel: Float = 0, farHeel: Float = 0
        var splay: Float = 0
    }

    /// Puts the body into a stance and stands the legs under it again. The
    /// feet stay where they are unless the stance moves them.
    func stand(_ sk: inout Skeleton, _ s: Stance, _ w: Float) {
        guard w > 0.001 else { return }
        let ankles = [sk.origin(.footL), sk.origin(.footR)], soles = [sk.turn(.footL), sk.turn(.footR)]
        sk.move(Self.above, by: s.hips * w)
        let root = sk.origin(.pelvis)
        sk.move(Self.hips, turn: rz(-0.3 * s.lean * w), about: root)
        sk.move(Self.chest, turn: ry(s.twist * w) * rx(s.tilt * w) * rz(-s.lean * w), about: root)
        // The ball of the foot, in the foot's own axes: it stays down while the heel comes up.
        let tread = V(0.122, -0.081, 0)
        for (i, near) in [true, false].enumerated() {
            let lifted = soles[i] * rz(-(near ? s.nearHeel : s.farHeel) * w)
            let ankle = ankles[i] + (near ? s.near : s.far) * w + soles[i] * tread - lifted * tread
            let thigh: Bone = near ? .thighL : .thighR
            let knee = V(1, 0.1, (near ? 1 : -1) * s.splay * w)
            let reach = sk.limb(thigh, near ? .calfL : .calfR, from: sk.origin(thigh), to: ankle, pole: knee)
            sk.put(near ? .footL : .footR, at: reach.end, rot: lifted)
        }
    }

    func slerp(_ a: Rotation, _ b: Rotation, _ t: Float) -> Rotation {
        t <= 0 ? a : t >= 1 ? b : Rotation(simd_slerp(simd_quatf(a), simd_quatf(b), t))
    }

    /// Axes for a hand whose fingers point along `fingers` and whose palm faces `palm`.
    func grasp(_ fingers: V, palm: V, near: Bool) -> Rotation {
        let y = -simd_normalize(fingers)
        var z = near ? -palm : palm
        z -= simd_dot(z, y) * y
        if simd_length_squared(z) < 1e-8 { z = simd_cross(y, abs(y.x) < 0.9 ? right3 : up3) }
        z = simd_normalize(z)
        return Rotation(columns: (simd_cross(y, z), y, z))
    }

    /// One arm, by `w`: the wrist to `wrist`, the elbow pushed toward
    /// `elbow` (a direction), the fingers along `fingers` (along the
    /// forearm if not said) with the palm facing `palm` (the body if not
    /// said). Called again with another place and weight, it goes on from
    /// where the first call left the arm.
    func arm(
        _ sk: inout Skeleton, near: Bool, wrist: V, elbow: V, fingers: V? = nil, palm: V? = nil, _ w: Float
    ) {
        guard w > 0.001 else { return }
        let upper: Bone = near ? .armL : .armR, lower: Bone = near ? .elbowL : .elbowR
        let hand: Bone = near ? .handL : .handR
        let from = sk.origin(upper)
        let was = simd_normalize(sk.origin(lower) - from)
        let reach = sk.limb(
            upper, lower, from: from, to: mix3(sk.origin(hand), wrist, w), pole: mix3(was, simd_normalize(elbow), w))
        let rot = grasp(fingers ?? reach.end - reach.joint, palm: palm ?? V(0, 0, near ? -1 : 1), near: near)
        sk.put(hand, at: reach.end, rot: slerp(sk.turn(hand), rot, w))
    }

    /// Where the wrist is when the ball at `ball` lies in the palm.
    func wrist(for ball: V, fingers: V, palm: V) -> V {
        ball - simd_normalize(fingers) * 0.03 - simd_normalize(palm) * 0.062
    }

    /// The ball's own axes as it is made: its length, its laces, and across.
    static let made: Rotation = {
        let lie = rz(0.23 - .pi / 2)
        let length = lie * up3, laces = lie * ry(-0.5) * front3
        return Rotation(columns: (length, laces, simd_cross(length, laces)))
    }()

    /// Axes for the ball with its length along `axis` and its laces toward `laces`.
    func ballTurn(_ axis: V, laces: V = up3) -> Rotation {
        let l = simd_normalize(axis)
        var n = laces - simd_dot(laces, l) * l
        if simd_length_squared(n) < 1e-6 { n = simd_cross(l, abs(l.z) < 0.9 ? front3 : right3) }
        n = simd_normalize(n)
        return Rotation(columns: (l, n, simd_cross(l, n))) * Self.made.transpose
    }

    /// The ball somewhere of the turn's choosing, by `w`.
    func place(_ sk: inout Skeleton, at p: V, _ r: Rotation, _ w: Float) {
        sk.put(.ball, at: mix3(sk.origin(.ball), p, w), rot: slerp(sk.turn(.ball), r, w))
    }

    /// Turns the head toward a point, as far as a neck goes.
    func look(_ sk: inout Skeleton, at target: V, _ w: Float, most: Float = 0.9) {
        let to = target - sk.point(.head, Helmet.centre)
        guard w > 0.001, simd_length_squared(to) > 1e-6 else { return }
        let ahead = sk.turn(.head) * right3, wanted = simd_normalize(to)
        let axis = simd_cross(ahead, wanted)
        guard simd_length_squared(axis) > 1e-8 else { return }
        let angle = acos(min(1, max(-1, simd_dot(ahead, wanted))))
        sk.swivel(.head, rot(simd_normalize(axis), min(angle, most) * w))
    }

    /// Against the chest, however the chest has been leant: where the
    /// ball is when both arms are round it.
    func hugged(_ sk: Skeleton) -> V {
        let mid = (sk.origin(.armL) + sk.origin(.armR)) * 0.5
        let up = simd_normalize(mid - sk.origin(.pelvis))
        let across = simd_normalize(sk.origin(.armL) - sk.origin(.armR))
        return mid + simd_cross(up, across) * 0.145 - up * 0.15 - across * 0.01
    }

    /// How each hand is held, for a turn to change.
    struct Grips {
        var near = Grip.loose, far = Grip.hold
    }

    // MARK: Throwing the ball up and catching it

    /// One throw, in seconds: the hand dips, throws, waits, and gives as
    /// the ball comes back into it. The ball is in the air in between,
    /// under the gravity the simulation uses.
    private enum Throw {
        static let first: Float = 0.45
        static let dip: Float = 0.16, release: Float = 0.30, settle: Float = 0.3
        /// Where the hand lets go and where it catches, above its rest.
        static let top: Float = 0.12, caught: Float = 0.02
    }

    /// Where the hand and the ball are, above the place the hand carries
    /// the ball for this turn, how far the ball has turned over, and how
    /// far the hand has opened.
    private func throwing(_ take: Take) -> (hand: Float, ball: Float, spin: Float, open: Float) {
        let rest: Float = 0.062, g = Flight.gravity
        var start = Throw.first
        var count: Float = 0
        while take.t >= start {
            // Each throw goes a little higher or lower than the last.
            let k = take.seed * 9.7 + count * 0.618
            let speed = 4.0 + 0.75 * (k - floor(k))
            let flight = (speed + sqrt(speed * speed + 2 * g * (Throw.top - Throw.caught))) / g
            let every = Throw.release + flight + Throw.settle
            guard start + every < take.length - 0.25 else { break }
            let t = take.t - start
            if t >= every {
                start += every
                count += 1
                continue
            }
            if t < Throw.dip {
                let y = -0.07 * ease(t / Throw.dip)
                return (y, y + rest, 0, 0)
            }
            if t < Throw.release {
                let y = -0.07 + (Throw.top + 0.07) * ease((t - Throw.dip) / (Throw.release - Throw.dip))
                return (y, y + rest, 0, 0)
            }
            let air = t - Throw.release
            if air < flight {
                let hand = Throw.top + (Throw.caught - Throw.top) * ease(air / 0.3)
                let ball = Throw.top + rest + speed * air - 0.5 * g * air * air
                return (hand, ball, air / flight * 4 * .pi, ease(air / 0.1) * ease((flight - air) / 0.12))
            }
            // The hand gives under the ball and comes back up to where it began.
            let back = (air - flight) / Throw.settle
            let y = Throw.caught * (1 - back) - 0.07 * sin(.pi * sat(back))
            return (y, y + rest, 0, 0)
        }
        return (0, rest, 0, 0)
    }

    func direct(_ m: inout LiveMotion) {
        guard !m.hasLooseBall, abs(m.ballGesture) < 0.001 else { return }
        guard let take = Take(m), take.name == "toss" else { return }
        let now = throwing(take)
        // The eyes go up with the ball, and the knees give at the catch.
        let height = CGFloat(sat((now.ball - 0.1) / 0.9))
        m.gaze += CGFloat(take.w) * (1.6 * height - m.gaze * 0.5)
        m.load += CGFloat(take.w) * CGFloat(max(0, -now.hand)) * 2.2
    }

    private func toss(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips) {
        let now = throwing(take), w = take.w
        // Out in front of the ribs, a little in from the far side, the palm up under the ball.
        let carry = sk.origin(.armR) + V(0.26, -0.19, 0.05)
        // He leans back a little under it, as it goes up.
        let high = sat((now.ball - 0.2) / 0.8)
        var s = Stance()
        s.lean = -0.07 * high
        s.hips = V(0.012 * high, 0, 0)
        stand(&sk, s, w)
        arm(
            &sk, near: false, wrist: carry + V(-0.03, now.hand, 0), elbow: V(-0.35, -1, -0.5), fingers: V(1, 0.1, 0),
            palm: V(-0.1, 1, 0.15), w)
        place(&sk, at: carry + V(0, now.ball, 0), rz(now.spin) * ballTurn(right3), w)
        grips.far = Grip.hold.toward(.open, w * now.open)
        // The head tips back further than the eyes alone would take it.
        sk.swivel(.head, rz(0.3 * w * high))
    }

    // MARK: Bouncing the ball on the ground

    /// He pushes it down like a basketball. Twice it comes back to his
    /// hand, near enough. The third time, pushed harder, it lands on its
    /// nose and goes off forward, and he has to go after it.
    private func bounce(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips) {
        let t = take.t, g = Flight.gravity
        let floor: Float = 0.054, x: Float = 0.3, z: Float = -0.03
        let drop1 = Flight(from: V(x, 0.52, z), velocity: V(0, -2.1, 0), start: 0.6)
        let hit1 = drop1.down(to: floor)
        let back1 = Flight(from: drop1.at(hit1), velocity: V(0, 0.78 * drop1.fall(at: hit1), 0), start: hit1)
        let top1 = hit1 + back1.velocity.y / g
        // The second comes back a little ahead of where it went down.
        let drop2 = Flight(from: V(x, 0.52, z), velocity: V(0, -2.5, 0), start: top1 + 0.19)
        let hit2 = drop2.down(to: floor)
        let back2 = Flight(from: drop2.at(hit2), velocity: V(0.14, 0.78 * drop2.fall(at: hit2), 0), start: hit2)
        let top2 = hit2 + back2.velocity.y / g
        let met = back2.at(top2)
        let drop3 = Flight(from: V(met.x, 0.52, z), velocity: V(0, -3.4, 0), start: top2 + 0.19)
        let hit3 = drop3.down(to: floor + 0.014)
        let wild = Flight(from: drop3.at(hit3), velocity: V(0.55 + 0.2 * take.seed, 3.9, 0.03), start: hit3)
        let snatch = hit3 + 0.42
        let got = wild.at(snatch)
        let w = take.w * (1 - take.rise(snatch + 1.2, snatch + 1.6))
        let ready = take.rise(0.15, 0.5)
        let lunge = take.rise(hit3 + 0.04, snatch) * (1 - take.rise(snatch + 0.35, snatch + 0.9))
        let out = take.rise(hit3 + 0.06, snatch - 0.06), back = take.rise(snatch + 0.4, snatch + 0.85)
        // The knees give with each push.
        let dip =
            pulse(t, 0.54, 0.08, 0.22) + pulse(t, drop2.start - 0.06, 0.08, 0.22)
            + pulse(t, drop3.start - 0.06, 0.08, 0.22)
        var s = Stance()
        s.lean = 0.16 * ready + 0.06 * dip + 0.5 * lunge
        s.hips = V(0.15 * lunge, -0.02 * ready - 0.035 * dip - 0.07 * lunge, 0)
        // The near foot goes out under the lunge and comes back afterwards.
        s.near = V(0.22 * (out - back), 0.05 * (sin(.pi * out) + sin(.pi * back)), 0)
        s.farHeel = 0.5 * lunge
        stand(&sk, s, w)
        let home = sk.origin(.ball)
        // Where the ball is while a hand has it, and where that hand waits for it otherwise.
        let held = track(
            t,
            [
                (0.05, home), (0.4, V(x, 0.66, z)), (0.5, V(x, 0.66, z)), (0.7, V(x, 0.38, z)),
                (top1, back1.at(top1)), (top1 + 0.12, V(x, 0.68, z)), (top1 + 0.26, V(x, 0.36, z)),
                (top2, met), (top2 + 0.12, V(met.x, 0.68, z)), (top2 + 0.26, V(met.x, 0.36, z)),
                (hit3 + 0.1, V(met.x + 0.06, 0.44, z)), (snatch, got), (snatch + 0.12, got + V(0.03, -0.05, 0)),
                (snatch + 0.55, hugged(sk)),
            ])
        // Its nose goes down a little with each bounce, and then it tumbles.
        let spun = -0.95 - 13 * (snatch - hit3)
        let at: V, nose: Float
        if t < drop1.start {
            at = held
            nose = 0
        } else if t < hit1 {
            at = drop1.at(t)
            nose = 0
        } else if t < top1 {
            at = back1.at(t)
            nose = -0.3 * ease((t - hit1) / (top1 - hit1))
        } else if t < drop2.start {
            at = held
            nose = -0.3
        } else if t < hit2 {
            at = drop2.at(t)
            nose = -0.3
        } else if t < top2 {
            at = back2.at(t)
            nose = -0.3 - 0.3 * ease((t - hit2) / (top2 - hit2))
        } else if t < hit3 {
            at = t < drop3.start ? held : drop3.at(t)
            nose = -0.6 - 0.35 * ease((t - top2) / (hit3 - top2))
        } else if t < snatch {
            at = wild.at(t)
            nose = -0.95 - 13 * (t - hit3)
        } else {
            at = held
            nose = mixf(spun, (spun / (2 * .pi)).rounded() * 2 * .pi, ease((t - snatch) / 0.3))
        }
        // He watches the ball, and afterwards looks to see who saw.
        let glance = take.span(snatch + 0.7, snatch + 1.15, soft: 0.16)
        look(&sk, at: at, w * ready * (1 - glance))
        sk.swivel(.head, ry(-0.85 * sk.toViewer.z * glance * w))

        // The far hand on top of the ball; both hands round it for the snatch.
        let side = take.rise(hit3 + 0.05, snatch)
        let ff = simd_normalize(mix3(V(1, 0, 0), V(1, -0.15, 0), side))
        let pf = simd_normalize(mix3(V(0, -1, 0), V(0.1, -0.15, 1), side))
        arm(
            &sk, near: false, wrist: wrist(for: held, fingers: ff, palm: pf), elbow: V(-0.4, -0.4, -1), fingers: ff,
            palm: pf, w)
        let pn = V(0.1, -0.15, -1)
        arm(&sk, near: true, wrist: sk.origin(.armL) + V(0.13, -0.25, 0.05), elbow: V(-0.4, -0.4, 1), w * (1 - side))
        arm(
            &sk, near: true, wrist: wrist(for: held, fingers: ff, palm: pn), elbow: V(-0.4, -0.4, 1), fingers: ff,
            palm: pn, w * side)
        place(&sk, at: at, rz(nose) * ballTurn(right3), w)
        var away = take.rise(0.6, 0.66) * (1 - take.rise(top1 - 0.06, top1))
        away += take.rise(drop2.start, drop2.start + 0.06) * (1 - take.rise(top2 - 0.06, top2))
        away += take.rise(drop3.start, drop3.start + 0.06) * (1 - take.rise(snatch - 0.08, snatch))
        grips.far = Grip.hold.toward(.open, w * away)
        grips.near = Grip.loose.toward(.hold, w * side)
    }

    // MARK: The touchdown dance

    /// Six beats of it on the spot, hips one way and shoulders the other,
    /// then down, up and right round in the air, and both arms up as he lands.
    private func dance(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips, dropped: Bool) {
        let t = take.t, beat: Float = 0.4, first: Float = 0.35
        let finale = first + 6 * beat
        let way: Float = take.seed < 0.5 ? 1 : -1
        let pointing = Int(take.seed * 4) % 2 == 1
        let w = take.w * (1 - take.rise(finale + 1.5, finale + 1.9))
        let b = (t - first) / beat
        let groove = take.rise(0.15, 0.45) * (1 - take.rise(finale - 0.12, finale + 0.08))
        let side = sin(.pi * b) * way, bob = 0.5 + 0.5 * cos(2 * .pi * b)
        let off = finale + 0.3, speed: Float = 2.9
        let air = 2 * speed / Flight.gravity
        let crouch = take.rise(finale - 0.05, finale + 0.2) * (1 - take.rise(off - 0.08, off + 0.02))
        let a = min(air, max(0, t - off))
        let height = speed * a - 0.5 * Flight.gravity * a * a
        let land = off + air
        let give = pulse(t, land - 0.02, 0.09, 0.35)
        let up = take.rise(land - 0.06, land + 0.14)
        let tuck = sin(.pi * a / air)

        var s = Stance()
        s.hips = V(0, -0.02 * groove - 0.055 * groove * bob - 0.11 * crouch - 0.08 * give, 0.075 * groove * side)
        s.twist = -0.3 * groove * side
        s.tilt = -0.1 * groove * side
        s.lean = 0.05 * groove + 0.22 * crouch + 0.1 * give - 0.06 * up
        // The heel of the leg that has no weight on it comes up.
        let nearUp = max(0, -side), farUp = max(0, side)
        s.nearHeel = 0.6 * groove * nearUp * nearUp + 0.5 * tuck
        s.farHeel = 0.6 * groove * farUp * farUp + 0.5 * tuck
        s.near = V(0, 0.07 * tuck, 0)
        s.far = V(0, 0.05 * tuck, 0)
        s.splay = 0.35 * max(groove, crouch, give)
        stand(&sk, s, w)
        let nod = 0.1 * groove * (bob - 0.5) - 0.2 * crouch + 0.22 * up
        sk.swivel(.head, rx(0.14 * groove * side * w) * rz(nod * w))

        let sn = sk.origin(.armL), sf = sk.origin(.armR)
        let pn = 0.5 - 0.5 * side, pf = 0.5 + 0.5 * side
        var nearAt = sn + V(0.08, 0.08 + 0.2 * pn, 0.07), farAt = sf + V(0.08, 0.08 + 0.2 * pf, -0.07)
        if pointing {
            // One arm up and out, then down across the body; the ball on the other hip.
            nearAt = sn + mix3(V(0.12, -0.2, -0.15), V(0.05, 0.27, 0.16), pn)
            farAt = sf + V(0.08, -0.2, -0.07)
        }
        nearAt = mix3(sk.origin(.handL), nearAt, groove)
        farAt = mix3(sk.origin(.handR), farAt, groove)
        nearAt = mix3(nearAt, sn + V(-0.08, -0.26, 0.05), crouch)
        farAt = mix3(farAt, sf + V(-0.08, -0.26, -0.05), crouch)
        nearAt = mix3(nearAt, sn + V(0.12, -0.1, -0.04), tuck)
        farAt = mix3(farAt, sf + V(0.12, -0.1, 0.04), tuck)
        nearAt = mix3(nearAt, sn + V(0.03, 0.31, 0.03), up)
        nearAt += V(0.22, 0, 0.09) * (up * (1 - w))
        farAt = mix3(farAt, sf + V(0.03, 0.31, -0.03), up)
        arm(&sk, near: true, wrist: nearAt, elbow: V(-0.2, -0.6, 1), w)
        arm(&sk, near: false, wrist: farAt, elbow: V(-0.2, -0.6, -1), palm: V(1, 0, 0.2), w)
        // The ball goes where the far hand goes, broadside to whoever watches.
        place(&sk, at: sk.point(.handR, V(0, -0.035, 0.062)), sk.turn(.handR) * ballTurn(right3, laces: front3), w)
        // One finger up at the end: number one.
        grips.near = Grip.loose.toward(pointing ? .point : .fist, w * groove).toward(.fist, w * max(crouch, tuck, up))
            .toward(.point, w * up)

        // Right round between leaving the ground and coming back to it. A
        // whole turn cannot be given back by halves: if the dance is taken
        // away while he is in the air, he goes round the shorter way from
        // where he was at that moment.
        func turned(_ at: Float) -> Float {
            let x = sat((at - off) / air)
            return 0.5 * (x + ease(x))
        }
        var round = turned(t - lettingGo(take.w, quickly: dropped))
        if round > 0.5 { round -= 1 }
        let root = sk.origin(.pelvis)
        sk.moveAll(by: V(0, height * w, 0), turn: ry(2 * .pi * round * way * take.w), about: V(root.x, 0, root.z))
    }

    // MARK: The finger

    /// Turned to whoever watches: a fist comes up beside the helmet, back
    /// of the hand outward, and the middle finger flicks up out of it. The
    /// hand is drawn larger as it comes forward, so the finger can be seen.
    private func finger(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips) {
        let t = take.t, w = take.w
        let up = take.rise(0.4, 0.85) * (1 - take.rise(2.6, 3.0))
        // Past straight and back, like a blade opening.
        let curl = curve(t, [(0.85, 1), (0.98, -0.14), (1.08, 0.05), (1.16, 0), (2.5, 0), (2.68, 1)])
        let pump = pulse(t, 1.45, 0.09, 0.24) + pulse(t, 1.95, 0.09, 0.24)
        let wag: Float = take.seed < 0.5 ? 0 : sin(2 * .pi * 2.4 * (t - 1.25)) * take.span(1.25, 2.45, soft: 0.2)
        var s = Stance()
        s.lean = 0.1 * up
        s.tilt = -0.05 * up
        s.hips = V(0, -0.01 * up, 0.03 * up)
        stand(&sk, s, w)
        sk.swivel(.head, rx(0.17 * up * w) * rz(-0.06 * up * w))
        let wrist = sk.origin(.armL) + V(0.16 + 0.03 * pump, 0.02 + 0.05 * pump, 0.05)
        arm(
            &sk, near: true, wrist: wrist, elbow: V(0.1, -1, 0.7), fingers: V(0, 1, 0.3 * wag), palm: V(-1, 0, 0),
            w * up)
        let rude = Grip(index: 1, middle: curl, rest: 1, thumb: 1, size: 1.9 + 0.2 * pump, rim: 1)
        grips.near = Grip.loose.toward(rude, w * up)
    }

    // MARK: Spiking the ball

    /// He winds up and spikes it. It goes straight up off the ground while
    /// he throws his arms in the air, and comes down on his helmet.
    private func spike(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips) {
        let t = take.t, g = Flight.gravity
        let w = take.w * (1 - take.rise(2.85, 3.25))
        let home = sk.origin(.ball)
        // Where the ball will meet the helmet, which is upright again by then.
        let crown = sk.point(.head, Helmet.centre + V(0, Helmet.radii.y + 0.048, 0))
        let top = sk.origin(.armR) + V(-0.1, 0.35, -0.05), low = V(0.42, 0.2, -0.07)
        let release: Float = 0.62
        let slam = Flight(from: mix3(top, low, 0.5), velocity: V(1, -7.2, 0), start: release)
        let hit = slam.down(to: 0.06)
        let ground = slam.at(hit)
        let lift: Float = 6.4
        let bonk = hit + (lift + sqrt(max(0, lift * lift - 2 * g * (crown.y - ground.y)))) / g
        var away = (crown - ground) / (bonk - hit)
        away.y = lift
        let up = Flight(from: ground, velocity: away, start: hit)
        let off = Flight(from: crown, velocity: V(0.55, 2.3, -0.04), start: bonk)
        let caught = bonk + 0.46
        let got = off.at(caught)
        let wound = track(t, [(0.05, home), (0.42, top), (0.52, top), (0.72, low)])
        let a1 = 1.3 - 9 * (hit - release), a2 = a1 - 21 * (bonk - hit), a3 = a2 + 7 * (caught - bonk)
        let nose: Float
        if t < release {
            nose = 1.3 * take.rise(0.1, 0.45)
        } else if t < hit {
            nose = 1.3 - 9 * (t - release)
        } else if t < bonk {
            nose = a1 - 21 * (t - hit)
        } else if t < caught {
            nose = a2 + 7 * (t - bonk)
        } else {
            nose = mixf(a3, (a3 / (2 * .pi)).rounded() * 2 * .pi, ease((t - caught) / 0.3))
        }

        let wind = take.rise(0.05, 0.42) * (1 - take.rise(0.5, 0.62))
        let crunch = take.rise(0.52, 0.68) * (1 - take.rise(0.8, 1.02))
        let cheer = take.rise(0.81, 1.08) * (1 - take.rise(bonk, bonk + 0.18))
        // He is standing straight again a moment before it lands on him.
        let pump = cheer * (0.5 - 0.5 * cos(2 * .pi * (t - 0.9) / 0.27)) * (1 - take.rise(bonk - 0.24, bonk - 0.05))
        let since = max(0, t - bonk)
        let jolt = t < bonk ? 0 : exp(-5 * since) * sin(11 * since)
        let dazed = pulse(t, bonk, 0.07, 0.6)
        let flail = pulse(t, bonk + 0.02, 0.1, 0.3)
        let grab = take.rise(bonk + 0.2, caught)
        let shake = sin(2 * .pi * 3 * (t - caught - 0.3)) * take.span(caught + 0.3, caught + 0.95, soft: 0.16)
        var s = Stance()
        s.lean = -0.2 * wind + 0.62 * crunch - 0.1 * pump + 0.12 * dazed
        s.hips = V(0.03 * wind + 0.03 * crunch, 0.015 * pump - 0.07 * crunch - 0.085 * dazed, 0)
        s.nearHeel = 0.4 * wind + 0.25 * pump
        s.farHeel = 0.4 * wind + 0.25 * pump
        stand(&sk, s, w)
        let nod = 0.22 * wind - 0.3 * crunch + 0.1 * pump - 0.5 * jolt - 0.12 * dazed
        sk.swivel(.head, ry(0.3 * shake * w) * rz(nod * w))
        let hug = track(
            t, [(caught, got), (caught + 0.1, got + V(0.01, -0.05, 0)), (caught + 0.5, hugged(sk))])
        let at: V
        if t < release {
            at = wound
        } else if t < hit {
            at = slam.at(t)
        } else if t < bonk {
            at = up.at(t)
        } else if t < caught {
            at = off.at(t)
        } else {
            at = hug
        }

        let sn = sk.origin(.armL), sf = sk.origin(.armR)
        // The far arm takes the ball up and back, and down past the head.
        let k = take.rise(0.5, 0.72)
        let ff = simd_normalize(mix3(V(-0.3, 1, 0), V(0.9, -0.4, 0), k))
        let pf = simd_normalize(mix3(V(1, 0.3, 0), V(-0.4, -0.9, 0), k))
        arm(
            &sk, near: false, wrist: wrist(for: wound, fingers: ff, palm: pf), elbow: V(-0.5, -0.3, -1), fingers: ff,
            palm: pf, w)
        var nearAt = mix3(sk.origin(.handL), sn + V(0.2, 0.06, 0.04), wind)
        nearAt = mix3(nearAt, sn + V(-0.14, -0.2, 0.06), crunch)
        arm(&sk, near: true, wrist: nearAt, elbow: V(-0.3, -0.6, 1), w)
        // Both arms up; then flung out when it lands on him; then round the ball.
        for near in [true, false] {
            let side: Float = near ? 1 : -1, shoulder = near ? sn : sf
            // Up and back, out of the way of what is coming down.
            let high = shoulder + V(-0.11, 0.285 + 0.03 * pump, 0.07 * side)
            // Pass straight from the cheer to the startled reach. Lowering
            // to the resting pose in between would snap the elbow across
            // the shoulder just as the ball hits the helmet.
            let flung = shoulder + V(0.20, 0, 0.10 * side)
            let reaction = take.rise(bonk, bonk + 0.18)
            let lift = min(1, cheer + flail)
            let current = sk.origin(near ? .handL : .handR)
            let arc = V(near ? 0.16 : 0.075, 0, side * 0.086) * sin(.pi * lift)
            let gesture = mix3(current, mix3(high, flung, reaction), lift) + arc
            let bend = V(-0.7, -0.34, side)
            arm(&sk, near: near, wrist: gesture, elbow: bend, w * ease(lift * 4))
            let fingers = V(1, 0.1, 0), palm = V(0, 0.2, -side)
            arm(
                &sk, near: near, wrist: wrist(for: hug, fingers: fingers, palm: palm), elbow: V(-0.3, -0.6, side),
                fingers: fingers, palm: palm, w * grab)
        }
        place(&sk, at: at, rz(nose) * ballTurn(right3), w)
        let free = take.rise(release, release + 0.06)
        grips.far = Grip.hold.toward(.fist, w * cheer).toward(.open, w * free * (1 - cheer) * (1 - grab))
        grips.near = Grip.loose.toward(.fist, w * cheer).toward(.open, w * flail).toward(.hold, w * grab)

        // Dust where it hits the ground, and a star where it hits him.
        let puff = t - hit
        if puff > 0, puff < 0.7 {
            let size = ease(puff / 0.08) * (1 - ease((puff - 0.12) / 0.5)) * w
            for (i, bone) in Spare.dust.enumerated() {
                let way = V(Float(i - 1) * 0.6, 0.3, i == 1 ? 0.35 : -0.15)
                sk.put(bone, at: V(ground.x, 0.03, ground.z) + way * (0.3 * (1 - exp(-6 * puff))), scale: size)
            }
        }
        let star = pulse(t, bonk, 0.05, 0.28)
        if star > 0.001 {
            sk.put(
                Spare.burst, at: crown + sk.toViewer * 0.12 + V(0, -0.02, 0), rot: sk.facingViewer * rz(0.6 * since),
                scale: star * w)
        }
    }

    // MARK: Spinning the ball on a fingertip

    /// The ball stood on its nose on one finger and set spinning. It leans
    /// further and further out as it slows, and he has to dive for it.
    private func spin(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips) {
        let t = take.t
        let fall = 2.5 + 0.5 * take.seed
        let w = take.w * (1 - take.rise(fall + 0.95, fall + 1.35))
        let tip = V(0.27, 0.78, -0.05)
        /// The ball on the fingertip: its middle, the way it stands, and the fingertip under it.
        func standing(_ t: Float) -> (at: V, axis: V, tip: V) {
            let k = sat((t - 1.2) / (fall - 1.2))
            let lean = 0.05 + 0.5 * k * k
            let round = 5.5 * (t - 0.7)
            let out = V(cos(round), 0, sin(round))
            let under = tip + out * (0.02 * k)
            let axis = out * sin(lean) + up3 * cos(lean)
            return (under + axis * 0.083, axis, under)
        }
        let last = standing(fall)
        let drop = Flight(from: last.at, velocity: V(0.55, 0.8, 0), start: fall)
        let caught = fall + 0.3
        let got = drop.at(caught)
        let now = standing(min(t, fall))
        let whirl = 48 * (1 - exp(-max(0, min(t, fall) - 0.62) / 1.6))

        let ready = take.rise(0.1, 0.5)
        let wobble = sat((t - 1.2) / (fall - 1.2)) * (1 - take.rise(fall, fall + 0.15))
        let round = 5.5 * (t - 0.7)
        let lunge = pulse(t, fall + 0.04, 0.24, 0.5)
        var s = Stance()
        // He shifts about under it to keep it up.
        s.hips = V(0.014 * wobble * cos(round) + 0.1 * lunge, -0.015 * ready - 0.06 * lunge, 0.014 * wobble * sin(round))
        s.lean = 0.04 * ready + 0.4 * lunge
        s.farHeel = 0.4 * lunge
        stand(&sk, s, w)
        let hug = track(
            t, [(caught, got), (caught + 0.1, got + V(0.02, -0.04, 0)), (caught + 0.5, hugged(sk))])

        let lifted = take.rise(0.05, 0.5)
        let upright = rot(now.axis, whirl) * ballTurn(now.axis, laces: right3)
        let at: V, turn: Rotation
        if t < fall {
            at = mix3(sk.origin(.ball), now.at, lifted)
            turn = slerp(sk.turn(.ball), upright, lifted)
        } else if t < caught {
            at = drop.at(t)
            turn = rz(-7 * (t - fall)) * upright
        } else {
            at = hug
            turn = slerp(rz(-7 * (caught - fall)) * upright, ballTurn(right3), ease((t - caught) / 0.3))
        }
        look(&sk, at: at, w * ready)

        let set = take.rise(0.45, 0.68), grab = take.rise(fall + 0.05, caught)
        // The far hand round the ball, and then one finger under its nose.
        let beside = wrist(for: at, fingers: up3, palm: front3)
        let size = 1 + 0.35 * w * set * (1 - grab)
        let under = now.tip - V(-0.006, 0.097, -0.0185) * size
        arm(
            &sk, near: false, wrist: mix3(beside, under, set), elbow: V(-0.3, -1, -0.4), fingers: up3,
            palm: simd_normalize(mix3(front3, V(-1, 0, 0), set)), w * (1 - grab))
        // The near hand steadies it, sets it spinning with a swipe, and stands by.
        let steady = wrist(for: at, fingers: up3, palm: V(0, 0, -1))
        let nearAt = track(
            t,
            [
                (0.1, sk.origin(.handL)), (0.42, steady), (0.56, steady + V(-0.04, 0.02, 0)),
                (0.72, steady + V(0.11, -0.05, 0.02)), (1.1, sk.origin(.armL) + V(0.12, -0.2, 0.13)),
            ])
        arm(&sk, near: true, wrist: nearAt, elbow: V(-0.3, -0.8, 1), w * (1 - grab))
        for near in [true, false] {
            let side: Float = near ? 1 : -1
            let fingers = V(1, 0.1, 0), palm = V(0, 0.2, -side)
            arm(
                &sk, near: near, wrist: wrist(for: hug, fingers: fingers, palm: palm), elbow: V(-0.3, -0.6, side),
                fingers: fingers, palm: palm, w * grab)
        }
        place(&sk, at: at, turn, w)
        grips.far = Grip.hold.toward(Grip(index: 0, middle: 1, rest: 1, thumb: 0.9, size: 1.35), w * set * (1 - grab))
        grips.near = Grip.loose.toward(.open, w * take.span(0.3, 1.0, soft: 0.15)).toward(.hold, w * grab)
    }

    // MARK: A breather

    /// For a tired body: bent over with his hands on his knees, heaving;
    /// then a bottle from behind his back and a squirt of water through
    /// the facemask.
    private func breather(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips) {
        let t = take.t
        let w = take.w * (1 - take.rise(4.95, 5.35))
        let bent = take.rise(0.1, 0.75) * (1 - take.rise(2.3, 2.9))
        let heave = bent * sin(2 * .pi * 1.45 * (t - 0.6))
        let fetch = take.rise(2.4, 2.72) * (1 - take.rise(4.85, 5.15))
        let have = take.rise(2.6, 2.85) * (1 - take.rise(4.6, 4.85))
        let drink = take.rise(2.9, 3.3) * (1 - take.rise(4.15, 4.5))
        let squirt = take.span(3.38, 4.1, soft: 0.08)
        let shake = sin(2 * .pi * 3.3 * (t - 4.25)) * take.span(4.25, 4.86, soft: 0.14)
        var s = Stance()
        s.hips = V(-0.07 * bent, -0.05 * bent + 0.012 * heave, 0)
        s.lean = 0.78 * bent + 0.05 * heave - 0.08 * drink
        stand(&sk, s, w)
        let nod = -0.2 * bent + 0.05 * heave + 0.4 * drink
        sk.swivel(.head, ry(0.3 * shake * w) * rz(nod * w))

        // The far hand rests the ball on the far thigh.
        let rest = sk.origin(.calfR) + V(-0.01, 0.105, 0)
        let ff = V(0.8, -0.6, 0), pf = V(-0.6, -0.8, 0)
        arm(
            &sk, near: false, wrist: wrist(for: rest, fingers: ff, palm: pf), elbow: V(-0.5, 0.2, -1), fingers: ff,
            palm: pf, w * bent)
        place(&sk, at: rest, ballTurn(V(1, 0.15, 0)), w * bent)
        // The near hand on its knee; then behind him for the bottle, and up with it.
        arm(
            &sk, near: true, wrist: sk.origin(.calfL) + V(-0.015, 0.075, 0.035), elbow: V(-0.5, 0.2, 1),
            fingers: V(0.35, -1, 0.1), palm: V(-0.7, -0.3, -0.6), w * bent)
        arm(&sk, near: true, wrist: sk.point(.pelvis, V(-0.1, 0, 0.09)), elbow: V(-1, -0.2, 0.5), w * fetch)
        let mouth = sk.point(.head, V(0.145, 0.012, 0))
        let spout = simd_normalize(V(-0.96, -0.28, 0))
        // The palm is under the bottle, and the bottle points along the thumb.
        let under = V(spout.y, -spout.x, 0)
        let middle = mouth - spout * 0.14 + V(0, 0, 0.02)
        arm(
            &sk, near: true, wrist: middle - under * 0.03 - V(0, 0, 0.03), elbow: V(0.2, -1, 0.6), fingers: front3,
            palm: under, w * drink)
        sk.attach(Spare.bottle, to: .handL, at: V(0, -0.03, -0.03), rot: rz(-.pi / 2), scale: V(repeating: have * w))
        grips.near = Grip.loose.toward(.open, w * bent).toward(.hold, w * fetch)
        if squirt * w > 0.001 {
            // What does not go in runs off his chin.
            let chin = sk.point(.head, V(0.125, -0.03, 0))
            for (i, bone) in Spare.drops.enumerated() {
                let p = (t * 3.4 + Float(i) / 4).truncatingRemainder(dividingBy: 1)
                let fallen = 0.3 * p, out = Float(i % 2) * 2 - 1
                let drop = V(0.12 * fallen, -0.5 * Flight.gravity * fallen * fallen, out * (0.035 + 0.1 * fallen))
                let size = 1.7 * squirt * w * ease(p / 0.15) * (1 - ease((p - 0.75) / 0.25))
                sk.put(bone, at: chin + drop, rot: rx(.pi), scale: size)
            }
        }
    }

    // MARK: Fumbling when poked

    /// Startled, he jumps and the ball is out of his arm. He bats it up
    /// with one hand, then the other, and gets both arms round it at last.
    private func fumble(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips) {
        let t = take.t
        let w = take.w * (1 - take.rise(2.8, 3.2))
        let home = sk.origin(.ball), carried = sk.turn(.ball)
        let pop = Flight(from: home, velocity: V(0.5, 3.4, 0.06), start: 0.16)
        let bat1 = pop.start + 0.5
        let p1 = pop.at(bat1)
        let off1 = Flight(from: p1, velocity: V(-0.15, 2.9, -0.04), start: bat1)
        let bat2 = bat1 + 0.44
        let p2 = off1.at(bat2)
        let off2 = Flight(from: p2, velocity: V(0.2, 2.2, 0), start: bat2)
        let caught = bat2 + 0.36
        let got = off2.at(caught)
        // A hop off the ground with the fright, and quick feet while the ball is loose.
        let hopping = min(0.239, max(0, t - pop.start))
        let hop = 1.6 * hopping - 0.5 * Flight.gravity * hopping * hopping
        let tuck = sin(.pi * hopping / 0.239)
        let give = pulse(t, pop.start + 0.22, 0.07, 0.25)
        let panic = take.span(0.44, caught, soft: 0.14)
        let step = sin(2 * .pi * 4.5 * t)
        let close = take.rise(caught, caught + 0.4)
        var s = Stance()
        s.lean = curve(
            t,
            [
                (0.16, 0), (0.34, -0.14), (bat1, 0.15), (bat2, -0.02), (caught, 0.28), (caught + 0.4, 0.5),
                (2.35, 0.5), (2.75, 0.12),
            ])
        // He goes after it as far as he can without moving his feet from the spot.
        let after = curve(t, [(0.3, 0), (bat1, 0.08), (bat2, 0.03), (caught, 0.07), (caught + 0.45, 0.03), (2.75, 0)])
        s.hips = V(after, -0.05 * give - 0.05 * close, 0)
        s.near = V(0, 0.05 * tuck + 0.04 * panic * max(0, step) * max(0, step), 0)
        s.far = V(0, 0.03 * tuck + 0.04 * panic * max(0, -step) * max(0, -step), 0)
        s.nearHeel = 0.3 * tuck
        s.farHeel = 0.3 * tuck
        stand(&sk, s, w)
        sk.moveAll(by: V(0, hop * w, 0))
        let hug = track(
            t, [(caught, got), (caught + 0.1, got + V(0.01, -0.05, 0)), (caught + 0.45, hugged(sk))])
        let b1 = -10 * (bat1 - pop.start), b2 = b1 + 13 * (bat2 - bat1), b3 = b2 - 8 * (caught - bat2)
        let at: V, nose: Float
        if t < pop.start {
            at = home
            nose = 0
        } else if t < bat1 {
            at = pop.at(t)
            nose = -10 * (t - pop.start)
        } else if t < bat2 {
            at = off1.at(t)
            nose = b1 + 13 * (t - bat1)
        } else if t < caught {
            at = off2.at(t)
            nose = b2 - 8 * (t - bat2)
        } else {
            at = hug
            nose = mixf(b3, (b3 / (2 * .pi)).rounded() * 2 * .pi, ease((t - caught) / 0.35))
        }
        let go = take.rise(0.14, 0.3)
        let glance = take.span(caught + 0.75, caught + 1.2, soft: 0.16)
        look(&sk, at: at, w * go * (1 - glance))
        sk.swivel(.head, ry(-0.85 * sk.toViewer.z * glance * w))

        let sn = sk.origin(.armL), sf = sk.origin(.armR)
        // From the ball to the wrist of a hand that is under it, palm up.
        let below = V(-0.03, -0.068, 0)
        let nearAt = track(
            t,
            [
                (0.16, sk.origin(.handL)), (0.34, sn + V(0.2, 0.12, 0.1)), (bat1 - 0.1, p1 + below + V(0, -0.05, 0.03)),
                (bat1, p1 + below + V(0, 0, 0.03)), (bat1 + 0.12, p1 + below + V(0, 0.04, 0.03)),
                (bat2, sn + V(0.2, -0.06, 0.08)),
            ])
        let farAt = track(
            t,
            [
                (0.16, sk.origin(.handR)), (0.34, sf + V(0.16, 0.14, -0.08)), (bat1, sf + V(0.22, -0.02, -0.06)),
                (bat2 - 0.1, p2 + below + V(0, -0.05, -0.02)), (bat2, p2 + below + V(0, 0, -0.02)),
                (bat2 + 0.12, p2 + below + V(0, 0.04, -0.02)),
            ])
        let grab = take.rise(bat2 + 0.14, caught)
        for near in [true, false] {
            let side: Float = near ? 1 : -1
            arm(
                &sk, near: near, wrist: near ? nearAt : farAt, elbow: V(-0.3, -0.7, side), fingers: V(1, 0.2, 0),
                palm: V(-0.2, 1, 0), w * go * (1 - grab))
            let fingers = V(1, 0.1, 0), palm = V(0, 0.2, -side)
            arm(
                &sk, near: near, wrist: wrist(for: hug, fingers: fingers, palm: palm), elbow: V(-0.3, -0.6, side),
                fingers: fingers, palm: palm, w * grab)
        }
        place(&sk, at: at, rz(nose) * carried, w)
        grips.near = Grip.loose.toward(.open, w * go * (1 - grab)).toward(.hold, w * grab)
        grips.far = Grip.hold.toward(.open, w * go * (1 - grab))
    }

    // MARK: Flexing when poked

    /// Turned to whoever poked him: both arms up and squeezed, three times,
    /// with a look at each of them.
    private func flex(_ sk: inout Skeleton, _ take: Take, _ grips: inout Grips) {
        let t = take.t, w = take.w
        let up = take.rise(0.3, 0.75) * (1 - take.rise(2.65, 3.05))
        let squeeze = pulse(t, 0.85, 0.12, 0.35) + pulse(t, 1.45, 0.12, 0.35) + pulse(t, 2.05, 0.12, 0.4)
        let strain = 0.004 * squeeze * sin(95 * t)
        var s = Stance()
        s.hips = V(0, (-0.02 + 0.014 * squeeze) * up, 0)
        s.lean = (-0.06 - 0.04 * squeeze) * up
        s.splay = 0.5 * up
        stand(&sk, s, w)
        let toNear = take.span(1.25, 1.85, soft: 0.18), toFar = take.span(1.95, 2.55, soft: 0.18)
        sk.swivel(.head, ry(0.55 * (toFar - toNear) * w) * rz(-0.1 * (toNear + toFar) * w))
        for near in [true, false] {
            let side: Float = near ? 1 : -1
            let upper: Bone = near ? .armL : .armR
            let wrist = sk.origin(upper) + V(0.03, 0.17 + 0.015 * squeeze + strain, side * (0.14 - 0.035 * squeeze))
            arm(
                &sk, near: near, wrist: wrist, elbow: V(-0.1, -0.25, side), fingers: V(0, 0.8, -0.6 * side),
                palm: V(0, -0.6, -0.8 * side), w * up)
            // The upper arm swells as it is squeezed.
            let swell = 1 + 0.32 * squeeze * up * w
            sk.put(upper, at: sk.origin(upper), rot: sk.turn(upper), scale: V(swell, 1, swell))
        }
        place(&sk, at: sk.point(.handR, V(0, -0.035, 0.062)), sk.turn(.handR) * ballTurn(up3, laces: front3), w * up)
        grips.near = Grip.loose.toward(Grip(index: 1, middle: 1, rest: 1, thumb: 1, size: 1.2), w * up)
    }

    // MARK: Every frame

    /// The far hand around the nose of the ball, wherever the rig carries
    /// it: the palm against its far side, the fingers over the point.
    /// Walking or running with it the ball is carried high and tight: it
    /// turns up about its back point, which stays in the crook of the elbow,
    /// until the nose is at the chest, and comes in against the ribs, so the
    /// forearm lies along it from below and the elbow is pinned to the side.
    /// Standing, and whenever the ball or a turn needs the arms, it is where
    /// the rig holds it for a catch.
    private func carry(_ sk: inout Skeleton, _ m: LiveMotion) {
        var turn = sk.turn(.ball)
        var at = sk.origin(.ball)
        let grip = Float(m.grip), air = Float(m.air) * (1 - grip)
        let busy = max(Take(m)?.w ?? 0, sat(Float(max(
            abs(m.ballGesture), m.catching, m.pass?.presence ?? 0, m.poleGrip, m.touch, m.load))))
        let tight = m.hasLooseBall ? 0 : sat(Float(m.pace)) * (1 - air) * (1 - grip) * (1 - Float(m.sit)) * (1 - busy)
        if tight > 0.001 {
            let back = at - turn * V(cos(0.23), sin(0.23), 0) * 0.081
            turn = rz(0.42 * tight) * turn
            at = back + turn * V(cos(0.23), sin(0.23), 0) * 0.081 + V(-0.012, 0.008, -0.006) * tight
        }
        let along = turn * V(cos(0.23), sin(0.23), 0)
        // The laces come round to whichever side is seen.
        let roll = -0.5 * (1 - cos(Float(m.heading))) * Float.pi
        sk.put(.ball, at: at, rot: rot(along, roll) * turn)
        var palm = V(0, 0.3, 1)
        palm = simd_normalize(palm - simd_dot(palm, along) * along)
        let hold = Rotation(columns: (simd_cross(-along, palm), -along, palm))
        let wrist = at + along * 0.026 - palm * 0.03 + V(0, -0.006, 0)
        let reach = sk.limb(
            .armR, .elbowR, from: sk.origin(.armR), to: wrist, pole: mix3(V(-0.6, -0.5, -0.6), V(-0.35, -1, -0.25), tight))
        sk.put(.handR, at: reach.end, rot: hold)
    }

    /// Both gloves take alternating holds on the pole, and the oval is
    /// tucked tight against the belly, under the jersey's front, where it
    /// stays as the body swings and leans, not held up in the air before
    /// the chest by arms that are on the pole.
    private func pole(_ sk: inout Skeleton, _ m: LiveMotion, _ grips: inout Grips) {
        let w = ease(Float(m.poleGrip) / 0.94)
        let d = Drive(m, run: 3)
        let grasp = Grip(index: 0.83, middle: 0.94, rest: 0.98, thumb: 0.78)
        for near in [true, false] {
            let point = near ? d.hand : d.other
            let sign: Float = near ? 1 : -1
            let wrist = V(point.x - 0.03, point.y, sign * 0.027)
            arm(&sk, near: near, wrist: wrist, elbow: V(0.03, -1, sign * 0.18),
                fingers: V(1, 0.04, -sign * 0.27), palm: V(0, 0, -sign), w)
        }
        let trunk = sk.turn(.trunk)
        let center = sk.point(.trunk, V(0.113, 0.14, -0.015))
        let laces = trunk * V(1, -0.2, 0.3 * cos(Float(m.heading)))
        place(&sk, at: center, ballTurn(trunk * V(0.25, 1, 0), laces: laces), w)
        grips.near = grips.near.toward(grasp, w)
        grips.far = grips.far.toward(grasp, w)
    }

    /// Close around the actual returning projectile. The bending knees,
    /// off hand and throwing arm have different jobs once it is secured.
    private func gather(_ sk: inout Skeleton, _ m: LiveMotion, _ ball: BallGather, _ grips: inout Grips) {
        let t = Float(ball.phase)
        let close = ball.caught ? 1 : ease(t / 0.43)
        let lift = ball.caught ? 1 : Float(BallGather.lift(at: ball.phase))
        let low = close * (1 - lift)
        let tuck = ease((t - 0.64) / 0.36)
        var stance = Stance()
        stance.hips = V(-0.045, -0.23, 0)
        stance.lean = 1.06
        stance.twist = -0.12
        stance.near = V(0.045, 0, 0.015)
        stance.far = V(-0.055, 0, -0.015)
        stand(&sk, stance, low)

        // Work backwards from the projected centre, allowing for the
        // depth of the ball between the hands as the player turns.
        let z: Float = ball.caught ? -0.071 * ease(t) : -0.071 * lift
        let normal = ry(Float(m.heading)) * right3
        let center = V(0, Float(ball.center.y), z) + normal * (Float(ball.center.x) - normal.z * z)
        if t > 0.55 { carry(&sk, m) }
        let secure = ball.caught ? ease(t / 0.3) : ease((t - 0.34) / 0.18)
        for near in [false, true] {
            let side: Float = near ? 1 : -1
            let wrist = center + mix3(V(-0.025, -0.028, side * 0.06), V(-0.016, 0.031, side * 0.058), low)
            let fingers = V(0.65, 0.68 - 1.42 * low, -0.23 * side)
            let palm = V(0.1, 0.35 - 0.66 * low, -side)
            arm(&sk, near: near, wrist: wrist, elbow: V(-0.4, -0.6, 0.7 * side),
                fingers: fingers, palm: palm, close * (1 - tuck))
        }
        let grip = Grip.open.toward(.hold, secure)
        grips.far = Grip.loose.toward(grip, close)
        grips.near = Grip.loose.toward(grip, close * (1 - tuck))
        look(&sk, at: center, close * (1 - tuck) * 0.72, most: 0.55)
        guard ball.attached else {
            sk.hide(.ball)
            return
        }
        // While it is caught let the fingers actually cover the leather.
        // Match the last free-flight rotation before easing to the laces-up carry.
        let flight = ry(Float(m.heading)) * rz(Float(ball.angle)) * rx(-Float(ball.roll))
        let rot = ballTurn(flight * right3, laces: flight * front3)
        sk.put(.ball, at: center, rot: slerp(rot, sk.turn(.ball), tuck))
    }

    /// The simulation owns the projectile. This cast owns only the body:
    /// an empty running hand, an overarm extension and a low, balanced scoop.
    private func looseBall(_ sk: inout Skeleton, _ m: LiveMotion, _ grips: inout Grips) {
        let d = Drive(m, run: 2.83)
        if m.hasLooseBall, d.grip < 0.05, d.sit < 0.05 {
            let moving = sat(d.pace) * (1 - d.air)
            let shoulder = sk.origin(.armR)
            let rest = V(0.035, -0.30, 0)
            // Walking and running, the rig swings this arm as it does the
            // other (Biped, AthleteGait); here it only hangs at rest.
            arm(&sk, near: false, wrist: shoulder + rest, elbow: V(-0.5, -1, -0.2), 1 - moving)
            grips.far = .loose
        }

        if m.hasLooseBall, let ball = m.gather {
            gather(&sk, m, ball, &grips)
            return
        }
        let gesture = min(1, max(-1, Float(m.ballGesture)))
        if gesture > 0.001 {
            let follow = ease(gesture)
            var s = Stance()
            s.lean = 0.23
            s.twist = -0.24
            s.hips = V(0.018, -0.018, 0)
            s.near = V(0.045, 0, 0)
            s.farHeel = 0.25
            stand(&sk, s, follow)
            let shoulder = sk.origin(.armR)
            // The elbow leads above the shoulder, then the forearm follows
            // through toward the target rather than pushing straight out.
            let offset: V
            if m.hasLooseBall {
                // After release this value falls back to zero: the hand
                // sweeps down and relaxes instead of reversing the windup.
                offset = track(gesture, [(0, V(0.04, -0.28, 0)), (0.45, V(0.23, -0.16, 0.04)),
                                         (1, V(0.29, 0.07, 0.04))])
            } else {
                offset = track(gesture, [(0, V(0.16, -0.17, 0.02)), (0.55, V(-0.07, 0.14, -0.035)),
                                         (0.85, V(0.18, 0.18, 0.015)), (1, V(0.29, 0.07, 0.04))])
            }
            arm(&sk, near: false, wrist: shoulder + offset,
                elbow: mix3(V(-0.7, 0.2, -0.6), V(0.2, -0.8, -0.5), follow),
                fingers: V(1, -0.5 * follow, 0.1), palm: V(0, 0.7, 0.7), sat(gesture * 5))
            arm(&sk, near: true, wrist: sk.origin(.armL) + V(0.1, -0.19, 0.005),
                elbow: V(-0.3, -0.8, 0.8), follow * 0.6)
            grips.far = (m.hasLooseBall ? Grip.loose : Grip.hold).toward(.open, sat(follow * 1.5))
            if !m.hasLooseBall {
                place(&sk, at: sk.point(.handR, V(0, -0.025, 0.05)), ballTurn(V(1, 0.2, 0)), sat(gesture * 5))
            }
        }
        // Set both palms around the returning ball, then absorb the catch
        // by pulling the wrists back in towards the tucked position.
        let receipt = sat(Float(m.catching))
        if receipt > 0.001 {
            let center = mix3(V(0.13, 0.63, -0.065), V(0.307, 0.65, 0), receipt)
            for near in [false, true] {
                let side: Float = near ? 1 : -1
                arm(&sk, near: near, wrist: center + V(-0.025, -0.028, side * 0.06),
                    elbow: V(-0.4, -0.6, 0.7 * side), fingers: V(0.65, 0.68, -0.23 * side),
                    palm: V(0.1, 0.35, -side), sat(receipt * 2.8))
            }
            grips.near = Grip.loose.toward(.open, receipt)
            grips.far = Grip.loose.toward(.open, receipt)
            look(&sk, at: center, receipt * 0.72, most: 0.48)
        }
        if m.hasLooseBall { sk.hide(.ball) }
    }

    /// A stronger light along the far edge, so that a dark kit keeps its
    /// outline, and a little more contrast than the photographed cast.
    var grade: Grade {
        Grade(rim: V4(0.075, 0.095, 0.125, 1), light: V4(1.6, 1.3, 1.45, 1.05), tone: V4(1.08, 1.02, 0, 1))
    }

    /// How much he is simply standing: not stepping, in the air, holding
    /// on, sitting, in a turn or busy with the ball. As the rig reckons it.
    private func atEase(_ m: LiveMotion) -> Float {
        let grip = Float(m.grip), air = Float(m.air) * (1 - grip)
        let planted = (1 - air) * (1 - grip)
        let moving = Float(m.pace) * planted
        let idle = (1 - moving) * planted * (1 - Float(m.sit) * planted)
        let handle = Float(max(abs(m.ballGesture), m.catching, m.pass?.presence ?? 0))
        let busy = max(Take(m)?.w ?? 0, sat(handle), sat(Float(m.load)), sat(Float(m.touch)), sat(Float(m.poleGrip)))
        return ease(idle) * (1 - busy)
    }

    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        var grips = Grips()
        // Feet under the shoulders, not under the hips, when he stands.
        // Each leg swings out from the hip as it is; the soles stay flat.
        let still = atEase(m)
        if still > 0.001 {
            for (sign, leg) in [(Float(1), [Bone.thighL, .calfL, .footL]), (-1, [.thighR, .calfR, .footR])] {
                let out = rx(-sign * 0.044 * still)
                sk.move(leg, turn: out, about: sk.origin(leg[0]))
                sk.swivel(leg[2], out.transpose)
            }
        }
        if !m.hasLooseBall { carry(&sk, m) }
        if m.hasLooseBall || abs(m.ballGesture) > 0.001 {
            looseBall(&sk, m, &grips)
        } else if let take = Take(m), take.w > 0.001 {
            switch take.name {
            case "toss": toss(&sk, take, &grips)
            case "bounce": bounce(&sk, take, &grips)
            case "dance": dance(&sk, take, &grips, dropped: m.air > 0.002)
            case "finger": finger(&sk, take, &grips)
            case "spike": spike(&sk, take, &grips)
            case "spin": spin(&sk, take, &grips)
            case "breather": breather(&sk, take, &grips)
            case "fumble": fumble(&sk, take, &grips)
            case "flex": flex(&sk, take, &grips)
            // The other dances: FootballDances/FootballDances.swift.
            default: routine(&sk, take, &grips, m)
            }
        }
        if m.poleGrip > 0.001, !m.hasLooseBall { pole(&sk, m, &grips) }
        tuck(&sk, m, &grips)
        if let pass = m.pass, pass.presence > 0.001 { passing(&sk, m, pass, &grips) }
        fingers(&sk, near: true, grips.near)
        fingers(&sk, near: false, grips.far)
        AthleteTailoring.poseWaist(&sk)
        AthleteTailoring.poseHips(&sk)
        AthleteTailoring.poseJointTube(&sk, upper: .armL, lower: .elbowL, rings: Spare.elbowL, length: 0.166, span: 0.030)
        AthleteTailoring.poseJointTube(&sk, upper: .armR, lower: .elbowR, rings: Spare.elbowR, length: 0.166, span: 0.030)
        // The model's head on its chest's own neck, once every turn has
        // said where he looks; none of them reaches for the head after this.
        if modelKnuckles != nil { FootballModel.seat(&sk) }
        // Last of all, the whole figure goes round (LoopCore/PoleDismount.swift).
        AerialRig.tumble(&sk, m)
    }

    /// A back tuck off a wall: the knees come up to the chest and the free
    /// hand takes the near shin, while the ball stays under the other arm.
    /// The tuck opens again at both ends of the turn.
    private func tuck(_ sk: inout Skeleton, _ m: LiveMotion, _ grips: inout Grips) {
        let spin = abs(Float(m.tumble))
        guard spin > 0.001 else { return }
        let w = sin(min(1, spin / (2 * .pi)) * .pi)
        for side: Float in [-1, 1] {
            let hip = sk.origin(AerialRig.limbs(side).thigh)
            // Heels in under the seat, so that the knees come up to the chest.
            AerialRig.foot(&sk, side, hip + V(0.09, -0.07, side * 0.05), w, pitch: -0.6, pole: V(0.8, 1, side * 0.15))
        }
        let hip = sk.origin(.thighL)
        AerialRig.hand(&sk, 1, hip + V(0.19, 0.06, 0.09), w, pole: V(-0.2, -0.5, 1))
        grips.near = grips.near.toward(.hold, w)
        // Going over backwards the eyes look for the ground behind.
        sk.swivel(.head, rz(0.22 * w))
    }
}

// MARK: - The pass the player aims

/// The pointer rests on him and the ball comes up beside his ear; a drag
/// aims it and letting go throws it (LoopCore/AimedThrow.swift). He throws
/// as a passer does: side on with the weight back, a step toward where it
/// is going, the hips and then the shoulders coming round, the elbow ahead
/// of the hand, and the arm on through across the body after it has gone.
/// The simulation owns the ball from the moment it leaves the hand.
extension FootballCast {
    /// A smooth way through `keys`, each at its time. Unlike `track` it
    /// does not stop at any of them, as an arm does not on its way through
    /// a throw; it leaves the first and comes to the last at rest.
    private func through(_ t: Float, _ keys: [(Float, V)]) -> V {
        guard let first = keys.first, let last = keys.last else { return .zero }
        if t <= first.0 { return first.1 }
        if t >= last.0 { return last.1 }
        var i = 0
        while i + 2 < keys.count, t >= keys[i + 1].0 { i += 1 }
        func slope(_ j: Int) -> V {
            guard j > 0, j < keys.count - 1 else { return .zero }
            return (keys[j + 1].1 - keys[j - 1].1) / (keys[j + 1].0 - keys[j - 1].0)
        }
        let a = keys[i], b = keys[i + 1], span = b.0 - a.0
        let u = (t - a.0) / span, u2 = u * u, u3 = u2 * u
        return a.1 * (2 * u3 - 3 * u2 + 1) + slope(i) * (span * (u3 - 2 * u2 + u))
            + b.1 * (3 * u2 - 2 * u3) + slope(i + 1) * (span * (u3 - u2))
    }
    private func through(_ t: Float, _ keys: [(Float, Float)]) -> Float {
        through(t, keys.map { ($0.0, V($0.1, 0, 0)) }).x
    }

    /// The moments of the delivery, in seconds from the arm starting
    /// forward: the step, the elbow coming through, the ball leaving
    /// (`PassPose.releaseAt`), the arm across the body, and standing up.
    private enum Pitch {
        static let step: Float = 0.07, lead: Float = 0.14
        static let release = Float(PassPose.releaseAt)
        static let across: Float = 0.33, done: Float = 0.52
    }

    private func passing(_ sk: inout Skeleton, _ m: LiveMotion, _ pass: PassPose, _ grips: inout Grips) {
        let w = Float(pass.presence)
        let ahead = cos(Float(m.heading))
        // He throws with the arm the viewer sees, so that the ball and the
        // chest are in view whichever way he faces. Half way through a turn
        // to the other side the ball is at his chest in both hands, and it
        // goes up again in the other one.
        let s: Float = ahead >= 0 ? 1 : -1
        let near = s > 0
        let up = ease((abs(ahead) - 0.3) / 0.5)
        let d = Float(pass.draw), loft = Float(pass.loft), t = Float(pass.clock)
        let high = sat((loft - 0.3) / 0.9)
        let to = V(cos(loft), sin(loft), 0)

        // The body: how far the chest and the hips are turned from square
        // to where it is going, and how far it leans that way.
        let chest = up * through(t, [
            (0, 1.0 + 0.2 * d), (Pitch.step, 1.06 + 0.2 * d), (Pitch.lead, 0.42), (Pitch.release, -0.14),
            (Pitch.across, -0.62), (Pitch.done, -0.5),
        ])
        let hips = up * through(t, [
            (0, 0.72), (Pitch.step, 0.3), (Pitch.lead, -0.02), (Pitch.release, -0.12), (Pitch.across, -0.3),
            (Pitch.done, -0.24),
        ])
        let back = 0.05 + 0.09 * d + 0.2 * high
        let lean = (0.35 + 0.65 * up) * through(t, [
            (0, -back), (Pitch.step, -back - 0.03), (Pitch.lead, 0.02 - 0.12 * high),
            (Pitch.release, 0.13 - 0.14 * high), (Pitch.across, 0.34 - 0.1 * high), (Pitch.done, 0.24),
        ])
        // The feet: the one on the throwing side behind and turned out, the
        // other stepping toward where it is going as the arm starts.
        let rear: Bone = near ? .footL : .footR, lead: Bone = near ? .footR : .footL
        let ankles = [sk.origin(.footL), sk.origin(.footR)], soles = [sk.turn(.footL), sk.turn(.footR)]
        let turnedOut = 0.8 - 0.55 * ease((t - Pitch.release) / 0.2)
        // A foot that has somewhere to go is picked up on the way there.
        let stepping = 0.036 * sin(.pi * w)
        let stride = through(t, [(0, 0.09), (Pitch.step, 0.135), (Pitch.lead, 0.17), (Pitch.done, 0.17)])
        let strideLift = 0.028 * ease(t / 0.035) * (1 - ease((t - 0.06) / 0.07))
        let trail = through(t, [(0, -0.1), (Pitch.release, -0.1), (Pitch.across, -0.05), (Pitch.done, -0.025)])
        let heel = through(t, [(0, 0), (Pitch.lead, 0.12), (Pitch.release, 0.5), (Pitch.across, 1.0), (Pitch.done, 0.65)])
        let shift = V(
            through(t, [(0, -0.028 - 0.02 * d), (Pitch.step, -0.008), (Pitch.lead, 0.03), (Pitch.release, 0.05),
                (Pitch.across, 0.066), (Pitch.done, 0.055)]) * up,
            through(t, [(0, -0.03 - 0.016 * d), (Pitch.step, -0.046), (Pitch.lead, -0.042), (Pitch.release, -0.03),
                (Pitch.across, -0.036), (Pitch.done, -0.02)]),
            0)
        let rearStep = V((trail - sk.origin(rear).x) * up, stepping * up, 0)
        let leadStep = V((stride - sk.origin(lead).x) * up, (stepping + strideLift) * up, 0)
        sk.move(Self.above, by: shift * w)
        let root = sk.origin(.pelvis)
        sk.move(Self.hips, turn: ry(-s * hips * w), about: root)
        sk.move(Self.chest, turn: rz(-lean * w) * ry(-s * chest * w), about: root)
        // Each leg again under where the hips now are, the knee over its
        // foot. The ball of the foot stays down while the heel comes up.
        let tread = V(0.122, -0.081, 0)
        for (i, isNear) in [true, false].enumerated() {
            let isRear = isNear == near
            let yaw = ry(-s * (isRear ? turnedOut : 0.3) * up * w)
            let turned = yaw * soles[i]
            let lifted = turned * rz(-(isRear ? heel : 0) * up * w)
            let ankle = ankles[i] + (isRear ? rearStep : leadStep) * w + turned * tread - lifted * tread
            let thigh: Bone = isNear ? .thighL : .thighR
            let knee = yaw * V(1, 0.1, (isNear ? 1 : -1) * 0.2 * w)
            let reach = sk.limb(thigh, isNear ? .calfL : .calfR, from: sk.origin(thigh), to: ankle, pole: knee)
            sk.put(isNear ? .footL : .footR, at: reach.end, rot: lifted)
        }

        // The ball: at the chest in both hands, up beside the ear, back a
        // little as the elbow starts forward, over the top, and out of the
        // hand where the simulation takes it over. After that it is only
        // where the empty hand goes.
        let head = sk.point(.head, Helmet.centre)
        let shoulder = sk.origin(near ? .armL : .armR), other = sk.origin(near ? .armR : .armL)
        let atChest = (shoulder + other) * 0.5 + V(0.135, -0.125, 0)
        let cocked = mix3(atChest, head + V(-0.15 - 0.05 * d, 0.005 + 0.03 * d, s * 0.125), up)
        let leaves = V(Float(pass.release.x), Float(pass.release.y), s * 0.07)
        let ball = through(t, [
            (0, cocked), (Pitch.step, cocked + V(-0.035, -0.04, 0) * up), (Pitch.lead, head + V(-0.035, 0.115, s * 0.125)),
            (Pitch.release, leaves), (Pitch.across, shoulder + V(0.16, -0.23, -s * 0.16)),
            (Pitch.done, shoulder + V(0.09, -0.28, -s * 0.09)),
        ])
        let palm = simd_normalize(through(t, [
            (0, mix3(V(0.25, 0.3, -s), V(0.8, 0.25, -s * 0.45), up)), (Pitch.lead, V(0.8, 0.55, 0)), (Pitch.release, to),
            (Pitch.across, V(0.15, -0.6, s * 0.75)), (Pitch.done, V(0.1, -0.5, s * 0.8)),
        ]))
        let along = simd_normalize(through(t, [
            (0, mix3(V(0.55, 0.75, 0), V(-0.25, 0.95, 0), up)), (Pitch.lead, V(-0.55, 0.8, 0)),
            (Pitch.release, V(-sin(loft), cos(loft), 0) * 0.8 + to * 0.6), (Pitch.across, V(0.75, -0.65, -s * 0.1)),
            (Pitch.done, V(0.5, -0.85, 0)),
        ]))
        let elbow = through(t, [
            (0, mix3(V(-0.2, -0.9, s * 0.4), V(-0.9, -0.05, s * 0.4), up)), (Pitch.lead, V(0.5, -0.2, s * 0.6)),
            (Pitch.release, V(0.1, -0.8, s * 0.6)), (Pitch.across, V(-0.4, -0.3, s * 0.9)),
            (Pitch.done, V(-0.5, -0.6, s * 0.6)),
        ])
        // The hand is turned with its palm squared to its fingers. The
        // wrist goes where that puts the ball on the path, so that it
        // leaves the hand exactly where its flight begins.
        let flat = palm - simd_dot(palm, along) * along
        let facing = simd_length_squared(flat) > 1e-6 ? simd_normalize(flat) : palm
        arm(&sk, near: near, wrist: ball - along * 0.03 - facing * 0.062, elbow: elbow, fingers: along, palm: palm, w)
        if !m.hasLooseBall {
            let nose = simd_normalize(through(t, [
                (0, mix3(V(0.9, 0.4, 0), V(0.1, 0.95, s * 0.1), up)), (Pitch.lead, V(0.35, 0.9, 0)), (Pitch.release, to),
            ]))
            place(&sk, at: sk.point(near ? .handL : .handR, V(0, -0.03, near ? -0.062 : 0.062)), ballTurn(nose, laces: -palm), w)
        }

        // The other arm: a hand on the ball for a short one, out toward
        // where a long one is going, then pulled in to the ribs as the
        // shoulders come round.
        let pointing = ease((d - 0.05) / 0.3) * up
        let level = min(1.0, max(-0.3, loft)) * 0.75
        let out = other + V(0.29 * cos(level), 0.29 * sin(level) - 0.035, -s * 0.03)
        let steady = mix3(ball + V(0.05, -0.035, -s * 0.055), out, pointing)
        let free = through(t, [
            (0, steady), (Pitch.lead, other + V(0.13, -0.1, s * 0.04)), (Pitch.release, other + V(0.05, -0.17, s * 0.07)),
            (Pitch.across, other + V(-0.03, -0.2, s * 0.05)), (Pitch.done, other + V(0, -0.25, s * 0.03)),
        ])
        let reaching = pointing * (1 - ease(t / 0.1))
        arm(
            &sk, near: !near, wrist: free, elbow: V(-0.25, -0.9, -s * 0.45),
            fingers: reaching > 0.5 ? V(cos(level), sin(level), 0) : nil, palm: reaching > 0.5 ? V(0.1, -1, 0) : nil, w)

        // The eyes stay on where it is going.
        look(&sk, at: sk.point(.head, Helmet.centre) + to * 2, w, most: 1.35)

        let letGo = ease((t - (Pitch.release - 0.035)) / 0.05)
        let relaxed = ease((t - Pitch.across) / 0.2)
        let throwing = Grip.hold.toward(.open, letGo).toward(.loose, relaxed)
        let steadying = Grip.loose.toward(.open, 0.5 * reaching)
        if near {
            grips.near = grips.near.toward(throwing, w)
            grips.far = grips.far.toward(steadying, w)
        } else {
            grips.far = grips.far.toward(throwing, w)
            grips.near = grips.near.toward(steadying, w)
        }
    }
}
