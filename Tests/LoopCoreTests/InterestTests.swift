import CoreGraphics
import Foundation
import Testing
@testable import LoopCore

/// What a character does with the things it stands among, besides standing
/// on them. The worlds here are a shelf with one thing on or beside it.
@Suite struct InterestTests {
    private let screen = CGRect(x: 0, y: 0, width: 1280, height: 800)
    private var yard: Playground { Playground(visible: screen, height: 100) }
    private let shelf = CGRect(x: 100, y: 240, width: 900, height: 60)
    /// Stands on the shelf: a button a child could pat without stretching.
    private let button = CGRect(x: 520, y: 306, width: 84, height: 34)
    /// A line of writing just above the shelf, low enough to go over.
    private let line = CGRect(x: 560, y: 304, width: 110, height: 16)

    private func world(_ elements: [ScreenElement]) -> (Terrain, Landmarks) {
        let map = Landmarks(window: screen, boxes: [shelf], source: 1, number: 2, elements: elements)
        return (Terrain(yard: yard, maps: [map]), map)
    }

    private func player(
        _ actor: DesktopActor, _ stage: Stage = .adult, seed: UInt64, at x: CGFloat = 300,
        on rect: CGRect? = nil, among elements: [ScreenElement], kind: VisibleObject.Kind? = nil
    ) throws -> PlaySimulation {
        let (terrain, map) = world(elements)
        let seat = try #require(yard.perch(on: rect ?? shelf, in: map, x: x, detail: kind))
        var s = PlaySimulation(in: terrain, from: seat.foot, on: seat, actor: actor, stage: stage, seed: seed)
        s.isCurious = true
        return s
    }

    @Test func aBareSimulationTakesNoInterest() throws {
        let (terrain, map) = world([ScreenElement(.button, button)])
        let seat = try #require(yard.perch(on: shelf, in: map, x: 300))
        var s = PlaySimulation(in: terrain, from: seat.foot, on: seat, actor: .tabby, seed: 5)
        #expect(!s.isCurious)
        for _ in 0..<(120 * 40) {
            s.advance(by: PlaySimulation.step)
            #expect(s.engagement == nil && s.motion.sit == 0 && s.motion.touch == 0)
        }
        #expect(s.hurdles == 0)
    }

    @Test func aBabyGoesToAButtonAndPatsIt() throws {
        var patted = 0
        for seed in UInt64(1)...8 {
            var s = try player(.original, .baby, seed: seed, among: [ScreenElement(.button, button)])
            var reached: CGFloat = 0, nearest = CGFloat.infinity, swing = (CGFloat.infinity, -CGFloat.infinity)
            for _ in 0..<(120 * 45) {
                s.advance(by: PlaySimulation.step)
                guard let now = s.engagement, now.act == .touch else { continue }
                #expect(now.kind == .button && now.subject == button)
                // It stands still beside the button, facing it.
                #expect(abs(s.velocity.x) < 60 && s.support != nil)
                let m = s.motion
                reached = max(reached, m.touch)
                guard m.touch > 0.9 else { continue }
                // The hand is held where the button is.
                let hand = CGPoint(x: s.foot.x + m.touchAt.x * 100, y: s.foot.y + m.touchAt.y * 100)
                let gap = max(0, max(button.minX - hand.x, hand.x - button.maxX))
                nearest = min(nearest, gap)
                swing = (min(swing.0, hand.x), max(swing.1, hand.x))
                #expect(hand.y > button.minY - 6 && hand.y < button.maxY + 8)
            }
            if s.count(of: .touch) > 0 {
                patted += 1
                #expect(reached > 0.95 && nearest < 1.5)
                // Patting, not pressing once: the hand comes back and goes again.
                #expect(swing.1 - swing.0 > 2.5)
            }
            #expect(s.count(of: .bat) == 0 && s.count(of: .sit) == 0 && s.hurdles == 0)
        }
        // Seven of these eight as the planner stands. The rest look at it
        // and are carried off by something else before a hand goes out.
        #expect(patted >= 5)
    }

