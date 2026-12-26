import AVFoundation
import CoreGraphics
import Foundation
import QuartzCore
import Testing
@testable import LoopArt
@testable import LoopCore

/// His lines as the app plays them: free play's own simulation and frames,
/// through the app's GamstVoice and its scheduler (GamstStage), with only
/// the players standing in for the speakers; once on real players nobody
/// hears. Turns are asked for as the 개인기 menu asks, or come of
/// themselves.
@MainActor
@Suite struct GamstVoiceTests {
    private var home: CGPoint { GamstStage.yard.home(left: true) }

    /// What each turn says, in order, and when in it (nil: as it begins).
    private static func lines(of name: String) -> [(names: [String], cue: Double?)] {
        switch name {
        case "dismount": [(GamstLines.ask + GamstLines.ride, GamstCues.dismountLine)]
        case "shotgun": [([GamstLines.shotgun], GamstCues.shotgunLine)]
        case "peach": [([GamstLines.ppotto], GamstCues.peachLine)]
        case "crash": [([GamstLines.fall.groan], GamstCues.crashGroan), ([GamstLines.fall.swear], GamstCues.crashSwear)]
        case "ask", "askYou": [(GamstLines.ask, nil)]
        case "thanks": [(GamstLines.thanks, nil)]
        case "rattle": [(GamstLines.ride, nil)]
        default: []
        }
    }

    /// Every turn of his, asked for while frames come unevenly: each of its
    /// lines starts once, on its moment by the clock (the start of the file
    /// on the moment the turn passes on screen, and a frame later), and is
    /// never set back, the frames keeping up with the clock.
    @Test func eachOfHisTurnsSaysItsLinesOnceOnTheirMoments() throws {
        let stage = GamstStage(GamstStage.scene, from: home, seed: 7)
        stage.rude = true
        stage.run(3)
        for name in ["dismount", "shotgun", "peach", "crash", "ask", "rattle", "thanks", "askYou"] {
            let act = try #require(stage.ask(name, gap: stage.uneven), "\(name) never began")
            stage.finish(act, gap: stage.uneven)
            let decks = stage.decks(during: act)
            let expected = Self.lines(of: name)
            #expect(decks.count == expected.count, "\(name): \(decks.map(\.name))")
            for (deck, line) in zip(decks, expected) {
                #expect(line.names.contains(deck.name), "\(name): \(deck.name)")
                #expect(deck.seeks == 0, "\(name) \(deck.name): set back \(deck.seeks) times")
                let origin = try #require(deck.origin, "\(name) \(deck.name) never played")
                if let cue = line.cue {
                    let due = try #require(stage.when(act, reached: cue), "\(name) never reached \(cue)")
                    #expect(abs(origin - (due + GamstTalk.lag)) < 0.02, "\(name) \(deck.name): \(origin - due) s")
                } else {
                    let began = try #require(stage.shots.first { $0.act?.seed == act.seed }?.at)
                    #expect(origin >= began - 0.001 && origin < began + 0.1, "\(name) \(deck.name): \(origin - began) s")
                }
            }
        }
    }

    /// Frames held up for a quarter to six tenths of a second, the first
    /// right where the shotgun's line is to start: free play goes on by at
    /// most `frameLimit` a frame, so the turn falls behind the clock and the
    /// sound is set back to it. Apart from just after a held frame the thumps
    /// are never a tenth of a second off his fists.
    @Test func heldUpFramesKeepTheThumpsUnderHisFists() throws {
        let stage = GamstStage(GamstStage.scene, from: home, seed: 9)
        stage.run(3)
        let act = try #require(stage.ask("shotgun"))
        var stalls: [(at: Double, length: Double)] = [(3.12, 0.25), (5.5, 0.6), (7.0, 0.4), (8.5, 0.3)]
        var held = [Double](), worst = 0.0, measured = 0
        while let now = stage.sim.sample.motion.act, now.seed == act.seed {
            var gap = 1.0 / 60
            if let stall = stalls.first, Double(now.time) >= stall.at {
                gap = stall.length
                stalls.removeFirst()
            }
            stage.frame(gap)
            if gap > 0.1 { held.append(stage.clock.now) }
            guard let deck = stage.decks.last(where: { $0.name == GamstLines.shotgun }), deck.heard,
                let shown = stage.sim.sample.motion.act, shown.seed == act.seed
            else { continue }
            let due = Double(shown.time) - GamstCues.shotgunLine - GamstTalk.lag
            guard due > 0.05, due < deck.duration - 0.15, !held.contains(where: { stage.clock.now - $0 < 0.75 })
            else { continue }
            worst = max(worst, abs(deck.currentTime - due))
            measured += 1
        }
        let decks = stage.decks.filter { $0.name == GamstLines.shotgun }
        #expect(decks.count == 1, "\(stage.decks.map(\.name))")
        #expect(stalls.isEmpty && held.count == 4)
        #expect(measured > 100)
        #expect(worst < 0.1, "\(worst) s off his fists")
        #expect((decks.first?.seeks ?? 0) >= 2, "set back \(decks.first?.seeks ?? 0) times")
    }

