import CoreGraphics
import CoreText
import Foundation
import ImageIO
import LoopCore
import simd

/// The football player as one whole model made in Tripo, bound to the rig
/// the uniform built in code uses. Every NFL team's home uniform is worn
/// on the same body: Tripo painted each anew from a photograph of it, and
/// each texture was moved onto this body's layout (TripoFootballTests.rebake).
/// An away uniform, or a team without a texture, is the one made in code.
///
/// Files: Media/Football/Body.glb (decoded, Mixamo joint names, facing +x,
/// one unit tall) and Media/Football/<team id>.jpg. LILLOOP_FOOTBALL_MODEL
/// and LILLOOP_FOOTBALL_TEAMS (a folder) stand in for them when set.
/// LILLOOP_FOOTBALL_NECK=old holds the head, neck and chest as they were
/// before the head was seated on the chest (`seated`), to compare.
enum FootballModel {
    private static let bundle =
        Bundle.main.url(forResource: "LilLoop_LoopArt", withExtension: "bundle").flatMap(Bundle.init(url:)) ?? Bundle.module
    private static let environment = ProcessInfo.processInfo.environment

    /// The team whose uniform the body was made in; its own texture is theirs.
    static let ownTeam = "nfl-lar"

    /// The head sits on the chest's own neck, the chest stands over its
    /// hips, and the helmet is one hard piece that stops at the pads
    /// (FootballCast.tune and finish, `seat`, `helmeted`).
    static let seated = environment["LILLOOP_FOOTBALL_NECK"] != "old"

    static let shared: RiggedModel? = {
        let url = environment["LILLOOP_FOOTBALL_MODEL"].map(URL.init(fileURLWithPath:))
            ?? bundle.url(forResource: "Body", withExtension: "glb", subdirectory: "Media/Football")
        guard let url, let data = try? Data(contentsOf: url),
            let model = try? RiggedModel(glb: data), let texture = model.texture, proportions(model) != nil
        else { return nil }
        return withoutBall(model, texture)
    }()

    /// What each point is made of. The body is the same under every
    /// uniform, so its own texture tells skin from cloth for all of them.
    static let finish: [UV]? = shared.flatMap { model in model.texture.map { finishes(model, $0) } }

    private final class Pages: @unchecked Sendable {
        let lock = NSLock()
        var photographed: [String: CGImage?] = [:]
        var worn: [String: CGImage?] = [:]
    }
    private static let pages = Pages()

    /// The team whose home uniform the kit wears on the body, or nil when
    /// the uniform made in code is worn instead.
    private static func team(of kit: SportsKit) -> String? {
        guard shared != nil, !kit.away else { return nil }
        return kit.team(for: .football)?.id ?? ownTeam
    }

    /// The team's home uniform as Tripo painted it from the photograph.
    /// The caller holds the lock.
    private static func photographed(_ team: String) -> CGImage? {
        if let known = pages.photographed[team] { return known }
        let url = environment["LILLOOP_FOOTBALL_TEAMS"].map { URL(fileURLWithPath: $0).appendingPathComponent(team + ".jpg") }
            ?? bundle.url(forResource: team, withExtension: "jpg", subdirectory: "Media/Football")
        var image = url.flatMap { CGImageSourceCreateWithURL($0 as CFURL, nil) }.flatMap {
            CGImageSourceCreateImageAtIndex($0, 0, nil)
        }
        if image == nil, team == ownTeam { image = shared?.texture }
        let page = image.flatMap { scaled($0, to: 1024) }
        pages.photographed[team] = page
        return page
    }

    /// The home uniform on the body as the kit wears it: the photograph's
    /// with the skin in the kit's tone and the kit's number on the chest
    /// and the back. Nil when the uniform made in code is worn instead.
    static func page(for kit: SportsKit) -> CGImage? {
        guard let team = team(of: kit) else { return nil }
        let number = min(99, max(0, kit.number))
        let key = "\(team)/\(kit.tone.rawValue)/\(number)"
        pages.lock.lock()
        defer { pages.lock.unlock() }
        if let known = pages.worn[key] { return known }
        let page = photographed(team).flatMap { worn($0, tone: kit.tone.rgb, number: String(number), colors: kit.colors(for: .football)) }
        pages.worn[key] = page
        return page
    }

    static func uses(_ kit: SportsKit) -> Bool {
        guard let team = team(of: kit) else { return false }
        pages.lock.lock()
        defer { pages.lock.unlock() }
        return photographed(team) != nil
    }

    // MARK: The kit's choices on a photographed uniform

    /// Where texels of the page lie on the body: those of bare skin, and
    /// those of the chest and of the back with their place on a number
    /// seen from in front or from behind (0...1 across, 0...1 down).
    struct Layout {
        var size = 0
        var skin: [Int] = []
        /// Legs, where a photographed player's skin may show that the body's own texture covers.
        var legs: [Int] = []
        var front: [(texel: Int, at: UV)] = []
        var back: [(texel: Int, at: UV)] = []
        /// Texels some triangle is drawn from; the rest is padding between
        /// the page's islands, which filtering at their edges still reads.
        var covered: [Bool] = []
        /// Width over height of each number's field.
        var frontAspect: Float = 1, backAspect: Float = 1
    }

