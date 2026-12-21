import CoreGraphics
import Foundation
import simd
import Testing
@testable import LoopCore
@testable import LoopArt

@Suite struct FreePlayTests {
    private let size = CGRect(x: 0, y: 0, width: 1280, height: 800)
    private var yard: Playground { Playground(visible: size, height: 100) }
    private var scene: Terrain {
        let demo = Landmarks(
            window: CGRect(x: 94, y: 6, width: 1080, height: 672),
            boxes: [
                CGRect(x: 110, y: 8, width: 142, height: 102), CGRect(x: 358, y: 15, width: 208, height: 170),
                CGRect(x: 935, y: 230, width: 219, height: 192), CGRect(x: 881, y: 20, width: 172, height: 113),
            ],
            elements: [
                ScreenElement(.button, CGRect(x: 227, y: 226, width: 104, height: 42)),
                ScreenElement(.text, CGRect(x: 394, y: 362, width: 244, height: 22)),
                ScreenElement(.icon, CGRect(x: 769, y: 512, width: 40, height: 44)),
                ScreenElement(.separator, CGRect(x: 455, y: 531, width: 136, height: 1)),
                ScreenElement(.field, CGRect(x: 703, y: 143, width: 166, height: 76)),
            ])
        return Terrain(yard: yard, maps: [demo])
    }
    func game(_ actor: DesktopActor = .tabby, _ seed: UInt64 = 937) -> PlaySimulation {
        PlaySimulation(in: scene, from: yard.home(left: true), actor: actor, seed: seed)
    }
    @Test func fixedStepIsIndependentOfDisplayCadence() {
        var slow = game(), fast = game(), uneven = game(), high = game()
        for _ in 0..<330 {
            slow.advance(by: 1.0 / 30)
            for _ in 0..<4 { fast.advance(by: 1.0 / 120) }
            for _ in 0..<8 { high.advance(by: 1.0 / 240) }
            for dt: Double in [0.73, 0.09, 0.18] { uneven.advance(by: dt / 30) }
            #expect(slow.foot == fast.foot && fast.foot == uneven.foot && slow.foot == high.foot)
            #expect(slow.intent == fast.intent && fast.intent == uneven.intent)
            #expect(fast.motion == uneven.motion && fast.velocity == slow.velocity)
        }
        let before = fast.foot
        fast.advance(by: .nan); fast.advance(by: -3)
        #expect(fast.foot == before)
        let clock = fast.time
        fast.advance(by: 500)
        #expect(fast.time - clock < 0.251)
    }

    @Test func obscuredIntervalsAndControlCaptionsCannotCatchFeet() throws {
        let card = CGRect(x: 110, y: 90, width: 779, height: 52)
        let face = CGRect(x: 110, y: 235, width: 136, height: 41)
        let text = face.insetBy(dx: 21, dy: 12)
        let pane = Landmarks(
            window: size, boxes: [card], covers: [CGRect(x: 319, y: 87, width: 84, height: 230)],
            elements: [ScreenElement(.text, text), ScreenElement(.button, face)])
        let field = Playfield(Terrain(yard: yard, maps: [pane]))
        let split = field.rails.filter { $0.perch?.frame == card }
        #expect(split.count == 2)
        #expect(!field.rails.contains { $0.kind == .text })
        #expect(field.rails.contains { $0.kind == .button })
        let excluded = field.impact(from: CGPoint(x: 350, y: 400), to: CGPoint(x: 350, y: 7))
        #expect(excluded == nil)
        let seat = try #require(field.impact(from: CGPoint(x: 718, y: 400), to: CGPoint(x: 704, y: 7)))
        #expect(seat.0.perch?.frame == card)
        for edge in split {
            for x in [edge.low, (edge.low + edge.high) * 0.5, edge.high] {
                #expect(yard.perch(on: card, in: pane, x: x) != nil)
            }
        }
    }
    @Test func movingDiagonallyCannotTunnelThroughThinDivider() throws {
        let rule = CGRect(x: 350, y: 487, width: 100, height: 0.65)
        let field = Playfield(
            Terrain(yard: yard, maps: [Landmarks(window: size, elements: [ScreenElement(.separator, rule)])]))
        let a = CGPoint(x: 100, y: rule.maxY + 85)
        let b = CGPoint(x: 700, y: rule.maxY - 85)
        let hit = try #require(field.impact(from: a, to: b))
        #expect(hit.0.kind == .separator && abs(hit.1 - 400) < 0.01)
        #expect(field.impact(from: b, to: a) == nil)
    }

