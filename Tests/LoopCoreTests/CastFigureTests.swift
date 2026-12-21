import CoreGraphics
import Foundation
import ImageIO
import LoopCore
import Testing
import simd

@testable import LoopArt

/// The whole models of the cast shaped like people (Artwork/Cast/CastFigure.swift):
/// each loads and is bound to its rig, and stands on the floor. When
/// CAST_LOOK names a folder, pictures of them are drawn straight to files
/// there. Nothing here opens a window.
@Suite(.serialized) struct CastFigureTests {
    private static let bipeds: [DesktopActor] = [.astronaut, .robot, .knight, .ninja, .firefighter, .jet, .silk]

    @Test func everyModelLoadsAndIsBound() throws {
        if ProcessInfo.processInfo.environment["LILLOOP_CAST_MODEL"] == "off" {
            // Switched off: every member is drawn as made in code.
            for actor in CastFigure.cast { #expect(CastFigure.whole(actor) == nil) }
            return
        }
        for actor in CastFigure.cast where actor.hasItsFiles {
            let whole = try #require(CastFigure.whole(actor), "Media/Cast/\(actor.rawValue).glb did not load")
            let model = whole.model
            let follow = CastFigure.follow(model)
            let bones = Set(follow.compactMap { $0 })
            for bone: Bone in [.trunk, .pelvis, .head, .armL, .armR, .elbowL, .elbowR, .handL, .handR,
                               .thighL, .thighR, .calfL, .calfR, .footL, .footR] {
                #expect(bones.contains(bone), "\(actor): \(bone) has no joint on the model")
            }
            #expect(whole.finish.count == model.positions.count)
            #expect(whole.page.width <= 1024 && whole.page.height <= 1024)
            let place: [Bone: BoneOnModel]
            if actor == .original {
                let rig = try #require(CastFigure.crawler(look: .first))
                place = try #require(CastFigure.placeCrawler(whole, rest: rig.pose(LiveMotion(), view: .wall)))
                #expect(Set(CastFigure.follow(model, neck: .neck).compactMap { $0 }).contains(.neck))
            } else {
                let rest = Biped(actor).pose(LiveMotion(), view: .wall)
                place = try #require(CastFigure.place(whole, rest: rest), "\(actor) has no place on the rig")
            }
            for i in stride(from: 0, to: model.weights.count, by: 97) {
                let w = model.weights[i]
                #expect(abs(w.x + w.y + w.z + w.w - 1) < 0.001)
                for k in 0..<4 where w[k] > 0.001 {
                    #expect(follow[model.joints[i][k]].flatMap { place[$0] } != nil)
                }
            }
        }
    }

    @Test func eachStandsOnTheFloor() throws {
        for actor in Self.bipeds where CastFigure.uses(actor) {
            var m = LiveMotion()
            m.seconds = 1.3
            let figure = try #require(Kinetic.shared.draw(m, actor: actor, pixels: 300), "\(actor) did not draw")
            #expect(figure.visibleOverhang <= 0.012, "\(actor) under the floor by \(figure.visibleOverhang)")
            #expect(lowest(figure) < 0.014, "\(actor) above the floor by \(lowest(figure))")
        }
    }

    /// The baby crawls on its hands and knees: on the floor, not through it,
    /// in every look, still and on the move.
    @Test func babyCrawlsOnTheFloor() throws {
        guard CastFigure.uses(.original) else { return }
        for look in [Look.first, Look(rawValue: 3) ?? .first, Look(rawValue: 8) ?? .first] {
            for (pace, stride) in [(CGFloat(0), CGFloat(0)), (0.5, 0.2), (0.5, 0.45)] {
                var m = LiveMotion()
                m.seconds = 1.3
                m.pace = pace; m.speed = pace * 0.8; m.stride = stride
                let figure = try #require(Kinetic.shared.draw(m, actor: .original, stage: .baby, look: look, pixels: 300))
                #expect(figure.visibleOverhang <= 0.02, "look \(look.id) pace \(pace) stride \(stride) under the floor by \(figure.visibleOverhang)")
                #expect(lowest(figure) < 0.02, "look \(look.id) above the floor by \(lowest(figure))")
                #expect(figure.rect.height < 0.95 && figure.rect.width < 1.3, "look \(look.id) pace \(pace) rect \(figure.rect)")
            }
        }
    }

    /// The height of the lowest visible row, in body heights.
    private func lowest(_ figure: RenderedFigure) -> CGFloat {
        let width = figure.image.width, height = figure.image.height
        let step = figure.rect.height / CGFloat(height)
        for y in 0..<height {
            let row = (height - 1 - y) * width
            var count = 0
            for x in 0..<width where figure.alpha[row + x] > 64 { count += 1 }
            if count >= 2 { return figure.rect.minY + CGFloat(y) * step }
        }
        return .infinity
    }

    /// CAST_MEASURE=1 prints each rig's landmarks as it stands next to the model's.
    @Test func measure() throws {
        guard ProcessInfo.processInfo.environment["CAST_MEASURE"] != nil else { return }
        for actor in Self.bipeds {
            let rest = Biped(actor).pose(LiveMotion(), view: .wall)
            func p(_ b: Bone) -> String {
                let o = rest.origin(b)
                return String(format: "(%.3f %.3f %.3f)", o.x, o.y, o.z)
            }
            func r(_ b: Bone) -> String { String(format: "%.3f", rest.rests[b.rawValue]) }
            print("RIG \(actor.rawValue): trunk \(p(.trunk)) head \(p(.head)) armL \(p(.armL)) armR \(p(.armR)) elbowL \(p(.elbowL)) handL \(p(.handL)) thighL \(p(.thighL)) calfL \(p(.calfL)) footL \(p(.footL))")
            print("    rests arm \(r(.armL)) fore \(r(.elbowL)) thigh \(r(.thighL)) calf \(r(.calfL))")
            if let fit = CastFigure.whole(actor)?.fit {
                print(String(format: "  MODEL root (%.3f %.3f) hipSide %.3f shoulder (%.3f %.3f) span %.3f head (%.3f %.3f) arm %.3f %.3f leg %.3f %.3f",
                             fit.root.x, fit.root.y, fit.hipSide, fit.shoulder.x, fit.shoulder.y, fit.span, fit.head.x, fit.head.y,
                             fit.arm.x, fit.arm.y, fit.leg.x, fit.leg.y))
            }
        }
        for look in [Look.first, Look(rawValue: 3) ?? .first] {
            guard let crawler = CastFigure.crawler(look: look) else { continue }
            let rest = crawler.pose(LiveMotion(), view: .wall)
            func p(_ b: Bone) -> String {
                let o = rest.origin(b)
                return String(format: "(%.3f %.3f %.3f)", o.x, o.y, o.z)
            }
            if let whole = CastFigure.whole(.original), let place = CastFigure.placeCrawler(whole, rest: rest) {
                let fit = whole.fit
                print("BABY palm \(fit.palm) scale \(CastFigure.crawlScale(fit))")
                // The model posed on the CPU as the shader does: its lowest points, by what they follow.
                let follow = CastFigure.follow(whole.model, neck: .neck)
                var lowest: [Bone: Float] = [:]
                for i in whole.model.positions.indices {
                    let w = whole.model.weights[i], q = whole.model.positions[i]
                    var p = V.zero, best = 0
                    for k in 0..<4 where w[k] > 0 {
                        guard let bone = follow[whole.model.joints[i][k]], let on = place[bone] else { continue }
                        let j = rest.joints[bone.rawValue], local = on.bind.local(q)
                        let basis = Rotation(columns: (V(j.x.x, j.x.y, j.x.z), V(j.y.x, j.y.y, j.y.z), V(j.z.x, j.z.y, j.z.z)))
                        p += w[k] * (j.position + basis * local)
                        if w[k] > w[best] { best = k }
                    }
                    if let bone = follow[whole.model.joints[i][best]] { lowest[bone] = min(lowest[bone] ?? 9, p.y) }
                }
                print("  lowest", lowest.sorted { $0.value < $1.value }.prefix(6).map { "\($0.key) \(String(format: "%.3f", $0.value))" })
            }
            print("CRAWLER \(look.id) ratio \(crawler.ratio) size \(crawler.size): trunk \(p(.trunk)) pelvis \(p(.pelvis)) neck \(p(.neck)) head \(p(.head)) armL \(p(.armL)) elbowL \(p(.elbowL)) handL \(p(.handL)) thighL \(p(.thighL)) calfL \(p(.calfL)) footL \(p(.footL))")
        }
    }

    /// CAST_DUMP=folder writes, for each biped, the points of its model
    /// that mostly follow the head and the chest, in those bones' axes as
    /// the rig stands, with their colour and finish: <actor>-<bone>.csv.
    @Test func dump() throws {
        guard let folder = ProcessInfo.processInfo.environment["CAST_DUMP"] else { return }
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        for actor in Self.bipeds + [.original] {
            guard let whole = CastFigure.whole(actor) else { continue }
            let place: [Bone: BoneOnModel]
            if actor == .original {
                guard let rig = CastFigure.crawler(look: .first),
                    let made = CastFigure.placeCrawler(whole, rest: rig.pose(LiveMotion(), view: .wall)) else { continue }
                place = made
            } else {
                guard let made = CastFigure.place(whole, rest: Biped(actor).pose(LiveMotion(), view: .wall)) else { continue }
                place = made
            }
            let model = whole.model, follow = CastFigure.follow(model, neck: actor == .original ? .neck : .trunk)
            let albedo = CastFigure.albedo(model, whole.page)
            for bone: Bone in [.head, .trunk] {
                guard let on = place[bone] else { continue }
                var text = "i,x,y,z,nx,ny,nz,r,g,b,material,finish\n"
                var mine = Set<Int>()
                for i in model.positions.indices {
                    let w = model.weights[i]
                    var best = 0
                    for k in 1..<4 where w[k] > w[best] { best = k }
                    guard follow[model.joints[i][best]] == bone else { continue }
                    mine.insert(i)
                    let q = on.bind.local(model.positions[i])
                    let n = simd_normalize(on.frame.transpose * model.normals[i])
                    let c = albedo[i], f = whole.finish[i]
                    text += String(format: "%d,%.5f,%.5f,%.5f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.0f,%.3f\n",
                                   i, q.x, q.y, q.z, n.x, n.y, n.z, c.x, c.y, c.z, f.x, f.y)
                }
                try text.write(toFile: "\(folder)/\(actor.rawValue)-\(bone).csv", atomically: true, encoding: .utf8)
                var faces = "a,b,c\n"
                for t in stride(from: 0, to: model.indices.count - 2, by: 3) {
                    let a = Int(model.indices[t]), b = Int(model.indices[t + 1]), c = Int(model.indices[t + 2])
                    if mine.contains(a) && mine.contains(b) && mine.contains(c) { faces += "\(a),\(b),\(c)\n" }
                }
                try faces.write(toFile: "\(folder)/\(actor.rawValue)-\(bone)-faces.csv", atomically: true, encoding: .utf8)
            }
        }
    }

    // MARK: Pictures

    private func save(_ image: CGImage, _ url: URL) {
        guard let file = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(file, image, nil)
        CGImageDestinationFinalize(file)
    }

    /// Figures side by side on a floor, each in a cell `low`…`high` body heights.
    private func sheet(_ figures: [RenderedFigure?], pixels: CGFloat,
                       low: CGPoint = CGPoint(x: -0.42, y: -0.06), high: CGPoint = CGPoint(x: 0.42, y: 1.12)) -> CGImage? {
        let cell = CGSize(width: ceil((high.x - low.x) * pixels), height: ceil((high.y - low.y) * pixels))
        let width = Int(cell.width) * max(1, figures.count), height = Int(cell.height)
        guard let c = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        c.interpolationQuality = .high
        c.setFillColor(CGColor(gray: 0.95, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let floor = -low.y * pixels
        c.setFillColor(CGColor(gray: 0.86, alpha: 1))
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

    /// CAST_LOOK=folder [CAST_ACTORS=knight,robot] [CAST_PIXELS=420] [CAST_TRICKS=1]:
    /// for each, standing from six sides, walking and running, and with
    /// CAST_TRICKS every turn of its repertoire as the cast sheet draws it.
    @Test func pictures() throws {
        let env = ProcessInfo.processInfo.environment
        guard let folder = env["CAST_LOOK"] else { return }
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let actors = env["CAST_ACTORS"].map { $0.split(separator: ",").compactMap { DesktopActor(rawValue: String($0)) } }
            ?? Self.bipeds
        let size = Int(env["CAST_PIXELS"] ?? "") ?? 420
        for actor in actors where actor != .original {
            func figure(_ degrees: Double, pace: CGFloat = 0, speed: CGFloat = 0, stride: CGFloat = 0,
                        seconds: Double = 1.3, pixels: Int? = nil, edit: (inout LiveMotion) -> Void = { _ in }) -> RenderedFigure? {
                var m = LiveMotion()
                // The robot blinks at 1.3 s.
                m.seconds = actor == .robot && seconds == 1.3 ? 1.7 : seconds
                m.heading = CGFloat(degrees) * .pi / 180
                m.pace = pace; m.speed = speed; m.stride = stride
                edit(&m)
                return Kinetic.shared.draw(m, actor: actor, pixels: pixels ?? size)
            }
            let turns: [Double] = [90, 50, 0, -40, -90, 180]
            if let image = sheet(turns.map { figure($0) }, pixels: CGFloat(size)) {
                save(image, out.appendingPathComponent("\(actor.rawValue)-turn.png"))
            }
            let moving = [
                figure(0, pace: 0.45, speed: 0.7, stride: 0.2), figure(0, pace: 0.45, speed: 0.7, stride: 0.45),
                figure(0, pace: 1, speed: 2.2, stride: 0.15), figure(0, pace: 1, speed: 2.2, stride: 0.6),
                figure(50, pace: 0.45, speed: 0.7, stride: 0.3), figure(0) { $0.sit = 1 },
            ]
            if let image = sheet(moving, pixels: CGFloat(size)) {
                save(image, out.appendingPathComponent("\(actor.rawValue)-move.png"))
            }
            let close = size * 3
            if let image = sheet([90, 50, 0, -90].map { figure($0, pixels: close) }, pixels: CGFloat(close),
                                 low: CGPoint(x: -0.22, y: 0.55), high: CGPoint(x: 0.22, y: 1.06)) {
                save(image, out.appendingPathComponent("\(actor.rawValue)-head.png"))
            }
            // A close look: CAST_BOX="x0:y0:x1:y1:pixels:heading,heading…" in body heights.
            if let box = env["CAST_BOX"] {
                let p = box.split(separator: ":").map(String.init)
                if p.count == 6, let x0 = Double(p[0]), let y0 = Double(p[1]), let x1 = Double(p[2]), let y1 = Double(p[3]),
                    let px = Int(p[4]) {
                    let headings = p[5].split(separator: ",").compactMap { Double($0) }
                    if let image = sheet(headings.map { figure($0, pixels: px) }, pixels: CGFloat(px),
                                         low: CGPoint(x: x0, y: y0), high: CGPoint(x: x1, y: y1)) {
                        save(image, out.appendingPathComponent("\(actor.rawValue)-box.png"))
                    }
                }
            }
            if env["CAST_TRICKS"] != nil {
                _ = CastSheet.run([actor.rawValue, "--frames", "6", "--pixels", "190",
                                   "--out", out.appendingPathComponent("\(actor.rawValue)-tricks.png").path])
            }
            if let act = env["CAST_ACT"] {
                // CAST_ACT="name:seconds"
                let p = act.split(separator: ":").map(String.init)
                if p.count == 2 {
                    _ = CastSheet.run([actor.rawValue, "--act", p[0], "--at", p[1], "--pixels", env["CAST_ACT_PIXELS"] ?? "520",
                                       "--out", out.appendingPathComponent("\(actor.rawValue)-act-\(p[0])-\(p[1]).png").path])
                }
            }
        }
        if actors.contains(.original) {
            for (i, look) in [Look.first, Look(rawValue: 3) ?? .first, Look(rawValue: 8) ?? .first].enumerated() {
                func baby(_ degrees: Double, pace: CGFloat = 0, speed: CGFloat = 0, stride: CGFloat = 0,
                          pixels: Int? = nil, edit: (inout LiveMotion) -> Void = { _ in }) -> RenderedFigure? {
                    var m = LiveMotion()
                    m.seconds = 1.3
                    m.heading = CGFloat(degrees) * .pi / 180
                    m.pace = pace; m.speed = speed; m.stride = stride
                    edit(&m)
                    return Kinetic.shared.draw(m, actor: .original, stage: .baby, look: look, pixels: pixels ?? size)
                }
                let shots = [baby(90), baby(50), baby(0), baby(-90), baby(180),
                             baby(0, pace: 0.5, speed: 0.4, stride: 0.2), baby(0, pace: 0.5, speed: 0.4, stride: 0.45)]
                if let image = sheet(shots, pixels: CGFloat(size), low: CGPoint(x: -0.62, y: -0.06), high: CGPoint(x: 0.62, y: 0.72)) {
                    save(image, out.appendingPathComponent("original-baby-\(i).png"))
                }
                // Closer, from the front, the side and three quarters.
                let close = size * 2
                if i == 0, let image = sheet([baby(90, pixels: close), baby(0, pixels: close), baby(40, pixels: close)],
                                             pixels: CGFloat(close), low: CGPoint(x: -0.6, y: -0.04), high: CGPoint(x: 0.6, y: 0.7)) {
                    save(image, out.appendingPathComponent("original-baby-close.png"))
                }
                // A close look: CAST_BOX="x0:y0:x1:y1:pixels:heading,heading…" in body heights.
                if i == 0, let box = env["CAST_BOX"] {
                    let p = box.split(separator: ":").map(String.init)
                    if p.count == 6, let x0 = Double(p[0]), let y0 = Double(p[1]), let x1 = Double(p[2]),
                        let y1 = Double(p[3]), let px = Int(p[4]) {
                        let headings = p[5].split(separator: ",").compactMap { Double($0) }
                        if let image = sheet(headings.map { baby($0, pixels: px) }, pixels: CGFloat(px),
                                             low: CGPoint(x: x0, y: y0), high: CGPoint(x: x1, y: y1)) {
                            save(image, out.appendingPathComponent("original-baby-box.png"))
                        }
                    }
                }
                // Held up by a hand, thrown, and reaching for something low.
                let held = [baby(0) { $0.grip = 1; $0.hand = CGPoint(x: 0.12, y: 0.78) },
                            baby(50) { $0.grip = 1; $0.hand = CGPoint(x: 0.12, y: 0.78) },
                            baby(0) { $0.air = 1; $0.vertical = 2 }, baby(60) { $0.air = 1; $0.tumble = 1.2 },
                            baby(0) { $0.touch = 1; $0.touchAt = CGPoint(x: 0.42, y: 0.1) }]
                if i == 0, let image = sheet(held, pixels: CGFloat(size), low: CGPoint(x: -0.62, y: -0.06),
                                             high: CGPoint(x: 0.62, y: 1.0)) {
                    save(image, out.appendingPathComponent("original-baby-held.png"))
                }
            }
            if env["CAST_TRICKS"] != nil {
                _ = CastSheet.run(["original", "--stage", "baby", "--frames", "6", "--pixels", "190",
                                   "--out", out.appendingPathComponent("original-baby-tricks.png").path])
            }
            if let act = env["CAST_ACT"] {
                let p = act.split(separator: ":").map(String.init)
                if p.count == 2 {
                    _ = CastSheet.run(["original", "--stage", "baby", "--act", p[0], "--at", p[1],
                                       "--pixels", env["CAST_ACT_PIXELS"] ?? "520",
                                       "--out", out.appendingPathComponent("original-baby-act-\(p[0])-\(p[1]).png").path])
                }
            }
        }
    }
}
