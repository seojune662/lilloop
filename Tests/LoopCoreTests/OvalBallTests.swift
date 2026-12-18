import Foundation
import Testing
@testable import LoopCore

/// A football thrown by hand, once it meets something. See
/// Sources/LoopCore/OvalBall.swift.
@Suite struct OvalBallTests {
    let screen = CGRect(x: 0, y: 0, width: 1600, height: 900)
    var yard: Playground { Playground(visible: screen, height: 120) }
    var field: Playfield { Playfield(Terrain(yard: yard, maps: [])) }
    let step = CGFloat(PlaySimulation.step)

    func ball(at center: CGPoint, speed: CGPoint, angle: CGFloat, spin: CGFloat = 0, twist: CGFloat = 0) -> LooseBall {
        var b = LooseBall(
            toy: .football, radius: 120 * AimedThrow.ballRadius, center: center, speed: speed, spin: spin, twist: twist)
        b.angle = angle
        b.oval = true
        return b
    }
    /// A pass as the passer throws it: nose along the flight, spiralling.
    func pass(loft degrees: CGFloat, speed: CGFloat, from x: CGFloat = 300) -> LooseBall {
        let a = degrees * .pi / 180, world = field
        return ball(
            at: CGPoint(x: x, y: world.ground.y + 100), speed: CGPoint(x: 120 * speed * cos(a), y: 120 * speed * sin(a)),
            angle: a, twist: -34)
    }
    /// All it has, moving, turning and raised, for a ball of mass one.
    func energy(_ b: LooseBall, in world: Playfield) -> CGFloat {
        let inertia = LooseBall.inertia * b.radius * b.radius
        return 0.5 * (b.speed.x * b.speed.x + b.speed.y * b.speed.y) + 0.5 * inertia * b.spin * b.spin
            + 9.8 * world.scale * (b.center.y - world.ground.y)
    }

    @Test func itsShapeIsThePointedOvalThatIsDrawn() {
        var b = ball(at: .zero, speed: .zero, angle: 0)
        let r = b.radius
        // Lying flat: half its width up, half its length along.
        #expect(abs(b.reach(CGPoint(x: 0, y: 1)).far - r) < 1e-9)
        #expect(abs(b.reach(CGPoint(x: 1, y: 0)).far - r * LooseBall.slender) < 1e-9)
        #expect(abs(b.reach(CGPoint(x: 0, y: -1)).point.x) < 1e-9)
        // On end: the point is under the middle.
        b.angle = .pi / 2
        let low = b.reach(CGPoint(x: 0, y: -1))
        #expect(abs(low.far - r * LooseBall.slender) < 1e-9 && abs(low.point.x) < 1e-9)
        // Nose down and ahead: it touches ahead of its middle, and how far
        // it reaches changes smoothly as it turns.
        b.angle = -.pi / 4
        #expect(b.reach(CGPoint(x: 0, y: -1)).point.x > 0.4 * r)
        var last = b.reach(CGPoint(x: 0, y: -1), at: 0).far
        for i in 1...720 {
            let far = b.reach(CGPoint(x: 0, y: -1), at: CGFloat(i) * .pi / 360).far
            #expect(abs(far - last) < 0.01 * r && far >= r - 1e-9 && far <= r * LooseBall.slender + 1e-9)
            last = far
        }
    }

    @Test func aBallDroppedFlatComesStraightBackUpWithoutTurning() {
        let world = field
        var b = ball(at: CGPoint(x: 800, y: world.ground.y + 200), speed: .zero, angle: 0)
        var down: CGFloat = 0
        while !b.grounded {
            down = b.speed.y
            b.move(step, in: world)
        }
        #expect(abs(b.spin) < 1e-6 && abs(b.speed.x) < 1e-6)
        #expect(abs(b.speed.y + LooseBall.liveliness.floor * (down - 9.8 * 120 * step)) < 0.04 * 120)
    }

