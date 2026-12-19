import CoreGraphics
import Foundation
import ImageIO
import LoopCore
import Testing
import simd

@testable import LoopArt

/// The six birds as whole models made in Tripo, bound to the shared bird
/// rig (Artwork/Cast/BirdFigure.swift). Pictures are drawn straight to
/// files and only when BIRD_LOOK names a folder; nothing opens a window.
@Suite(.serialized) struct BirdModelLookTests {
    static let birds: [DesktopActor] = [.penguin, .chick, .mallard, .owl, .parrot, .puffin]

    /// The visible extent of a figure, in body heights.
    private func extent(_ figure: RenderedFigure) -> CGRect {
        let width = figure.image.width, height = figure.image.height
        var x0 = width, x1 = -1, y0 = height, y1 = -1
        for y in 0..<height {
            for x in 0..<width where figure.alpha[y * width + x] > 64 {
                x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
            }
        }
        let sx = figure.rect.width / CGFloat(width), sy = figure.rect.height / CGFloat(height)
        return CGRect(
            x: figure.rect.minX + CGFloat(x0) * sx, y: figure.rect.minY + CGFloat(height - 1 - y1) * sy,
            width: CGFloat(x1 - x0 + 1) * sx, height: CGFloat(y1 - y0 + 1) * sy)
    }

    @Test func eachModelIsBoundToTheRig() throws {
        for actor in Self.birds where BirdFigure.wanted(actor) {
            let loaded = try #require(BirdFigure.loaded(actor), "Media/Cast/\(actor.rawValue).glb did not load")
            let model = loaded.model, fit = loaded.fit
            let bones = Set(model.names.compactMap { Bone(named: $0) })
            for bone in [Bone.trunk, .neck, .head, .thighL, .thighR, .calfL, .calfR, .footL, .footR] {
                #expect(bones.contains(bone), "\(actor): \(bone) has no joint on the model")
            }
            for i in stride(from: 0, to: model.weights.count, by: 61) {
                let w = model.weights[i]
                #expect(abs(w.x + w.y + w.z + w.w - 1) < 0.001)
                for k in 0..<4 where w[k] > 0.001 {
                    #expect(Bone(named: model.names[model.joints[i][k]]) != nil, "\(actor): weight on a mark")
                }
            }
            // The rig is fitted to it: its hip pivot where the rig keeps it,
            // the neck above it, the bill ahead of the head.
            #expect(abs(fit.hip.x + 0.038) < 0.001)
            #expect(fit.shoulder.y > fit.hip.y && fit.head.y > fit.hip.y)
            #expect(fit.bill.x > fit.head.x)
            #expect(fit.legs > 0.03 && fit.legs < 0.5)
            // Each wing: hinged at the side of the body, near or far.
            let wings = [fit.wingL, fit.wingR].compactMap { $0 }
            #expect(wings.count == 2, "\(actor): wings without landmarks")
            for (wing, side) in zip(wings, [Float(1), -1]) {
                #expect(wing.root.z * side > 0.05, "\(actor): wing root off the side")
                #expect(wing.root.y > fit.hip.y, "\(actor): wing root below the hip")
            }
        }
    }

