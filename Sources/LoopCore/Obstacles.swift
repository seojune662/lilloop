import CoreGraphics
import Foundation

/// The run-up ends at takeoff. The airborne part either clears the obstacle,
/// lands on a low broad step or ends with the hands fixed at its top corner.
package struct ObstacleRoute: Equatable, Sendable {
    package let obstacle: Perch
    package let direction: CGFloat
    package let takeoff: CGPoint
    package let end: CGPoint
    package let landing: Perch?
    package let vault: Bool
    package let corner: CGPoint
    fileprivate let flightEnd: CGPoint
    /// The excursion above the straight chord at mid-flight.
    package let lift: CGFloat

    package func point(_ t: CGFloat) -> CGPoint {
        guard t > 0 else { return takeoff }
        guard t < 1 else { return flightEnd }
        var p = takeoff.interpolate(to: flightEnd, amount: t)
        p.y += 4 * lift * t * (1 - t)
        return p
    }

    /// Wings lift the feet to the lip rather than leaving a body
    /// suspended below it. The horizontal correction builds late so
    /// that the toes clear the side of the obstacle on the way up.
    package func point(_ t: CGFloat, for actor: DesktopActor) -> CGPoint {
        guard actor.isBird, !vault else { return point(t) }
        let u = min(1, max(0, t))
        var p = point(u)
        p.y += (corner.y - flightEnd.y) * u * (2 - u)
        p.x += (corner.x - flightEnd.x) * u * u
        return p
    }

    private var apex: CGFloat {
        min(1, max(0, 0.5 + (flightEnd.y - takeoff.y) / (8 * lift)))
    }

    fileprivate var highestFoot: CGFloat { max(end.y, point(apex).y) }

    /// Sweep a body through the whole move, independent of display cadence.
    /// Over any horizontal interval a parabola is lowest at an endpoint and
    /// highest at either an endpoint or its vertex. Even thin rules count.
    fileprivate func crosses(_ r: CGRect, from foot: CGPoint, height h: CGFloat) -> Bool {
        guard r.maxY > foot.y + 0.01 else { return false }
        let radius = h * 0.20
        func occupied(_ a: CGPoint, _ b: CGPoint) -> CGRect {
            CGRect(
                x: min(a.x, b.x) - radius, y: min(a.y, b.y), width: abs(a.x - b.x) + 2 * radius,
                height: abs(a.y - b.y) + 1.03 * h)
        }
        if r.intersects(occupied(foot, takeoff)) || r.intersects(occupied(flightEnd, end)) { return true }
        let length = abs(flightEnd.x - takeoff.x)
        guard length > 0.001 else { return false }
        let center = (r.midX - takeoff.x) * direction
        let half = r.width / 2 + radius
        let a = max(0, (center - half) / length), b = min(1, (center + half) / length)
        guard a <= b else { return false }
        let bottom = min(point(a).y, point(b).y)
        let top = point(max(a, min(b, apex))).y + 1.03 * h
        return bottom < r.maxY && top > r.minY
    }
}

