import CoreGraphics
import Foundation
import ImageIO
import Testing
import simd

@testable import LoopArt
@testable import LoopCore

/// Off the top of a divider some other way than sliding back down: a back
/// tuck onto something behind, a jump to a ledge, a pull-up onto an edge
/// level with the hands, a leap to the next line, or a kick off part way
/// down a tall one. With POLE_LOOK naming a folder, the football player's
/// ways off are also drawn to files. Nothing here opens a window.
@Suite(.serialized) struct PoleDismountTests {
    static let screen = CGRect(x: 0, y: 0, width: 1200, height: 520)
    var yard: Playground { Playground(visible: Self.screen, height: 90) }

    func scene(lines: [CGRect], boxes: [CGRect] = []) -> Terrain {
        Terrain(yard: yard, maps: [Landmarks(window: Self.screen, boxes: boxes, source: 3, number: 7, uprights: lines)])
    }
    /// A line with a low box behind it and a taller one beyond it.
    var desk: Terrain {
        scene(
            lines: [CGRect(x: 600, y: 6, width: 2, height: 294)],
            boxes: [CGRect(x: 380, y: 6, width: 130, height: 110), CGRect(x: 700, y: 6, width: 160, height: 160)])
    }

    struct Frame {
        let foot: CGPoint
        let motion: LiveMotion
        let title: String?
        let onPole: Bool
        let standing: Bool
    }

    final class Run {
        var rides = 0
        var frames: [Frame] = []
        /// Where it stood again after its first ride, and on what.
        var landed: (point: CGPoint, floor: Bool)?
        var wayOff: (move: PoleDismount.Move, from: CGPoint, to: CGPoint)?
    }

    /// One ride from `x`, until the feet are on something again.
    func ride(_ actor: DesktopActor, in world: Terrain, from x: CGFloat, seed: UInt64, seconds: Double = 14) -> Run {
        var sim = PlaySimulation(in: world, from: yard.ground(at: x), actor: actor, seed: seed)
        let started = sim.play(.pole)
        #expect(started, "\(actor) \(seed)")
        let run = Run()
        var t = 0.0
        while t < seconds {
            sim.advance(by: PlaySimulation.step)
            t += PlaySimulation.step
            run.frames.append(
                Frame(
                    foot: sim.sample.foot, motion: sim.sample.motion, title: sim.trickTitle, onPole: sim.isOnPole,
                    standing: sim.support != nil))
            if sim.rides > 0, !sim.isOnPole, !sim.isClimbing, let on = sim.support {
                run.landed = (sim.foot, on.isFloor)
                break
            }
        }
        run.rides = sim.rides
        run.wayOff = sim.lastWayOff
        return run
    }

    func sane(_ run: Run, _ note: String) {
        let room = Self.screen.insetBy(dx: -1, dy: -1)
        #expect(run.frames.allSatisfy { $0.foot.x.isFinite && $0.foot.y.isFinite && room.contains($0.foot) }, "\(note)")
        #expect(run.landed != nil, "\(note) never stood again")
    }

