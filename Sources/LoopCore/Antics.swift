import CoreGraphics
import Foundation

/// A turn a character does for its own amusement when there is a moment to
/// spare: a ball thrown up and caught, a few dance steps, a paw washed.
/// The simulation decides when there is time and room for one. How it looks
/// is the artwork's business (Artwork/Cast), which is told which turn this
/// is and how far along. Each character's list is in Antics/<Name>.swift.
package struct Antic: Sendable, Equatable {
    package enum Occasion: Sendable, Equatable {
        /// With nothing better to do.
        case idle
        /// In answer to the player, who has just touched or teased it.
        case poked
    }
    /// Unique within one character. The artwork switches on it.
    package let name: String
    /// What the status line says meanwhile, such as "공을 던져 받는 중".
    package let title: String
    /// How long one lasts. Each time is drawn from this range.
    package var seconds: ClosedRange<Double>
    /// How often, next to the others of the same occasion.
    package var weight: CGFloat
    package var occasion: Occasion
    /// Done sitting down: the rig lowers the body onto the edge first.
    package var seated: Bool
    /// The body turns to the screen for it, away from where it was going.
    package var facesViewer: Bool
    /// The width of foothold it needs, in body lengths. The body is put in
    /// the middle of that much, walking a few steps if it has to.
    package var room: CGFloat
    /// How far above the soles it reaches, in body lengths. It is not
    /// begun closer than this under the top of the screen.
    package var headroom: CGFloat
    /// Only when the body's energy is within this: a yawn belongs to a
    /// tired body and a somersault to a fresh one.
    package var energy: ClosedRange<CGFloat>
    /// Rude. Only when the player has switched that on, and never for a
    /// child of their own.
    package var cheeky: Bool
    /// How far the turn is drawn ahead of the feet and behind them, in body
    /// lengths, when that is not the same both ways (감스트 goes over his
    /// handlebar ahead and leaves the scooter behind). It is then only done
    /// where the foothold has that much clear on each side the way it faces,
    /// riding there first if need be (`placement`).
    package var reach: Reach?

    package struct Reach: Sendable, Equatable {
        package var ahead: CGFloat
        package var behind: CGFloat
        package init(ahead: CGFloat, behind: CGFloat) { self.ahead = ahead; self.behind = behind }
    }

    package init(
        _ name: String, title: String, seconds: ClosedRange<Double>, weight: CGFloat = 1,
        occasion: Occasion = .idle, seated: Bool = false, facesViewer: Bool = false, room: CGFloat = 0.6,
        headroom: CGFloat = 1.15, energy: ClosedRange<CGFloat> = 0.25...1, cheeky: Bool = false, reach: Reach? = nil
    ) {
        self.name = name; self.title = title; self.seconds = seconds; self.weight = weight
        self.occasion = occasion; self.seated = seated; self.facesViewer = facesViewer
        self.room = room; self.headroom = headroom; self.energy = energy; self.cheeky = cheeky
        self.reach = reach
    }

    /// Where on a foothold a turn with `reach` can be done facing one way:
    /// the stretch of it with that much clear ahead and behind.
    package func stretch(on base: Foothold, facing: CGFloat, height: CGFloat) -> ClosedRange<CGFloat>? {
        guard let reach else { return base.low...base.high }
        let low = base.low + (facing > 0 ? reach.behind : reach.ahead) * height
        let high = base.high - (facing > 0 ? reach.ahead : reach.behind) * height
        return low <= high ? low...high : nil
    }

    package enum Placement: Equatable {
        /// Where the body stands, the way it faces.
        case here
        /// Ridden (walked) to there, facing the way it went.
        case go(CGFloat)
        /// Not on this foothold.
        case nowhere
    }

    /// Whether the turn can be done where the body stands and faces or, if
    /// not, the nearest place it can get to on the same foothold and face
    /// the way it went there, a little way inside the stretch so that it
    /// still fits if it stops a little short or runs a little on.
    package func placement(at x: CGFloat, facing: CGFloat, on base: Foothold, height: CGFloat) -> Placement {
        if let here = stretch(on: base, facing: facing, height: height), here.contains(x) { return .here }
        var best: CGFloat?
        for side: CGFloat in [1, -1] {
            guard let room = stretch(on: base, facing: side, height: height) else { continue }
            let inside = min(0.25 * height, (room.upperBound - room.lowerBound) / 2)
            // Far enough the way it is to face for it to turn round on the way.
            let spot = side > 0 ? max(x + 0.3 * height, room.lowerBound + inside)
                : min(x - 0.3 * height, room.upperBound - inside)
            guard spot >= room.lowerBound, spot <= room.upperBound else { continue }
            if best.map({ abs(spot - x) < abs($0 - x) }) ?? true { best = spot }
        }
        return best.map { .go($0) } ?? .nowhere
    }
}

/// What one character knows how to do, and how often it feels like it.
package struct Repertoire: Sendable {
    package var antics: [Antic]
    /// The chance, out of one, of a turn when there is a moment for one.
    package var eagerness: CGFloat
    /// Seconds of ordinary play between one turn and the next.
    package var lull: ClosedRange<Double>
    /// The chance, out of one, of answering a poke with a turn.
    package var answers: CGFloat

    package init(
        _ antics: [Antic] = [], eagerness: CGFloat = 0.6, lull: ClosedRange<Double> = 7...15, answers: CGFloat = 0.7
    ) {
        self.antics = antics; self.eagerness = eagerness; self.lull = lull; self.answers = answers
    }

    package static func of(_ actor: DesktopActor, stage: Stage = .adult) -> Repertoire {
        switch actor {
        case .original: .original(stage)
        case .tabby: .tabby
        case .tuxedo: .tuxedo
        case .siamese: .siamese
        case .corgi: .corgi
        case .fox: .fox
        case .rabbit: .rabbit
        case .panda: .panda
        case .raccoon: .raccoon
        case .football: .football
        case .soccer: .soccer
        case .silk: .silk
        case .jet: .jet
        case .astronaut: .astronaut
        case .robot: .robot
        case .knight: .knight
        case .ninja: .ninja
        case .firefighter: .firefighter
        case .penguin: .penguin
        case .chick: .chick
        case .mallard: .mallard
        case .owl: .owl
        case .parrot: .parrot
        case .puffin: .puffin
        case .gamst: .gamst
        }
    }
}

/// The turn in progress, as the skeleton is told about it.
package struct Act: Sendable, Equatable {
    /// Which entry of the character's repertoire, and its name.
    package var index: Int
    package var name: String
    /// Seconds since it began, and how many it lasts.
    package var time: CGFloat
    package var length: CGFloat
    /// From 0 up to 1, fixed for this one performance: for doing the same
    /// turn a little differently each time.
    package var seed: CGFloat
    /// From 0 to 1: how much of the body the turn has. It rises as the turn
    /// begins and falls away when it ends or is interrupted, so that no
    /// pose is ever cut to.
    package var presence: CGFloat
    package var progress: CGFloat { length > 0 ? min(1, max(0, time / length)) : 1 }

    package init(index: Int, name: String, time: CGFloat = 0, length: CGFloat, seed: CGFloat = 0, presence: CGFloat = 1)
    {
        self.index = index; self.name = name; self.time = time; self.length = length
        self.seed = seed; self.presence = presence
    }
}