    @Test func movingWindowIsFollowedAndReleasedWithoutTeleport() throws {
        let frame = CGRect(x: -991, y: 456, width: 540, height: 342)
        let area = Playground(visible: CGRect(x: -1230, y: 332, width: 1230, height: 920), height: 100)
        func terrain(_ dx: CGFloat, _ dy: CGFloat) -> Terrain {
            Terrain(yard: area, maps: [Landmarks(window: frame.offsetBy(dx: dx, dy: dy), source: 640, number: 816)])
        }
        let initial = terrain(0, 0)
        let seat = try #require(initial.below(CGPoint(x: frame.midX, y: frame.maxY + 2)))
        var s = PlaySimulation(in: initial, from: seat.foot, on: seat, actor: .tuxedo, seed: 5)
        s.distracted = true
        let p = s.foot
        s.observe(terrain(29, 15))
        #expect(s.foot == p)
        s.advance(by: 0.22)
        #expect(abs(s.foot.x - p.x - 29) < 1 && abs(s.foot.y - p.y - 15) < 1)
        let unsupported = s.foot
        s.observe(Terrain(yard: area, maps: []))
        #expect(s.support == nil && s.foot == unsupported && s.releases == 1)
        s.advance(by: 0.05)
        #expect(s.foot.y < unsupported.y && s.foot.y > unsupported.y - 8)
        for _ in 0..<54 { s.advance(by: 1.0 / 60) }
        #expect(s.support?.isFloor == true && s.foot.y == area.limits.minY)
    }

    @Test func fractionalWindowDragsKeepTheIdentityOfRetinaEdges() throws {
        let frame = CGRect(x: 61, y: 61, width: 538, height: 449)
        let mark = ScreenElement(.text, CGRect(x: 148.5, y: 213, width: 75, height: 14.5))
        let map = Landmarks(window: frame, source: 1, number: 25, elements: [mark])
        func support(_ observed: Landmarks) throws -> Foothold {
            try #require(Playfield(Terrain(yard: yard, maps: [observed])).rails.first { $0.kind == .text })
        }
        let start = try support(map)
        for i in 1...36 {
            let u = CGFloat(i) / 36
            let t = u * u * (3 - 2 * u)
            let next = try #require(map.aligned(to: frame.offsetBy(dx: 52 * t, dy: 29 * t)))
            let moving = try support(next)
            #expect(moving.id == start.id)
        }
    }