    @Test func theFootballPlayerBackTucksOrJumpsOnInsteadOfAlwaysSliding() {
        var moves: [PoleDismount.Move: Int] = [:]
        var slides = 0, ontoBoxes = 0, tucks = 0
        for seed in UInt64(1)...24 {
            let run = ride(.football, in: desk, from: 545, seed: seed)
            sane(run, "football \(seed)")
            guard let off = run.wayOff else { slides += 1; continue }
            moves[off.move, default: 0] += 1
            if run.landed?.floor == false { ontoBoxes += 1 }
            guard off.move == .backTuck else { continue }
            tucks += 1
            // Over backwards all the way round, still facing the line, and
            // open again before the feet come down.
            let flight = run.frames.drop { $0.onPole || $0.standing }.prefix { !$0.standing }
            let deepest = flight.map(\.motion.tumble).min() ?? 0
            #expect(deepest < -6, "seed \(seed): turned only \(deepest)")
            #expect(flight.allSatisfy { $0.motion.tumble <= 0.001 }, "seed \(seed) turned forward")
            #expect(flight.allSatisfy { $0.motion.heading < 0.35 }, "seed \(seed) turned away from the wall")
            #expect(flight.last.map { $0.motion.tumble == 0 || $0.motion.tumble < -6.2 } ?? false, "seed \(seed)")
            #expect(off.to.x < off.from.x - 50, "seed \(seed) went the wrong way: \(off)")
            #expect(run.frames.contains { $0.title == "벽을 차고 뒤로 공중제비를 도는 중" }, "seed \(seed)")
        }
        print("football ways off", moves, "slides", slides)
        #expect(tucks >= 3, "\(moves)")
        #expect((moves[.leap] ?? 0) >= 1, "\(moves)")
        #expect(ontoBoxes >= 4, "\(moves)")
        // Sliding back down is still one of the ways down.
        #expect(slides >= 1, "\(moves)")
    }

    @Test func otherClimbersJumpOnButNeverFlip() {
        for actor in [DesktopActor.tabby, .firefighter, .raccoon] {
            var leaps = 0, slides = 0
            for seed in UInt64(1)...16 {
                let run = ride(actor, in: desk, from: 545, seed: seed)
                sane(run, "\(actor) \(seed)")
                #expect(run.frames.allSatisfy { $0.motion.tumble == 0 }, "\(actor) \(seed)")
                #expect(run.wayOff?.move != .backTuck, "\(actor) \(seed)")
                if run.wayOff?.move == .leap { leaps += 1 } else if run.wayOff == nil { slides += 1 }
            }
            #expect(leaps >= 2 && slides >= 1, "\(actor): \(leaps) leaps, \(slides) slides")
        }
    }

    @Test func handsLevelWithAnEdgePullTheBodyUpOntoIt() {
        let world = scene(
            lines: [CGRect(x: 600, y: 6, width: 2, height: 194)], boxes: [CGRect(x: 600, y: 6, width: 220, height: 194)])
        var pulls = 0
        for seed in UInt64(1)...16 {
            let run = ride(.football, in: world, from: 520, seed: seed)
            sane(run, "pull \(seed)")
            guard run.wayOff?.move == .mantle else { continue }
            pulls += 1
            #expect(run.landed?.floor == false && abs((run.landed?.point.y ?? 0) - 200) < 1, "seed \(seed)")
            #expect(run.frames.contains { $0.title == "위로 올라서는 중" }, "seed \(seed)")
            // Up the face, never through the air.
            let after = run.frames.drop { !$0.onPole }.drop { $0.onPole }
            let stray = after.first { !($0.foot.x < 680 && $0.foot.y >= 110) }
            #expect(stray == nil, "seed \(seed): \(String(describing: stray?.foot)) \(stray?.title ?? "-") from \(String(describing: run.wayOff))")
        }
        #expect(pulls >= 2, "\(pulls)")
    }

    @Test func aLeapTakesTheNextLineBehind() {
        let world = scene(lines: [CGRect(x: 600, y: 6, width: 2, height: 294), CGRect(x: 740, y: 6, width: 2, height: 294)])
        var across = 0
        for seed in UInt64(1)...20 {
            let run = ride(.firefighter, in: world, from: 700, seed: seed, seconds: 20)
            sane(run, "transfer \(seed)")
            guard run.rides == 2 else { continue }
            across += 1
            #expect(run.frames.contains { $0.title == "옆 세로선으로 건너가는 중" }, "seed \(seed)")
            // Turned round in the air to face the second line.
            #expect(run.frames.contains { $0.onPole && $0.motion.heading > 2.9 }, "seed \(seed)")
        }
        #expect(across >= 2, "\(across)")
    }