    /// The sound switched off stops his line at once and nothing plays while
    /// it is off; on again, the lines still to come, on their moments, and
    /// none that went by meanwhile.
    @Test func soundOffAndOnAgainPartway() throws {
        func play(_ name: String, off: ClosedRange<Double>, seed: UInt64) throws -> (GamstStage, Act, Bool) {
            let stage = GamstStage(GamstStage.scene, from: home, seed: seed)
            stage.rude = true
            stage.run(3)
            let act = try #require(stage.ask(name))
            var heardWhileOff = false
            while let now = stage.sim.sample.motion.act, now.seed == act.seed {
                stage.sounds = !off.contains(Double(now.time))
                stage.frame()
                if !stage.sounds, stage.heard > 0 { heardWhileOff = true }
            }
            stage.sounds = true
            stage.run(1)
            return (stage, act, heardWhileOff)
        }
        // The crash, off while the groan plays: the swear still comes.
        let (crash, fall, loud) = try play("crash", off: 1.3...3.0, seed: 11)
        #expect(!loud)
        let decks = crash.decks(during: fall)
        #expect(decks.map(\.name) == [GamstLines.fall.groan, GamstLines.fall.swear], "\(decks.map(\.name))")
        #expect((decks.first?.stopped).map { $0 < (crash.when(fall, reached: 1.35) ?? 0) } == true)
        if let swear = decks.last, let due = crash.when(fall, reached: GamstCues.crashSwear) {
            #expect(abs((swear.origin ?? 0) - due - GamstTalk.lag) < 0.02)
        }
        // Off over the shotgun's moment: not begun late.
        let (shotgun, chair, _) = try play("shotgun", off: 3.0...4.0, seed: 12)
        #expect(shotgun.decks(during: chair).isEmpty, "\(shotgun.decks(during: chair).map(\.name))")
        // Off just before "뽀또": it comes on its moment all the same.
        let (peach, fork, _) = try play("peach", off: 8.0...8.5, seed: 13)
        #expect(peach.decks(during: fork).map(\.name) == [GamstLines.ppotto])
    }

