import CoreGraphics
import Foundation
@testable import LoopArt
@testable import LoopCore

/// Free play as the app runs it for 감스트, for the tests and the film. Each
/// frame on screen does what FreePlay.displayPlay and Director.draw do for
/// him: the simulation reads the screen (`observe`, at most every 0.038 s)
/// and goes on by the frame's time, up to `PlaySimulation.frameLimit`; the
/// app's GamstVoice hears what is on screen (`listen(body, …)`, which takes
/// `sample`); and `settle` ends the frame. Held (`pickUp`) he is not in free
/// play, as Touch.carry has it, and play begins afresh when he is put down.
/// Only the players are not the app's: decks that play nothing, against a
/// clock of the stage's own.
@MainActor
final class GamstStage {
    /// The audio clock, which is also the frames' clock.
    final class Clock { var now = 0.0 }

    /// A player that plays nothing: where its file would be by the clock.
    final class Deck: GamstDeck {
        let name: String
        let duration: TimeInterval
        let clock: Clock
        var volume: Float = 1
        /// Playing since `since` (by the clock) from `from` in the file.
        private var run: (since: Double, from: Double)?
        private var parked = 0.0
        private(set) var seeks = 0
        private(set) var stopped: Double?
        /// By the clock, when the start of the file was (or is to be) played.
        private(set) var origin: Double?
        /// By the clock, when it was opened, and when it went quiet.
        let opened: Double
        private(set) var silenced: Double?

        init(_ name: String, duration: Double, clock: Clock) {
            self.name = name; self.duration = duration; self.clock = clock
            opened = clock.now
        }
        var isPlaying: Bool { run != nil && currentTime < duration }
        var currentTime: TimeInterval {
            get {
                guard let run else { return parked }
                return min(duration, run.from + max(0, clock.now - run.since))
            }
            set {
                if let going = run {
                    seeks += 1
                    let since = max(clock.now, going.since)
                    run = (since, newValue)
                    origin = since - newValue
                } else {
                    parked = newValue
                }
            }
        }
        var deviceCurrentTime: TimeInterval { clock.now }
        func prepareToPlay() -> Bool { true }
        func play() -> Bool { run = (clock.now, parked); origin = clock.now - parked; return true }
        func play(atTime time: TimeInterval) -> Bool { run = (time, parked); origin = time - parked; return true }
        func stop() {
            if run != nil { stopped = clock.now }
            parked = currentTime
            run = nil
        }
        func setVolume(_ volume: Float, fadeDuration: TimeInterval) {
            self.volume = volume
            if volume == 0, silenced == nil { silenced = clock.now }
        }
        /// Heard: begun, playing, and not faded out.
        var heard: Bool { isPlaying && volume > 0 && (origin.map { clock.now >= $0 + currentTime - 1e-9 } ?? false) }
    }

    /// One frame: the clock and, if a turn is on screen, which and how far.
    struct Shot {
        let at: Double
        let act: Act?
        let foot: CGPoint
        let support: Foothold?
        let facesRight: Bool
    }

