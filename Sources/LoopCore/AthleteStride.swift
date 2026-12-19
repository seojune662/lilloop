import CoreGraphics

/// How far the football and soccer players travel in one full gait cycle
/// (two steps), walking or running. Motion capture (CMU Graphics Lab Motion
/// Capture Database, mocap.cs.cmu.edu; see Artwork/AthleteGait.swift) gives
/// one straight line for both gaits, from a slow walk to a fast run:
/// 0.86 + 0.52·v leg lengths, with v in leg lengths a second. That is about
/// 110 steps a minute at a walk and 180 at a run.
///
/// The motor advances the cycle with it and the rig plants the feet with
/// it, at the same smoothed speed (`LiveMotion.speed`), so that a planted
/// boot neither slides nor skates. Nobody else should keep a stride law
/// for these two.
package enum AthleteStride {
    /// Hip to ankle, thigh and shank, in body heights: the rig's landmarks
    /// for each player (Biped.Study and SoccerCast.tune).
    package static func leg(_ actor: DesktopActor) -> CGFloat? {
        switch actor {
        case .football: 0.464
        case .soccer: 0.447
        default: nil
        }
    }

    /// Body heights per cycle at `speed` body heights a second, or nil for
    /// everyone else.
    package static func cycle(_ actor: DesktopActor, speed: CGFloat) -> CGFloat? {
        guard let leg = leg(actor) else { return nil }
        return 0.86 * leg + 0.52 * max(0, speed)
    }

    /// The four captured gaits' speeds (leg lengths a second), the share of
    /// a cycle each foot is down in them, and where the flat foot is at
    /// mid-stance (leg lengths ahead of the body): walk, brisk walk, jog,
    /// run. The same as in AthleteGaitCaptured.swift (AthleteGaitFilmTests
    /// checks).
    package static let canons: [(speed: CGFloat, duty: CGFloat, footprint: CGFloat)] = [
        (1.393, 0.6511, -0.09348), (1.979, 0.5977, -0.1032), (3.363, 0.3525, -0.2657), (4.042, 0.3356, -0.2778),
    ]

    /// How much of each captured gait there is in the one at `v` leg lengths
    /// a second, and how far it has gone from walking to running.
    package static func blend(legSpeed v: CGFloat) -> (weights: [CGFloat], running: CGFloat) {
        func sat(_ x: CGFloat) -> CGFloat { min(1, max(0, x)) }
        let t = sat((v - 2.15) / 0.5)
        let running = t * t * (3 - 2 * t)
        let brisk = sat((v - canons[0].speed) / (canons[1].speed - canons[0].speed))
        let fast = min(1.8, max(0, (v - canons[2].speed) / (canons[3].speed - canons[2].speed)))
        return ([(1 - running) * (1 - brisk), (1 - running) * brisk, running * (1 - fast), running * fast], running)
    }

    /// The share of a cycle each foot is down at `speed` body heights a
    /// second. Past the fastest capture the planted foot still sweeps about
    /// one leg length under the body, so it is down for less of the cycle.
    package static func duty(_ actor: DesktopActor, speed: CGFloat) -> CGFloat? {
        guard let leg = leg(actor) else { return nil }
        let v = max(0, speed) / leg
        let (w, running) = blend(legSpeed: v)
        var share = zip(canons, w).reduce(0) { $0 + $1.0.duty * $1.1 }
        if v > canons[3].speed {
            let sweep = canons[3].duty * (0.86 + 0.52 * canons[3].speed)
            share += (sweep / (0.86 + 0.52 * v) - share) * running
        }
        return share
    }

    /// Where the flat foot meets the ground at `speed`, body heights ahead
    /// of the point under the body; or, `leaving`, where it comes up.
    package static func landing(_ actor: DesktopActor, speed: CGFloat, leaving: Bool = false) -> CGFloat? {
        guard let leg = leg(actor), let cycle = cycle(actor, speed: speed), let duty = duty(actor, speed: speed)
        else { return nil }
        let w = blend(legSpeed: max(0, speed) / leg).weights
        return zip(canons, w).reduce(0) { $0 + $1.0.footprint * $1.1 } * leg + cycle * duty / 2 * (leaving ? -1 : 1)
    }

    /// Standing, each foot is this far ahead of the middle (the near one)
    /// or behind it (the far one), times `LiveMotion.stance`: the rig's
    /// own standing feet (Biped).
    package static let apart: CGFloat = 0.068

    /// Where one of the two players' feet last went down, kept by the motor
    /// so that the rig can leave a planted boot where it is while the body
    /// speeds up, slows down or changes gait over it, and closes up its
    /// stance with a short step once it stands. Phases are the foot's own:
    /// the cycle (`LiveMotion.stride`), plus a half for the far foot.
    package struct Plant: Sendable, Equatable {
        /// The phase at which it went down.
        package var down: CGFloat
        /// `LiveMotion.travel` then, and where the flat foot was, body
        /// heights ahead of the point under the body.
        package var at, spot: CGFloat
        /// The phase at which it came up again, once it has.
        package var rose: CGFloat?
        /// Walking backward the cycle runs back: a foot comes up at `down`
        /// and goes down again at `rose`, so the place kept is the one its
        /// swing goes back to rather than the one it left.
        package var backward = false
        /// A step to close up the stance, standing: from where it was to
        /// `spot`, `step` of the way (0...1).
        package var from: CGFloat?
        package var step: CGFloat = 0
        /// How much the rig keeps the foot here rather than where the gait
        /// alone would put it: it lets go over a few hundredths of a second
        /// when the body leaves the ground or takes hold of something.
        package var hold: CGFloat = 1

        /// Where the flat foot is now (body heights ahead of the point under
        /// the body) when the body has gone to `travel`.
        package func place(travel: CGFloat) -> CGFloat {
            var x = spot
            if let from {
                let t = min(1, max(0, step))
                x = from + (spot - from) * t * t * (3 - 2 * t)
            }
            return x - (travel - at)
        }
    }
}
