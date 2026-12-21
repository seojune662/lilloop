import AVFoundation
import Foundation
import LoopCore

/// What plays one of his lines: an AVAudioPlayer in the app, in a test one
/// that is not heard or one that only keeps count.
package protocol GamstDeck: AnyObject {
    var isPlaying: Bool { get }
    var currentTime: TimeInterval { get set }
    var duration: TimeInterval { get }
    var deviceCurrentTime: TimeInterval { get }
    var volume: Float { get set }
    @discardableResult func prepareToPlay() -> Bool
    @discardableResult func play() -> Bool
    @discardableResult func play(atTime time: TimeInterval) -> Bool
    func stop()
    func setVolume(_ volume: Float, fadeDuration duration: TimeInterval)
}

extension AVAudioPlayer: GamstDeck {}

/// 감스트's own recorded lines (GamstLines) played as GamstTalk has him say
/// them: at their moments in his turns, and now and then on the way. Only
/// with the sounds switch on, one line at a time, on a player of its own so
/// that the horn of a grab (the app's Chirp) does not cut it off; a grab
/// stops it instead (`hush`).
///
/// A line that keeps time with his turn (the shotgun's thumps under his
/// fists) is started on its moment by the audio clock, and kept to it: when
/// the turn falls behind the sound (a frame held up for longer than the
/// simulation catches up in one step), the sound is set back to where the
/// turn is, at most once in a while.
@MainActor
package final class GamstVoice {
    package typealias Opener = (URL) -> (any GamstDeck)?

    private let open: Opener
    private let loudness: Float
    private let note: ((String) -> Void)?
    private var talk: GamstTalk?
    private var deck: (any GamstDeck)?
    /// The line playing keeps time with a turn: when in the turn it is due.
    private var keeping: Double?
    /// The line playing is one of a turn's, which is over when the turn is
    /// no longer on screen.
    private var turnLine = false
    /// When free play last showed him (`listen`) or he last rode (`ride`).
    private var lastShown = -Double.infinity
    private var lastFix = -Double.infinity
    /// Lines being faded out, and when to stop each.
    private var fading: [(deck: any GamstDeck, at: Double)] = []
    /// Half a second after a start, written down: playing or not, how far,
    /// and for a line kept to its turn how far from the turn.
    private var checks: [(deck: any GamstDeck, name: String, at: Double, cue: Double?)] = []
    /// The turn written down last (`note` only).
    private var shown: (name: String, time: Double)?

    /// Seconds each line lasts, read from the files once.
    package static let lengths: [String: Double] = {
        var out = [String: Double]()
        let names = GamstLines.ask + GamstLines.thanks + GamstLines.ride
            + [GamstLines.shotgun, GamstLines.ppotto, GamstLines.fall.groan, GamstLines.fall.swear]
        for name in names {
            if let url = GamstLines.url(name), let p = try? AVAudioPlayer(contentsOf: url) { out[name] = p.duration }
        }
        return out
    }()

    /// `note`: each turn begun and ended, each line started or stopped and,
    /// half a second after a start, whether it is playing and how far it has
    /// got.
    package init(
        open: @escaping Opener = { try? AVAudioPlayer(contentsOf: $0) }, loudness: Float = 0.5,
        note: ((String) -> Void)? = nil
    ) {
        self.open = open
        self.loudness = loudness
        self.note = note
    }

    /// Each frame of free play, as the app's FreePlay has it: what is on
    /// screen of him (`sample`, between the simulation's steps), at the time
    /// of the frame. `rude`: the line that swears may be said.
    package func listen(_ body: PlaySimulation, at time: Double, sounds: Bool, rude: Bool) {
        listen(body.sample.motion, at: time, sounds: sounds, rude: rude)
    }

    package func listen(_ m: LiveMotion, at time: Double, sounds: Bool, rude: Bool) {
        guard sounds else { return stop() }
        lastShown = time
        if note != nil { noteTurns(m) }
        tidy(m, at: time)
        if talk == nil { talk = GamstTalk(lengths: Self.lengths) }
        for event in talk?.listen(m, at: time, rude: rude) ?? [] { perform(event, m, at: time) }
        keepTime(m, at: time)
    }

    /// Riding where there is no free play, too (a walk along the bottom).
    package func ride(moving: Bool, at time: Double, sounds: Bool) {
        guard sounds else { return stop() }
        lastShown = time
        tidy(nil, at: time)
        // A walk is no turn of his: one still going from free play stops.
        if turnLine, deck?.isPlaying == true {
            talk?.interrupt(at: time)
            fade(at: time, why: "walking on, his turn is over")
        }
        if talk == nil { talk = GamstTalk(lengths: Self.lengths) }
        for event in talk?.ride(moving: moving, at: time) ?? [] { perform(event, nil, at: time) }
    }

    /// Picked up: whatever he is saying stops, and nothing on the way for a
    /// few seconds.
    package func hush(at time: Double) {
        talk?.interrupt(at: time)
        fade(at: time, why: "picked up")
    }

    /// At the end of every frame on screen, whatever it showed (the app's
    /// Director.draw). Lines faded out are stopped. A turn's line goes on
    /// only while free play shows the turn: on a frame without it (he is
    /// held, or falls as the window under him goes, or play has started
    /// again elsewhere) it fades out.
    package func settle(at time: Double) {
        tidy(nil, at: time)
        guard turnLine, time > lastShown, deck?.isPlaying == true else { return }
        talk?.interrupt(at: time)
        fade(at: time, why: "his turn is no longer on screen")
    }

    /// Sound off, or another character: everything stops and starts afresh.
    package func stop() {
        if deck?.isPlaying == true { note?("stop (sound off or another character)") }
        deck?.stop(); deck = nil
        for f in fading { f.deck.stop() }
        fading = []; checks = []
        keeping = nil; turnLine = false
        talk = nil
    }

    private func perform(_ event: GamstTalk.Event, _ m: LiveMotion?, at time: Double) {
        let turn = m?.act.map { String(format: "%@ %.2f s", $0.name, Double($0.time)) } ?? "riding"
        switch event {
        case .hush:
            fade(at: time, why: "cut short (\(turn))")
        case .say(let line):
            guard let url = GamstLines.url(line.name), let p = open(url) else {
                note?("missing \(line.name)")
                return
            }
            deck?.stop()
            p.volume = loudness
            p.prepareToPlay()
            if line.delay > 0.005 {
                p.play(atTime: p.deviceCurrentTime + line.delay)
            } else {
                p.currentTime = min(p.duration, max(0, -line.delay))
                p.play()
            }
            deck = p
            keeping = line.cue
            turnLine = line.turn
            if note != nil {
                note?(String(format: "say %@ in %.3f s (%@, %@)", line.name, line.delay,
                             line.turn ? "turn" : "on the way", turn))
                checks.append((p, line.name, time + max(0, line.delay) + 0.5, line.cue))
            }
        }
    }

    /// Fades the line playing out over a few hundredths of a second.
    private func fade(at time: Double, why: String) {
        guard let p = deck else { return }
        if p.isPlaying { note?("hush, \(why)") }
        p.setVolume(0, fadeDuration: 0.12)
        fading.append((p, time + 0.15))
        deck = nil
        keeping = nil; turnLine = false
    }

    /// Lines faded out are stopped; starts are written down.
    private func tidy(_ m: LiveMotion?, at time: Double) {
        for f in fading where time >= f.at { f.deck.stop() }
        fading.removeAll { time >= $0.at }
        for c in checks where time >= c.at {
            var text = String(format: "  %@ playing %@ at %.3f of %.2f s", c.name, c.deck.isPlaying ? "yes" : "no",
                              c.deck.currentTime, c.deck.duration)
            if let cue = c.cue, let act = m?.act {
                let due = Double(act.time) - cue - GamstTalk.lag
                text += String(format: ", %+.3f s from his turn (%@ at %.3f s)", c.deck.currentTime - due,
                               act.name, Double(act.time))
            }
            note?(text)
        }
        checks.removeAll { time >= $0.at }
    }

    private func noteTurns(_ m: LiveMotion) {
        let now = m.act.map { (name: $0.name, time: Double($0.time)) }
        if let was = shown, now == nil || now!.name != was.name || now!.time < was.time {
            note?(String(format: "turn %@ ends at %.2f s", was.name, was.time))
        }
        if let now, shown == nil || now.name != shown!.name || now.time < shown!.time {
            note?(String(format: "turn %@ begins at %.2f s", now.name, now.time))
        }
        shown = now
    }

    /// The line kept to its turn: set back (or on) to where the turn is when
    /// the two have come more than a tenth of a second apart.
    private func keepTime(_ m: LiveMotion, at time: Double) {
        guard let cue = keeping, let p = deck, let act = m.act, p.isPlaying else { return }
        let due = Double(act.time) - cue - GamstTalk.lag
        guard due > 0.05, due < p.duration - 0.15, time - lastFix > 0.6 else { return }
        let drift = p.currentTime - due
        guard abs(drift) > 0.1 else { return }
        p.currentTime = due
        lastFix = time
        note?(String(format: "kept to the turn: %.3f s %@", abs(drift), drift > 0 ? "back" : "on"))
    }
}
