import CoreGraphics
import Foundation
import LoopCore
import Testing

@Suite struct ObstacleTests {
    private let screen = CGRect(x: -1200, y: 40, width: 1200, height: 850)
    private let host = CGRect(x: -1190, y: 42, width: 1180, height: 838)
    private let hurdle = CGRect(x: -700, y: 46, width: 68, height: 43)
    private let wall = CGRect(x: -700, y: 46, width: 118, height: 120)
    private let start = CGPoint(x: -920, y: 46)

    private func world(_ boxes: [CGRect], covers: [CGRect] = [], blocked: [CGRect] = []) -> Terrain {
        Terrain(
            yard: Playground(visible: screen, height: 100),
            maps: [Landmarks(window: host, boxes: boxes, blocked: blocked, covers: covers)])
    }

    @Test func mirroredVaultClearsBothEdgesAndLandsOnTheFloor() throws {
        for sign: CGFloat in [-1, 1] {
            let origin = CGPoint(x: hurdle.midX - sign * 250, y: start.y)
            let route = try #require(world([hurdle]).obstacle(from: origin, support: nil, direction: sign, range: 300))
            #expect(route.obstacle.frame == hurdle && route.vault && route.landing == nil)
            #expect(route.point(-1) == route.takeoff && route.point(1.5) == route.end)
            #expect((route.takeoff.x - origin.x) * sign > 0)
            #expect((route.end.x - hurdle.midX) * sign > hurdle.width / 2)
            #expect(route.takeoff.y == origin.y && route.end.y == origin.y)
            for i in 0...100 {
                let p = route.point(CGFloat(i) / 100)
                if p.x >= hurdle.minX - 36 && p.x <= hurdle.maxX + 36 { #expect(p.y > hurdle.maxY) }
            }
        }
    }

    @Test func previewCourseVaultThenClimb() throws {
        let yard = Playground(visible: CGRect(x: 0, y: 0, width: 760, height: 330), height: 100, view: .wall)
        let low = CGRect(x: 246, y: 6, width: 68, height: 43)
        let high = CGRect(x: 560, y: 6, width: 118, height: 120)
        let game = Terrain(yard: yard, maps: [Landmarks(window: yard.visible, boxes: [low, high])])
        let first = try #require(game.obstacle(from: CGPoint(x: 96, y: 6), support: nil, direction: 1, range: 320))
        #expect(first.vault && first.obstacle.frame == low && first.landing == nil)
        #expect(first.end == CGPoint(x: 404, y: 6))
        let long = try #require(game.obstacle(
            from: CGPoint(x: 96, y: 6), support: nil, direction: 1, range: 320, extraLandingRoom: true))
        #expect(long.vault && long.takeoff == first.takeoff)
        #expect(long.end.x - low.maxX >= 1.09 * yard.height && long.end.y == first.end.y)
        #expect(game.obstacle(from: long.end, support: nil, direction: 1, range: 320)?.landing?.frame == high)
        let second = try #require(game.obstacle(from: first.end, support: first.landing, direction: 1, range: 320))
        #expect(!second.vault && second.landing?.frame == high)
        #expect(second.corner == CGPoint(x: 560, y: 126))
        #expect(second.end == CGPoint(x: 592, y: 126))
    }

    @Test func consecutiveObstaclesScaleWithTheActorAndCamera() throws {
        for view in SurfaceView.allCases {
            for h: CGFloat in [80, 132, 220] {
                let area = CGRect(x: 0, y: 0, width: 9 * h, height: 5 * h)
                let yard = Playground(visible: area, height: h, view: view)
                let p = yard.ground(at: h)
                let low = CGRect(x: 2.25 * h, y: p.y, width: 0.68 * h, height: 0.43 * h)
                let high = CGRect(x: low.maxX + 2 * h, y: p.y, width: 1.18 * h, height: 1.2 * h)
                let game = Terrain(yard: yard, maps: [Landmarks(window: area, boxes: [high, low])])
                let first = try #require(game.obstacle(from: p, support: nil, direction: 1, range: 4 * h))
                #expect(first.vault && first.landing == nil && first.end.y == p.y)
                let second = try #require(game.obstacle(from: first.end, support: nil, direction: 1, range: 2 * h))
                #expect(!second.vault && second.obstacle.frame == high)
                #expect(second.takeoff.x >= first.end.x)
            }
        }
    }

    @Test func highWallHasFixedHandAndFootContactsOnEitherSide() throws {
        let game = Terrain(yard: Playground(visible: screen, height: 100), maps: [Landmarks(window: wall)])
        for sign: CGFloat in [-1, 1] {
            let x = sign > 0 ? wall.minX : wall.maxX
            let origin = CGPoint(x: x - sign * 180, y: game.floor)
            let route = try #require(game.obstacle(from: origin, support: nil, direction: sign, range: 200))
            #expect(!route.vault && route.obstacle.isWindow)
            #expect(route.corner == CGPoint(x: x, y: wall.maxY))
            #expect(route.point(1) == CGPoint(x: x - sign * 30, y: wall.maxY - 72))
            #expect(route.end == CGPoint(x: x + sign * 32, y: wall.maxY))
            #expect(route.landing == route.obstacle && route.end == route.obstacle.foot)
            #expect(route.point(0.8).y > route.point(1).y)
        }
    }

    @Test func adjacentPlatformLaunchesFromTheLastSafeFooting() throws {
        let base = CGRect(x: -970, y: 90, width: 202, height: 80)
        let next = CGRect(x: -700, y: 227, width: 163, height: 60)
        let game = world([base, next])
        let support = try #require(game.below(CGPoint(x: -920, y: 190)))
        let route = try #require(game.obstacle(from: support.foot, support: support, direction: 1, range: 260))
        #expect(!route.vault && route.obstacle.frame == next)
        #expect(route.takeoff.x == base.maxX - 24)
        #expect(route.end.y == next.maxY)
        #expect(world([next]).obstacle(from: support.foot, support: support, direction: 1, range: 260) == nil)
        let far = next.offsetBy(dx: 110, dy: 0)
        #expect(world([base, far]).obstacle(from: support.foot, support: support, direction: 1, range: 340) == nil)
    }

    @Test func buttonVaultStaysOnItsRealSupport() throws {
        let base = CGRect(x: -980, y: 100, width: 580, height: 80)
        let button = CGRect(x: -700, y: 186, width: 24, height: 24)
        let map = Landmarks(window: host, boxes: [base], elements: [ScreenElement(.button, button)])
        let game = Terrain(yard: Playground(visible: screen, height: 100), maps: [map])
        let support = try #require(game.below(CGPoint(x: -920, y: 190)))
        let route = try #require(game.obstacle(from: support.foot, support: support, direction: 1, range: 250))
        #expect(route.vault && route.obstacle.detail == .button)
        #expect(route.landing?.frame == base && route.end.y == base.maxY && route.end.x > button.maxX)
    }

    @Test func broadLowStepOrObstructedRunoutStopsOnTop() throws {
        let step = CGRect(x: hurdle.minX, y: hurdle.minY, width: 340, height: hurdle.height)
        let fence = wall.offsetBy(dx: 145, dy: 0)
        for boxes in [[step], [fence, hurdle]] {
            let route = try #require(world(boxes).obstacle(from: start, support: nil, direction: 1, range: 300))
            #expect(route.vault && route.landing == route.obstacle)
            #expect(route.point(1) == route.end && route.end.y == hurdle.maxY)
            #expect(route.end.x < hurdle.maxX)
        }
    }

    @Test func firstSideWinsAndThePathCannotCrossAnOccluder() throws {
        let later = wall.offsetBy(dx: 275, dy: 0)
        let game = world([later, hurdle])
        let first = try #require(game.obstacle(from: start, support: nil, direction: 1, range: 550))
        #expect(first.obstacle.frame == hurdle)
        let obstruction = CGRect(x: -852, y: 51, width: 1, height: 9)
        let hiddenGrip = CGRect(x: wall.minX - 3, y: wall.maxY - 12, width: 4, height: 10)
        let ceiling = CGRect(x: -776, y: 164, width: 1, height: 1)
        let intervening = CGRect(x: -855, y: 46, width: 60, height: 270)
        let layered = Terrain(yard: game.field, maps: [Landmarks(window: wall), Landmarks(window: intervening)])
        for blocked in [
            world([wall], covers: [obstruction]), world([wall], blocked: [hiddenGrip]),
            world([wall], blocked: [ceiling]), layered,
        ] {
            #expect(blocked.obstacle(from: start, support: nil, direction: 1, range: 260) == nil)
        }
    }

    @Test func walkStopsShortOfAnUnclimbableSideButCanPassBehindABackdrop() {
        let cap = CGRect(x: wall.minX, y: wall.maxY - 2, width: 90, height: 5)
        let game = world([wall], blocked: [cap])
        #expect(game.obstacle(from: start, support: nil, direction: 1, range: 320) == nil)
        let limit = game.walkLimit(from: start, support: nil, direction: 1, range: 320)
        #expect(limit == wall.minX - start.x - 36)
        #expect(
            game.walkLimit(from: CGPoint(x: start.x + limit, y: start.y), support: nil, direction: 1, range: 20) == 0)
        #expect(game.walkLimit(from: start, support: nil, direction: -1, range: 70) == 70)
        let right = CGPoint(x: wall.maxX + 120, y: start.y)
        #expect(game.walkLimit(from: right, support: nil, direction: -1, range: 230) == 84)
        let canopy = CGRect(x: wall.minX, y: start.y + 105, width: 200, height: 20)
        let backdrop = CGRect(x: wall.minX + 55, y: start.y, width: 350, height: 500)
        let open = world([wall, canopy, backdrop], covers: [wall])
        #expect(open.walkLimit(from: start, support: nil, direction: 1, range: 320) == 320)
    }

    @Test func aNewObstructionInvalidatesTheArcEvenWhenBothEndsRemainVisible() throws {
        let game = world([wall])
        let route = try #require(game.obstacle(from: start, support: nil, direction: 1, range: 320))
        let distance = route.corner.x - start.x
        #expect(game.obstacle(from: start, support: nil, direction: 1, range: distance) == route)
        let crossing = CGRect(x: -776, y: 164, width: 1, height: 1)
        let changed = world([wall], covers: [crossing])
        #expect(changed.follow(route.obstacle) == route.obstacle)
        #expect(changed.obstacle(from: start, support: nil, direction: 1, range: distance) != route)
    }

    @Test func rejectsBadDirectionsExcessHeightAndInsufficientHeadroom() {
        let game = world([wall])
        for sign: CGFloat in [-1, 0, .nan, .infinity] {
            #expect(game.obstacle(from: start, support: nil, direction: sign, range: 320) == nil)
        }
        #expect(game.obstacle(from: start, support: nil, direction: 1, range: 200) == nil)
        let tooHigh = CGRect(x: wall.minX, y: wall.minY, width: 140, height: 260)
        #expect(world([tooHigh]).obstacle(from: start, support: nil, direction: 1, range: 320) == nil)
        let small = Playground(visible: CGRect(x: -1200, y: 40, width: 1200, height: 200), height: 100)
        let lowCeiling = Terrain(yard: small, maps: [Landmarks(window: wall)])
        #expect(lowCeiling.obstacle(from: start, support: nil, direction: 1, range: 320) == nil)
    }
}
