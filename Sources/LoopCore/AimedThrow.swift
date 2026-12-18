import CoreGraphics
import Foundation

/// A pass the player aims by hand: the pointer rests on the football player,
/// a dotted line shows where the ball would go, a drag moves that line and
/// letting go throws it. The simulation holds the body still, works out the
/// throw and owns the ball (PlaySimulation.swift, at the end); how the body
/// looks while it does is the artwork's business (Artwork/Cast/Football.swift).

/// What the skeleton is told about such a pass.
package struct PassPose: Sendable, Equatable {
    /// How far the arm is drawn back, from a short toss (0) to all it has (1).
    package var draw: CGFloat
    /// The angle the ball leaves at above level, the way the body faces. Radians.
    package var loft: CGFloat
    /// Seconds since the arm started forward. Zero while it is still held back.
    package var clock: CGFloat
    /// From 0 to 1: how much of the body the pass has. It rises as the ball
    /// comes up and falls away after the follow-through, so no pose is cut to.
    package var presence: CGFloat
    /// Where the ball leaves the hand: ahead of the soles and above them,
    /// in body lengths. The hand is there at `releaseAt`.
    package var release: CGPoint
    var rate: CGFloat = 0

    /// From the arm starting forward to the ball leaving the hand, and to
    /// the body being its own again, in seconds.
    package static let releaseAt: CGFloat = 0.2
    package static let recover: CGFloat = 0.66

    package init(draw: CGFloat, loft: CGFloat, clock: CGFloat = 0, presence: CGFloat = 1, release: CGPoint? = nil) {
        self.draw = draw; self.loft = loft; self.clock = clock; self.presence = presence
        self.release = release ?? Self.release(loft: loft)
    }

    /// A flat pass leaves the hand further ahead, a high one further up.
    package static func release(loft: CGFloat) -> CGPoint {
        let a = min(1.45, max(-0.5, loft))
        return CGPoint(x: 0.2 + 0.085 * cos(a), y: 0.935 + 0.085 * sin(a))
    }

    func blended(toward b: Self, by f: CGFloat) -> Self {
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + f * (b - a) }
        var out = self
        out.draw = mix(draw, b.draw)
        out.loft = mix(loft, b.loft)
        out.clock = mix(clock, b.clock)
        out.presence = mix(presence, b.presence)
        out.release = release.interpolate(to: b.release, amount: f)
        out.rate = mix(rate, b.rate)
        return out
    }
}

/// The pass as it left the hand, kept with the ball for the follow-through.
struct HandThrow: Sendable {
    /// When the arm started forward.
    var began: Double
    var loft: CGFloat
    var draw: CGFloat
}

/// The pass while the player still has hold of it.
struct AimHold: Sendable {
    /// Which way the body is turned for it: 1 to the right.
    var side: CGFloat
    /// What the ball would leave with, in points a second. It follows the
    /// pointer a little behind, so the dotted line glides.
    var velocity: CGPoint
    /// Where the player points, in desktop points. Nil before they have
    /// dragged anywhere: a pass of its own choosing, the way it faces.
    var pointed: CGPoint?
    /// When the arm started forward. Nil while still aiming.
    var thrown: Double?
}

package enum AimedThrow {
    /// The hardest and the softest it throws, in body lengths a second.
    static let fastest: CGFloat = 10
    static let slowest: CGFloat = 2.6
    /// What a loose ball falls at. See `LooseBall.move`.
    static let gravity: CGFloat = 9.8
    /// Half the width of the ball he carries, in body lengths, so that it
    /// is the same size in the air as it was in his hand.
    static let ballRadius: CGFloat = 0.0495

    /// The pass it offers before the player has pointed anywhere.
    static func ready(side: CGFloat, scale h: CGFloat) -> CGPoint {
        CGPoint(x: side * 4.7 * h, y: 3.5 * h)
    }

    /// How far the arm comes back for a ball that leaves this fast.
    static func draw(for velocity: CGPoint, scale h: CGFloat) -> CGFloat {
        let speed = hypot(velocity.x, velocity.y) / max(1, h)
        return min(1, max(0, (speed - slowest) / (fastest - slowest)))
    }

    /// The angle a ball with this velocity leaves at, above level.
    static func loft(of velocity: CGPoint) -> CGFloat {
        atan2(velocity.y, max(0.0001, abs(velocity.x)))
    }

    /// What the ball has to leave `start` with to pass through `target`.
    /// A near point gets a quick flat ball and a far one a longer, higher
    /// one, as a passer would throw them. A point that is out of range gets
    /// the hardest throw toward it, and the ball comes down short.
    static func velocity(from start: CGPoint, to target: CGPoint, scale h: CGFloat) -> CGPoint {
        let g = gravity * h
        let dx = target.x - start.x, dy = target.y - start.y
        func launch(_ part: CGFloat) -> CGPoint {
            let x = dx * part, y = dy * part
            let t = min(1.3, max(0.3, 0.3 + 0.085 * hypot(x, y) / h))
            return CGPoint(x: x / t, y: y / t + 0.5 * g * t)
        }
        func speed(_ v: CGPoint) -> CGFloat { hypot(v.x, v.y) }
        var v = launch(1)
        if speed(v) > fastest * h {
            // The furthest point along the way to it that can be reached.
            var low: CGFloat = 0, high: CGFloat = 1
            for _ in 0..<18 {
                let mid = 0.5 * (low + high)
                if speed(launch(mid)) > fastest * h { high = mid } else { low = mid }
            }
            v = launch(low)
        }
        let s = speed(v)
        if s < slowest * h, s > 0.0001 {
            v = CGPoint(x: v.x * slowest * h / s, y: v.y * slowest * h / s)
        }
        return v
    }

    /// The dotted line: where a ball thrown like this goes until it first
    /// comes down on something, bouncing off whatever stands in its way.
    package struct Trajectory: Sendable, Equatable {
        /// Evenly spaced along the flight, in desktop points.
        package var dots: [CGPoint]
        /// Where it first comes down, when that is within sight.
        package var landing: CGPoint?
    }

    /// `gap`: how far apart the dots are, in points. `phase`: from 0 to 1,
    /// how far the first of them is along its gap; raising it steadily
    /// makes the line run toward where the ball goes.
    static func trajectory(
        of ball: LooseBall, in world: Playfield, gap: CGFloat, phase: CGFloat = 0, seconds: CGFloat = 2.6
    ) -> Trajectory {
        var ball = ball
        var out = Trajectory(dots: [], landing: nil)
        let dt = CGFloat(PlaySimulation.step)
        let gap = max(2, gap)
        var next = gap * min(1, max(0, phase))
        var travelled: CGFloat = 0
        var time: CGFloat = 0
        while time < seconds, out.dots.count < 160 {
            let before = ball.center, falling = ball.speed.y - gravity * world.scale * dt < 0
            ball.move(dt, in: world)
            time += dt
            let step = before.distance(to: ball.center)
            // A step that ends on something is cut short at it.
            while step > 0.0001, travelled + step >= next {
                out.dots.append(before.interpolate(to: ball.center, amount: (next - travelled) / step))
                next += gap
            }
            travelled += step
            if let floor = ball.floored {
                out.landing = CGPoint(x: ball.center.x, y: floor)
                break
            }
            if !ball.oval, falling, ball.speed.y >= 0 {
                out.landing = CGPoint(x: ball.center.x, y: ball.center.y - ball.radius)
                break
            }
        }
        return out
    }
}
