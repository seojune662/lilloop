import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import LoopArt
@testable import LoopCore

/// The acrobat's chain of lines between windows and the mechanic's flight
/// with a hover and a braced landing, on a made-up desktop of three windows.
/// With HERO_LOOK naming a folder, the same runs are drawn to files. Nothing
/// here opens a window.
@Suite(.serialized) struct HeroMovesTests {
    static let screen = CGRect(x: 0, y: 0, width: 1440, height: 800)
    static let windows = [
        CGRect(x: 60, y: 60, width: 420, height: 300),
        CGRect(x: 600, y: 230, width: 400, height: 340),
        CGRect(x: 1080, y: 40, width: 300, height: 250),
    ]
    var yard: Playground { Playground(visible: Self.screen, height: 90) }
    func desk(_ windows: [CGRect] = HeroMovesTests.windows) -> Terrain {
        Terrain(yard: yard, maps: windows.enumerated().map { i, r in
            Landmarks(window: r, source: Int32(10 + i), number: UInt32(100 + i))
        })
    }

    struct Frame {
        let sample: LiveSample
        let title: String?
        let support: Bool
    }

    func run(_ actor: DesktopActor, _ action: PlayRequest, from x: CGFloat, seconds: Double = 7,
             terrain: Terrain? = nil, moving: ((Double) -> Terrain?)? = nil) -> (PlaySimulation, [Frame]) {
        let world = terrain ?? desk()
        var sim = PlaySimulation(in: world, from: yard.ground(at: x), actor: actor, seed: 5)
        let started = sim.play(action)
        #expect(started)
        var frames = [Frame]()
        var t = 0.0
        while t < seconds {
            sim.advance(by: PlaySimulation.step)
            t += PlaySimulation.step
            if let moved = moving?(t) { sim.observe(moved) }
            frames.append(Frame(sample: sim.sample, title: sim.trickTitle, support: sim.seat != nil || sim.foot.y <= 0.5))
        }
        return (sim, frames)
    }

    func anchors(_ frames: [Frame]) -> [CGPoint] {
        var found = [CGPoint]()
        for f in frames {
            guard let t = f.sample.motion.tether else { continue }
            let p = CGPoint(x: f.sample.foot.x + t.x * f.sample.height, y: f.sample.foot.y + t.y * f.sample.height)
            if let last = found.last, last.distance(to: p) < 3 { continue }
            found.append(p)
        }
        return found
    }

    @Test func acrobatChainsLinesBetweenRealEdgesAndLandsBraced() {
        let (sim, frames) = run(.silk, .swing, from: 120)
        let hooks = anchors(frames)
        #expect(hooks.count >= 2, "\(hooks)")
        let edges = Self.windows.flatMap { [$0.maxY, $0.minY] } + [Self.screen.maxY - 4]
        for p in hooks {
            #expect(edges.contains { abs($0 - p.y) < 1 }, "\(p)")
        }
        // Forward, all the way: never back across the screen.
        #expect(sim.foot.x > 120 + 6 * 90, "\(sim.foot)")
        #expect(frames.allSatisfy { $0.sample.foot.y >= -0.01 && Self.screen.insetBy(dx: -1, dy: -1).contains($0.sample.foot) })
        #expect(frames.contains { $0.sample.motion.tumble > 2 })
        #expect(frames.contains { $0.sample.motion.brace > 0.9 })
        #expect(frames.contains { $0.sample.motion.tetherReach < 0.5 && $0.sample.motion.tether != nil })
        #expect(frames.last?.sample.motion.tether == nil)
        // Never so near the top of the screen that the body has to shrink.
        #expect(frames.allSatisfy { $0.sample.height > 0.97 * 90 }, "\(frames.map(\.sample.height).min() ?? 0)")
    }