    @Test func aMissingGripNeverPullsTheBodyUpToAnInvisibleTarget() throws {
        var s = game()
        for _ in 0..<700 {
            s.advance(by: 1 / 120)
            if s.isClimbing && s.targetSeat != nil { break }
        }
        let seat = try #require(s.targetSeat)
        #expect(s.isClimbing)
        let p = s.foot
        s.observe(Terrain(yard: yard, maps: []))
        #expect(!s.isClimbing && s.foot == p && s.targetSeat != seat)
        for _ in 0..<360 { s.advance(by: 1 / 120) }
        #expect(s.catches >= 1 && s.releases == 1 && s.seat == nil)
    }
    @Test func aFreshGeometryChangeCanRedirectAChoice() {
        let vacant = Terrain(yard: yard, maps: [])
        var lured = PlaySimulation(in: vacant, from: CGPoint(x: 520, y: 6), actor: .tabby, seed: 13)
        var plain = lured
        let button = CGRect(x: 647, y: 84, width: 131, height: 39)
        lured.observe(Terrain(yard: yard, maps: [Landmarks(window: size, elements: [ScreenElement(.button, button)])]))
        for _ in 0..<24 { lured.advance(by: 1 / 60); plain.advance(by: 1 / 60) }
        #expect(lured.targetSeat?.frame == button && lured.target != plain.target)
        let velocity = lured.velocity
        lured.observe(vacant)
        #expect(lured.targetSeat == nil && lured.velocity == velocity)
    }
    @Test func emptyScreenAllowsGroundPlayButHasNoInvisibleLadder() {
        let only = Terrain(yard: yard, maps: [])
        var s = PlaySimulation(in: only, from: yard.home(left: true), actor: .football, seed: 937)
        var high: CGFloat = 0, travel: CGFloat = 0
        for _ in 0..<1080 {
            let x = s.foot.x
            s.advance(by: 1 / 60)
            high = max(high, s.foot.y)
            travel += abs(x - s.foot.x)
        }
        #expect(high > only.floor + 0.36 * yard.height && high < only.floor + 1.5 * yard.height)
        #expect(s.catches == 0 && s.arrivals > 0 && s.decisions > 2 && travel > size.width)
    }
    @Test func fullFieldTraversalHasMemoryAndNoOneFrameJumps() {
        // The top row is accessible via these three intermediate controls,
        // even for the heavier characters with a shorter jump.
        let base = scene.maps[0]
        let steps = [
            ScreenElement(.button, CGRect(x: 324, y: 278, width: 130, height: 31)),
            ScreenElement(.button, CGRect(x: 603, y: 427, width: 138, height: 42)),
            ScreenElement(.button, CGRect(x: 783, y: 317, width: 152, height: 25)),
        ]
        let world = Terrain(
            yard: yard, maps: [Landmarks(window: base.window, boxes: base.boxes, elements: steps + base.elements)])
        for actor in [DesktopActor.tabby, .football, .parrot, .original] {
            var s = PlaySimulation(in: world, from: yard.home(left: true), actor: actor, seed: 937)
            var hits = Set<Foothold.ID>(), intents = Set<String>()
            var range = CGRect(x: s.foot.x, y: s.foot.y, width: 1, height: 1)
            var worst: CGFloat = 0, turn: CGFloat = 0
            for _ in 0..<7200 {
                let last = s.foot, m = s.motion
                s.advance(by: 1 / 120)
                worst = max(worst, last.distance(to: s.foot))
                turn = max(turn, abs(s.motion.heading - m.heading))
                if let on = s.support { hits.insert(on.id) }
                intents.insert(s.intent.rawValue)
                range = range.union(CGRect(x: s.foot.x, y: s.foot.y, width: 1, height: 1))
            }
            #expect(s.arrivals > 7 && hits.count > 4)
            #expect(intents.count > 4 && range.height > 500 && range.width > 630)
            #expect(turn < 0.24 && worst < 9)
            if actor == .parrot { #expect(intents.contains("fly")) } else { #expect(intents.contains("climb")) }
        }
    }

    @Test func aShortJumpAndLowCeilingDoNotStrandThePandaOnTwoNarrowCards() {
        let room = CGRect(x: 0, y: 0, width: 1123, height: 529)
        let short = Playground(visible: room, height: 277)
        let map = Landmarks(
            window: room,
            elements: [
                ScreenElement(.card, CGRect(x: 769, y: 20, width: 46, height: 193)),
                ScreenElement(.card, CGRect(x: 186, y: 222, width: 130, height: 97)),
                ScreenElement(.card, CGRect(x: 392, y: 157, width: 32, height: 181)),
                ScreenElement(.card, CGRect(x: 800, y: 160, width: 133, height: 181)),
            ])
        let field = Terrain(yard: short, maps: [map])
        var s = PlaySimulation(in: field, from: short.home(left: false), actor: .panda, seed: 1226)
        var stood = false, back = false, west = false
        for _ in 0..<1800 {
            s.advance(by: PlaySimulation.step)
            if s.seat != nil { stood = true }
            if stood && s.support?.isFloor == true { back = true }
            if back && s.foot.x < room.midX { west = true }
        }
        #expect(stood && back && west)
    }
    @Test func flyingInAnEmptyRoomDoesNotNeedAnEdgeToTurn() {
        let space = Terrain(yard: yard, maps: [])
        var s = PlaySimulation(in: space, from: yard.home(left: true), actor: .owl, seed: 397)
        var goals = [CGPoint](), last = CGPoint.zero
        for _ in 0..<3600 {
            s.advance(by: 1 / 60)
            if let p = s.target, s.intent == .fly && s.targetSeat == nil && p.y > yard.height && p != last {
                goals.append(p)
                last = p
            }
        }
        #expect(goals.count >= 4 && s.catches == 0)
        #expect(goals.contains { $0.x > size.width * 0.27 && $0.x < size.width * 0.73 })
        #expect(goals.allSatisfy { size.insetBy(dx: yard.height * 0.55, dy: 1).contains($0) })
    }

    @Test func flightCanReachAnIsolatedHighPerchWithoutClimbingTheWall() {
        let peak = CGRect(x: 782, y: 80, width: 330, height: 456)
        let world = Terrain(yard: yard, maps: [Landmarks(window: peak)])
        for actor in [DesktopActor.parrot, .puffin, .mallard, .owl, .penguin, .football, .tabby] {
            var s = PlaySimulation(in: world, from: yard.ground(at: 52), actor: actor, seed: 7)
            s.lure = CGPoint(x: peak.midX, y: peak.maxY + 149)
            var flew = false, landed = false, highest: CGFloat = 0
            for _ in 0..<1200 {
                s.advance(by: PlaySimulation.step)
                flew = flew || s.intent == .fly
                landed = landed || s.seat?.frame == peak
                highest = max(highest, s.foot.y)
                if landed { break }
            }
            let capable = Ability(actor, stage: .adult).wings
            #expect(
                flew == capable && landed == capable && s.catches == 0,
                "\(actor) reached \(highest) on a route to \(peak.maxY)")
        }
    }
    @Test func takingAnApproachAndClearingBothCornersIsAnAutonomousChoice() {
        let yard = Playground(visible: CGRect(x: 0, y: 0, width: 1180, height: 740), height: 100)
        let bar = CGRect(x: 355, y: 6, width: 79, height: 50)
        let map = Terrain(yard: yard, maps: [Landmarks(window: yard.visible, boxes: [bar])])
        for actor in [DesktopActor.football, .tabby] {
            var cleared = 0, perched = 0
            for seed in 1...24 {
                var s = PlaySimulation(in: map, from: yard.ground(at: 195), actor: actor, seed: UInt64(seed))
                var sawApproach = false
                var minGap: CGFloat = 1000
                for _ in 0..<540 {
                    s.advance(by: 1.0 / 120)
                    if s.crossing != nil && s.support != nil { sawApproach = true }
                    if s.foot.x > bar.minX - 22 && s.foot.x < bar.maxX + 22 {
                        minGap = min(minGap, s.foot.y - bar.maxY)
                    }
                    if s.arrivals > 0 { break }
                }
                if s.clearances > 0 {
                    #expect(sawApproach && s.foot.x > bar.maxX && s.support?.isFloor == true)
                    #expect(minGap > 10)
                    cleared += 1
                } else if s.seat?.frame == bar {
                    perched += 1
                }
            }
            #expect(cleared > 0 && perched > 0)
        }
    }

