import CoreGraphics
import Foundation
import Testing
import LoopCore

@Suite struct TerrainTests {
    private let wall = Playground(visible: CGRect(x: -1250, y: 28, width: 1250, height: 930), height: 110)
    private let window = CGRect(x: -1070, y: 82, width: 790, height: 850)
    private let shelf = CGRect(x: -954, y: 460, width: 360, height: 29)
    private let lower = CGRect(x: -939, y: 262, width: 486, height: 103)
    private func terrain(_ boxes: [CGRect], covering: [CGRect] = [], number: UInt32 = 99) -> Terrain {
        Terrain(
            yard: wall, maps: [Landmarks(window: window, boxes: boxes, source: 20, number: number, covers: covering)])
    }
    @Test func gravityAcceleratesAndCannotSkipThinShelf() {
        let game = terrain([lower, shelf])
        let p = CGPoint(x: shelf.midX, y: 794)
        var fall = Gravity(from: p, start: 40, height: 110)
        #expect(fall.advance(to: 40, in: game) == .airborne(p))
        let first = p.y - fall.altitude(0.10)
        #expect(abs((p.y - fall.altitude(0.20)) / first - 4) < 0.00001)
        guard case let .landed(seat) = fall.advance(to: 45, in: game) else {
            Issue.record("missed the upper lip"); return
        }
        #expect(seat.frame == shelf && seat.foot.y == shelf.maxY)
        #expect(abs(seat.foot.x - p.x) < 0.001)
    }
    @Test func identicalLandingAtManyFrameRates() {
        let game = terrain([shelf, lower])
        for fps in [1, 12, 30, 60, 120] {
            let origin = CGPoint(x: shelf.midX, y: 648)
            var gravity = Gravity(from: origin, start: 0, height: wall.height)
            var hit: Perch?
            for tick in 0...fps {
                if case .landed(let seat) = gravity.advance(to: Double(tick) / Double(fps), in: game) {
                    hit = seat; break
                }
            }
            #expect(hit?.frame == shelf)
        }
    }
    @Test func draggingToMiddleAndDroppingFromAboveAreDistinct() {
        let game = terrain([shelf, lower])
        let p = CGPoint(x: lower.midX, y: lower.midY)
        #expect(game.direct(pointer: p, grip: wall.grip(p))?.frame == lower)
        let high = CGPoint(x: shelf.midX, y: 780)
        #expect(game.direct(pointer: high, grip: wall.grip(high)) == nil)
        #expect(game.below(high)?.frame == shelf)
        let gap = CGPoint(x: shelf.midX, y: shelf.maxY - 1)
        #expect(game.below(gap)?.frame == lower)
        #expect(game.below(CGPoint(x: shelf.maxX + 112, y: 527))?.frame == lower)
        #expect(game.below(CGPoint(x: lower.maxX + 12, y: 527)) == nil)
    }
    @Test func disappearingOrOccludedSurfaceSendsActorToNextLevel() throws {
        let p = CGPoint(x: shelf.midX, y: 700)
        let old = try #require(terrain([shelf, lower]).below(p))
        let cover = CGRect(x: p.x - 45, y: shelf.maxY - 2, width: 90, height: 48)
        for after in [terrain([lower]), terrain([shelf, lower], covering: [cover])] {
            #expect(after.follow(old) == nil)
            var fall = Gravity(from: old.foot, start: 9, height: 110)
            guard case let .landed(next) = fall.advance(to: 10, in: after) else {
                Issue.record("no lower shelf"); return
            }
            #expect(next.frame == lower)
        }
        #expect(terrain([shelf, lower], number: 100).follow(old) == nil)
    }
    @Test func supportMovementStopsAtEndsAndObstructions() throws {
        let p = CGPoint(x: shelf.midX, y: 710)
        let initial = terrain([shelf, lower])
        let seat = try #require(initial.below(p))
        let moved = try #require(initial.step(from: seat, by: 27))
        #expect(abs(moved.foot.x - p.x - 27) < 0.001 && moved.foot.y == shelf.maxY)
        #expect(initial.step(from: moved, by: 205) == nil)
        let barrier = CGRect(x: p.x + 65, y: shelf.maxY, width: 5, height: 22)
        #expect(terrain([shelf], covering: [barrier]).step(from: seat, by: 125) == nil)
    }
    @Test func hopsPassThroughLedgesOnlyWhenAscending() {
        let game = terrain([shelf, lower])
        let p = CGPoint(x: shelf.midX, y: lower.maxY)
        var rise = Gravity(from: p, start: 0, height: 110, hop: 146)
        guard case .airborne(let pt) = rise.advance(to: rise.apex, in: game) else { Issue.record("ceiling"); return }
        #expect(pt.y > shelf.maxY)
        guard case let .landed(s) = rise.advance(to: 2, in: game) else { Issue.record("no landing"); return }
        #expect(s.frame == shelf)
        var quick = Gravity(from: p, start: 2, height: 110, hop: 146)
        #expect(quick.advance(to: 3, in: game) == .landed(s))
    }
    @Test func noGeometryFallsToGroundAndCameraChoiceIsHonored() {
        for view in SurfaceView.allCases {
            let yard = Playground(visible: wall.visible, height: wall.height, view: view)
            let field = Terrain(yard: yard, maps: [])
            let p = CGPoint(x: -610, y: 709)
            var gravity = Gravity(from: p, start: 0, height: 110)
            #expect(gravity.advance(to: 10, in: field) == .floor(yard.ground(at: p.x)))
            var options = DesktopOptions(view: view)
            #expect(options.usesPlatforms)
            options.snap = false
            #expect(!options.usesPlatforms)
            options.snap = true; options.floorEdgeOnly = false
            #expect(options.usesPlatforms == (view == .wall))
        }
    }
}