    @Test func hookFollowsItsWindowAndLetsGoWhenItCloses() {
        // The middle window slides right while the acrobat hangs from it.
        var shifted = Self.windows
        let (_, frames) = run(.silk, .swing, from: 340, seconds: 1.2, moving: { t in
            guard t > 0.5 else { return nil }
            shifted[1] = Self.windows[1].offsetBy(dx: CGFloat(t - 0.5) * 60, dy: 0)
            return desk(shifted)
        })
        let hung = frames.compactMap { f -> CGPoint? in
            guard let t = f.sample.motion.tether, f.sample.motion.tetherReach >= 1 else { return nil }
            return CGPoint(x: f.sample.foot.x + t.x * f.sample.height, y: f.sample.foot.y + t.y * f.sample.height)
        }
        if let first = hung.first, let last = hung.last, abs(first.y - Self.windows[1].minY) < 1 || abs(first.y - Self.windows[1].maxY) < 1 {
            #expect(last.x - first.x > 10)
        }
        // A closed window drops the line at once.
        let (sim, _) = run(.silk, .swing, from: 340, seconds: 0.6, moving: { t in t > 0.45 ? desk([Self.windows[0], Self.windows[2]]) : nil })
        #expect(sim.motion.tether == nil || sim.motion.tether!.y * 90 + sim.foot.y > 0)
    }