    static let layout: Layout? = shared.flatMap { model in finish.flatMap { layout(model, $0, size: 1024) } }

    /// Every triangle of bare skin or of the chest drawn into the page, a
    /// texel at a time, to find where on the body each texel is.
    static func layout(_ model: RiggedModel, _ finish: [UV], size: Int) -> Layout? {
        guard let hipL = at(model, "RightUpLeg"), let hipR = at(model, "LeftUpLeg"),
            let armL = at(model, "RightArm"), let armR = at(model, "LeftArm"),
            model.normals.count == model.positions.count, finish.count == model.positions.count
        else { return nil }
        let hip = (hipL.y + hipR.y) / 2, chest = (armL.y + armR.y) / 2 - hip
        let middle = (armL.z + armR.z) / 2
        // The numbers' fields: across the chest below the yoke and above
        // the belly, and larger across the back.
        let fields: [(top: Float, bottom: Float, half: Float)] = [
            (hip + 0.86 * chest, hip + 0.40 * chest, 0.075), (hip + 0.9 * chest, hip + 0.34 * chest, 0.092),
        ]
        let follow = follow(model)
        func main(_ i: Int) -> Bone? {
            let w = model.weights[i]
            var best = 0
            for k in 1..<4 where w[k] > w[best] { best = k }
            return follow[model.joints[i][best]]
        }
        // Which way the chest faces is read from where its points are, in
        // front of or behind the middle of the body at their height; the
        // skin's normals need not point out.
        let torso = model.positions.indices.filter {
            let p = model.positions[$0]
            return main($0) == .trunk && p.y > fields[0].bottom && p.y < fields[0].top && abs(p.z - middle) < fields[1].half
        }
        guard !torso.isEmpty else { return nil }
        let ahead = torso.reduce(Float(0)) { $0 + model.positions[$1].x } / Float(torso.count)
        let outward: Float = torso.reduce(Float(0)) { $0 + (model.positions[$1].x - ahead) * model.normals[$1].x } < 0 ? -1 : 1
        var out = Layout(size: size)
        out.covered = [Bool](repeating: false, count: size * size)
        out.frontAspect = 2 * fields[0].half / (fields[0].top - fields[0].bottom)
        out.backAspect = 2 * fields[1].half / (fields[1].top - fields[1].bottom)
        let n = Float(size)
        for t in stride(from: 0, to: model.indices.count - 2, by: 3) {
            let c = [Int(model.indices[t]), Int(model.indices[t + 1]), Int(model.indices[t + 2])]
            let skin = c.filter { finish[$0].x == Paint.Material.skin.rawValue }.count >= 2
            let cloth = c.allSatisfy { main($0) == .trunk || main($0) == .pelvis }
            let leg = !skin && c.filter { [.thighL, .thighR, .calfL, .calfR].contains(main($0)) }.count >= 2
            let a = model.uvs[c[0]] * n, b = model.uvs[c[1]] * n, d = model.uvs[c[2]] * n
            let area = (b.x - a.x) * (d.y - a.y) - (d.x - a.x) * (b.y - a.y)
            guard abs(area) > 1e-9 else { continue }
            let x0 = max(0, Int(min(a.x, b.x, d.x))), x1 = min(size - 1, Int(max(a.x, b.x, d.x)))
            let y0 = max(0, Int(min(a.y, b.y, d.y))), y1 = min(size - 1, Int(max(a.y, b.y, d.y)))
            guard x0 <= x1, y0 <= y1 else { continue }
            for y in y0...y1 {
                for x in x0...x1 {
                    let p = UV(Float(x) + 0.5, Float(y) + 0.5)
                    let wb = ((p.x - a.x) * (d.y - a.y) - (d.x - a.x) * (p.y - a.y)) / area
                    let wd = ((b.x - a.x) * (p.y - a.y) - (p.x - a.x) * (b.y - a.y)) / area
                    let wa = 1 - wb - wd
                    guard wa >= -0.02, wb >= -0.02, wd >= -0.02 else { continue }
                    let texel = y * size + x
                    out.covered[texel] = true
                    guard skin || cloth || leg else { continue }
                    if leg {
                        out.legs.append(texel)
                        continue
                    }
                    if skin {
                        out.skin.append(texel)
                        continue
                    }
                    let point = model.positions[c[0]] * wa + model.positions[c[1]] * wb + model.positions[c[2]] * wd
                    let facing = outward * (model.normals[c[0]] * wa + model.normals[c[1]] * wb + model.normals[c[2]] * wd).x
                    let side = (point.z - middle)
                    // A margin around each field is kept too: the
                    // photograph's number may reach past where ours goes.
                    func inField(_ at: UV) -> Bool { at.x > -0.2 && at.x < 1.2 && at.y > -0.15 && at.y < 1.15 }
                    if facing > 0.3, point.x > ahead {
                        let f = fields[0]
                        let at = UV(0.5 - side / (2 * f.half), (f.top - point.y) / (f.top - f.bottom))
                        if inField(at) { out.front.append((texel, at)) }
                    } else if facing < -0.3, point.x < ahead {
                        let f = fields[1]
                        let at = UV(0.5 + side / (2 * f.half), (f.top - point.y) / (f.top - f.bottom))
                        if inField(at) { out.back.append((texel, at)) }
                    }
                }
            }
        }
        return out
    }

