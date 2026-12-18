import CoreGraphics
import Foundation
import Testing
import LoopCore

@Suite struct PhysiqueTests {
    private let wall = Playground(visible: CGRect(x: 0, y: 30, width: 1400, height: 900), height: 120)
    private let window = CGRect(x: 300, y: 120, width: 700, height: 700)
    private let shelf = CGRect(x: 420, y: 380, width: 360, height: 40)
    private var open: Terrain { Terrain(yard: wall, maps: []) }
    private var shelved: Terrain {
        Terrain(yard: wall, maps: [Landmarks(window: window, boxes: [shelf], source: 7, number: 3)])
    }
    private func run(
        _ body: inout Physique, from start: Double, seconds: Double, fps: Double = 60,
        _ cue: (Double) -> Physique.Cue
    ) -> [Posture] {
        (0...Int(seconds * fps)).map { i in
            let t = Double(i) / fps
            return body.observe(cue(t), at: start + t)
        }
    }

    @Test func aRestingBodyNeverStopsBreathing() {
        var body = Physique()
        let frames = run(&body, from: 10, seconds: 12) { _ in
            .init(anchor: CGPoint(x: 400, y: 36), height: 120, breaths: 0.5)
        }
        let air = frames.map(\.breath)
        #expect(air.max()! > 0.9 && air.min()! < 0.1)
        // About six breaths in twelve seconds, each one a full cycle.
        let peaks = (1..<air.count - 1).filter { air[$0] > 0.9 && air[$0] >= air[$0 - 1] && air[$0] > air[$0 + 1] }
        #expect((5...7).contains(peaks.count))
        // Weight keeps shifting, but only by a few points at this size.
        let sway = frames.map(\.lean)
        #expect(sway.max()! - sway.min()! > 0.012)
        #expect(sway.allSatisfy { abs($0) < 0.06 })
        #expect(frames.allSatisfy { $0.rise == 0 && abs($0.turn) < 0.001 && abs($0.squash) < 0.012 })
    }

    @Test func sameInputsGiveTheSameMotion() {
        func sample(fps: Double) -> Posture {
            var body = Physique(seed: 11)
            return run(&body, from: 3, seconds: 4, fps: fps) { t in
                .init(anchor: CGPoint(x: 300 + min(t, 2) * 140, y: 36), height: 120)
            }.last!
        }
        let a = sample(fps: 60), b = sample(fps: 60)
        #expect(a == b)
        // A slower display reaches nearly the same pose.
        let slow = sample(fps: 30)
        #expect(abs(slow.lean - a.lean) < 0.004 && abs(slow.breath - a.breath) < 0.02)
    }

    @Test func stoppingThrowsTheHeadForwardThenSettles() {
        var body = Physique()
        let speed = 110.0
        let frames = run(&body, from: 0, seconds: 5) { t in
            .init(anchor: CGPoint(x: 200 + min(t, 2) * speed, y: 36), height: 120)
        }
        // Balance drifts a little at all times, so compare with the moment before.
        let whileWalking = frames[119].lean
        #expect(abs(whileWalking) < 0.05)
        // Right after the feet stop, momentum carries the top on.
        let after = frames[121...150].map(\.lean).max()! - whileWalking
        #expect(after > 0.015 && after < 0.11)
        #expect(abs(frames.last!.lean) < 0.06)
    }

    @Test func landingCompressesAndFallingStretches() {
        var body = Physique()
        let g = Double(Physique.gravity(height: 120))
        let fall = 0.42
        let frames = run(&body, from: 0, seconds: 2.4) { t in
            let dropped = min(t, fall)
            return .init(
                anchor: CGPoint(x: 500, y: 600 - 0.5 * g * dropped * dropped), height: 120,
                stance: t < fall ? .airborne : .standing)
        }
        let falling = frames[10..<Int(fall * 60)].map(\.squash)
        #expect(falling.max()! > 0.01)
        let impact = frames[Int(fall * 60)...].map(\.squash)
        #expect(impact.min()! < -0.06 && impact.min()! > -0.21)
        // It rebounds past rest at least once before settling.
        let low = impact.firstIndex(of: impact.min()!)!
        #expect(impact[low...].max()! > 0.005)
        #expect(abs(frames.last!.squash) < 0.01)
    }