    @Test func goneBeforeLaunchCancelsTheRunUp() {
        let yard = Playground(visible: CGRect(x: 0, y: 0, width: 1180, height: 740), height: 100)
        let bar = CGRect(x: 355, y: 6, width: 79, height: 50)
        let map = Terrain(yard: yard, maps: [Landmarks(window: yard.visible, boxes: [bar])])
        var s = PlaySimulation(in: map, from: yard.ground(at: 195), actor: .football, seed: 1)
        for _ in 0..<51 { s.advance(by: 1 / 120) }
        #expect(s.crossing?.frame == bar && s.velocity.x > 0)
        let before = s.foot
        s.observe(Terrain(yard: yard, maps: []))
        #expect(s.foot == before && s.crossing == nil && s.target == nil && s.support?.isFloor == true)
    }

    @Test func movingTargetUsesRelativeMotionAtTheLip() {
        func layout(_ x: CGFloat) -> Terrain {
            let window = CGRect(x: 32 + x, y: 10, width: 875, height: 790)
            let goal = CGRect(x: 363 + x, y: 91, width: 61, height: 36)
            let map = Landmarks(window: window, source: 57, number: 983, elements: [ScreenElement(.button, goal)])
            return Terrain(yard: yard, maps: [map])
        }
        for actor in [DesktopActor.football, .tabby, .parrot] {
            var s = PlaySimulation(in: layout(0), from: yard.ground(at: 244), actor: actor, seed: 1)
            var t = 0
            for _ in 0..<480 {
                s.advance(by: 1 / 120)
                if s.support == nil {
                    if t % 5 == 0 { s.observe(layout(CGFloat(t) * 100 / 120)) }
                    t += 1
                } else if t > 0 {
                    break
                }
            }
            #expect(s.seat?.detail == .button && s.foot.x > 400 && s.foot.y == 127)
            #expect(s.arrivals == 1 && !s.isClimbing)
        }
    }