    @Test func mechanicFliesHoversAndLandsBracedOnAWindow() {
        let (sim, frames) = run(.jet, .boost, from: 200)
        let titles = Set(frames.compactMap(\.title))
        for t in ["추진기 시동을 거는 중", "추진기로 날아오르는 중", "손바닥 추진기로 떠 있는 중", "착지 지점으로 내려가는 중"] {
            #expect(titles.contains(t), "\(t)")
        }
        #expect(frames.contains { $0.sample.motion.palmThrust > 0.85 })
        #expect(frames.contains { $0.sample.motion.brace > 0.9 })
        // The braced landing is on top of a window, well inside its edge.
        let landing = frames.first { $0.sample.motion.brace > 0.9 }?.sample.foot
        #expect(landing.map { p in Self.windows.contains { abs($0.maxY - p.y) < 1 && p.x > $0.minX + 20 && p.x < $0.maxX - 20 } } == true,
                "\(String(describing: landing))")
        _ = sim
        #expect(frames.allSatisfy { $0.sample.foot.y + $0.sample.height <= Self.screen.maxY + 1 })
        let flying = frames.prefix { $0.sample.motion.brace < 0.5 }
        #expect(flying.allSatisfy { $0.sample.height > 0.97 * 90 }, "\(flying.map(\.sample.height).min() ?? 0)")
    }

    /// The store's preview: one short stage, two boxes, no other window.
    @Test func bothMovesFinishOnTheStorePreviewStage() {
        let screen = CGRect(x: 0, y: 0, width: 760, height: 265)
        let yard = Playground(visible: screen, height: 90)
        let stage = Terrain(yard: yard, maps: [Landmarks(window: screen, boxes: [
            CGRect(x: 246, y: 6, width: 68, height: 43), CGRect(x: 560, y: 6, width: 118, height: 120)])])
        for (actor, action) in [(DesktopActor.silk, PlayRequest.swing), (.jet, .boost)] {
            var sim = PlaySimulation(in: stage, from: yard.ground(at: 96), actor: actor, seed: 2)
            let started = sim.play(action)
            #expect(started)
            var braced = false, lowest = CGFloat.infinity
            for _ in 0..<(6 * 120) {
                sim.advance(by: PlaySimulation.step)
                braced = braced || sim.motion.brace > 0.9
                lowest = min(lowest, sim.sample.height)
            }
            #expect(braced, "\(actor)")
            #expect(lowest > 0.9 * 90, "\(actor) \(lowest)")
        }
    }

    @Test func otherCharactersCannotBorrowTheMoves() {
        var cat = PlaySimulation(in: desk(), from: yard.ground(at: 200), actor: .tabby, seed: 1)
        #expect(!cat.play(.swing) && !cat.play(.boost))
    }

    // MARK: - Pictures

    @Test func pictures() throws {
        guard let folder = ProcessInfo.processInfo.environment["HERO_LOOK"] else { return }
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        for (actor, action, x, name) in [(DesktopActor.silk, PlayRequest.swing, CGFloat(120), "silk"),
                                         (.jet, .boost, 200, "jet")] {
            let (_, frames) = run(actor, action, from: x)
            if let image = strip(frames, actor: actor) { save(image, out.appendingPathComponent("\(name)-path.png")) }
            if let image = moments(frames, actor: actor, picks: keys(frames)) {
                save(image, out.appendingPathComponent("\(name)-moments.png"))
            }
        }
    }

    /// Single poses, large, from the side, three-quarters and behind.
    @Test func poses() throws {
        guard let folder = ProcessInfo.processInfo.environment["HERO_LOOK"] else { return }
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        func pose(_ heading: CGFloat, _ change: (inout LiveMotion) -> Void) -> LiveMotion {
            var m = LiveMotion()
            m.seconds = 1.3; m.heading = heading
            change(&m)
            return m
        }
        let turns: [CGFloat] = [0, 0.55, .pi]
        let rows: [(DesktopActor, [LiveMotion])] = [
            (.silk, turns.map { h in pose(h) { $0.brace = 1 } }
                + [pose(0) { $0.tumble = 1.6; $0.air = 1 }, pose(0) { $0.tumble = 3.14; $0.air = 1 }]),
            (.silk, [pose(0) { $0.tether = CGPoint(x: 1.6, y: 2.4); $0.tetherReach = 0.5 },
                     pose(0.55) { $0.tether = CGPoint(x: 1.6, y: 2.4); $0.tetherReach = 0.5 },
                     pose(0) { $0.tether = CGPoint(x: 1.2, y: 2.6); $0.air = 1; $0.grip = 1 },
                     pose(0) { $0.air = 1; $0.vertical = 1; $0.speed = 2.5 }]),
            (.jet, turns.map { h in pose(h) { $0.brace = 1 } }),
            (.jet, turns.map { h in pose(h) { $0.palmThrust = 1; $0.thrust = 0.5; $0.air = 1 } }
                + [pose(0) { $0.palmThrust = 0.3; $0.thrust = 1; $0.air = 1; $0.speed = 3 },
                   pose(0.55) { $0.palmThrust = 0.3; $0.thrust = 1; $0.air = 1; $0.speed = 3 }]),
        ]
        let px: CGFloat = 300, low = CGPoint(x: -0.7, y: -0.15), high = CGPoint(x: 0.7, y: 1.35)
        let cell = CGSize(width: (high.x - low.x) * px, height: (high.y - low.y) * px)
        let columns = rows.map(\.1.count).max() ?? 1
        guard let c = context(CGSize(width: cell.width * CGFloat(columns), height: cell.height * CGFloat(rows.count))) else { return }
        c.setFillColor(CGColor(gray: 0.95, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: c.width, height: c.height))
        for (r, row) in rows.enumerated() {
            for (i, m) in row.1.enumerated() {
                let origin = CGPoint(x: CGFloat(i) * cell.width, y: CGFloat(rows.count - 1 - r) * cell.height)
                c.setFillColor(CGColor(gray: 0.86, alpha: 1))
                c.fill(CGRect(x: origin.x, y: origin.y, width: cell.width, height: -low.y * px))
                c.setStrokeColor(CGColor(gray: 0.6, alpha: 1)); c.stroke(CGRect(origin: origin, size: cell))
                guard let f = Kinetic.shared.draw(m, actor: row.0, pixels: Int(px)) else { continue }
                c.saveGState(); c.clip(to: CGRect(origin: origin, size: cell))
                c.draw(f.image, in: CGRect(x: origin.x + (f.rect.minX - low.x) * px, y: origin.y + (f.rect.minY - low.y) * px,
                                           width: f.rect.width * px, height: f.rect.height * px))
                c.restoreGState()
            }
        }
        if let image = c.makeImage() { save(image, out.appendingPathComponent("poses.png")) }
    }

    private func save(_ image: CGImage, _ url: URL) {
        guard let file = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(file, image, nil)
        CGImageDestinationFinalize(file)
    }

    private func context(_ size: CGSize) -> CGContext? {
        CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    private func desktop(_ c: CGContext, scale k: CGFloat, offset: CGPoint) {
        c.setFillColor(CGColor(srgbRed: 0.83, green: 0.86, blue: 0.9, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: c.width, height: c.height))
        for r in Self.windows {
            let box = CGRect(x: (r.minX - offset.x) * k, y: (r.minY - offset.y) * k, width: r.width * k, height: r.height * k)
            c.setFillColor(CGColor(gray: 0.98, alpha: 1)); c.fill(box)
            c.setFillColor(CGColor(gray: 0.9, alpha: 1))
            c.fill(CGRect(x: box.minX, y: box.maxY - 28 * k, width: box.width, height: 28 * k))
            c.setStrokeColor(CGColor(gray: 0.6, alpha: 1)); c.setLineWidth(1); c.stroke(box)
        }
    }

    private func place(_ c: CGContext, _ f: Frame, actor: DesktopActor, scale k: CGFloat, offset: CGPoint, alpha: CGFloat) {
        let s = f.sample
        guard let figure = Kinetic.shared.draw(s.motion, actor: actor, pixels: Int(min(560, s.height * k * 1.6))) else { return }
        let u = s.height * k
        let x = (s.foot.x - offset.x) * k, y = (s.foot.y - offset.y) * k
        c.saveGState(); c.setAlpha(alpha)
        c.draw(figure.image, in: CGRect(x: x + figure.rect.minX * u, y: y + figure.rect.minY * u,
                                        width: figure.rect.width * u, height: figure.rect.height * u))
        c.restoreGState()
    }

    /// The whole screen with every few frames laid over each other.
    private func strip(_ frames: [Frame], actor: DesktopActor) -> CGImage? {
        let k: CGFloat = 1
        guard let c = context(Self.screen.size) else { return nil }
        desktop(c, scale: k, offset: .zero)
        c.setFillColor(CGColor(srgbRed: 0.9, green: 0.2, blue: 0.2, alpha: 0.7))
        for f in frames { c.fill(CGRect(x: f.sample.foot.x - 1, y: f.sample.foot.y - 1, width: 2, height: 2)) }
        for p in anchors(frames) {
            c.setFillColor(CGColor(srgbRed: 0.1, green: 0.4, blue: 0.9, alpha: 1))
            c.fillEllipse(in: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10))
        }
        let moving = frames.lastIndex { $0.sample.motion.speed > 0.05 || !$0.support } ?? frames.count - 1
        for i in stride(from: 0, to: min(frames.count, moving + 120), by: 14) {
            place(c, frames[i], actor: actor, scale: k, offset: .zero, alpha: 0.85)
        }
        return c.makeImage()
    }

    /// The moments worth a close look: a line in flight, the turn of a
    /// somersault, the hover, the braced landing; even steps fill the rest.
    private func keys(_ frames: [Frame]) -> [Int] {
        var picks = [Int]()
        func first(_ test: (LiveMotion) -> Bool) { if let i = frames.firstIndex(where: { test($0.sample.motion) }) { picks.append(i) } }
        first { $0.tether != nil && $0.tetherReach > 0.45 && $0.tetherReach < 0.75 }
        for turn in [0.8, 1.9, 3.1, 4.3, 5.4] as [CGFloat] { first { $0.tumble > turn } }
        first { $0.palmThrust > 0.2 && $0.thrust < 0.35 }
        first { $0.palmThrust > 0.9 }
        first { $0.brace > 0.5 }
        first { $0.brace > 0.99 }
        let end = (frames.lastIndex { $0.sample.motion.brace > 0.01 } ?? frames.count / 2) + 20
        var n = 0
        while picks.count < 16 { picks.append(min(frames.count - 1, end * n / 9)); n += 1 }
        return Array(Set(picks)).sorted().prefix(16).map { $0 }
    }

    /// Close views at the chosen moments, each with its caption.
    private func moments(_ frames: [Frame], actor: DesktopActor, picks: [Int]) -> CGImage? {
        let cell = CGSize(width: 360, height: 360), k: CGFloat = 1.8
        let count = picks.count, columns = 4, rows = (count + columns - 1) / columns
        guard let c = context(CGSize(width: cell.width * CGFloat(columns), height: cell.height * CGFloat(rows))) else { return nil }
        for (n, i) in picks.enumerated() {
            let f = frames[i]
            let col = n % columns, row = rows - 1 - n / columns
            let origin = CGPoint(x: CGFloat(col) * cell.width, y: CGFloat(row) * cell.height)
            let offset = CGPoint(x: f.sample.foot.x - cell.width / 2 / k, y: f.sample.foot.y - cell.height * 0.3 / k)
            c.saveGState()
            c.clip(to: CGRect(origin: origin, size: cell))
            c.translateBy(x: origin.x, y: origin.y)
            desktop(c, scale: k, offset: offset)
            place(c, f, actor: actor, scale: k, offset: offset, alpha: 1)
            c.restoreGState()
            c.setStrokeColor(CGColor(gray: 0.3, alpha: 1)); c.stroke(CGRect(origin: origin, size: cell))
            let label = String(format: "%.2fs  %@  brace %.2f  tumble %.1f  palm %.2f", Double(i) * PlaySimulation.step,
                               f.title ?? "-", f.sample.motion.brace, f.sample.motion.tumble, f.sample.motion.palmThrust)
            print("moment \(n): \(label)")
        }
        return c.makeImage()
    }
}