    /// The free play test's screen and window: boxes to get onto and over,
    /// and things to look at, touch and sit on. He is a hundred points tall.
    static let yard = Playground(visible: CGRect(x: 0, y: 0, width: 1280, height: 800), height: 100)
    static var scene: Terrain {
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

    let clock = Clock()
    var sim: PlaySimulation
    var terrain: Terrain
    private(set) var decks: [Deck] = []
    /// What the voice wrote down (`note`): "say …", "hush, …".
    private(set) var notes: [(at: Double, text: String)] = []
    private(set) var voice: GamstVoice!
    private(set) var shots: [Shot] = []
    var sounds = true
    var rude = false
    /// In free play on screen; false while he is held.
    private(set) var shown = true
    private var observed = -Double.infinity
    private var random: UInt64

    init(_ terrain: Terrain, from point: CGPoint, seed: UInt64, start: Double = 100) {
        self.terrain = terrain
        random = seed &* 0x9E37_79B9_7F4A_7C15 | 1
        sim = Self.play(terrain, from: point, seed: seed)
        clock.now = start
        voice = GamstVoice(
            open: { [unowned self] url in
                let name = url.deletingPathExtension().lastPathComponent
                let deck = Deck(name, duration: GamstVoice.lengths[name] ?? 0, clock: self.clock)
                self.decks.append(deck)
                return deck
            },
            note: { [unowned self] text in self.notes.append((self.clock.now, text)) })
    }

    private static func play(_ terrain: Terrain, from point: CGPoint, seed: UInt64) -> PlaySimulation {
        var sim = PlaySimulation(in: terrain, from: point, actor: .gamst, seed: seed)
        sim.isCurious = true
        sim.isPlayful = true
        return sim
    }

    /// One frame on screen, `gap` seconds after the last.
    func frame(_ gap: Double = 1.0 / 60) {
        clock.now += gap
        if shown {
            if clock.now - observed >= 0.038 {
                sim.observe(terrain)
                observed = clock.now
            }
            sim.advance(by: min(PlaySimulation.frameLimit, gap))
            voice.listen(sim, at: clock.now, sounds: sounds, rude: rude)
            let m = sim.sample.motion
            shots.append(Shot(at: clock.now, act: m.act, foot: sim.foot, support: sim.support, facesRight: m.facesRight))
        }
        voice.settle(at: clock.now)
    }

    /// Frames for `seconds`, `gap()` apart.
    func run(_ seconds: Double, gap: () -> Double = { 1.0 / 60 }) {
        let end = clock.now + seconds
        while clock.now < end { frame(gap()) }
    }

    /// Frames 8 to 40 ms apart, as a busy screen has them.
    func uneven() -> Double {
        random = random &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return 0.008 + 0.032 * Double(random >> 11) / Double(1 << 53)
    }

    /// Asked for from the 개인기 menu (`play(.turn)`), and played on until
    /// it begins: true if it has within `within` seconds.
    @discardableResult func ask(_ name: String, within: Double = 25, gap: (() -> Double)? = nil) -> Act? {
        _ = sim.play(.turn(name))
        let end = clock.now + within
        let before = sim.sample.motion.act?.seed
        while clock.now < end {
            frame(gap?() ?? 1.0 / 60)
            if let act = sim.sample.motion.act, act.name == name, act.seed != before { return act }
        }
        return nil
    }

    /// The turn on screen until it is over (and a second more).
    func finish(_ act: Act, gap: (() -> Double)? = nil) {
        while let now = sim.sample.motion.act, now.seed == act.seed, now.name == act.name { frame(gap?() ?? 1.0 / 60) }
        run(1, gap: gap ?? { 1.0 / 60 })
    }

    /// Picked up, as Touch.carry has it: free play stops, he is hushed.
    func pickUp() {
        shown = false
        voice.hush(at: clock.now)
    }

    /// A frame of a walk along the bottom instead of free play
    /// (Director.presentPath).
    func walk(_ gap: Double = 1.0 / 60) {
        shown = false
        clock.now += gap
        voice.ride(moving: true, at: clock.now, sounds: sounds)
        voice.settle(at: clock.now)
    }

    /// Something else shows him for a while (he falls as the window under
    /// him goes, a course, a scene): free play stops without a grab.
    func leave() { shown = false }

    /// Put down: free play begins afresh where he is (Director.enterPlay).
    func putDown(seed: UInt64) {
        sim = Self.play(terrain, from: sim.foot, seed: seed)
        observed = -.infinity
        shown = true
    }

    /// By the clock, when the turn `act` (its seed) was at `t` of it, from
    /// the frames either side of that moment.
    func when(_ act: Act, reached t: Double) -> Double? {
        let mine = shots.filter { $0.act?.seed == act.seed && $0.act?.name == act.name }
        for (a, b) in zip(mine, mine.dropFirst()) {
            let ta = Double(a.act!.time), tb = Double(b.act!.time)
            if ta <= t, tb >= t, tb > ta { return a.at + (b.at - a.at) * (t - ta) / (tb - ta) }
        }
        return nil
    }

    /// The decks opened while the turn `act` was on screen.
    func decks(during act: Act) -> [Deck] {
        let mine = shots.filter { $0.act?.seed == act.seed && $0.act?.name == act.name }
        guard let first = mine.first?.at, let last = mine.last?.at else { return [] }
        return decks.filter { $0.opened >= first && $0.opened <= last }
    }

    /// How many lines can be heard at once now.
    var heard: Int { decks.filter(\.heard).count }
}