    @Test func aCarriedBodySwingsBehindTheHandAndStaysBelowIt() {
        var body = Physique()
        var widest: CGFloat = 0
        // Shake the grip from side to side, harder than a person would.
        let frames = run(&body, from: 0, seconds: 3) { t in
            .init(anchor: CGPoint(x: 600 + 260 * sin(t * 9), y: 500), height: 120, stance: .held)
        }
        for frame in frames {
            widest = max(widest, abs(frame.turn))
            #expect(abs(frame.turn) <= 0.93 && abs(frame.dangle) <= 0.71)
        }
        #expect(widest > 0.3)
        // Held still, the swing dies away and the legs hang straight.
        let calm = run(&body, from: 3, seconds: 6) { _ in
            .init(anchor: CGPoint(x: 600 + 260 * sin(27.0), y: 500), height: 120, stance: .held)
        }
        #expect(abs(calm.last!.turn) < 0.03 && abs(calm.last!.dangle) < 0.04)
    }

    @Test func swingPeriodMatchesAPendulumOfThatLength() {
        var body = Physique()
        // One sharp sideways tug, then a still hand.
        let frames = run(&body, from: 0, seconds: 3, fps: 120) { t in
            .init(anchor: CGPoint(x: t < 0.1 ? 600 + t * 900 : 690, y: 500), height: 120, stance: .held)
        }
        let turns = frames.map(\.turn)
        var crossings = [Int]()
        for i in 13..<turns.count where turns[i - 1] < 0 && turns[i] >= 0 { crossings.append(i) }
        #expect(crossings.count >= 2)
        if crossings.count >= 2 {
            let period = Double(crossings[1] - crossings[0]) / 120
            // Two links of about 0.3 heights each under 24 heights/s².
            #expect(period > 0.45 && period < 1.1)
        }
    }

    @Test func aCutDoesNotShakeTheBody() {
        var body = Physique()
        _ = run(&body, from: 0, seconds: 1) { _ in .init(anchor: CGPoint(x: 200, y: 36), height: 120) }
        let moved = run(&body, from: 1.02, seconds: 1) { _ in .init(anchor: CGPoint(x: 1200, y: 36), height: 120) }
        #expect(moved.allSatisfy { abs($0.lean) < 0.06 && abs($0.squash) < 0.012 })
        // Fading out and reappearing nearby is a cut as well.
        var hidden = Physique()
        _ = run(&hidden, from: 0, seconds: 1) { _ in .init(anchor: CGPoint(x: 200, y: 36), height: 120) }
        _ = hidden.observe(.init(anchor: CGPoint(x: 200, y: 36), height: 120, hidden: true), at: 1.02)
        let back = run(&hidden, from: 1.04, seconds: 1) { _ in .init(anchor: CGPoint(x: 420, y: 36), height: 120) }
        #expect(back.allSatisfy { abs($0.lean) < 0.06 })
    }

    @Test func aHopLeavesTheGroundOnceAndLands() {
        var body = Physique()
        let still = Physique.Cue(anchor: CGPoint(x: 200, y: 36), height: 120)
        _ = run(&body, from: 0, seconds: 0.5) { _ in still }
        body.nudge(.hop(1.5))
        let frames = run(&body, from: 0.5 + 1.0 / 60, seconds: 2) { _ in still }
        let top = frames.map(\.rise).max()!
        #expect(top > 0.02 && top < 0.08)
        // The crouch comes before lift-off.
        let lift = frames.firstIndex { $0.rise > 0 }!
        #expect(frames[..<lift].map(\.squash).min()! < -0.02)
        #expect(frames.last!.rise == 0 && abs(frames.last!.squash) < 0.01)
    }

    @Test func overheadViewOnlyBreathesAndTurns() {
        var body = Physique()
        let frames = run(&body, from: 0, seconds: 4) { t in
            .init(anchor: CGPoint(x: 200 + t * 60, y: 300), height: 120, stance: .overhead)
        }
        #expect(frames.allSatisfy { $0.lean == 0 && $0.dangle == 0 && $0.rise == 0 })
        #expect(frames.map(\.breath).max()! > 0.8)
    }