    /// The photographed uniform with the kit's skin tone and number. The
    /// skin keeps the photograph's light and shade at the new colour. The
    /// photograph's own numbers stand out from the cloth around them; they
    /// become cloth, and the kit's number is printed there in the plain
    /// athletic type of the uniform made in code.
    static func worn(_ page: CGImage, tone: Int, number: String, colors: KitColors) -> CGImage? {
        guard let layout, page.width == layout.size, page.height == layout.size else { return page }
        let size = layout.size
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let info = CGImageAlphaInfo.premultipliedLast.rawValue
        var bytes = [UInt8](repeating: 0, count: size * size * 4)
        return bytes.withUnsafeMutableBytes { raw -> CGImage? in
            guard let base = raw.baseAddress,
                let c = CGContext(data: base, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4, space: space, bitmapInfo: info)
            else { return page }
            c.draw(page, in: CGRect(x: 0, y: 0, width: size, height: size))
            let px = raw.bindMemory(to: UInt8.self)
            func color(_ t: Int) -> V { V(Float(px[4 * t]), Float(px[4 * t + 1]), Float(px[4 * t + 2])) / 255 }
            func set(_ t: Int, _ v: V) {
                px[4 * t] = UInt8(min(255, max(0, v.x * 255)).rounded())
                px[4 * t + 1] = UInt8(min(255, max(0, v.y * 255)).rounded())
                px[4 * t + 2] = UInt8(min(255, max(0, v.z * 255)).rounded())
                px[4 * t + 3] = 255
            }

            func neighbours(_ t: Int) -> [Int] {
                let x = t % size
                return [x > 0 ? t - 1 : -1, x < size - 1 ? t + 1 : -1, t - size, t + size].filter { $0 >= 0 && $0 < size * size }
            }

            // Skin: where bare skin is on the body, what has the colour of
            // the photographed player's skin (a sleeve or a glove over it
            // does not), at the kit's tone with a softened shade.
            func luma(_ v: V) -> Float { 0.299 * v.x + 0.587 * v.y + 0.114 * v.z }
            func chroma(_ v: V) -> UV {
                UV(-0.1687 * v.x - 0.3313 * v.y + 0.5 * v.z, 0.5 * v.x - 0.4187 * v.y - 0.0813 * v.z)
            }
            func skinLike(_ v: V) -> Bool {
                let k = chroma(v)
                return k.x < 0.005 && k.y > 0.012 && k.y < 0.19 && max(v.x, v.y, v.z) > 0.05
            }
            let candidates = layout.skin.filter { skinLike(color($0)) }
            if candidates.count > 200 {
                let us = candidates.map { chroma(color($0)).x }.sorted(), vs = candidates.map { chroma(color($0)).y }.sorted()
                let own = UV(us[us.count / 2], vs[vs.count / 2])
                let bare = layout.skin.filter { simd_distance(chroma(color($0)), own) < 0.045 && max(color($0).x, color($0).y) > 0.03 }
                let mean0 = bare.reduce(Float(0)) { $0 + luma(color($1)) } / Float(max(1, bare.count))
                // On the legs only what is very like it: gold or tan cloth is near.
                let knees = layout.legs.filter {
                    let v = color($0)
                    return simd_distance(chroma(v), own) < 0.032 && luma(v) > 0.55 * mean0 && luma(v) < 1.6 * mean0
                }
                let target = tint(tone)
                func gain(_ t: Int) -> Float { min(1.25, max(0.7, (luma(color(t)) / max(0.02, mean0)).squareRoot())) }
                var painted = [Bool](repeating: false, count: size * size)
                var gains = [Float](repeating: 1, count: size * size)
                func paint(_ t: Int, _ g: Float) {
                    gains[t] = g
                    painted[t] = true
                }
                for t in bare + knees { paint(t, gain(t)) }
                // Marks and deep shadow on the photographed arms are not
                // the colour of the skin; where they lie within it, closed
                // in by what was painted, they take the shade around them.
                var isSkin = [Bool](repeating: false, count: size * size)
                for t in layout.skin { isSkin[t] = true }
                var seen = painted
                for start in layout.skin where !seen[start] {
                    var hole = [start], border = 0, closed = 0
                    var sum: Float = 0
                    seen[start] = true
                    var i = 0
                    while i < hole.count {
                        let t = hole[i]
                        i += 1
                        for n in neighbours(t) {
                            if painted[n] {
                                border += 1
                                closed += 1
                                sum += gains[n]
                            } else if isSkin[n] {
                                if !seen[n] {
                                    seen[n] = true
                                    hole.append(n)
                                }
                            } else {
                                border += 1
                            }
                        }
                    }
                    guard hole.count <= 4000, closed > 0, Float(closed) >= 0.75 * Float(border) else { continue }
                    let g = sum / Float(closed)
                    for t in hole { paint(t, g) }
                }
                // The padding around the skin's islands of the page takes
                // the new colour too, or filtering at their edges brings
                // the old one back as a seam.
                var frontier = painted.indices.filter { painted[$0] }
                for _ in 0..<3 {
                    var next = [(Int, Float)]()
                    for t in frontier {
                        for n in neighbours(t)
                        where !painted[n] && (!layout.covered[n] || simd_distance(chroma(color(n)), own) < 0.06) {
                            painted[n] = true
                            next.append((n, layout.covered[n] ? gain(n) : gains[t]))
                        }
                    }
                    for (n, g) in next { paint(n, g) }
                    frontier = next.map(\.0)
                }
                // The shade is the photograph's broad light on the arm, not
                // its every freckle, hair and mark: softened over a few
                // texels before the colour goes on.
                let all = painted.indices.filter { painted[$0] }
                for _ in 0..<2 {
                    var soft = gains
                    for t in all {
                        let x = t % size, y = t / size
                        var sum: Float = 0, count: Float = 0
                        for dy in -2...2 where y + dy >= 0 && y + dy < size {
                            for dx in -2...2 where x + dx >= 0 && x + dx < size {
                                let n = t + dy * size + dx
                                guard painted[n] else { continue }
                                sum += gains[n]
                                count += 1
                            }
                        }
                        soft[t] = sum / count
                    }
                    gains = soft
                }
                for t in all { set(t, target * gains[t]) }
            }

            // Numbers, in front and behind. The cloth of a field is its
            // commonest colour; the photograph's number is what stands out
            // from it, and its commonest colour is the colour of the team's
            // numbers, which the kit's own colours need not know (a white
            // jersey at home has numbers of the shirt colour the kit made
            // in code wears).
            func commonest(_ ts: [Int]) -> (count: Int, mean: V)? {
                var bins = [Int: (count: Int, sum: V)]()
                for t in ts {
                    let v = color(t)
                    let key = Int(v.x * 15.99) << 8 | Int(v.y * 15.99) << 4 | Int(v.z * 15.99)
                    let old = bins[key] ?? (0, .zero)
                    bins[key] = (old.count + 1, old.sum + v)
                }
                return bins.values.max(by: { $0.count < $1.count }).map { ($0.count, $0.sum / Float($0.count)) }
            }
            let fields = [(layout.front, layout.frontAspect), (layout.back, layout.backAspect)].compactMap {
                texels, aspect -> (texels: [(texel: Int, at: UV)], aspect: Float, cloth: V, standing: [Int])? in
                guard let cloth = commonest(texels.map(\.texel))?.mean else { return nil }
                return (texels, aspect, cloth, texels.map(\.texel).filter { simd_distance(color($0), cloth) > 0.2 })
            }
            let photographed = commonest(fields.flatMap(\.standing)).flatMap { $0.count >= 40 ? $0.mean : nil }
            for (texels, aspect, cloth, standing) in fields {
                let own = tint(colors.ink)
                var ink = own
                if let photographed, simd_distance(photographed, cloth) > 0.3 {
                    ink = photographed
                } else if simd_distance(own, cloth) < 0.3 {
                    ink = [tint(colors.shirt), tint(colors.trim), V(1, 1, 1), V(0.06, 0.07, 0.09)]
                        .max { simd_distance($0, cloth) < simd_distance($1, cloth) } ?? own
                }
                let decal = typeset(number, ink: ink, trim: tint(colors.trim), width: 240, aspect: aspect)
                // The old number's soft edge goes too, a few texels past
                // where it stands out.
                var field = [Bool](repeating: false, count: size * size)
                for (t, _) in texels { field[t] = true }
                var erased = [Bool](repeating: false, count: size * size)
                var edge = standing
                for t in edge { erased[t] = true }
                for _ in 0..<3 {
                    edge = edge.flatMap { neighbours($0) }.filter { field[$0] && !erased[$0] }
                    for t in edge { erased[t] = true }
                }
                for (t, _) in texels where erased[t] { set(t, cloth) }
                if let decal {
                    for (t, at) in texels where at.x >= 0 && at.x <= 1 && at.y >= 0 && at.y <= 1 {
                        let ink = decal.sample(at)
                        guard ink.w > 0.004 else { continue }
                        set(t, color(t) * (1 - ink.w) + V(ink.x, ink.y, ink.z))
                    }
                }
                // The padding beside the field, as for the skin: the old
                // number left there would come back along the seams.
                var done = [Bool](repeating: false, count: size * size)
                var frontier = texels.map(\.texel)
                for t in frontier { done[t] = true }
                for _ in 0..<3 {
                    var next = [(Int, V)]()
                    for t in frontier {
                        for n in neighbours(t) where !done[n] && !layout.covered[n] {
                            done[n] = true
                            next.append((n, color(t)))
                        }
                    }
                    for (n, v) in next { set(n, v) }
                    frontier = next.map(\.0)
                }
            }
            return c.makeImage()
        }
    }

