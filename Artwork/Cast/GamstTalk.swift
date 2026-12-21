import CoreGraphics
import Foundation
import LoopCore

/// When 감스트 says which of his recorded lines (GamstLines), worked out
/// frame by frame from his motion. Only GamstVoice uses it: the app plays
/// what it says, and the tests and the film run the same GamstVoice on
/// players that keep count.
///
/// - A turn's lines come at their moments in it (GamstCues): the way asked
///   as he asks it, "이게 뭐야" and the twelve thumps under his fists, "뽀또
///   개 레전드" when the peach is down, "아유" on the ground. "아유 씨발",
///   as he gets up, only when rude turns are allowed (`rude`, the 설정
///   switch 거친 장난 허용). A turn's line stops if the turn is cut short.
/// - On the way: after a few seconds of riding, one of the four lines he
///   says riding (one broadcast) every twelve to twenty-two seconds,
///   shuffled, so that none comes twice running or again before the rest.
/// - One line at a time: a turn's line comes when it is due, over a line on
///   the way if one is still going; nothing on the way comes over a turn's.
///   A rattle, whose line is just one more of those he says riding, says
///   nothing if he is still saying one on the way (in the real app one
///   was cut off 0.34 s in for another).
/// - Each line of a turn once: a frame that comes late starts it that far
///   into it, to keep time; sound switched on partway through a turn gives
///   the lines still to come, at their moments, and not those gone by.
package struct GamstTalk {
    package struct Line: Equatable {
        package let name: String
        /// Seconds from now to start it or, when negative, how far into it
        /// to start it, being that late.
        package let delay: Double
        /// One of a turn's lines.
        package let turn: Bool
        /// For a turn's line that keeps time with it: when in the turn it is
        /// due. Its place in the file should then be the turn's time less
        /// this and `lag`.
        package let cue: Double?
    }
    package enum Event: Equatable {
        case say(Line)
        /// Stop the line of a turn that has been cut short.
        case hush
    }

    /// Seconds each line lasts.
    package let lengths: [String: Double]
    /// Lines are started this far ahead of their moment, to come exactly on
    /// it, and a little after it, since a frame is on screen a frame or so
    /// after it is worked out.
    static let lead = 0.12, lag = 0.03
    /// On the way: the first line after `firstAfter` seconds of riding, then
    /// one this many seconds after the last has ended (riding all along);
    /// none sooner than `afterTurn` after a turn's line or `afterGrab` after
    /// he is picked up.
    package static let firstAfter = 3.0
    package static let gap: ClosedRange<Double> = 12...22
    package static let afterTurn = 6.0, afterGrab = 5.0

    private var random: Shuffle
    private var heard: (name: String, seed: CGFloat)?
    private var presence: CGFloat = 0
    private var due: [(at: Double, line: String, keeps: Bool)] = []
    /// Whether the line going is a turn's, and when it ends.
    private var owned = false
    private(set) package var busyUntil = -Double.infinity
    /// Seconds ridden since he set off or last said something, and how long
    /// he has stood still: a real stop (a second or more) starts it again.
    private var ridden = 0.0
    private var still = 0.0
    private var nextOnTheWay = 0.0
    private var last: Double?
    private var bag: [String] = []
    /// The last drawn from the bag, which the next bag does not start with
    /// even if other lines have come between.
    private var drawn: String?
    private var thanked: String?
    private(set) package var lastSaid: String?

    package init(lengths: [String: Double], seed: UInt64 = .random(in: .min ... .max)) {
        self.lengths = lengths
        random = Shuffle(state: seed)
    }

    /// Each frame of free play.
    package mutating func listen(_ m: LiveMotion, at time: Double, rude: Bool) -> [Event] {
        var out = [Event]()
        let dt = last.map { min(0.25, max(0, time - $0)) } ?? 0
        last = time
        if let act = m.act {
            let t = Double(act.time)
            if heard?.name != act.name || heard?.seed != act.seed {
                hush(&out, at: time)
                heard = (act.name, act.seed)
                presence = act.presence
                if t < 0.6 {
                    // A rattle's line is one more of those he says riding: none
                    // over one he is still saying on the way (hush has ended
                    // any turn's, so what is still going is such a line).
                    let saying = time < busyUntil
                    due = act.name == "rattle" && saying ? [] : lines(act.name, seed: act.seed, rude: rude)
                } else if GamstCues.scripted.contains(act.name) {
                    // Already under way when sound came on: what is still to come.
                    due = lines(act.name, seed: act.seed, rude: rude).filter { $0.keeps && $0.at >= t }
                } else {
                    due = []
                }
            }
            // Cut short: it is going while there is still a good while of it left.
            let falling = act.presence < presence - 0.0005
            presence = act.presence
            if falling, act.presence < 0.6, t < Double(act.length) - 0.35 {
                due = []
                hush(&out, at: time)
            }
            while let next = due.first, t >= next.at - (next.keeps ? Self.lead : 0) {
                due.removeFirst()
                let length = lengths[next.line] ?? 2
                // A line that keeps time starts on its moment, or that far into it.
                let delay = next.keeps ? next.at - t + Self.lag : 0
                // Too late to be worth starting partway.
                guard delay > 0.25 - length else { continue }
                out.append(.say(Line(name: next.line, delay: delay, turn: true, cue: next.keeps ? next.at : nil)))
                owned = true
                busyUntil = time + delay + length
                lastSaid = next.line
                nextOnTheWay = max(nextOnTheWay, busyUntil + Self.afterTurn)
            }
            ridden = 0
        } else if heard != nil {
            heard = nil
            due = []
            // A turn's last line is over before its turn is; one still going was cut short.
            hush(&out, at: time)
        }
        onTheWay(&out, moving: m.act == nil && m.pace > 0.6 && m.air < 0.2, at: time, dt: dt)
        return out
    }

    /// Riding where there is no free play (a walk along the bottom).
    package mutating func ride(moving: Bool, at time: Double) -> [Event] {
        let dt = last.map { min(0.25, max(0, time - $0)) } ?? 0
        last = time
        var out = [Event]()
        onTheWay(&out, moving: moving, at: time, dt: dt)
        return out
    }

    private mutating func onTheWay(_ out: inout [Event], moving: Bool, at time: Double, dt: Double) {
        if moving {
            ridden += dt
            still = 0
        } else {
            still += dt
            if still >= 1 { ridden = 0 }
        }
        guard moving, ridden > Self.firstAfter, time >= nextOnTheWay, time > busyUntil + 1.5 else { return }
        let line = draw()
        out.append(.say(Line(name: line, delay: 0, turn: false, cue: nil)))
        owned = false
        busyUntil = time + (lengths[line] ?? 2)
        lastSaid = line
        ridden = 0
        nextOnTheWay = busyUntil + Self.gap.lowerBound + (Self.gap.upperBound - Self.gap.lowerBound) * random.unit()
    }

    /// He has been picked up: the player stops what he is saying, and
    /// nothing comes on the way for a few seconds.
    package mutating func interrupt(at time: Double) {
        busyUntil = min(busyUntil, time)
        owned = false
        due = []
        nextOnTheWay = max(nextOnTheWay, time + Self.afterGrab)
    }

    private mutating func hush(_ out: inout [Event], at time: Double) {
        if owned, time < busyUntil {
            out.append(.hush)
            busyUntil = time
        }
        owned = false
    }

    /// A turn's lines, in seconds of it, and whether each keeps time with
    /// it (its turn is scripted to it) or is simply said as it begins.
    private mutating func lines(_ name: String, seed: CGFloat, rude: Bool) -> [(at: Double, line: String, keeps: Bool)] {
        let ask = GamstLines.ask[0]
        switch name {
        case "ask", "askYou": return [(0, ask, false)]
        case "thanks":
            // "예, 감사드리고" more often than "오케이, 감사드리고"; not the
            // same twice running, whatever else he said between.
            var line = seed < 0.65 ? GamstLines.thanks[0] : GamstLines.thanks[1]
            if line == thanked, let other = GamstLines.thanks.first(where: { $0 != line }) { line = other }
            thanked = line
            return [(0, line, false)]
        case "rattle": return [(0, draw(), false)]
        case "dismount": return [(GamstCues.dismountLine, lastSaid == ask ? draw() : ask, true)]
        case "shotgun": return [(GamstCues.shotgunLine, GamstLines.shotgun, true)]
        case "peach": return [(GamstCues.peachLine, GamstLines.ppotto, true)]
        case "crash":
            var lines = [(GamstCues.crashGroan, GamstLines.fall.groan, true)]
            if rude { lines.append((GamstCues.crashSwear, GamstLines.fall.swear, true)) }
            return lines
        default: return []
        }
    }

    /// The next of his lines on the way, from a shuffled bag of them.
    private mutating func draw() -> String {
        if bag.isEmpty {
            bag = GamstLines.ride
            for i in stride(from: bag.count - 1, to: 0, by: -1) {
                let j = Int(random.unit() * Double(i + 1))
                bag.swapAt(i, min(i, j))
            }
            // The bag is drawn from its end: not the one drawn last first.
            if bag.count > 1, bag.last == drawn { bag.swapAt(0, bag.count - 1) }
        }
        drawn = bag.removeLast()
        return drawn!
    }

    /// Numbers of its own (SplitMix64), so that a seed says everything.
    private struct Shuffle {
        var state: UInt64
        mutating func unit() -> Double {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            z ^= z >> 31
            return Double(z >> 11) / Double(1 << 53)
        }
    }
}