    /// Folded on the ground, spread in the air: seen from ahead, a bird
    /// whose wings are part of its body is far wider in flight with its
    /// wings level than standing.
    @Test func wingsSpreadOnlyInFlight() throws {
        for actor in Self.birds where BirdFigure.loaded(actor)?.fit.sheet != nil {
            var standing = LiveMotion()
            standing.seconds = 1.3
            standing.heading = .pi / 2
            var walking = standing
            walking.pace = 1; walking.speed = 0.8; walking.stride = 0.3
            var flying = standing
            flying.air = 1; flying.lift = 1; flying.flutter = 0.25; flying.speed = 2
            let still = extent(try #require(Kinetic.shared.draw(standing, actor: actor, pixels: 240)))
            let walk = extent(try #require(Kinetic.shared.draw(walking, actor: actor, pixels: 240)))
            let flight = extent(try #require(Kinetic.shared.draw(flying, actor: actor, pixels: 240)))
            #expect(flight.width > 2.2 * still.width, "\(actor): \(flight.width) wide flying, \(still.width) standing")
            #expect(walk.width < 1.25 * still.width, "\(actor): wings out in a walk (\(walk.width) against \(still.width))")
        }
    }

    /// A bird whose wings are part of its body: folded, the spread wing and
    /// the cover over the folded one are out of sight; spread, the wing's
    /// tip reaches far out to the side and the cover is out, as large as
    /// the body it lies on; an owl's head turned past a half turn shares
    /// the turn along its neck the same way round.
    @Test func spreadWingAndCoverFollowTheHold() throws {
        for actor in Self.birds where BirdFigure.loaded(actor)?.fit.sheet != nil {
            var m = LiveMotion()
            m.seconds = 1.3
            _ = try #require(Kinetic.shared.draw(m, actor: actor, pixels: 120))  // bound
            let fit = try #require(BirdFigure.loaded(actor)?.fit)
            let wing = try #require(fit.wingL)
            #expect(fit.cover != nil, "\(actor): no place for the cover")
            func size(_ sk: Skeleton, _ bone: Bone) -> Float { simd_length(sk.basis(bone).columns.0) }
            var sk = Skeleton(m)
            sk.set(.trunk, V(-0.038, 0.35, 0))
            BirdFigure.wing(&sk, actor: actor, side: 0, hold: .init(open: 0))
            #expect(size(sk, .elbowL) == 0 && size(sk, .wristL) == 0 && size(sk, .handL) == 0, "\(actor): out while folded")
            BirdFigure.wing(&sk, actor: actor, side: 0, hold: .init(open: 1))
            #expect(abs(size(sk, .handL) - size(sk, .trunk)) < 0.02, "\(actor): cover not out over the flank")
            let tip = sk.origin(.wristL) + sk.basis(.wristL) * (wing.tip - wing.wrist)
            #expect(tip.z > sk.origin(.elbowL).z + 0.3, "\(actor): spread wing reaches \(tip.z)")
        }
        guard BirdFigure.loaded(.owl)?.nape == true else { return }
        var last: Float = 0
        for turn in stride(from: Float(0), through: 3.9, by: 0.3) {
            var sk = Skeleton(LiveMotion())
            sk.set(.neck, V(0.16, 0.53, 0))
            BirdFigure.shareTwist(&sk, turn: turn, nape: true)
            let n = sk.basis(.pelvis).columns.0
            var yaw = atan2(-n.z, n.x)
            if yaw < last - 0.5 { yaw += 2 * .pi }
            #expect(abs(yaw - 2 * turn / 3) < 0.01, "upper neck at \(yaw) for a turn of \(turn)")
            last = yaw
        }
    }

    @Test func eachStandsOnTheFloor() throws {
        for actor in Self.birds where BirdFigure.active(actor) {
            var m = LiveMotion()
            m.seconds = 1.3
            let figure = try #require(Kinetic.shared.draw(m, actor: actor, pixels: 300))
            let e = extent(figure)
            #expect(figure.visibleOverhang <= 0.012, "\(actor) under the floor by \(figure.visibleOverhang)")
            #expect(e.minY < 0.012, "\(actor) above the floor by \(e.minY)")
            #expect(e.height > 0.4 && e.height < 1.0, "\(actor) is \(e.height) tall")
        }
    }

    private func save(_ image: CGImage, _ url: URL) {
        guard let file = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(file, image, nil)
        CGImageDestinationFinalize(file)
    }

    /// BIRD_LOOK=folder draws, for each bird in BIRD_ACTORS (all six when
    /// unset): its poses (standing turned, walking, running, flying…),
    /// and BIRD_ACTS=1 every turn of its repertoire as a strip. With
    /// BIRD_ACT="name:seconds" one moment of one turn, large.
    @Test func pictures() throws {
        let env = ProcessInfo.processInfo.environment
        guard let folder = env["BIRD_LOOK"] else { return }
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let wanted = env["BIRD_ACTORS"].map { $0.split(separator: ",").compactMap { DesktopActor(rawValue: String($0)) } }
            ?? Self.birds
        let tag = env["BIRD_TAG"] ?? (BirdFigure.active(wanted.first ?? .owl) ? "model" : "code")
        for actor in wanted {
            let name = actor.rawValue
            if let act = env["BIRD_ACT"] {
                let p = act.split(separator: ":").map(String.init)
                if p.count == 2 {
                    _ = CastSheet.run([name, "--act", p[0], "--at", p[1], "--pixels", "420",
                                       "--out", out.appendingPathComponent("\(name)-\(tag)-\(p[0])-\(p[1]).png").path])
                }
                continue
            }
            _ = CastSheet.run([name, "--poses", "--pixels", env["BIRD_PIXELS"] ?? "150",
                               "--out", out.appendingPathComponent("\(name)-\(tag)-poses.png").path])
            if env["BIRD_ACTS"] != nil {
                _ = CastSheet.run([name, "--pixels", "110", "--out", out.appendingPathComponent("\(name)-\(tag)-acts.png").path])
            }
        }
    }

    /// BIRD_FLIGHT names a folder for one strip per bird of a wingbeat in
    /// flight: eight moments from the side, four turned 50 degrees, four
    /// from ahead; then the wings opening and closing on the ground.
    @Test func flight() throws {
        let env = ProcessInfo.processInfo.environment
        guard let folder = env["BIRD_FLIGHT"] else { return }
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let wanted = env["BIRD_ACTORS"].map { $0.split(separator: ",").compactMap { DesktopActor(rawValue: String($0)) } }
            ?? Self.birds
        let tag = env["BIRD_TAG"] ?? (BirdFigure.active(wanted.first ?? .owl) ? "model" : "code")
        func flying(_ phase: CGFloat, _ degrees: CGFloat) -> LiveMotion {
            var m = LiveMotion()
            m.seconds = 1.3 + phase
            m.heading = degrees * .pi / 180
            m.air = 1; m.lift = 1; m.flutter = phase; m.speed = 2
            return m
        }
        func gliding(_ lift: CGFloat) -> LiveMotion {
            var m = LiveMotion()
            m.seconds = 1.3
            m.air = 1; m.lift = lift; m.flutter = 0.25; m.speed = 1
            return m
        }
        let rows: [[LiveMotion]] = [
            (0..<8).map { flying(CGFloat($0) / 8, 0) },
            (0..<4).map { flying(CGFloat($0) / 4, 50) } + (0..<4).map { flying(CGFloat($0) / 4, 90) },
            [0, 0.15, 0.3, 0.45, 0.6, 0.75, 0.9, 1].map { gliding($0) },
        ]
        let unit: CGFloat = 130, cellW = 2.6 * unit, cellH = 2.0 * unit
        let width = Int(cellW * 8), height = Int(cellH * CGFloat(rows.count))
        for actor in wanted {
            guard let ctx = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { continue }
            ctx.setFillColor(CGColor(red: 0.94, green: 0.94, blue: 0.94, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            for (r, row) in rows.enumerated() {
                for (c, m) in row.enumerated() {
                    guard let figure = Kinetic.shared.draw(m, actor: actor, pixels: 300) else { continue }
                    let ox = CGFloat(c) * cellW + cellW / 2, oy = CGFloat(rows.count - 1 - r) * cellH + 0.35 * unit
                    let rect = CGRect(
                        x: ox + figure.rect.minX * unit, y: oy + figure.rect.minY * unit,
                        width: figure.rect.width * unit, height: figure.rect.height * unit)
                    ctx.draw(figure.image, in: rect)
                    ctx.setFillColor(CGColor(red: 0.6, green: 0.6, blue: 0.6, alpha: 1))
                    ctx.fill(CGRect(x: CGFloat(c) * cellW + 4, y: oy - 1, width: cellW - 8, height: 1))
                }
            }
            if let image = ctx.makeImage() {
                save(image, out.appendingPathComponent("\(actor.rawValue)-\(tag)-flight.png"))
            }
        }
    }

    /// BIRD_CLOSE names a folder for large pictures of each bird's spread
    /// wings: three moments of the beat turned 50 degrees, one from ahead,
    /// two turned away (140 degrees), for the feathers' edges and colours.
    @Test func closeups() throws {
        let env = ProcessInfo.processInfo.environment
        guard let folder = env["BIRD_CLOSE"] else { return }
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let wanted = env["BIRD_ACTORS"].map { $0.split(separator: ",").compactMap { DesktopActor(rawValue: String($0)) } }
            ?? Self.birds
        let tag = env["BIRD_TAG"] ?? (BirdFigure.active(wanted.first ?? .owl) ? "model" : "code")
        let cells: [(CGFloat, CGFloat)] = [(0.0, 50), (0.25, 50), (0.5, 50), (0.25, 90), (0.25, 140), (0.6, 140)]
        let unit: CGFloat = 400, cellW = 2.4 * unit, cellH = 1.6 * unit
        let width = Int(cellW * 3), height = Int(cellH * 2)
        for actor in wanted {
            guard let ctx = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { continue }
            ctx.setFillColor(CGColor(red: 0.94, green: 0.94, blue: 0.94, alpha: 1))
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            for (i, (phase, degrees)) in cells.enumerated() {
                var m = LiveMotion()
                m.seconds = 1.3 + phase
                m.heading = degrees * .pi / 180
                m.air = 1; m.lift = 1; m.flutter = phase; m.speed = 2
                guard let figure = Kinetic.shared.draw(m, actor: actor, pixels: 900) else { continue }
                let c = CGFloat(i % 3), r = CGFloat(1 - i / 3)
                let ox = c * cellW + cellW / 2, oy = r * cellH + 0.25 * unit
                ctx.draw(figure.image, in: CGRect(
                    x: ox + figure.rect.minX * unit, y: oy + figure.rect.minY * unit,
                    width: figure.rect.width * unit, height: figure.rect.height * unit))
            }
            if let image = ctx.makeImage() {
                save(image, out.appendingPathComponent("\(actor.rawValue)-\(tag)-close.png"))
            }
        }
    }

    /// BIRD_MEASURE=1 prints where each bird's drawn figure reaches, and
    /// how bright it is standing and flying (the mean of its pixels' light,
    /// 0...1), to match the models' exposure to the birds made in code.
    @Test func measure() throws {
        guard ProcessInfo.processInfo.environment["BIRD_MEASURE"] != nil else { return }
        for actor in Self.birds {
            var m = LiveMotion()
            m.seconds = 1.3
            guard let figure = Kinetic.shared.draw(m, actor: actor, pixels: 400) else { continue }
            let e = extent(figure)
            var f = LiveMotion()
            f.seconds = 1.3; f.heading = 50 * .pi / 180; f.air = 1; f.lift = 1; f.flutter = 0.25; f.speed = 2
            let flying = Kinetic.shared.draw(f, actor: actor, pixels: 400).map { brightness($0.image) } ?? 0
            print("MEASURE \(actor.rawValue) x \(e.minX)...\(e.maxX) y \(e.minY)...\(e.maxY)"
                + " light \(brightness(figure.image)) flying \(flying)")
        }
    }

    /// The mean light (Rec. 601 luma) of a figure's opaque pixels.
    private func brightness(_ image: CGImage) -> Double {
        let w = image.width, h = image.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(
            data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return 0 }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var sum = 0.0, count = 0.0
        for i in stride(from: 0, to: px.count, by: 4) where px[i + 3] > 200 {
            let a = Double(px[i + 3])
            sum += (0.299 * Double(px[i]) + 0.587 * Double(px[i + 1]) + 0.114 * Double(px[i + 2])) / a
            count += 1
        }
        return count > 0 ? sum / count : 0
    }
}