    /// Cut short, a turn's line fades out at once and stops within a fifth
    /// of a second: picked up (and held, with no free play meanwhile), or
    /// free play stopping without a grab (as when the window under him
    /// goes), or giving way to a walk, or a touch that ends his turn. Begun
    /// again, it plays again.
    @Test func cutShortAndBegunAgain() throws {
        func atFive(_ stage: GamstStage, _ act: Act) {
            while let now = stage.sim.sample.motion.act, now.seed == act.seed, now.time < 5 { stage.frame() }
        }
        // Picked up at 5 s, held for two seconds, put down, asked again.
        let stage = GamstStage(GamstStage.scene, from: home, seed: 21)
        stage.run(3)
        let first = try #require(stage.ask("shotgun"))
        atFive(stage, first)
        let deck = try #require(stage.decks.last)
        #expect(deck.name == GamstLines.shotgun && deck.heard)
        let grabbed = stage.clock.now
        stage.pickUp()
        #expect(deck.volume == 0)
        stage.run(2)
        #expect((deck.stopped ?? 99) <= grabbed + 0.2, "stopped \((deck.stopped ?? 99) - grabbed) s after")
        #expect(stage.decks.count == 1)
        stage.putDown(seed: 22)
        stage.run(2)
        let again = try #require(stage.ask("shotgun"))
        stage.finish(again)
        #expect(stage.decks(during: again).map(\.name) == [GamstLines.shotgun])
        #expect(stage.decks.last?.volume ?? 0 > 0, "the second one was cut")

        // Free play stops without a grab: the frame after, the line fades.
        let falls = GamstStage(GamstStage.scene, from: home, seed: 23)
        falls.run(3)
        let chair = try #require(falls.ask("shotgun"))
        atFive(falls, chair)
        let going = try #require(falls.decks.last)
        let left = falls.clock.now
        falls.leave()
        falls.run(1)
        #expect(going.volume == 0 && (going.silenced ?? 99) <= left + 0.02)
        #expect((going.stopped ?? 99) <= left + 0.2)

        // Free play gives way to a walk along the bottom: the same.
        let walks = GamstStage(GamstStage.scene, from: home, seed: 25)
        walks.run(3)
        let walkedOff = try #require(walks.ask("shotgun"))
        atFive(walks, walkedOff)
        let fists = try #require(walks.decks.last)
        let walked = walks.clock.now
        for _ in 0..<60 { walks.walk() }
        #expect(fists.volume == 0 && (fists.silenced ?? 99) <= walked + 0.02)
        #expect((fists.stopped ?? 99) <= walked + 0.2)

        // A touch ends his turn: its line fades as the turn goes, and an
        // answer, if he has one, comes after it, never over it.
        let touched = GamstStage(GamstStage.scene, from: home, seed: 24)
        touched.run(3)
        let shotgun = try #require(touched.ask("shotgun"))
        atFive(touched, shotgun)
        let thumps = try #require(touched.decks.last)
        let poked = touched.clock.now
        touched.sim.acknowledge(1, touch: true)
        var most = 0
        for _ in 0..<(60 * 6) {
            touched.frame()
            most = max(most, touched.heard)
        }
        #expect(thumps.volume == 0 && (thumps.silenced ?? 99) < poked + 0.4, "faded \((thumps.silenced ?? 99) - poked) s after")
        #expect((thumps.stopped ?? 99) < poked + 0.6)
        #expect(most == 1)
    }

    /// Six minutes of free play with turns of his own and asked for, touches
    /// and a grab: never two lines heard at once, and never a line on the
    /// way over a turn.
    @Test func oneLineAtATime() throws {
        let stage = GamstStage(GamstStage.scene, from: home, seed: 31)
        stage.rude = true
        var most = 0
        func watch(_ seconds: Double) {
            let end = stage.clock.now + seconds
            while stage.clock.now < end {
                stage.frame(stage.uneven())
                most = max(most, stage.heard)
            }
        }
        watch(60)
        for name in ["shotgun", "crash", "peach", "dismount"] {
            _ = stage.ask(name)
            watch(25)
            stage.sim.acknowledge(-1, touch: true)
            watch(20)
        }
        // A grab while he says something on the way, and riding on after.
        var grabbed = false
        let end = stage.clock.now + 90
        while stage.clock.now < end {
            stage.frame()
            most = max(most, stage.heard)
            if !grabbed, let deck = stage.decks.last, deck.heard, GamstLines.ride.contains(deck.name),
                stage.sim.sample.motion.act == nil
            {
                grabbed = true
                stage.pickUp()
                #expect(deck.volume == 0)
                stage.run(1.5)
                #expect(deck.stopped != nil && stage.heard == 0)
                stage.putDown(seed: 32)
            }
        }
        #expect(grabbed)
        #expect(most == 1, "\(most) lines heard at once")
        #expect(Self.cutForAnother(stage.decks).isEmpty, "\(Self.cutForAnother(stage.decks))")
        // Each line on the way was said with no turn on screen.
        let ways = stage.notes.filter { $0.text.hasPrefix("say ") && $0.text.contains("on the way") }
        #expect(ways.count >= 6, "\(ways.count) on the way")
        for way in ways {
            let shot = stage.shots.last { $0.at <= way.at + 1e-9 }
            #expect(shot?.act == nil, "\(way.text) over \(shot?.act?.name ?? "")")
        }
    }