    @Test func nearbyPointerGetsAcknowledgedWithoutPermanentFreeze() {
        var s = game(.tabby)
        let p = s.foot
        for _ in 0..<49 {
            s.acknowledge(-1)
            s.advance(by: 1 / 120)
        }
        #expect(s.foot == p && s.motion.heading > 2.1 && s.motion.gaze > 0.2)
        for _ in 0..<260 {
            s.acknowledge(-1)
            s.advance(by: 1 / 120)
        }
        #expect(s.decisions > 0 && s.foot.distance(to: p) > 48)
    }

    @Test func gripAndTurnEaseInAndBreathDoesNotAccelerateWithSessionLength() {
        var s = game(.football)
        var worst: CGFloat = 0, turn: CGFloat = 0
        for _ in 0..<4800 {
            let previous = s.motion
            s.advance(by: 1 / 120)
            worst = max(worst, abs(s.motion.grip - previous.grip))
            turn = max(turn, abs(s.motion.heading - previous.heading))
        }
        #expect(s.catches > 0 && worst < 0.08 && turn < 0.081)
        var m = s.motion
        m.seconds = 5100
        var manual = MotionGuide(actor: .football, stage: .adult, facingRight: true, at: 0, from: m)
        let a = Drive(m, run: 2.83)
        let b = Drive(manual.follow(at: 0, facingRight: true, velocity: .zero, airborne: false), run: 2.83)
        #expect(abs(a.breath - b.breath) < 0.034)
    }

    @Test func castCanRecoverFromLayoutChurn() {
        for actor in DesktopActor.allCases {
            var s = game(actor, UInt64(actor.rawValue.utf8.first ?? 0))
            let world = scene, none = Terrain(yard: yard, maps: [])
            var escaped = false
            for frame in 0..<760 {
                if frame % 223 == 86 { s.observe(none) }
                if frame % 223 == 130 { s.observe(world) }
                s.advance(by: frame % 9 == 0 ? 1 / 30 : 1 / 90)
                if !size.contains(s.foot) || !(0...1).contains(s.energy) || !s.sample.height.isFinite { escaped = true }
            }
            #expect(!escaped && s.decisions > 1)
        }
    }

    @Test func losingAButtonEndsTheReachEvenWhenTheFloorIsUnchanged() throws {
        let shelf = CGRect(x: 100, y: 240, width: 900, height: 60)
        let button = CGRect(x: 520, y: 306, width: 84, height: 34)
        func room(_ elements: [ScreenElement]) -> Landmarks {
            Landmarks(window: size, boxes: [shelf], source: 1, number: 2, elements: elements)
        }
        let map = room([ScreenElement(.button, button)])
        let base = try #require(yard.perch(on: shelf, in: map, x: 300))
        var s = PlaySimulation(
            in: Terrain(yard: yard, maps: [map]), from: base.foot, on: base, actor: .original, stage: .baby, seed: 1)
        s.isCurious = true
        for _ in 0..<1200 {
            s.advance(by: PlaySimulation.step)
            if s.motion.touch > 0.95 { break }
        }
        #expect(s.motion.touch > 0.95 && s.engagement?.kind == .button)
        s.observe(Terrain(yard: yard, maps: [room([])]))
        #expect(s.engagement == nil && s.seat?.frame == shelf)
        s.advance(by: 0.25)
        s.advance(by: 0.1)
        #expect(s.motion.touch < 0.03 && s.seat?.frame == shelf)
    }