    /// A number drawn as the uniform made in code draws it, filling most of
    /// a field `aspect` wide for each unit high, on clear ground.
    struct Decal {
        var width = 0, height = 0
        var pixels: [UInt8] = []

        /// Premultiplied colour and coverage at a place on it (0...1 each way, down from the top).
        func sample(_ at: UV) -> V4 {
            let x = min(Float(width - 1), max(0, at.x * Float(width) - 0.5))
            let y = min(Float(height - 1), max(0, at.y * Float(height) - 0.5))
            let x0 = Int(x), y0 = Int(y), x1 = min(width - 1, x0 + 1), y1 = min(height - 1, y0 + 1)
            let fx = x - Float(x0), fy = y - Float(y0)
            func px(_ x: Int, _ y: Int) -> V4 {
                let o = (y * width + x) * 4
                return V4(Float(pixels[o]), Float(pixels[o + 1]), Float(pixels[o + 2]), Float(pixels[o + 3])) / 255
            }
            let top = px(x0, y0) * (1 - fx) + px(x1, y0) * fx
            let bottom = px(x0, y1) * (1 - fx) + px(x1, y1) * fx
            return top * (1 - fy) + bottom * fy
        }
    }

    static func typeset(_ number: String, ink: V, trim: V, width: Int, aspect: Float) -> Decal? {
        let height = max(1, Int(Float(width) / max(0.2, aspect)))
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { raw -> Bool in
            guard let c = CGContext(
                data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            func color(_ v: V) -> CGColor { CGColor(srgbRed: CGFloat(v.x), green: CGFloat(v.y), blue: CGFloat(v.z), alpha: 1) }
            let font = CTFontCreateWithName("HelveticaNeue-CondensedBlack" as CFString, 160, nil)
            let string = NSAttributedString(string: number, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color(ink),
            ])
            let line = CTLineCreateWithAttributedString(string)
            let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            let rect = CGRect(x: 0, y: 0, width: width, height: height).insetBy(dx: CGFloat(width) * 0.1, dy: CGFloat(height) * 0.08)
            let scale = min(rect.width / max(1, bounds.width), rect.height / max(1, bounds.height))
            c.translateBy(x: rect.midX, y: rect.midY)
            c.scaleBy(x: scale, y: scale)
            c.textPosition = CGPoint(x: -bounds.midX, y: -bounds.midY)
            c.setTextDrawingMode(.stroke)
            c.setLineJoin(.round)
            c.setLineWidth(5)
            c.setStrokeColor(color(trim))
            CTLineDraw(line, c)
            c.setTextDrawingMode(.fill)
            c.textPosition = CGPoint(x: -bounds.midX, y: -bounds.midY)
            CTLineDraw(line, c)
            return true
        }
        return drawn ? Decal(width: width, height: height, pixels: pixels) : nil
    }