    @Test func aPassThatComesDownOnItsNoseIsSetTumbling() throws {
        let world = field
        var seen = Set<Int>(), tumbling = 0
        for loft in [18, 30, 42, 55] as [CGFloat] {
            var b = pass(loft: loft, speed: 6)
            var steps = 0
            while !b.grounded, steps < 600 {
                // Until then it is a spiral: nose along the flight.
                #expect(b.spirals)
                b.move(step, in: world)
                steps += 1
            }
            #expect(b.grounded && !b.spirals, "loft \(loft)")
            #expect(b.speed.y > 0.5 * 120, "it comes back up: \(b.speed.y / 120)")
            if abs(b.spin) > 1.5 { tumbling += 1 }
            #expect(b.lowest >= world.ground.y - 0.01)
            seen.insert(Int((b.spin * 2).rounded()))
        }
        // Most of them turn end over end, and no two alike.
        #expect(tumbling >= 3 && seen.count == 4, "\(tumbling) tumbling, \(seen)")
    }

    @Test func itStaysInsideGainsNothingAndEndsLyingFlat() {
        let world = field
        var cases = [LooseBall]()
        for loft in [-20, 5, 25, 40, 60, 80] as [CGFloat] {
            for speed in [2.6, 5, 7.5, 10] as [CGFloat] {
                cases.append(pass(loft: loft, speed: speed))
                cases.append(pass(loft: 180 - loft, speed: speed, from: 1300))
            }
        }
        // Tumbling from the start, and thrown at a wall from close by.
        cases.append(ball(at: CGPoint(x: 800, y: world.ground.y + 300), speed: CGPoint(x: 200, y: 0), angle: 1, spin: 19))
        cases.append(ball(at: CGPoint(x: 1500, y: world.ground.y + 80), speed: CGPoint(x: 1100, y: 500), angle: 0.4, twist: 30))
        cases.append(ball(at: CGPoint(x: 800, y: world.ground.y + 40), speed: .zero, angle: .pi / 2))
        for (i, start) in cases.enumerated() {
            var b = start
            var had = energy(b, in: world)
            var rested: Int?
            for n in 0..<Int(9 / step) {
                b.move(step, in: world)
                let wide = b.reach(CGPoint(x: 1, y: 0)).far, now = energy(b, in: world)
                #expect(b.lowest >= world.ground.y - 0.01, "case \(i) step \(n): \(b.lowest - world.ground.y)")
                #expect(b.center.x - wide >= screen.minX - 0.01 && b.center.x + wide <= screen.maxX + 0.01, "case \(i)")
                // A hair is allowed for being set back on a surface it turned into.
                #expect(now <= had + 0.02 * 120 * 120, "case \(i) step \(n): \((now - had) / 14400)")
                had = min(had, now)
                if b.resting, rested == nil { rested = n }
            }
            #expect(rested != nil, "case \(i) never came to rest: \(b)")
            #expect(b.resting && abs(sin(b.angle)) < 0.02 && abs(b.center.y - b.radius - world.ground.y) < 0.05, "case \(i): \(b)")
            #expect(b.speed == .zero && b.spin == 0)
        }
    }

    @Test func itComesDownOnTopOfAWindow() throws {
        let window = CGRect(x: 700, y: 0, width: 500, height: 380)
        let world = Playfield(Terrain(yard: yard, maps: [Landmarks(window: window)]))
        let rail = try #require(world.rails.first { !$0.isFloor })
        var b = ball(at: CGPoint(x: rail.low + 60, y: rail.y + 160), speed: CGPoint(x: 90, y: 0), angle: -0.9, spin: -3)
        var landed = false
        for _ in 0..<Int(6 / step) {
            b.move(step, in: world)
            if b.grounded, abs(b.lowest - rail.y) < 0.5 { landed = true }
            #expect(b.lowest >= world.ground.y - 0.01)
        }
        #expect(landed, "it came down on the window's top")
    }
}
