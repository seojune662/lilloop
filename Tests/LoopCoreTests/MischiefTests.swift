import CoreGraphics
import Testing
@testable import LoopCore

/// Really moving the knob of a scroll bar. The test plays the part of the
/// desktop: it owns the knob and moves it by what the hand asks for.
@Suite struct MischiefTests {
    private let screen = CGRect(x: 0, y: 0, width: 1280, height: 800)
    private var yard: Playground { Playground(visible: screen, height: 100) }
    private let shelf = CGRect(x: 100, y: 240, width: 900, height: 60)
    /// An upright bar beside the shelf's top, with a long knob in it.
    private let upright = Handle(
        id: 7, axis: .vertical, knob: CGRect(x: 640, y: 330, width: 8, height: 180),
        track: CGRect(x: 640, y: 180, width: 8, height: 420))
    /// A bar lying just above the shelf.
    private let lying = Handle(
        id: 9, axis: .horizontal, knob: CGRect(x: 420, y: 312, width: 160, height: 7),
        track: CGRect(x: 200, y: 312, width: 700, height: 7))

    private func player(_ actor: DesktopActor, _ stage: Stage = .adult, seed: UInt64, at x: CGFloat = 560) throws
        -> PlaySimulation
    {
        let map = Landmarks(window: screen, boxes: [shelf], source: 1, number: 2, elements: [])
        let seat = try #require(yard.perch(on: shelf, in: map, x: x))
        var s = PlaySimulation(
            in: Terrain(yard: yard, maps: [map]), from: seat.foot, on: seat, actor: actor, stage: stage, seed: seed)
        s.isCurious = true
        return s
    }

    /// Runs a session with one knob in it and reports what became of the knob.
    private func play(
        _ s: inout PlaySimulation, with start: Handle, seconds: Int, obeys: Bool = true,
        each: (PlaySimulation, Handle) -> Void = { _, _ in }
    ) -> Handle {
        var real = start
        var grip = 0
        var origin = start
        for _ in 0..<(120 * seconds) {
            s.handles = [real]
            s.advance(by: PlaySimulation.step)
            if let tug = s.tug, tug.handle == real.id {
                if tug.grip != grip {
                    grip = tug.grip
                    origin = real
                }
                if obeys { real = origin.moved(by: tug.travel) }
            }
            each(s, real)
        }
        return real
    }

    @Test func aKnobIsLeftAloneUntilThePlayerAllowsIt() throws {
        for seed in UInt64(1)...6 {
            var plain = try player(.football, seed: seed)
            var offered = try player(.football, seed: seed)
            // Knobs in sight change nothing while the switch is off.
            for _ in 0..<(120 * 40) {
                plain.advance(by: PlaySimulation.step)
                offered.handles = [upright]
                offered.advance(by: PlaySimulation.step)
                #expect(offered.tug == nil && offered.engagement?.act != .pull)
            }
            #expect(offered.hauls == 0)
            #expect(plain.foot == offered.foot && plain.arrivals == offered.arrivals)
        }
    }

    @Test func aSwitchedOnSessionWithNoKnobsPlaysTheSame() throws {
        for seed in UInt64(1)...4 {
            var plain = try player(.tabby, seed: seed)
            var keen = try player(.tabby, seed: seed)
            keen.isMischievous = true
            for _ in 0..<(120 * 40) {
                plain.advance(by: PlaySimulation.step)
                keen.advance(by: PlaySimulation.step)
            }
            #expect(plain.foot == keen.foot && plain.arrivals == keen.arrivals && keen.hauls == 0)
        }
    }

    @Test func itTakesHoldOfAnUprightKnobAndTheKnobComesAlong() throws {
        var pulled = 0
        for actor in [DesktopActor.football, .tabby, .robot] {
            for seed in UInt64(1)...6 {
                var s = try player(actor, seed: seed)
                s.isMischievous = true
                var farthest: CGFloat = 0, held = 0
                let end = play(&s, with: upright, seconds: 90) { s, real in
                    // The knob never leaves its track.
                    #expect(real.knob.minY >= upright.track.minY - 0.01 && real.knob.maxY <= upright.track.maxY + 0.01)
                    guard s.tug != nil else { return }
                    // It stands still while it pulls.
                    #expect(s.support != nil && abs(s.velocity.x) < 40)
                    let m = s.motion
                    guard m.touch > 0.95 else { return }
                    // The hand is on the knob, wherever the knob has got to.
                    let h = s.sample.height
                    let hand = CGPoint(x: s.foot.x + m.touchAt.x * h, y: s.foot.y + m.touchAt.y * h)
                    #expect(real.knob.insetBy(dx: -14, dy: -14).contains(hand), "\(actor) \(seed) hand \(hand) knob \(real.knob)")
                    held += 1
                    farthest = max(farthest, abs(real.place - upright.place))
                }
                if s.hauls > 0 {
                    pulled += 1
                    #expect(held > 20 && farthest > 8, "\(actor) \(seed) held \(held) moved \(farthest)")
                    #expect(end.place != upright.place)
                }
            }
        }
        print("upright knob pulled in", pulled, "of 18 sessions")
        #expect(pulled >= 9, "only \(pulled) of 18 sessions pulled the knob")
    }

    @Test func aLyingKnobIsPulledSideways() throws {
        var pulled = 0
        for seed in UInt64(1)...10 {
            var s = try player(.football, seed: seed, at: 470)
            s.isMischievous = true
            let end = play(&s, with: lying, seconds: 90) { _, real in
                #expect(real.knob.minX >= lying.track.minX - 0.01 && real.knob.maxX <= lying.track.maxX + 0.01)
                #expect(real.knob.minY == lying.knob.minY)
            }
            if s.hauls > 0, abs(end.place - lying.place) > 4 { pulled += 1 }
        }
        #expect(pulled >= 4, "only \(pulled) of 10 sessions pulled the lying knob")
    }

    @Test func aKnobThatDoesNotComeAlongIsLetGo() throws {
        for seed in UInt64(1)...8 {
            var s = try player(.football, seed: seed)
            s.isMischievous = true
            var longest = 0, run = 0
            _ = play(&s, with: upright, seconds: 60, obeys: false) { s, _ in
                run = s.tug == nil ? 0 : run + 1
                longest = max(longest, run)
            }
            // A stuck knob is held for a moment, never for the whole pull.
            #expect(longest < 120, "seed \(seed) held a stuck knob for \(longest) steps")
        }
    }

    @Test func itDoesNotPullAllTheTime() throws {
        var s = try player(.football, seed: 3)
        s.isMischievous = true
        _ = play(&s, with: upright, seconds: 300)
        // Five minutes beside a knob: a handful of pulls, not dozens.
        print("pulls in five minutes:", s.hauls)
        #expect(s.hauls >= 1 && s.hauls <= 12, "\(s.hauls) pulls in five minutes")
    }

    @Test func aKnobWithNoRoomIsNoHandle() {
        let full = Handle(
            id: 1, axis: .vertical, knob: CGRect(x: 0, y: 0, width: 8, height: 300),
            track: CGRect(x: 0, y: 0, width: 8, height: 302))
        #expect(!full.usable && upright.usable && lying.usable)
        #expect(upright.moved(by: 1000).knob.maxY == upright.track.maxY)
        #expect(upright.moved(by: -1000).knob.minY == upright.track.minY)
    }
}