    /// The photographed player held a ball in a hand; ours is a prop of
    /// its own that leaves the hand. Take the model's away: what follows a
    /// hand and is not the blue of the glove, where the leather is. The
    /// bits it leaves loose go too; the body is the largest piece.
    static func withoutBall(_ model: RiggedModel, _ texture: CGImage) -> RiggedModel {
        let albedo = albedo(model, texture)
        let hands = Set(model.names.indices.filter {
            let name = model.names[$0].replacingOccurrences(of: "mixamorig:", with: "")
            return name.hasPrefix("RightHand") || name.hasPrefix("LeftHand")
        })
        func main(_ i: Int) -> Int {
            let w = model.weights[i]
            var best = 0
            for k in 1..<4 where w[k] > w[best] { best = k }
            return model.joints[i][best]
        }
        func glove(_ c: V) -> Bool { c.z > c.x + 0.12 && c.z > c.y + 0.12 }
        func leather(_ c: V) -> Bool { c.x > 0.18 && c.x > 2.2 * c.y && c.x > 2.2 * c.z }
        let held = model.positions.indices.filter { hands.contains(main($0)) && leather(albedo[$0]) }
        guard held.count > 200 else { return model }
        // The leather's own extent, a little larger, stands for the ball.
        let centre = held.reduce(V.zero) { $0 + model.positions[$1] } / Float(held.count)
        let reach = held.map { simd_distance(model.positions[$0], centre) }.sorted()[held.count * 97 / 100] + 0.012
        let ball = model.positions.indices.map { i in
            hands.contains(main(i)) && !glove(albedo[i]) && simd_distance(model.positions[i], centre) < reach
        }
        var kept = [UInt32]()
        for t in stride(from: 0, to: model.indices.count - 2, by: 3) {
            let corners = model.indices[t...t + 2].map(Int.init)
            if corners.filter({ ball[$0] }).count >= 2 { continue }
            kept += model.indices[t...t + 2]
        }
        var result = model
        result.indices = kept
        return result.largestPiece()
    }