    @Test func aCatOnAButtonSwatsAtItAndSitsDown() throws {
        var swatted = 0, sat = 0
        for seed in UInt64(1)...8 {
            var s = try player(
                .tabby, seed: seed, at: button.midX, on: button, among: [ScreenElement(.button, button)],
                kind: .button)
            var seated: CGFloat = 0, paw: CGFloat = 0
            for _ in 0..<(120 * 30) {
                s.advance(by: PlaySimulation.step)
                guard let now = s.engagement else { continue }
                // On the button or on the shelf below it, wherever it is by then.
                #expect(now.subject == button || now.subject == shelf)
                if now.act == .sit {
                    seated = max(seated, s.motion.sit)
                    // Sitting is staying.
                    #expect(abs(s.velocity.x) < 40)
                }
                if now.act == .bat { paw = max(paw, s.motion.touch) }
            }
            if s.count(of: .bat) > 0 { swatted += 1; #expect(paw > 0.9) }
            if s.count(of: .sit) > 0 { sat += 1; #expect(seated > 0.9) }
            #expect(s.count(of: .touch) == 0)
        }
        #expect(swatted >= 4 && sat >= 4)
    }

    @Test func aGrownUpSitsOnAnEdgeOnlyWithRoomForTheLegs() throws {
        let high = CGRect(x: 420, y: 420, width: 120, height: 36)
        let low = CGRect(x: 700, y: 304, width: 120, height: 22)
        let map = Landmarks(
            window: screen, boxes: [shelf], elements: [ScreenElement(.button, high), ScreenElement(.button, low)])
        let field = Playfield(Terrain(yard: yard, maps: [map]))
        let body = Ability(.football, stage: .adult)
        func sits(on rect: CGRect) throws -> Int {
            let base = try #require(field.rails.first { $0.perch?.frame == rect })
            var count = 0, wrong = 0
            for seed in UInt64(0)..<300 {
                var mind = Interest(.football, stage: .adult, seed: seed)
                mind.enabled = true
                let p = CGPoint(x: rect.midX, y: rect.maxY)
                if case .stay? = mind.decide(
                    from: p, on: base, facing: 1, height: 100, energy: 0.8, in: field, time: 10, body: body),
                    let now = mind.current, now.act == .sit
                {
                    count += 1
                    // It means to stay a while, on this button.
                    if now.ends - 10 < 3 || now.kind != .button || now.subject != rect { wrong += 1 }
                }
            }
            #expect(wrong == 0)
            return count
        }
        // A button well above anything: about a third of the time with fresh legs.
        #expect(try sits(on: high) > 60)
        // One that stands a quarter of a body above the shelf: never. The
        // shins would have to go through the shelf.
        #expect(try sits(on: low) == 0)
        // A cat tucks its legs under, so the low one will do.
        let base = try #require(field.rails.first { $0.perch?.frame == low })
        var loaf = 0
        for seed in UInt64(0)..<300 {
            var mind = Interest(.tabby, stage: .adult, seed: seed)
            mind.enabled = true
            _ = mind.decide(
                from: CGPoint(x: low.midX, y: low.maxY), on: base, facing: 1, height: 100, energy: 0.8, in: field,
                time: 10, body: Ability(.tabby, stage: .adult))
            if mind.current?.act == .sit { loaf += 1 }
        }
        #expect(loaf > 60)
    }

    @Test func anAthleteTakesALineOfWritingAsAHurdle() throws {
        var cleared = 0
        for seed in UInt64(1)...8 {
            var s = try player(.football, seed: seed, among: [ScreenElement(.text, line)])
            var over = false
            for _ in 0..<(120 * 40) {
                s.advance(by: PlaySimulation.step)
                if s.crossing?.frame == line, s.support == nil, s.foot.x > line.minX, s.foot.x < line.maxX {
                    over = true
                    // Above the writing all the way across, not through it.
                    #expect(s.foot.y > line.maxY)
                }
            }
            if s.hurdles > 0, over {
                cleared += 1
                #expect(s.clearances > 0)
            }
        }
        #expect(cleared >= 5)
        // A baby does not hurdle, and neither does a bird.
        for actor in [DesktopActor.original, .parrot] {
            var s = try player(actor, actor == .original ? .baby : .adult, seed: 3, among: [ScreenElement(.text, line)])
            for _ in 0..<(120 * 30) { s.advance(by: PlaySimulation.step) }
            #expect(s.hurdles == 0)
        }
    }

    @Test func theUserAndAVanishedThingBothEndIt() throws {
        // Find a cat in the middle of something.
        func busy(_ seed: UInt64) throws -> PlaySimulation? {
            var s = try player(
                .tabby, seed: seed, at: button.midX, on: button, among: [ScreenElement(.button, button)],
                kind: .button)
            for _ in 0..<(120 * 30) {
                s.advance(by: PlaySimulation.step)
                if let now = s.engagement, s.time - now.began > 0.5, now.ends - s.time > 1 { return s }
            }
            return nil
        }
        var tried = 0
        for seed in UInt64(1)...6 {
            guard var s = try busy(seed) else { continue }
            tried += 1
            var other = s
            // A touch from the user: it lets go and looks up.
            s.acknowledge(1, touch: true)
            s.advance(by: 0.05)
            #expect(s.engagement == nil)
            for _ in 0..<60 { s.advance(by: PlaySimulation.step) }
            #expect(s.motion.touch < 0.05 && s.motion.sit < 0.3)
            // The button is gone from the screen: so is the reason.
            other.observe(world([]).0)
            for _ in 0..<30 { other.advance(by: PlaySimulation.step) }
            #expect(other.engagement == nil)
        }
        #expect(tried >= 4)
    }

    /// Runs what is going on to its end, as the simulation would.
    private func finish(_ mind: inout Interest, at p: CGPoint, on base: Foothold, from time: Double) -> Double {
        var motor = MotorControl(right: true), t = time
        while mind.current != nil, t < time + 30 {
            t += PlaySimulation.step
            _ = mind.drive(&motor, foot: p, height: 100, support: base, busy: false, time: t)
        }
        return t
    }

    @Test func aLookBecomesAPatAndASwatBecomesASit() throws {
        let map = Landmarks(window: screen, boxes: [shelf], elements: [ScreenElement(.button, button)])
        let field = Playfield(Terrain(yard: yard, maps: [map]))
        let floor = try #require(field.rails.first { $0.perch?.frame == shelf })
        let top = try #require(field.rails.first { $0.perch?.frame == button })
        // A baby beside the button, near enough to reach it.
        let beside = CGPoint(x: button.minX - 35, y: shelf.maxY)
        var looked = 0, patted = 0
        for seed in UInt64(0)..<300 {
            var mind = Interest(.original, stage: .baby, seed: seed)
            mind.enabled = true
            let body = Ability(.original, stage: .baby)
            _ = mind.decide(from: beside, on: floor, facing: 1, height: 100, energy: 0.9, in: field, time: 10, body: body)
            guard mind.current?.act == .watch else { continue }
            looked += 1
            let after = finish(&mind, at: beside, on: floor, from: 10)
            _ = mind.decide(from: beside, on: floor, facing: 1, height: 100, energy: 0.9, in: field, time: after, body: body)
            if let now = mind.current, now.act == .touch, now.subject == button, now.face == 1 { patted += 1 }
        }
        // Most looks end with a hand going out, as a baby's would.
        #expect(looked > 30 && patted * 10 > looked * 6)

        // A cat on the button. It swats at what is under its paws, and
        // about two times in five then sits down on it.
        let on = CGPoint(x: button.midX, y: button.maxY)
        var swatted = 0, sat = 0
        for seed in UInt64(0)..<300 {
            var mind = Interest(.tabby, stage: .adult, seed: seed)
            mind.enabled = true
            let body = Ability(.tabby, stage: .adult)
            _ = mind.decide(from: on, on: top, facing: 1, height: 100, energy: 0.9, in: field, time: 10, body: body)
            guard let first = mind.current, first.act == .bat else { continue }
            #expect(first.subject == button && abs(first.point.y - button.maxY) < 0.5)
            swatted += 1
            let after = finish(&mind, at: on, on: top, from: 10)
            _ = mind.decide(from: on, on: top, facing: 1, height: 100, energy: 0.9, in: field, time: after, body: body)
            if mind.current?.act == .sit { sat += 1 }
        }
        #expect(swatted > 100 && sat * 10 > swatted * 2 && sat * 10 < swatted * 6)
    }

    @Test func aCatSetsOutForAButtonItCanGetOnTopOf() throws {
        let far = CGRect(x: 520, y: 306, width: 84, height: 40)
        let map = Landmarks(window: screen, boxes: [shelf], elements: [ScreenElement(.button, far)])
        let field = Playfield(Terrain(yard: yard, maps: [map]))
        let floor = try #require(field.rails.first { $0.perch?.frame == shelf })
        let top = try #require(field.rails.first { $0.perch?.frame == far })
        var set = 0, wrong = 0
        for seed in UInt64(0)..<400 {
            var mind = Interest(.tabby, stage: .adult, seed: seed)
            mind.enabled = true
            let wish = mind.decide(
                from: CGPoint(x: 300, y: shelf.maxY), on: floor, facing: 1, height: 100, energy: 0.9, in: field, time: 10,
                body: Ability(.tabby, stage: .adult))
            guard case .go(let plan)? = wish, plan.edge?.id == top.id else { continue }
            set += 1
            // A way there that the planner would have found: a jump or a
            // climb that ends on the button.
            if plan.intent == .trot || !top.contains(plan.end.x, pad: 1) || abs(plan.end.y - far.maxY) > 0.5 { wrong += 1 }
        }
        #expect(set >= 8 && wrong == 0)
        // A panda does not get that high, and is not sent.
        for seed in UInt64(0)..<200 {
            var mind = Interest(.panda, stage: .adult, seed: seed)
            mind.enabled = true
            let high = CGRect(x: 520, y: 470, width: 84, height: 40)
            let above = Playfield(
                Terrain(
                    yard: yard,
                    maps: [Landmarks(window: screen, boxes: [shelf], elements: [ScreenElement(.button, high)])]))
            let from = try #require(above.rails.first { $0.perch?.frame == shelf })
            if case .go(let plan)? = mind.decide(
                from: CGPoint(x: 450, y: shelf.maxY), on: from, facing: 1, height: 100, energy: 0.9, in: above, time: 10,
                body: Ability(.panda, stage: .adult))
            {
                #expect(plan.edge?.perch?.frame != high)
            }
        }
    }

    @Test func tooCloseToALineOfWritingItStepsBackForARunUp() throws {
        let map = Landmarks(window: screen, boxes: [shelf], elements: [ScreenElement(.text, line)])
        let field = Playfield(Terrain(yard: yard, maps: [map]))
        let floor = try #require(field.rails.first { $0.perch?.frame == shelf })
        let writing = try #require(field.rails.first { $0.perch?.frame == line })
        let body = Ability(.football, stage: .adult)
        // A third of a body from the near end of it: no room to take off.
        let close = CGPoint(x: line.minX - 30, y: shelf.maxY)
        var backed = 0, went = 0
        for seed in UInt64(0)..<200 {
            var mind = Interest(.football, stage: .adult, seed: seed)
            mind.enabled = true
            guard case .go(let away)? = mind.decide(
                from: close, on: floor, facing: 1, height: 100, energy: 0.9, in: field, time: 10, body: body),
                away.intent == .trot, away.obstacle == nil, away.end.x < close.x - 45
            else { continue }
            backed += 1
            #expect(mind.hurdles == 0)
            // Having got there, it turns and goes, without a second thought.
            guard case .go(let leap)? = mind.decide(
                from: away.end, on: floor, facing: -1, height: 100, energy: 0.9, in: field, time: 11.2, body: body)
            else { continue }
            if leap.intent == .vault, leap.obstacle?.id == writing.id, leap.side == 1, leap.end.x > line.maxX + 40,
                leap.launchX < line.minX - 40, mind.hurdles == 1
            {
                went += 1
            }
        }
        #expect(backed > 60 && went == backed)
    }

    @Test func aBoxInTheWayOfTheRunUpRulesAHurdleOut() throws {
        // The same line, with a box an arm's length high standing between
        // the athlete and it.
        let block = CGRect(x: 380, y: 300, width: 90, height: 60)
        let map = Landmarks(window: screen, boxes: [shelf, block], elements: [ScreenElement(.text, line)])
        let field = Playfield(Terrain(yard: yard, maps: [map]))
        let floor = try #require(field.rails.first { $0.perch?.frame == shelf })
        let body = Ability(.football, stage: .adult)
        var open = 0, shut = 0
        for seed in UInt64(0)..<200 {
            for (x, blocked) in [(CGFloat(300), true), (500, false)] {
                var mind = Interest(.football, stage: .adult, seed: seed)
                mind.enabled = true
                // From the far side of the box, and from between the two.
                if case .go(let plan)? = mind.decide(
                    from: CGPoint(x: x, y: shelf.maxY), on: floor, facing: 1, height: 100, energy: 0.9, in: field,
                    time: 10, body: body), plan.intent == .vault || mind.hurdles > 0 || plan.obstacle != nil
                {
                    if blocked { shut += 1 } else { open += 1 }
                }
            }
        }
        #expect(shut == 0)
        _ = open
    }

    @Test func whatIsNoLongerOnTheScreenIsLetGoOf() throws {
        let map = Landmarks(window: screen, boxes: [shelf], elements: [ScreenElement(.button, button)])
        let field = Playfield(Terrain(yard: yard, maps: [map]))
        let bare = Playfield(Terrain(yard: yard, maps: [Landmarks(window: screen, boxes: [shelf])]))
        let floor = try #require(field.rails.first { $0.perch?.frame == shelf })
        let beside = CGPoint(x: button.minX - 35, y: shelf.maxY)
        var tried = 0
        for seed in UInt64(0)..<40 {
            var mind = Interest(.original, stage: .baby, seed: seed)
            mind.enabled = true
            _ = mind.decide(
                from: beside, on: floor, facing: 1, height: 100, energy: 0.9, in: field, time: 10,
                body: Ability(.original, stage: .baby))
            guard mind.current != nil else { continue }
            tried += 1
            var other = mind
            // Read again and found the same: carry on.
            #expect(mind.revalidate(in: field, at: 10.5) && mind.current != nil)
            // Read again and the button is gone: so is the hand.
            #expect(!other.revalidate(in: bare, at: 10.5) && other.current == nil)
        }
        #expect(tried > 20)
    }

    @Test func aScreenFullOfThingsCostsLittle() throws {
        // Twelve rows of twenty things, as a busy page would have.
        var elements = [ScreenElement]()
        for row in 0..<12 {
            for column in 0..<20 {
                let x = CGFloat(40 + column * 60), y = CGFloat(120 + row * 52)
                let kind: VisibleObject.Kind = (row + column) % 3 == 0 ? .button : ((row + column) % 3 == 1 ? .text : .icon)
                let size = kind == .button ? CGSize(width: 48, height: 24) : (kind == .text ? CGSize(width: 50, height: 14) : CGSize(width: 22, height: 22))
                elements.append(ScreenElement(kind, CGRect(origin: CGPoint(x: x, y: y), size: size)))
            }
        }
        let map = Landmarks(window: screen, source: 1, number: 2, elements: elements)
        let terrain = Terrain(yard: yard, maps: [map])
        var slowest = 0.0, acts = 0
        for actor in [DesktopActor.tabby, .football, .original] {
            var s = PlaySimulation(
                in: terrain, from: yard.ground(at: 300), actor: actor, stage: actor == .original ? .baby : .adult, seed: 4)
            s.isCurious = true
            for _ in 0..<(120 * 30) {
                let began = ProcessInfo.processInfo.systemUptime
                s.advance(by: PlaySimulation.step)
                slowest = max(slowest, ProcessInfo.processInfo.systemUptime - began)
            }
            acts += s.count(of: .watch) + s.count(of: .touch) + s.count(of: .bat) + s.count(of: .sit) + s.hurdles
        }
        print("interest among", elements.count, "things: slowest step", slowest * 1000, "ms,", acts, "things done")
        #expect(acts > 6)
        // A frame at 120 Hz is 8 ms. This is an unoptimised build.
        #expect(slowest < 0.05)
    }

    @Test func aBodyThatIsPickedUpWhileSeatedStandsUp() {
        var motor = MotorControl(right: true)
        let body = Ability(.football, stage: .adult)
        motor.seat = 1
        motor.reach = 1
        motor.reachAt = CGPoint(x: 0.3, y: 0.6)
        func step() {
            motor.step(
                1.0 / 120, body: body, velocity: .zero, traveled: 0, gap: 0, windup: 0, climbing: false, hold: nil,
                second: nil, air: false, flight: false, energy: 1, attention: 0.3, footing: 1)
        }
        for _ in 0..<120 { step() }
        #expect(motor.pose.sit > 0.99 && motor.pose.touch > 0.99)
        #expect(abs(motor.pose.touchAt.x - 0.3) < 0.001 && abs(motor.pose.touchAt.y - 0.6) < 0.001)
        // Whoever drives the motor next asks for nothing.
        motor.seat = 0
        motor.reach = 0
        for _ in 0..<120 { step() }
        #expect(motor.pose.sit < 0.01 && motor.pose.touch < 0.01)
    }
}