    @Test func aThrowArcsBouncesLessEachTimeAndStops() {
        var toss = Toss(from: CGPoint(x: 300, y: 300), velocity: CGVector(dx: 520, dy: 900), at: 0, height: 120)
        var peaks = [CGFloat](), strikes = 0, last: CGFloat = 300, rising = true
        var end: CGPoint?
        for i in 1...600 {
            switch toss.advance(to: Double(i) / 60, in: open) {
            case .flying(let p), .sliding(let p):
                if rising && p.y < last { peaks.append(last); rising = false }
                last = p.y
            case .bounced(let p, let speed):
                #expect(speed > 0)
                strikes += 1; rising = true; last = p.y
            case .floor(let p): end = p
            case .landed: Issue.record("nothing to land on")
            }
            if end != nil { break }
        }
        #expect(peaks.count >= 2 && strikes >= 1)
        for i in 1..<peaks.count { #expect(peaks[i] < peaks[i - 1]) }
        // The first peak is where the launch speed says it should be.
        let g = Physique.gravity(height: 120)
        #expect(abs(peaks[0] - (300 + 900 * 900 / (2 * g))) < 24)
        #expect(end?.y == open.floor)
        #expect((end?.x ?? 0) > 300 && (end?.x ?? 0) <= wall.limits.maxX)
    }

    @Test func wallsAndCeilingKeepAThrowOnTheDisplay() {
        var toss = Toss(from: CGPoint(x: 1200, y: 200), velocity: CGVector(dx: 5000, dy: 5000), at: 0, height: 120)
        // The reported speed is capped before it is used.
        #expect(hypot(toss.velocity.dx, toss.velocity.dy) <= 120 * 17 + 0.5)
        var hitWall = false
        for i in 1...900 {
            let sample = toss.advance(to: Double(i) / 120, in: open)
            let p: CGPoint
            switch sample {
            case .flying(let q), .sliding(let q): p = q
            case .bounced(let q, _): p = q; hitWall = true
            case .floor(let q): p = q
            case .landed(let seat): p = seat.foot
            }
            #expect(p.x >= wall.limits.minX - 0.01 && p.x <= wall.limits.maxX + 0.01)
            #expect(p.y >= open.floor - 0.01 && p.y <= wall.limits.maxY + 0.01)
            if case .floor = sample { break }
        }
        #expect(hitWall)
    }

    @Test func aThrowComesToRestOnAShelfItFallsOnto() {
        // Lobbed gently from the left, coming down over the shelf.
        var toss = Toss(from: CGPoint(x: 470, y: 470), velocity: CGVector(dx: 260, dy: 240), at: 0, height: 120)
        var seat: Perch?
        for i in 1...600 {
            if case .landed(let perch) = toss.advance(to: Double(i) / 60, in: shelved) { seat = perch; break }
        }
        #expect(seat?.frame == shelf)
        // Rising through the same shelf from below is not a landing.
        var up = Toss(from: CGPoint(x: 600, y: 200), velocity: CGVector(dx: 0, dy: 1500), at: 0, height: 120)
        guard case .flying(let p) = up.advance(to: 0.2, in: shelved) else { Issue.record("caught on the way up"); return }
        #expect(p.y > shelf.maxY)
    }

    @Test func onlyAMovingHandThrows() {
        var flick = Flick()
        for i in 0..<8 { flick.add(CGPoint(x: 100 + Double(i) * 12, y: 300 + Double(i) * 6), at: Double(i) / 120) }
        let v = flick.velocity(at: 7.0 / 120)
        #expect(abs(v.dx - 1440) < 2 && abs(v.dy - 720) < 2)
        #expect(Toss.isThrow(v, height: 120))
        // The hand stopped a moment before letting go.
        #expect(flick.velocity(at: 7.0 / 120 + 0.2) == .zero)
        // One jump and an immediate release, as a scripted drag produces.
        var jump = Flick()
        jump.add(CGPoint(x: 0, y: 0), at: 1)
        jump.add(CGPoint(x: 700, y: 400), at: 1.0001)
        jump.add(CGPoint(x: 700, y: 400), at: 1.0002)
        #expect(jump.velocity(at: 1.0003) == .zero)
        #expect(!Toss.isThrow(CGVector(dx: 60, dy: -80), height: 120))
    }
}