    private static func at(_ model: RiggedModel, _ name: String) -> V? {
        model.joint("mixamorig:" + name).map(model.position)
    }

    /// Heights above the hip joints of the shoulders and of the head's
    /// pivot, and how far out the shoulders are, on the model.
    static func proportions(_ model: RiggedModel) -> (shoulder: Float, head: Float, span: Float)? {
        guard let hipL = at(model, "RightUpLeg"), let hipR = at(model, "LeftUpLeg"), let head = at(model, "Head"),
            let armL = at(model, "RightArm"), let armR = at(model, "LeftArm")
        else { return nil }
        let hip = (hipL.y + hipR.y) / 2
        return ((armL.y + armR.y) / 2 - hip, head.y - hip, abs(armL.z - armR.z) / 2)
    }

    /// Our bone for each joint of its skin. Its right is the side seen when
    /// it faces right, the near (L) one. The neck and collarbones go with
    /// the chest: our neck is a link the rig stretches, not a joint of the skin.
    static func follow(_ model: RiggedModel) -> [Bone?] {
        model.names.map { name in
            let full = name.replacingOccurrences(of: "mixamorig:", with: "")
            let near = full.hasPrefix("Right"), far = full.hasPrefix("Left")
            let part = near ? String(full.dropFirst(5)) : far ? String(full.dropFirst(4)) : full
            func side(_ l: Bone, _ r: Bone) -> Bone { near ? l : r }
            switch part {
            case "Hips": return .pelvis
            case "Spine", "Spine1", "Spine2", "Neck", "Shoulder": return .trunk
            case "Head", "HeadTop_End": return .head
            case "Arm": return side(.armL, .armR)
            case "ForeArm": return side(.elbowL, .elbowR)
            case "UpLeg": return side(.thighL, .thighR)
            case "Leg": return side(.calfL, .calfR)
            case "Foot", "ToeBase", "Toe_End": return side(.footL, .footR)
            default:
                guard part.hasPrefix("Hand") else { return nil }
                // Each finger turns at its knuckle on the spare bone the
                // rig curls it with (FootballCast.fingers), and the thumb
                // at its root on the last one.
                let fingers = near ? FootballCast.Spare.fingersL : FootballCast.Spare.fingersR
                if let group = fingerGroups.firstIndex(where: { $0.contains { part.hasPrefix("Hand" + $0) } }) {
                    return fingers[group]
                }
                return part.hasPrefix("HandThumb") ? fingers[3] : side(.handL, .handR)
            }
        }
    }

    /// The fingers our rig curls as one: index, middle, and the last two together.
    static let fingerGroups = [["Index"], ["Middle"], ["Ring", "Pinky"]]

    /// Where the model's knuckles are in its hand's own axes (`hand`):
    /// one for each of `fingerGroups` and last the thumb's root, the near
    /// hand's and the far one's.
    static let knuckles: (near: [V], far: [V])? = shared.flatMap { model in
        var sides = [[V]]()
        for side in ["Right", "Left"] {
            guard let wrist = at(model, side + "Hand"), let knuckle = at(model, side + "HandMiddle1"),
                let hand = hand(model, side, wrist: wrist, knuckle: knuckle)
            else { return nil }
            var points = [V]()
            for group in fingerGroups {
                let roots = group.compactMap { at(model, side + "Hand" + $0 + "1") }
                guard roots.count == group.count else { return nil }
                let root = roots.reduce(V.zero, +) / Float(roots.count)
                points.append(hand.frame.transpose * (root - wrist))
            }
            guard let thumb = at(model, side + "HandThumb1") else { return nil }
            points.append(hand.frame.transpose * (thumb - wrist))
            sides.append(points)
        }
        return (sides[0], sides[1])
    }

