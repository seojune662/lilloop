import CoreGraphics
import Foundation

extension DesktopActor {
    /// Kicks off a wall into a backward somersault. Only the rigs that
    /// draw a turn of the whole body (`LiveMotion.tumble`) are listed.
    var flipsOffWalls: Bool { self == .football || self == .silk }
}

/// The ways off a divider other than sliding all the way back down it: a
/// back tuck off the line onto something behind, a jump to a window top, a
/// ledge or the floor, a pull-up onto an edge level with the hands, or a
/// leap across to the next divider behind. Each one is planned from where
/// the body hangs, as an ordinary flight under the same gravity as every
/// other jump. PlaySimulation flies it and lands it like any other.
///
/// A class, so that the simulation carries a pointer to the plan and not
/// the plan itself: a debug build copies the simulation a great many times
/// a step, on the small stack of a test thread.
final class PoleDismount: Sendable {
    enum Move: Sendable, Equatable { case backTuck, leap, mantle, transfer }
    let move: Move
    /// Where the feet come down. Nil on the way to another divider.
    let edge: Foothold?
    /// The landing, or where the feet are as the hands take the next line.
    let end: CGPoint
    /// At the push. Zero for a pull-up, which the arms do.
    let velocity: CGPoint
    /// Seconds from the push to the landing or the catch.
    let flight: CGFloat
    /// Which way the body faces in the air: still to the wall in a back
    /// tuck, the way it goes otherwise. For a transfer, also the side the
    /// next line is taken from.
    let face: CGFloat
    /// The divider to take next.
    let line: PlayPole?
    let score: CGFloat

    init(
        move: Move, edge: Foothold?, end: CGPoint, velocity: CGPoint, flight: CGFloat, face: CGFloat,
        line: PlayPole?, score: CGFloat
    ) {
        self.move = move; self.edge = edge; self.end = end; self.velocity = velocity
        self.flight = flight; self.face = face; self.line = line; self.score = score
    }

    /// The same move to the same place, in a world that may have moved.
    func same(as other: PoleDismount, scale h: CGFloat) -> Bool {
        guard move == other.move else { return false }
        if let a = line, let b = other.line {
            return a.source == b.source && a.number == b.number && abs(a.x - b.x) < 0.3 * h
        }
        return edge?.id == other.edge?.id && edge?.isFloor == other.edge?.isFloor
    }

    var gatherTitle: String {
        switch move {
        case .backTuck: "뒤로 넘어갈 곳을 보는 중"
        case .leap: "건너뛸 곳을 보는 중"
        case .mantle: "위로 올라설 곳을 잡는 중"
        case .transfer: "옆 세로선으로 건너갈 채비를 하는 중"
        }
    }

    var flightTitle: String {
        switch move {
        case .backTuck: "벽을 차고 뒤로 공중제비를 도는 중"
        case .leap: edge?.isFloor == false ? "다른 곳으로 건너뛰는 중" : "벽에서 뛰어내리는 중"
        case .mantle: "위로 올라서는 중"
        case .transfer: "옆 세로선으로 건너가는 중"
        }
    }