    @Test func onATallLineTheSlideCanEndInAKick() {
        let world = scene(lines: [CGRect(x: 600, y: 6, width: 2, height: 494)])
        let floor = world.floor
        var kicks = 0
        for seed in UInt64(1)...20 {
            let run = ride(.football, in: world, from: 545, seed: seed)
            sane(run, "tall \(seed)")
            guard let off = run.wayOff else { continue }
            kicks += 1
            #expect(off.move == .backTuck, "seed \(seed): \(off)")
            #expect(off.from.y - floor > 0.85 * 90 && off.from.y - floor < 2.1 * 90, "seed \(seed): \(off)")
        }
        #expect(kicks >= 3, "\(kicks)")
    }

    @Test func aWindowMovingAwayMidGatherMeansSlidingInstead() {
        // The box behind goes away as the body gathers at the top: no
        // jump into thin air, and no landing on what is not there.
        for seed in UInt64(1)...24 {
            var sim = PlaySimulation(in: desk, from: yard.ground(at: 545), actor: .football, seed: seed)
            _ = sim.play(.pole)
            var gone = false
            for _ in 0..<1800 {
                sim.advance(by: PlaySimulation.step)
                if !gone, sim.trickTitle == "뒤로 넘어갈 곳을 보는 중" {
                    sim.observe(scene(lines: [CGRect(x: 600, y: 6, width: 2, height: 294)]))
                    gone = true
                }
                if sim.rides > 0, !sim.isOnPole, sim.support != nil { break }
            }
            guard gone else { continue }
            #expect(sim.support != nil && sim.foot.y < 30, "seed \(seed) at \(sim.foot)")
        }
    }

    @Test func theFootballPlayerStaysInOnePieceThroughEveryWayOff() {
        let rig = Performer(base: Biped(.football), member: FootballCast(), paint: 6)
        var checked = Set<PoleDismount.Move>()
        for seed in UInt64(1)...24 {
            let run = ride(.football, in: desk, from: 545, seed: seed)
            guard let off = run.wayOff else { continue }
            checked.insert(off.move)
            let start = run.frames.firstIndex { $0.onPole } ?? 0
            var previous: (Skeleton, LiveMotion)?
            var worst: Float = 0, worstAt = 0, fastest: CGFloat = 0
            for (i, f) in run.frames.enumerated().dropFirst(start) {
                let sk = rig.pose(f.motion, view: .wall)
                defer { previous = (sk, f.motion) }
                guard let (old, m) = previous else { continue }
                // All the way round is where it started.
                fastest = max(fastest, abs((f.motion.tumble - m.tumble).remainder(dividingBy: 2 * .pi)))
                // A turning body moves fast by rights; the turn itself is
                // checked for smoothness instead.
                guard f.motion.tumble == 0, m.tumble == 0 else { continue }
                for bone in [Bone.handL, .handR, .elbowL, .elbowR, .ball, .footL, .footR] {
                    let d = simd_distance(old.origin(bone), sk.origin(bone))
                    if d > worst { worst = d; worstAt = i }
                }
            }
            #expect(worst < 0.065, "seed \(seed) \(off.move): \(worst) at frame \(worstAt) \(run.frames[worstAt].title ?? "-")")
            #expect(fastest < 0.2, "seed \(seed) \(off.move): turn step \(fastest)")
        }
        #expect(checked.contains(.backTuck) && checked.contains(.leap), "\(checked)")
    }

    // MARK: Pictures