package extension Terrain {
    /// Only nearby, raised geometry can behave as a wall. In particular,
    /// ignore the window or pane surrounding the actor and tall backdrops.
    private func forEachFace(
        from foot: CGPoint, height h: CGFloat, direction: CGFloat, range: CGFloat,
        _ visit: (CGRect, Landmarks, VisibleObject.Kind?, CGFloat, CGFloat) -> Void
    ) {
        func face(_ r: CGRect, in map: Landmarks, detail: VisibleObject.Kind? = nil) {
            let edge = direction > 0 ? r.minX : r.maxX
            let gap = (edge - foot.x) * direction
            let rise = r.maxY - foot.y
            guard r.size.width > 0, r.size.height > 0, gap >= 0, gap <= range, rise > 2, rise <= h * 2,
                r.minY < foot.y + h * 1.15, map.window.insetBy(dx: -1, dy: -1).contains(r)
            else { return }
            visit(r, map, detail, edge, gap)
        }
        for map in maps {
            face(map.window, in: map)
            for box in map.boxes { face(box, in: map) }
            for item in map.elements where item.usable { face(item.rect, in: map, detail: item.kind) }
        }
    }

    /// When a jump is unavailable, leave enough room for the next footfall
    /// before the first exposed side. A hidden face or a shelf high enough
    /// to walk underneath does not stop movement.
    func walkLimit(from foot: CGPoint, support: Perch?, direction: CGFloat, range: CGFloat) -> CGFloat {
        guard direction == 1 || direction == -1, range.isFinite, range > 0, field.visible.contains(foot) else {
            return 0
        }
        let h = support?.height(in: field) ?? field.height
        let margin = 0.36 * h
        var limit = range
        forEachFace(from: foot, height: h, direction: direction, range: range + margin) { r, map, detail, edge, gap in
            guard detail != nil || (r.width >= max(45, field.height * 0.48) && r.height >= 18) else { return }
            let low = max(r.minY, foot.y), high = min(r.maxY, foot.y + h)
            guard high > low else { return }
            let contact = CGPoint(x: edge + direction, y: (low + high) / 2)
            guard !map.covers.contains(where: { $0.contains(contact) }) else { return }
            limit = min(limit, max(0, gap - margin))
        }
        return limit
    }

    /// Find the closest visible side in the requested direction. The start
    /// must be a real contact and the approach must remain on that support.
    func obstacle(
        from foot: CGPoint, support: Perch?, direction: CGFloat, range: CGFloat, extraLandingRoom: Bool = false
    ) -> ObstacleRoute? {
        guard direction == 1 || direction == -1, range.isFinite, range > 0, field.visible.contains(foot) else {
            return nil
        }
        if let support {
            guard let current = follow(support), current.frame == support.frame, current.foot.distance(to: foot) < 0.01
            else { return nil }
        } else if abs(foot.y - floor) > 0.01 || foot.x < field.limits.minX || foot.x > field.limits.maxX {
            return nil
        }
        let h = support?.height(in: field) ?? field.height
        var nearest: (seat: Perch, map: Landmarks, edge: CGFloat, gap: CGFloat)?
        forEachFace(from: foot, height: h, direction: direction, range: range) { r, map, detail, edge, gap in
            guard gap > h * 0.20, gap < (nearest?.gap ?? .infinity) else { return }
            let size = field.supportHeight(r, detail: detail)
            let x = edge + direction * min(size * 0.32, r.width * 0.5)
            guard let seat = field.perch(on: r, in: map, x: x, detail: detail), abs(seat.foot.x - x) < 0.01 else {
                return
            }
            let grip = CGRect(x: edge - 3, y: r.maxY - 3, width: 6, height: 6)
            guard field.visible.contains(grip), !map.covers.contains(where: { $0.intersects(grip) }),
                !map.blocked.contains(where: { $0.intersects(grip) })
            else { return }
            nearest = (seat, map, edge, gap)
        }
        guard let (seat, map, edge, gap) = nearest else { return nil }
        let corner = CGPoint(x: edge, y: seat.foot.y)
        let rise = corner.y - foot.y
        let size = seat.height(in: field)
        let body = max(h, size)
        let width = seat.frame.width
        let hurdle = rise <= 0.75 * h && width <= 1.25 * h
        let walk = max(0, gap - (hurdle ? 0.94 : 0.82) * body)
        var takeoff = CGPoint(x: foot.x + direction * walk, y: foot.y)
        var baseMap: Landmarks?
        if let support {
            guard let base = maps.first(where: { $0.source == support.source && $0.number == support.number }),
                let departure = field.perch(on: support.frame, in: base, x: takeoff.x, detail: support.detail)
            else { return nil }
            baseMap = base
            let distance = departure.foot.x - foot.x
            if abs(distance) > 0.001 && step(from: support, by: distance) == nil { return nil }
            takeoff = departure.foot
        }
        let lead = (edge - takeoff.x) * direction
        guard lead > 0.20 * body, lead <= 1.7 * h else { return nil }

        func clear(_ route: ObstacleRoute) -> Bool {
            func blocks(_ r: CGRect) -> Bool { route.crosses(r, from: foot, height: body) }
            guard route.highestFoot + body * 1.03 <= field.visible.maxY - 4 else { return false }
            if map.covers.contains(where: blocks) { return false }
            // The enclosing window and backing panels form the background.
            // Other controls and ledges can still interrupt the arc.
            func solid(_ r: CGRect) -> Bool {
                !r.contains(seat.frame) && !seat.frame.contains(r) && blocks(r)
            }
            for pane in maps {
                if pane.window != map.window && pane.window != baseMap?.window {
                    if !pane.window.contains(foot) && solid(pane.window) { return false }
                    continue
                }
                if pane.boxes.contains(where: solid) || pane.elements.contains(where: { solid($0.rect) })
                    || pane.buttons.contains(where: solid) || pane.blocked.contains(where: blocks)
                {
                    return false
                }
            }
            return true
        }

        // A low hurdle needs enough runway on BOTH sides. Solve for the
        // apex required to clear the least favourable lip, including toes.
        let toes = 0.36 * h
        // A folding hind leg can trail the centre farther than a
        // running foot. Reserve that distance at the far edge too.
        let trailing = 0.415 * h
        if hurdle && lead > trailing {
            // Long tails and folded wingtips still trail the rear feet in
            // the final tenth of a landing. Clear the back corner too.
            let excess = max(0, rise - 0.45 * h)
            let trail = extraLandingRoom ? 1.1 * h + excess * 0.30 : 0.90 * h + excess * 0.50
            let run = lead + width + trail
            let x = takeoff.x + direction * run
            let t = (min(lead, trail) - trailing) / run
            let lift = max(0.4 * h, (rise + 0.07 * h) / (4 * t * (1 - t)))
            let landing = support.flatMap { s in
                baseMap.flatMap { field.perch(on: s.frame, in: $0, x: x, detail: s.detail) }
            }
            let end = landing?.foot ?? CGPoint(x: x, y: floor)
            let supported = support == nil ? (field.limits.minX...field.limits.maxX).contains(x) : landing != nil
            if supported, lift <= 1.3 * h, abs(end.x - x) < 0.01 {
                let route = ObstacleRoute(
                    obstacle: seat, direction: direction, takeoff: takeoff, end: end, landing: landing, vault: true,
                    corner: corner, flightEnd: end, lift: lift)
                if clear(route) { return route }
            }
        }

        // A short step cannot accommodate a hanging body. Jump onto the
        // tread instead. On a high wall the grip pose takes over at contact.
        let stepUp = rise < size * 0.72
        let grip = CGPoint(x: edge - direction * size * 0.30, y: corner.y - size * 0.72)
        let target = stepUp ? seat.foot : grip
        let delta = target.y - takeoff.y
        guard (target.x - takeoff.x) * direction > 0.001, delta <= 1.22 * h else { return nil }
        var lift = max(h * 0.28, delta * 0.44 + h * 0.09)
        if stepUp {
            guard lead > toes else { return nil }
            let t = (lead - toes) / abs(target.x - takeoff.x)
            lift = max(lift, (rise * (1 - t) + 0.055 * body) / (4 * t * (1 - t)))
            guard lift <= h * 0.96 else { return nil }
        }
        let route = ObstacleRoute(
            obstacle: seat, direction: direction, takeoff: takeoff, end: seat.foot, landing: seat, vault: stepUp,
            corner: corner, flightEnd: target, lift: lift)
        return clear(route) ? route : nil
    }
}