    /// Every way off from where the body hangs on `ride`. `top`: at the
    /// top of the line, where the hands can also go over it, onto an edge
    /// beside them or across to the next line. Part-way down a slide only
    /// the ways off backwards are open.
    static func options(
        from foot: CGPoint, ride: PoleRide, in world: Playfield, body: Ability, height: CGFloat,
        reach: CGFloat, flips: Bool, top: Bool
    ) -> [PoleDismount] {
        let h = world.scale, g = h * body.gravity
        let side = ride.side, back = -side
        let line = ride.line
        // The crown of the flight stays a body clear of the top of the screen.
        let ceiling = world.top - height * 1.04
        let hands = foot.y + reach * h
        let overTop = line.rect.maxY - hands < 0.12 * h
        var found: [PoleDismount] = []

        /// Up by `rise` above the feet, then down onto `q`.
        func arc(to q: CGPoint, rise: CGFloat) -> (v: CGPoint, t: CGFloat)? {
            let apex = foot.y + rise
            guard rise > 0, apex <= ceiling, apex >= q.y + 0.04 * h else { return nil }
            let up = sqrt(2 * g * rise)
            let t = up / g + sqrt(2 * (apex - q.y) / g)
            return (CGPoint(x: (q.x - foot.x) / t, y: up), t)
        }
        /// The lowest rise in `rises` that keeps the push within `speed`
        /// and the flight at least `least` seconds long.
        func solve(to q: CGPoint, rises: ClosedRange<CGFloat>, speed: CGFloat, least: CGFloat)
            -> (v: CGPoint, t: CGFloat)?
        {
            var r = rises.lowerBound
            while r <= rises.upperBound + 0.0001 {
                if let a = arc(to: q, rise: r), abs(a.v.x) <= speed, a.t >= least { return a }
                r += 0.05 * h
            }
            return nil
        }

        for edge in world.rails {
            let drop = foot.y - edge.y
            // A back tuck: a kick off the wall, up, over backwards and
            // down onto the feet, still facing the wall.
            if flips, drop >= -0.25 * h, drop <= 3.2 * h {
                let x = edge.nearest(foot.x + back * 1.3 * h)
                let gap = (x - foot.x) * back
                if gap >= 0.6 * h, gap <= 2.7 * h,
                    let a = solve(to: edge.point(x), rises: 0.45 * h...1.0 * h, speed: 2.7 * h, least: 0.5)
                {
                    found.append(
                        PoleDismount(
                            move: .backTuck, edge: edge, end: edge.point(x), velocity: a.v, flight: a.t, face: side,
                            line: nil, score: (edge.isFloor ? 1.6 : 3) - 0.2 * max(0, drop) / h))
                }
            }
            // A jump, turned the way it goes: back from the wall, or over
            // the top of the line when the hands are at its end.
            for way in overTop && top ? [back, side] : [back] {
                let above = -drop
                guard drop <= (edge.isFloor ? 2.3 : 3) * h, above <= (body.jump - 0.3) * h else { continue }
                let x = edge.nearest(foot.x + way * 1.1 * h)
                let gap = (x - foot.x) * way
                guard gap >= 0.5 * h, gap <= 2.9 * h, way == back || (x - line.x) * way >= 0.4 * h else { continue }
                var low = max(0.2 * h, above + 0.22 * h)
                // Over the top, the hips go over the end of the line.
                if way == side { low = max(low, line.rect.maxY - 0.45 * h - foot.y) }
                guard low <= body.jump * h,
                    let a = solve(
                        to: edge.point(x), rises: low...body.jump * h, speed: min(2.8, body.run) * h, least: 0.3)
                else { continue }
                found.append(
                    PoleDismount(
                        move: .leap, edge: edge, end: edge.point(x), velocity: a.v, flight: a.t, face: way,
                        line: nil, score: (edge.isFloor ? 0.5 : 2.6) - 0.15 * max(0, drop) / h))
            }
            // An edge level with the hands, on the far side of the line:
            // hands onto it, and up and over as onto the top of a box.
            if top, !edge.isFloor, -drop >= 0.35 * h, -drop <= (reach + 0.28) * h, edge.headroom > 0.6 * h {
                let x = edge.nearest(line.x + side * 0.34 * h)
                let past = (x - line.x) * side
                if past >= 0.05 * h, past <= 0.9 * h {
                    found.append(
                        PoleDismount(
                            move: .mantle, edge: edge, end: edge.point(x), velocity: .zero, flight: 0, face: side,
                            line: nil, score: 3.2))
                }
            }
        }
        // The next divider behind, within a leap: turn, push off this one
        // and take that one with both hands.
        guard top else { return found }
        for other in world.poles {
            let gap = (other.x - line.x) * back
            guard gap >= 0.75 * h, gap <= 2.3 * h,
                let (low, high) = PoleRide.limits(other, in: world, reach: reach)
            else { continue }
            let x = other.x - back * 0.245 * h
            let wanted = foot.y - 0.15 * h
            let y = min(high, max(low, wanted))
            guard abs(y - wanted) < 0.35 * h, world.ground.contains(x),
                let a = solve(to: CGPoint(x: x, y: y), rises: 0.25 * h...0.7 * h, speed: 2.6 * h, least: 0.25)
            else { continue }
            found.append(
                PoleDismount(
                    move: .transfer, edge: nil, end: CGPoint(x: x, y: y), velocity: a.v, flight: a.t, face: back,
                    line: other, score: 2.4))
        }
        return found
    }
}