    @Test func aNarrowDesktopAllowsShorterStepsWhenNoWindowsAreVisible() {
        let small = Playground(visible: CGRect(x: -497, y: -212, width: 801, height: 771), height: 275)
        let terrain = Terrain(yard: small, maps: [])
        for actor in [DesktopActor.football, .original, .rabbit, .knight] {
            var game = PlaySimulation(in: terrain, from: small.home(left: true), actor: actor, seed: 955)
            game.isCurious = true
            var stopped = 0, worst = 0
            for _ in 0..<5400 {
                let p = game.foot
                game.advance(by: PlaySimulation.step)
                stopped = game.foot == p ? stopped + 1 : 0
                worst = max(worst, stopped)
            }
            #expect(worst < 480)
            #expect(game.arrivals > 0)
        }
    }

    @Test func brakingAndChangingSupportsCannotSkipAHalfStride() {
        let keys: [Bone] = [.head, .trunk, .handL, .handR, .footL, .footR, .elbowL, .elbowR, .calfL, .calfR]
        for actor in [DesktopActor.fox, .rabbit, .tabby, .panda, .football] {
            let rig: any Rigging = actor.wearsGear ? Biped(actor) : Quadruped(actor)
            var s = game(actor, 3)
            s.isCurious = true
            var old = rig.pose(s.sample.motion, view: .wall).joints
            var worst: Float = 0
            for _ in 0..<3000 {
                s.advance(by: PlaySimulation.step)
                let new = rig.pose(s.sample.motion, view: .wall).joints
                for key in keys {
                    let index = key.rawValue
                    worst = max(worst, simd_distance(old[index].position, new[index].position))
                }
                old = new
            }
            #expect(worst < 0.15)
        }
    }

    @Test func aDirectedReachFollowsTheTargetOnBothSides() {
        for sign: CGFloat in [-1, 1] {
            var pose = LiveMotion()
            pose.heading = sign < 0 ? .pi : 0
            pose.touch = 1
            for (actor, goal) in [
                (DesktopActor.tabby, CGPoint(x: 0.423 * sign, y: 0.164)),
                (.football, CGPoint(x: 0.334 * sign, y: 0.642)),
            ] {
                let rig: any Rigging = actor.wearsGear ? Biped(actor) : Quadruped(actor)
                pose.touchAt = goal
                let wrist = rig.pose(pose, view: .wall).joints[Bone.handL.rawValue].position
                #expect(abs(CGFloat(wrist.x) - goal.x) < 0.06)
                #expect(abs(CGFloat(wrist.y) - goal.y) < 0.06)
            }
        }
    }
}

@Suite(.serialized) struct KineticTests {
    @Test func everyCharacterHasAnArticulatedSurfaceAndMatchingHitMask() throws {
        let studio = Kinetic.shared
        #expect(studio.available)
        for actor in DesktopActor.allCases where actor.hasItsFiles {
            let stages: [Stage] = actor == .original ? Stage.allCases : [.adult]
            for stage in stages {
                for yaw: CGFloat in [0, .pi / 2, .pi] {
                    var action = LiveMotion()
                    action.pace = 1; action.speed = 1.43; action.stride = 0.72; action.heading = yaw
                    let frame = try #require(studio.draw(action, actor: actor, stage: stage, pixels: 149))
                    #expect(frame.rect.width > 0.085 && frame.rect.height > 0.35)
                    #expect(frame.alpha.count == frame.image.width * frame.image.height)
                    let count = frame.alpha.count(where: { $0 > 42 })
                    #expect(count > 455)
                    #expect(!frame.opaque(u: -0.1, v: 0.25) && !frame.opaque(u: 1.11, v: 0.25))
                }
            }
        }
    }
    @Test func eachDisplaySampleHasFreshJointGeometry() throws {
        for actor in [DesktopActor.tabby, .football, .owl, .original] {
            var masks = Set<Data>()
            for i in 0..<120 {
                var m = LiveMotion()
                m.seconds = CGFloat(i) / 120
                m.stride = m.seconds * 1.81
                m.speed = 1.65; m.pace = 1
                m.lean = 0.27; m.gaze = 0.42 * sin(m.seconds * 4)
                if actor == .owl { m.air = 1; m.lift = 1; m.flutter = m.seconds * 3.38 }
                let result = try #require(Kinetic.shared.draw(m, actor: actor, stage: .adult, pixels: 172))
                masks.insert(result.alpha)
            }
            #expect(masks.count >= 118)
        }
    }
}