    @Test func look() throws {
        guard let folder = ProcessInfo.processInfo.environment["POLE_LOOK"] else { return }
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let boxes = [CGRect(x: 380, y: 6, width: 130, height: 110), CGRect(x: 700, y: 6, width: 160, height: 160)]
        let lines = [CGRect(x: 600, y: 6, width: 2, height: 294)]
        var shown = Set<PoleDismount.Move>()
        for seed in UInt64(1)...24 {
            let run = ride(.football, in: desk, from: 545, seed: seed)
            guard let off = run.wayOff, !shown.contains(off.move) else { continue }
            shown.insert(off.move)
            let start = run.frames.firstIndex { $0.title?.contains("보는 중") == true } ?? 0
            let picks = stride(from: max(0, start - 10), to: run.frames.count, by: 7).map { $0 }
            if let image = sheet(run.frames, picks: Array(picks.prefix(20)), lines: lines, boxes: boxes) {
                save(image, out.appendingPathComponent("football-\(off.move)-seed\(seed).png"))
            }
        }
        let tall = [CGRect(x: 600, y: 6, width: 2, height: 494)]
        for seed in UInt64(1)...20 {
            let run = ride(.football, in: scene(lines: tall), from: 545, seed: seed)
            guard run.wayOff != nil else { continue }
            let start = (run.frames.firstIndex { !$0.onPole && !$0.standing && run.frames.first!.standing } ?? 0)
            let kick = run.frames.lastIndex { $0.onPole } ?? start
            let picks = stride(from: max(0, kick - 20), to: run.frames.count, by: 6).map { $0 }
            if let image = sheet(run.frames, picks: Array(picks.prefix(16)), lines: tall, boxes: []) {
                save(image, out.appendingPathComponent("football-kick-seed\(seed).png"))
            }
            break
        }
    }

    private func sheet(_ frames: [Frame], picks: [Int], lines: [CGRect], boxes: [CGRect]) -> CGImage? {
        let cell = CGSize(width: 340, height: 340), k: CGFloat = 1.5
        let columns = 5, rows = (picks.count + columns - 1) / columns
        guard rows > 0, let c = context(CGSize(width: cell.width * CGFloat(columns), height: cell.height * CGFloat(rows)))
        else { return nil }
        for (n, i) in picks.enumerated() {
            let f = frames[i]
            let col = n % columns, row = rows - 1 - n / columns
            let origin = CGPoint(x: CGFloat(col) * cell.width, y: CGFloat(row) * cell.height)
            let offset = CGPoint(x: f.foot.x - cell.width / 2 / k, y: f.foot.y - cell.height * 0.3 / k)
            c.saveGState()
            c.clip(to: CGRect(origin: origin, size: cell))
            c.translateBy(x: origin.x, y: origin.y)
            c.setFillColor(CGColor(gray: 0.97, alpha: 1)); c.fill(CGRect(origin: .zero, size: cell))
            func box(_ r: CGRect) -> CGRect {
                CGRect(x: (r.minX - offset.x) * k, y: (r.minY - offset.y) * k, width: r.width * k, height: r.height * k)
            }
            c.setFillColor(CGColor(gray: 0.86, alpha: 1))
            c.fill(box(CGRect(x: 0, y: -50, width: Self.screen.width, height: 56)))
            for r in boxes {
                c.setFillColor(CGColor(gray: 0.9, alpha: 1)); c.fill(box(r))
                c.setStrokeColor(CGColor(gray: 0.55, alpha: 1)); c.stroke(box(r))
            }
            c.setFillColor(CGColor(gray: 0.6, alpha: 1))
            for r in lines { c.fill(box(r)) }
            let u = 90 * k
            if let figure = Kinetic.shared.draw(f.motion, actor: .football, pixels: Int(u * 1.6)) {
                let x = (f.foot.x - offset.x) * k, y = (f.foot.y - offset.y) * k
                c.draw(
                    figure.image,
                    in: CGRect(
                        x: x + figure.rect.minX * u, y: y + figure.rect.minY * u, width: figure.rect.width * u,
                        height: figure.rect.height * u))
            }
            c.restoreGState()
            c.setStrokeColor(CGColor(gray: 0.3, alpha: 1)); c.stroke(CGRect(origin: origin, size: cell))
            print(String(format: "frame %d  %.2fs  %@  tumble %.2f  heading %.2f", n, Double(i) * PlaySimulation.step,
                         f.title ?? "-", f.motion.tumble, f.motion.heading))
        }
        return c.makeImage()
    }

    private func save(_ image: CGImage, _ url: URL) {
        guard let file = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(file, image, nil)
        CGImageDestinationFinalize(file)
    }

    private func context(_ size: CGSize) -> CGContext? {
        CGContext(
            data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }
}