    /// Where each of our bones is on the model. Limbs are drawn out to the
    /// lengths our rig gives them (`rests`), so a hand ends where the rig
    /// put it; the trunk, head and boots keep the model's own size.
    static func place(_ model: RiggedModel, rest: Skeleton) -> [Bone: BoneOnModel]? {
        guard let hipL = at(model, "RightUpLeg"), let hipR = at(model, "LeftUpLeg"), let head = at(model, "Head"),
            let armL = at(model, "RightArm"), let armR = at(model, "LeftArm")
        else { return nil }
        let root = (hipL + hipR) / 2
        let rests = rest.rests
        // The rig keeps its shoulders where the uniform made in code has
        // them, because every throw, toss and catch the simulation plays is
        // measured from there; the model's chest is drawn to that height.
        let trunk = rest.basis(.trunk).transpose
        let made = (trunk * (rest.origin(.armL) - rest.origin(.trunk))).y / 2
            + (trunk * (rest.origin(.armR) - rest.origin(.trunk))).y / 2
        let chest = (armL.y + armR.y) / 2 - root.y
        var place: [Bone: BoneOnModel] = [
            .pelvis: BoneOnModel(anchor: root),
            .trunk: BoneOnModel(anchor: root, stretch: made > 0 && chest > 0 ? made / chest : 1),
            .head: BoneOnModel(anchor: head),
        ]
        for (near, side) in [(true, "Right"), (false, "Left")] {
            guard let shoulder = at(model, side + "Arm"), let elbow = at(model, side + "ForeArm"),
                let wrist = at(model, side + "Hand"), let knuckle = at(model, side + "HandMiddle1"),
                let hip = at(model, side + "UpLeg"), let knee = at(model, side + "Leg"),
                let ankle = at(model, side + "Foot")
            else { return nil }
            func made(_ bone: Bone) -> Float { rests[bone.rawValue] }
            let arm: Bone = near ? .armL : .armR, elbowBone: Bone = near ? .elbowL : .elbowR
            let thigh: Bone = near ? .thighL : .thighR, calf: Bone = near ? .calfL : .calfR
            // An arm drawn out to the rig's length is drawn that much
            // thicker too, or it reads as a long, thin alien's.
            for (bone, segment) in [(arm, BoneOnModel.segment(shoulder, elbow, made: made(arm))),
                                    (elbowBone, BoneOnModel.segment(elbow, wrist, made: made(elbowBone)))] {
                var segment = segment
                segment.girth = max(1, segment.stretch).squareRoot()
                place[bone] = segment
            }
            let palm = hand(model, side, wrist: wrist, knuckle: knuckle) ?? .segment(wrist, knuckle, made: nil)
            place[near ? .handL : .handR] = palm
            let fingers = near ? FootballCast.Spare.fingersL : FootballCast.Spare.fingersR
            for (group, names) in fingerGroups.enumerated() {
                let roots = names.compactMap { at(model, side + "Hand" + $0 + "1") }
                guard roots.count == names.count else { continue }
                place[fingers[group]] = BoneOnModel(anchor: roots.reduce(V.zero, +) / Float(roots.count), frame: palm.frame)
            }
            if let thumb = at(model, side + "HandThumb1") { place[fingers[3]] = BoneOnModel(anchor: thumb, frame: palm.frame) }
            place[thigh] = .segment(hip, knee, made: made(thigh))
            place[calf] = .segment(knee, ankle, made: made(calf))
            place[near ? .footL : .footR] = BoneOnModel(anchor: ankle)
        }
        return place
    }

    /// The model's hand as our rig holds a hand (MixamoBinding.hand).
    static func hand(_ model: RiggedModel, _ side: String, wrist: V, knuckle: V) -> BoneOnModel? {
        MixamoBinding.hand(model, side, wrist: wrist, knuckle: knuckle)
    }

    /// Upper arm and forearm on the model, the two sides' mean.
    static func arm(_ model: RiggedModel) -> UV? {
        var sum = UV.zero
        for side in ["Right", "Left"] {
            guard let shoulder = at(model, side + "Arm"), let elbow = at(model, side + "ForeArm"),
                let wrist = at(model, side + "Hand")
            else { return nil }
            sum += UV(simd_distance(shoulder, elbow), simd_distance(elbow, wrist)) / 2
        }
        return sum
    }

    /// The model's collarbones carry half of each sleeve and of the
    /// deltoid under it; what hangs round the upper arm goes with the arm
    /// (MixamoBinding.shouldered).
    static func shouldered(_ model: RiggedModel) -> RiggedModel { MixamoBinding.shouldered(model) }

    /// Where the model's head joint is in its chest's own axes, as the rig
    /// holds the chest (`place`): the head's place on the chest in every
    /// pose (`seat`). The chest is the same under every uniform.
    static let headSeat: V? = shared.flatMap { model -> V? in
        let rest = Biped(.football).pose(LiveMotion(), view: .wall)
        guard let chest = place(model, rest: rest)?[.trunk], let head = at(model, "Head") else { return nil }
        return chest.bind.local(head)
    }

    /// How far the helmet nods against the chest, in radians, down and up:
    /// as far as its mask clears the chest and its rim the back of the
    /// pads. `far` is how much of its facing is across the chest toward
    /// the far shoulder, where the mask has less room to come down.
    static func nod(far: Float) -> ClosedRange<Float> { (-0.26 + 0.17 * sat(far / 0.94))...0.79 }

    /// How far it tips to either side before its edge is on a shoulder.
    static let tip: ClosedRange<Float> = -0.35...0.35

    /// An angle kept inside `range`: untouched in the middle, and eased
    /// up to each end rather than stopped dead at it.
    static func held(_ rise: Float, in range: ClosedRange<Float>) -> Float {
        let knee: Float = 0.12
        let high = range.upperBound - knee, low = range.lowerBound + knee
        if rise > high { return range.upperBound - knee * exp(-(rise - high) / knee) }
        if rise < low { return range.lowerBound + knee * exp((rise - low) / knee) }
        return rise
    }