    /// A rattle beginning 0.36 s into a line he says on the way, as in the
    /// real app (run 5: "ride-1" stopped 0.34 s in for the rattle's
    /// "ride-4"), on the app's GamstVoice with motion made by hand. The
    /// rattle's line would be another of those he says riding, so nothing
    /// is said over the one going, which plays to its end. A rattle with
    /// nothing going says one as it begins, not the one just heard.
    @Test func aRattleDoesNotCutOffWhatHeIsSayingOnTheWay() throws {
        let clock = GamstStage.Clock()
        var decks = [GamstStage.Deck]()
        let voice = GamstVoice(open: { url in
            let name = url.deletingPathExtension().lastPathComponent
            let deck = GamstStage.Deck(name, duration: GamstVoice.lengths[name] ?? 0, clock: clock)
            decks.append(deck)
            return deck
        })
        var riding = LiveMotion()
        riding.pace = 1
        func frame(_ m: LiveMotion) {
            clock.now += 1.0 / 60
            voice.listen(m, at: clock.now, sounds: true, rude: false)
            voice.settle(at: clock.now)
        }
        func rattle(seed: CGFloat) {
            var m = riding
            var t: CGFloat = 0.03
            while t < 4 {
                m.act = Act(index: 1, name: "rattle", time: t, length: 4, seed: seed)
                frame(m)
                t += 1.0 / 60
            }
        }
        clock.now = 100
        while decks.isEmpty, clock.now < 110 { frame(riding) }
        let way = try #require(decks.first, "nothing said on the way")
        #expect(GamstLines.ride.contains(way.name))
        let began = clock.now
        while clock.now < began + 0.36 { frame(riding) }
        rattle(seed: 0.4)
        for _ in 0..<60 { frame(riding) }
        #expect(decks.count == 1, "said over it: \(decks.map(\.name))")
        #expect(way.volume > 0 && way.seeks == 0)
        #expect(way.currentTime >= way.duration - 1e-6, "cut at \(way.currentTime) of \(way.duration) s")

        let next = clock.now
        rattle(seed: 0.8)
        #expect(decks.count == 2, "\(decks.map(\.name))")
        if decks.count == 2 {
            #expect(GamstLines.ride.contains(decks[1].name) && decks[1].name != way.name, "\(decks[1].name)")
            #expect(abs((decks[1].origin ?? 0) - next) < 0.05)
        }
    }

    /// Riding lines stopped partway, not faded, the moment another of them
    /// was opened: cut off for another riding line.
    private static func cutForAnother(_ decks: [GamstStage.Deck]) -> [String] {
        decks.compactMap { d in
            guard GamstLines.ride.contains(d.name), let stopped = d.stopped, d.silenced == nil,
                d.currentTime < d.duration - 0.02,
                let by = decks.first(where: { $0 !== d && abs($0.opened - stopped) < 1e-9 && GamstLines.ride.contains($0.name) })
            else { return nil }
            return String(format: "%@ at %.2f of %.2f s for %@", d.name, d.currentTime, d.duration, by.name)
        }
    }

