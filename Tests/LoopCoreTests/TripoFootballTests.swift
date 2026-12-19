import CoreGraphics
import Foundation
import ImageIO
import LoopCore
import Testing
import simd

@testable import LoopArt

/// The football player as a whole model bound to the rig (FootballModel).
/// Pictures go straight to files; nothing opens a window. They are drawn
/// only when TRIPO_LOOK names a folder, from the model LILLOOP_FOOTBALL_MODEL
/// names, or from the uniform built in code when it names none.
@Suite(.serialized) struct TripoFootballTests {
    private func save(_ image: CGImage, _ url: URL) {
        guard let file = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(file, image, nil)
        CGImageDestinationFinalize(file)
    }

    private func sheet(_ figures: [RenderedFigure?], pixels: CGFloat) -> CGImage? {
        let low = CGPoint(x: -0.42, y: -0.06), high = CGPoint(x: 0.42, y: 1.12)
        let cell = CGSize(width: ceil((high.x - low.x) * pixels), height: ceil((high.y - low.y) * pixels))
        let width = Int(cell.width) * figures.count, height = Int(cell.height)
        guard let c = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        c.interpolationQuality = .high
        c.setFillColor(CGColor(gray: 0.96, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let floor = -low.y * pixels
        c.setFillColor(CGColor(gray: 0.87, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: CGFloat(width), height: floor))
        for (i, figure) in figures.enumerated() {
            guard let figure else { continue }
            let x = CGFloat(i) * cell.width - low.x * pixels
            c.draw(figure.image, in: CGRect(
                x: x + figure.rect.minX * pixels, y: floor + figure.rect.minY * pixels,
                width: figure.rect.width * pixels, height: figure.rect.height * pixels))
        }
        return c.makeImage()
    }

    /// Moves a team's Tripo texture onto the layout of the shared body.
    /// Tripo keeps the surface when it paints a model anew but numbers and
    /// unwraps it its own way, so every triangle of the body is found on
    /// the team's model by where its corners are, and each texel of the
    /// body's layout reads the team's texture at the same place on it.
    /// TRIPO_REBAKE="base.glb:team.glb:out.jpg", 1024 square.
    @Test func rebake() throws {
        guard let spec = ProcessInfo.processInfo.environment["TRIPO_REBAKE"] else { return }
        let parts = spec.split(separator: ":").map(String.init)
        try #require(parts.count == 3)
        let base = try RiggedModel(glb: Data(contentsOf: URL(fileURLWithPath: parts[0])))
        let team = try RiggedModel(glb: Data(contentsOf: URL(fileURLWithPath: parts[1])))
        let source = try #require(team.texture)
        let image = try #require(Self.rebake(base, team, source, size: 1024))
        let out = URL(fileURLWithPath: parts[2])
        let file = try #require(CGImageDestinationCreateWithURL(out as CFURL, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(file, image, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
        #expect(CGImageDestinationFinalize(file))
    }

    static func rebake(_ base: RiggedModel, _ team: RiggedModel, _ source: CGImage, size n: Int) -> CGImage? {
        func key(_ p: V) -> SIMD3<Int32> { SIMD3<Int32>((p * 100000).rounded(.toNearestOrAwayFromZero)) }
        struct Corner: Hashable { let a, b, c: SIMD3<Int32> }
        func sorted(_ k: [SIMD3<Int32>]) -> Corner {
            let s = k.sorted { ($0.x, $0.y, $0.z) < ($1.x, $1.y, $1.z) }
            return Corner(a: s[0], b: s[1], c: s[2])
        }
        var found = [Corner: Int]()
        for t in stride(from: 0, to: team.indices.count - 2, by: 3) {
            let k = (0..<3).map { key(team.positions[Int(team.indices[t + $0])]) }
            found[sorted(k)] = t
        }
        // The team's texture, to sample.
        let sw = source.width, sh = source.height
        var src = [UInt8](repeating: 0, count: sw * sh * 4)
        guard let sc = CGContext(data: &src, width: sw, height: sh, bitsPerComponent: 8, bytesPerRow: sw * 4,
                                 space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        sc.draw(source, in: CGRect(x: 0, y: 0, width: sw, height: sh))
        func sample(_ uv: UV) -> V {
            let x = min(Float(sw - 1), max(0, uv.x * Float(sw) - 0.5)), y = min(Float(sh - 1), max(0, uv.y * Float(sh) - 0.5))
            let x0 = Int(x), y0 = Int(y), x1 = min(sw - 1, x0 + 1), y1 = min(sh - 1, y0 + 1)
            let fx = x - Float(x0), fy = y - Float(y0)
            func at(_ x: Int, _ y: Int) -> V {
                let o = (y * sw + x) * 4
                return V(Float(src[o]), Float(src[o + 1]), Float(src[o + 2]))
            }
            return (at(x0, y0) * (1 - fx) + at(x1, y0) * fx) * (1 - fy) + (at(x0, y1) * (1 - fx) + at(x1, y1) * fx) * fy
        }
        var color = [V](repeating: .zero, count: n * n)
        var filled = [Bool](repeating: false, count: n * n)
        var missing = 0
        for t in stride(from: 0, to: base.indices.count - 2, by: 3) {
            let ids = (0..<3).map { Int(base.indices[t + $0]) }
            let keys = ids.map { key(base.positions[$0]) }
            guard let u = found[sorted(keys)] else { missing += 1; continue }
            let teamIds = (0..<3).map { Int(team.indices[u + $0]) }
            // The team's texture coordinate at each of the body's corners.
            let target = keys.map { k in teamIds.first { key(team.positions[$0]) == k }.map { team.uvs[$0] } ?? team.uvs[teamIds[0]] }
            let p = ids.map { base.uvs[$0] * Float(n) }
            let lo = simd_min(simd_min(p[0], p[1]), p[2]), hi = simd_max(simd_max(p[0], p[1]), p[2])
            let d = (p[1].y - p[2].y) * (p[0].x - p[2].x) + (p[2].x - p[1].x) * (p[0].y - p[2].y)
            guard abs(d) > 1e-9 else { continue }
            for y in max(0, Int(lo.y) - 1)...min(n - 1, Int(hi.y) + 1) {
                for x in max(0, Int(lo.x) - 1)...min(n - 1, Int(hi.x) + 1) {
                    let q = UV(Float(x) + 0.5, Float(y) + 0.5)
                    let a = ((p[1].y - p[2].y) * (q.x - p[2].x) + (p[2].x - p[1].x) * (q.y - p[2].y)) / d
                    let b = ((p[2].y - p[0].y) * (q.x - p[2].x) + (p[0].x - p[2].x) * (q.y - p[2].y)) / d
                    let c = 1 - a - b
                    // A texel just outside the edge still belongs to it.
                    let slack: Float = 0.75 / max(1, simd_length(hi - lo))
                    guard a >= -slack, b >= -slack, c >= -slack else { continue }
                    let i = y * n + x
                    if filled[i] && (a < 0 || b < 0 || c < 0) { continue }
                    color[i] = sample(target[0] * a + target[1] * b + target[2] * c)
                    filled[i] = true
                }
            }
        }
        print("rebake: \(base.indices.count / 3) triangles, \(missing) not found on the team's model")
        // Pad the islands so filtering never reads the empty space between them.
        for _ in 0..<8 {
            var next = filled
            for y in 0..<n {
                for x in 0..<n where !filled[y * n + x] {
                    var sum = V.zero, count: Float = 0
                    for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                        let xx = x + dx, yy = y + dy
                        guard xx >= 0, yy >= 0, xx < n, yy < n, filled[yy * n + xx] else { continue }
                        sum += color[yy * n + xx]; count += 1
                    }
                    if count > 0 { color[y * n + x] = sum / count; next[y * n + x] = true }
                }
            }
            filled = next
        }
        var out = [UInt8](repeating: 255, count: n * n * 4)
        for i in 0..<(n * n) {
            out[4 * i] = UInt8(min(255, max(0, color[i].x))); out[4 * i + 1] = UInt8(min(255, max(0, color[i].y)))
            out[4 * i + 2] = UInt8(min(255, max(0, color[i].z)))
        }
        let provider = CGDataProvider(data: Data(out) as CFData)!
        return CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Colours of the points that follow the hand that held the photographed ball.
    @Test func probeHandColours() throws {
        guard ProcessInfo.processInfo.environment["TRIPO_PROBE"] != nil, let model = FootballModel.shared,
            let texture = model.texture else { return }
        let albedo = FootballModel.albedo(model, texture)
        let follow = model.names.map { $0.replacingOccurrences(of: "mixamorig:", with: "") }
        var buckets = [String: (Int, V)]()
        for i in model.positions.indices {
            let j = model.joints[i], w = model.weights[i]
            var best = 0
            for k in 1..<4 where w[k] > w[best] { best = k }
            let name = follow[j[best]]
            guard name.hasPrefix("RightHand") || name == "RightForeArm" else { continue }
            let c = albedo[i]
            let key = "\(name == "RightForeArm" ? "fore" : "hand") r\(Int(c.x * 10)) g\(Int(c.y * 10)) b\(Int(c.z * 10))"
            let old = buckets[key] ?? (0, .zero)
            buckets[key] = (old.0 + 1, old.1 + model.positions[i])
        }
        for (key, value) in buckets.sorted(by: { $0.value.0 > $1.value.0 }) where value.0 > 40 {
            let m = value.1 / Float(value.0)
            print(key, value.0, String(format: "at %.3f %.3f %.3f", m.x, m.y, m.z))
        }
    }

    /// The page with the texels the kit repaints marked: skin red, the
    /// chest's number field green and the back's blue. TRIPO_LAYOUT names
    /// the file; TRIPO_TEAM the page.
    @Test func probeLayout() throws {
        guard let path = ProcessInfo.processInfo.environment["TRIPO_LAYOUT"], let layout = FootballModel.layout else { return }
        var kit = SportsKit()
        kit.teamID = ProcessInfo.processInfo.environment["TRIPO_TEAM"]
        let page = try #require(FootballModel.page(for: kit))
        let size = layout.size
        let c = try #require(CGContext(
            data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        c.draw(page, in: CGRect(x: 0, y: 0, width: size, height: size))
        let px = try #require(c.data).bindMemory(to: UInt8.self, capacity: size * size * 4)
        func mark(_ t: Int, _ r: UInt8, _ g: UInt8, _ b: UInt8) {
            px[4 * t] = px[4 * t] / 2 + r / 2; px[4 * t + 1] = px[4 * t + 1] / 2 + g / 2; px[4 * t + 2] = px[4 * t + 2] / 2 + b / 2
        }
        for t in layout.skin { mark(t, 255, 0, 0) }
        for (t, _) in layout.front { mark(t, 0, 255, 0) }
        for (t, _) in layout.back { mark(t, 0, 80, 255) }
        save(try #require(c.makeImage()), URL(fileURLWithPath: path))
        print("layout: skin \(layout.skin.count) front \(layout.front.count) back \(layout.back.count)")
    }

    /// Where the rig's joints stand at rest with the model's proportions and
    /// with the code-built uniform's.
    @Test func probeProportions() throws {
        guard ProcessInfo.processInfo.environment["TRIPO_PROBE"] != nil else { return }
        var away = SportsKit()
        away.away = true
        let model = Biped(.football).pose(LiveMotion(), view: .wall)
        let code = Biped(.football, kit: away).pose(LiveMotion(), view: .wall)
        for bone in [Bone.pelvis, .trunk, .head, .armL, .armR, .elbowL, .handL, .handR] {
            let a = model.origin(bone), b = code.origin(bone)
            print(bone, String(format: "model %.3f %.3f %.3f  code %.3f %.3f %.3f", a.x, a.y, a.z, b.x, b.y, b.z))
        }
    }

    /// Every team that has a uniform on the body, in rows of eight, from a
    /// quarter in front and from behind. TRIPO_TEAMS_LOOK names the file.
    /// Skin tones and numbers go round so the kit's choices show too.
    @Test func teams() throws {
        guard let path = ProcessInfo.processInfo.environment["TRIPO_TEAMS_LOOK"] else { return }
        let size = 300
        var figures = [RenderedFigure?]()
        let numbers = [1, 7, 11, 22, 34, 58, 80, 99, 4, 13, 26, 47]
        for (i, team) in SportsTeam.all(for: .football).enumerated() {
            var kit = SportsKit()
            kit.teamID = team.id
            kit.number = numbers[i % numbers.count]
            kit.tone = PlayerTone.allCases[i % PlayerTone.allCases.count]
            guard FootballModel.uses(kit) else { continue }
            for degrees in [35.0, -145] {
                var m = LiveMotion()
                m.seconds = 1.3
                m.heading = CGFloat(degrees) * .pi / 180
                figures.append(Kinetic.shared.draw(m, actor: .football, stage: .adult, pixels: size, kit: kit))
            }
        }
        var rows = [CGImage]()
        for start in stride(from: 0, to: figures.count, by: 16) {
            if let row = sheet(Array(figures[start..<min(figures.count, start + 16)]), pixels: CGFloat(size)) { rows.append(row) }
        }
        guard let first = rows.first else { return }
        let c = try #require(CGContext(
            data: nil, width: first.width, height: first.height * rows.count, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        c.setFillColor(CGColor(gray: 1, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: first.width, height: first.height * rows.count))
        for (i, row) in rows.enumerated() {
            c.draw(row, in: CGRect(x: 0, y: first.height * (rows.count - 1 - i), width: row.width, height: row.height))
        }
        save(try #require(c.makeImage()), URL(fileURLWithPath: path))
    }

    @Test func pictures() throws {
        guard let folder = ProcessInfo.processInfo.environment["TRIPO_LOOK"] else { return }
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let size = 420
        var kit = SportsKit()
        kit.teamID = ProcessInfo.processInfo.environment["TRIPO_TEAM"]
        // TRIPO_NUMBER and TRIPO_TONE (a PlayerTone) are the kit's own choices.
        if let number = ProcessInfo.processInfo.environment["TRIPO_NUMBER"].flatMap(Int.init) { kit.number = number }
        if let tone = ProcessInfo.processInfo.environment["TRIPO_TONE"].flatMap(PlayerTone.init(rawValue:)) { kit.tone = tone }
        if let page = FootballModel.page(for: kit) { save(page, out.appendingPathComponent("page.png")) }
        func figure(_ degrees: Double, _ setup: (inout LiveMotion) -> Void = { _ in }) -> RenderedFigure? {
            var m = LiveMotion()
            m.seconds = 1.3
            m.heading = CGFloat(degrees) * .pi / 180
            setup(&m)
            return Kinetic.shared.draw(m, actor: .football, stage: .adult, pixels: size, kit: kit)
        }
        let turns: [Double] = [0, 50, 90, 130, 180, -90]
        if let image = sheet(turns.map { figure($0) }, pixels: CGFloat(size)) {
            save(image, out.appendingPathComponent("turn.png"))
        }
        // Close: three quarters from the front, at the size of a large desktop figure.
        let close = [30.0, 90, 150].map { degrees -> RenderedFigure? in
            var m = LiveMotion()
            m.seconds = 1.3
            m.heading = CGFloat(degrees) * .pi / 180
            return Kinetic.shared.draw(m, actor: .football, stage: .adult, pixels: 800, kit: kit)
        }
        if let image = sheet(close, pixels: 800) {
            save(image, out.appendingPathComponent("close.png"))
        }
        // In motion: the captured gait at a jog and a run, seen from the side and a quarter.
        var moving = [RenderedFigure?]()
        for (speed, stride) in [(CGFloat(1.6), CGFloat(0.2)), (1.6, 0.45), (2.6, 0.2), (2.6, 0.7)] {
            for degrees in [0.0, 40] {
                moving.append(figure(degrees) { m in
                    m.speed = speed; m.pace = 1; m.stride = stride; m.lean = min(0.86, speed * 0.17); m.stance = 1
                })
            }
        }
        if let image = sheet(moving, pixels: CGFloat(size)) {
            save(image, out.appendingPathComponent("moving.png"))
        }
        // A back tuck off a divider, through the turn.
        let flips = [0.0, 1.2, 2.6, 4.2, 5.4].map { spin in
            figure(20) { m in m.tumble = -CGFloat(spin); m.air = 1 }
        }
        if let image = sheet(flips, pixels: CGFloat(size)) {
            save(image, out.appendingPathComponent("tuck.png"))
        }
    }
}