    /// The head put on the chest's own neck, after every turn has had its
    /// say about where he looks. First the nod and the tip to one side: a
    /// hard helmet stops where it meets the pads, and a turn that asks for
    /// more (eyes on a ball at his feet, or along a lofted pass with the
    /// chest side-on) gets what there is; how far he looks to either side
    /// is left alone. Then the place: the model's head joint where its
    /// chest holds it (`headSeat`).
    static func seat(_ sk: inout Skeleton) {
        guard seated, let seat = headSeat else { return }
        let chest = sk.turn(.trunk), up = chest * up3
        let ahead = sk.turn(.head) * right3
        let level = ahead - simd_dot(ahead, up) * up
        let length = simd_length(level)
        if length > 1e-4 {
            let rise = atan2(simd_dot(ahead, up), length)
            let kept = held(rise, in: nod(far: -simd_dot(level, chest * front3) / length))
            if abs(kept - rise) > 1e-6 {
                sk.swivel(.head, rot(simd_normalize(simd_cross(level, up)), kept - rise))
            }
        }
        // And the tip to one side, about where it now faces.
        let facing = sk.turn(.head) * right3, crown = sk.turn(.head) * up3
        let upright = up - simd_dot(up, facing) * facing
        if simd_length(upright) > 1e-4 {
            let square = simd_normalize(upright)
            let tipped = atan2(simd_dot(crown, simd_cross(facing, square)), simd_dot(crown, square))
            let kept = held(tipped, in: tip)
            if abs(kept - tipped) > 1e-6 { sk.swivel(.head, rot(facing, kept - tipped)) }
        }
        sk.move([.head], by: sk.origin(.trunk) + sk.basis(.trunk) * seat - sk.origin(.head))
    }

    /// The helmet is one hard shell with its mask, and whoever rigged the
    /// model shared its lower half and the whole mask between the head and
    /// the neck as if it were skin (the mask's lowest bars follow the head
    /// by less than half). Our neck goes with the chest, so the shell was
    /// drawn out of shape between the two whenever the head turned or
    /// nodded. What follows the head more than any other joint is the
    /// helmet and what is inside it, and follows the head alone; the skin
    /// of the neck under its rim keeps the shares it was given.
    static func helmeted(_ model: RiggedModel) -> RiggedModel {
        guard seated else { return model }
        var out = model
        let head = Set(model.names.indices.filter {
            model.names[$0].replacingOccurrences(of: "mixamorig:", with: "").hasPrefix("Head")
        })
        for i in model.positions.indices {
            let w = model.weights[i]
            var best = 0
            for k in 1..<4 where w[k] > w[best] { best = k }
            guard head.contains(model.joints[i][best]) else { continue }
            out.joints[i] = SIMD4(repeating: model.joints[i][best])
            out.weights[i] = V4(1, 0, 0, 0)
        }
        return out
    }

    /// What each point is made of, read from its colour and what it
    /// follows: a lacquered helmet with a glass visor, skin, the knit of
    /// the uniform, gloves and boots.
    static func finishes(_ model: RiggedModel, _ texture: CGImage) -> [UV] {
        let albedo = albedo(model, texture)
        let names = model.names.map { $0.replacingOccurrences(of: "mixamorig:", with: "") }
        return model.positions.indices.map { i in
            let w = model.weights[i]
            var best = 0
            for k in 1..<4 where w[k] > w[best] { best = k }
            let name = names[model.joints[i][best]]
            let c = albedo[i]
            let dark = max(c.x, c.y, c.z) < 0.16
            let yellow = c.x > 0.45 && c.y > 0.35 && c.z < 0.5 * c.y
            let skin = !yellow && c.x > c.y && c.y > c.z && c.x - c.z > 0.08 && c.z < 0.45
            func paint(_ m: Paint.Material, _ gloss: Float) -> UV { UV(m.rawValue, gloss) }
            if name.hasPrefix("Head") { return dark ? paint(.glass, 0.92) : paint(.enamel, 0.78) }
            if skin { return paint(.skin, 0.14) }
            if name.contains("Foot") || name.contains("Toe") { return paint(.plain, yellow ? 0.32 : 0.12) }
            if name.contains("Hand") { return paint(.plain, 0.22) }
            return paint(.woven, 0.06)
        }
    }

    /// The colour of the texture under each point, 0...1.
    static func albedo(_ model: RiggedModel, _ texture: CGImage) -> [V] {
        let w = texture.width, h = texture.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        guard let c = CGContext(
            data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return Array(repeating: .zero, count: model.uvs.count) }
        c.draw(texture, in: CGRect(x: 0, y: 0, width: w, height: h))
        return model.uvs.map { uv in
            let x = min(w - 1, max(0, Int(uv.x * Float(w)))), y = min(h - 1, max(0, Int(uv.y * Float(h))))
            let o = (y * w + x) * 4
            return V(Float(bytes[o]), Float(bytes[o + 1]), Float(bytes[o + 2])) / 255
        }
    }

    private static func scaled(_ image: CGImage, to size: Int) -> CGImage? {
        guard image.width > size || image.height > size else { return image }
        let w = image.width >= image.height ? size : size * image.width / image.height
        let h = image.width >= image.height ? size * image.height / image.width : size
        guard let c = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        c.interpolationQuality = .high
        c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return c.makeImage()
    }
}