    /// Ten minutes of free play, two ways: a line on the way after a few
    /// seconds' riding, then one every `gap` seconds after the last ended
    /// (`afterTurn` after one of a turn's), the four drawn from a shuffled
    /// bag so that none comes twice running, and none cut off for another.
    @Test(arguments: [41 as UInt64, 77])
    func onTheWayHeTalksEveryFewSecondsWithoutRepeatingHimself(seed: UInt64) {
        let stage = GamstStage(GamstStage.scene, from: home, seed: seed)
        stage.run(600)
        #expect(Self.cutForAnother(stage.decks).isEmpty, "\(Self.cutForAnother(stage.decks))")
        struct Said { let name: String; let at: Double; let end: Double; let way: Bool }
        var said = [Said]()
        for note in stage.notes where note.text.hasPrefix("say ") {
            let name = String(note.text.dropFirst(4).prefix { $0 != " " })
            let delay = Double(note.text.components(separatedBy: " in ").last?.prefix { $0 != " " } ?? "") ?? 0
            let start = note.at + max(0, delay)
            said.append(Said(name: name, at: start, end: start + (GamstVoice.lengths[name] ?? 0),
                             way: note.text.contains("on the way")))
        }
        let ways = said.filter(\.way)
        #expect(ways.count >= 12, "\(ways.count) on the way in ten minutes")
        for (a, b) in zip(said, said.dropFirst()) where b.way {
            let wait = b.at - a.end
            let least = a.way ? GamstTalk.gap.lowerBound : GamstTalk.afterTurn
            #expect(wait >= least - 0.05, "\(b.name) \(wait) s after \(a.name)")
        }
        let bag = said.filter { GamstLines.ride.contains($0.name) }
        for (a, b) in zip(bag, bag.dropFirst()) { #expect(a.name != b.name, "\(a.name) twice running") }
        print("gamst on the way, seed \(seed):", ways.count, "lines;", said.count - ways.count, "in turns")
    }

    /// Walking along the bottom (no free play, Director.presentPath): lines
    /// on the way as he goes, none while he stands, nothing with the sound
    /// off, and the end of each frame does not cut them.
    @Test func alongTheBottomToo() {
        let clock = GamstStage.Clock()
        var decks = [GamstStage.Deck]()
        let voice = GamstVoice(open: { url in
            let name = url.deletingPathExtension().lastPathComponent
            let deck = GamstStage.Deck(name, duration: GamstVoice.lengths[name] ?? 0, clock: clock)
            decks.append(deck)
            return deck
        })
        var times = [Double]()
        for frame in 0..<(60 * 120) {
            clock.now = Double(frame) / 60
            let moving = clock.now < 60 || clock.now >= 90
            voice.ride(moving: moving, at: clock.now, sounds: clock.now < 100)
            voice.settle(at: clock.now)
            if decks.count > times.count { times.append(clock.now) }
        }
        #expect(times.count >= 3, "\(times)")
        #expect(!times.contains { $0 >= 60 && $0 < 90 + GamstTalk.firstAfter })
        #expect(!times.contains { $0 >= 100 })
        #expect(decks.allSatisfy { $0.volume > 0 }, "a line on the way was faded")
    }

    /// The same on real players, turned down to nothing, in real time: the
    /// crash's groan and swear start on their moments by the audio device's
    /// own clock, the second after a frame held up for 0.3 s just before its
    /// moment and another as it plays, and it stops when he is picked up.
    @Test func realPlayersStartOnTheirMoments() async throws {
        var players = [AVAudioPlayer]()
        let voice = GamstVoice(open: { url in
            let p = try? AVAudioPlayer(contentsOf: url)
            if let p { players.append(p) }
            return p
        }, loudness: 0)
        var sim = PlaySimulation(in: GamstStage.scene, from: home, actor: .gamst, seed: 51)
        sim.isCurious = true
        sim.isPlayful = true
        var last = CACurrentMediaTime()
        func frame(_ wait: Int) async throws {
            try await Task.sleep(for: .milliseconds(wait))
            let now = CACurrentMediaTime()
            sim.advance(by: min(PlaySimulation.frameLimit, now - last))
            last = now
            voice.listen(sim, at: now, sounds: true, rude: true)
            voice.settle(at: now)
        }
        for _ in 0..<60 { try await frame(16) }
        _ = sim.play(.turn("crash"))
        var act: Act?
        for _ in 0..<600 where act == nil {
            try await frame(16)
            if let now = sim.sample.motion.act, now.name == "crash" { act = now }
        }
        let crash = try #require(act)
        var drift = [String: [Double]]()
        var held = Set<Int>()
        while let now = sim.sample.motion.act, now.seed == crash.seed, now.time < 4.4 {
            let t = Double(now.time)
            var wait = 16
            for (k, at) in [3.55, 4.0].enumerated() where t > at && !held.contains(k) { held.insert(k); wait = 300 }
            try await frame(wait)
            guard let shown = sim.sample.motion.act, shown.seed == crash.seed else { break }
            for p in players where p.isPlaying && p.currentTime > 0.05 {
                let name = p.url?.deletingPathExtension().lastPathComponent ?? ""
                let cue = name == GamstLines.fall.groan ? GamstCues.crashGroan : GamstCues.crashSwear
                drift[name, default: []].append(p.currentTime - (Double(shown.time) - cue - GamstTalk.lag))
            }
        }
        // Picked up: Touch.carry hushes him, and frames go on without free play.
        let grabbed = CACurrentMediaTime()
        voice.hush(at: grabbed)
        var stoppedAfter: Double?
        for _ in 0..<30 {
            try await Task.sleep(for: .milliseconds(16))
            let now = CACurrentMediaTime()
            voice.settle(at: now)
            if stoppedAfter == nil, players.count == 2, !players[1].isPlaying { stoppedAfter = now - grabbed }
        }
        #expect(players.count == 2, "\(players.count) players")
        for (name, values) in drift {
            let sorted = values.sorted()
            let middle = sorted[sorted.count / 2]
            #expect(abs(middle) < 0.06, "\(name): \(middle) s off in the middle of \(values.count) frames")
        }
        #expect(drift[GamstLines.fall.groan] != nil && drift[GamstLines.fall.swear] != nil)
        #expect((stoppedAfter ?? 9) < 0.3, "stopped \(stoppedAfter ?? -1) s after the grab")
        voice.stop()
    }
}
