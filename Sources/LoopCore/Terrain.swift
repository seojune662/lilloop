import Foundation
import CoreGraphics

/// One snapshot of the visible platforms under a carried or falling actor.
/// Coordinates are global AppKit points; the camera can still be overhead
/// when the actor is on the desktop floor.
package struct Terrain: Sendable {
    package let field: Playground
    package let maps: [Landmarks]
    package let floor: CGFloat

    package init(yard: Playground, maps: [Landmarks]) {
        field = Playground(visible: yard.visible, height: yard.height, view: .wall)
        floor = yard.limits.minY
        self.maps = maps
    }

    /// The pointer can place the actor on a box directly. A release into
    /// free space is handled independently by the vertical sweep below.
    package func direct(pointer: CGPoint, grip: CGPoint) -> Perch? {
        for map in maps {
            if let seat = field.landing(pointer: pointer, grip: grip, in: map), seat.foot.y > floor + 1 { return seat }
        }
        return nil
    }

    /// Sweep across every crossed lip, including on slow frames. A ledge
    /// behind an overlapping window, above the starting point or beyond
    /// the character's footprint does not count.
    package func below(_ point: CGPoint, through bottom: CGFloat? = nil) -> Perch? {
        guard point.x.isFinite, point.y.isFinite else { return nil }
        var highest: Perch?
        let low = max(floor + 1, bottom ?? floor)
        for map in maps {
            for item in map.elements {
                let r = item.rect
                guard r.maxY >= low, r.maxY <= point.y + 0.001, r.maxY > (highest?.foot.y ?? floor),
                    point.x >= r.minX + 1, point.x <= r.maxX - 1,
                    !item.isCaption(in: map),
                    let seat = field.perch(on: r, in: map, x: point.x, detail: item.kind),
                    abs(seat.foot.x - point.x) <= field.height * 0.16
                else { continue }
                highest = seat
            }
            for r in map.boxes + [map.window] {
                guard r.maxY >= low, r.maxY <= point.y + 0.001,
                    r.maxY > (highest?.foot.y ?? floor),
                    point.x >= r.minX + 3, point.x <= r.maxX - 3,
                    let seat = field.perch(on: r, in: map, x: point.x),
                    abs(seat.foot.x - point.x) <= field.height * 0.18
                else { continue }
                highest = seat
            }
        }
        return highest
    }

    package func follow(_ old: Perch) -> Perch? {
        for map in maps where map.number == old.number && map.source == old.source {
            if let next = old.following(map, in: field), next.foot.y > floor + 1 { return next }
        }
        return nil
    }

    /// Movement on a platform is limited to the connected clear section.
    /// Checking the path prevents a walk through an overlaid control.
    package func step(from seat: Perch, by distance: CGFloat) -> Perch? {
        guard distance.isFinite, abs(distance) > 0.0001, abs(distance) <= field.visible.width,
            let map = maps.first(where: { $0.number == seat.number && $0.source == seat.source })
        else { return nil }
        let steps = Int(ceil(abs(distance) / 6))
        var result = seat
        for i in 1...steps {
            let x = seat.foot.x + distance * CGFloat(i) / CGFloat(steps)
            guard let next = field.perch(on: seat.frame, in: map, x: x, detail: seat.detail),
                abs(next.foot.x - x) < 0.01
            else { return nil }
            result = next
        }
        return result
    }
}

package extension Perch {
    /// A short window near the menu bar can still hold a seated figure.
    func height(in field: Playground) -> CGFloat {
        min(
            field.supportHeight(frame, detail: detail),
            max(1, (field.visible.maxY - frame.maxY - 4) / (isWindow ? 0.78 : 1.02)))
    }
}

/// A continuous vertical trajectory. Horizontal motion belongs to the
/// hand or to feet on a ledge, never to a random destination in mid-air.
package struct Gravity: Sendable {
    package enum Sample: Equatable, Sendable {
        case airborne(CGPoint), landed(Perch), floor(CGPoint)
    }
    package let origin: CGPoint
    package let start: Double
    package let launch: CGFloat
    package let acceleration: CGFloat
    package private(set) var last: Double
    package init(from: CGPoint, start: Double, height: CGFloat, hop: CGFloat = 0) {
        origin = from
        self.start = start
        last = 0
        acceleration = min(4600, max(2550, height * 24))
        launch = sqrt(2 * acceleration * max(0, hop))
    }
    package var apex: Double { launch / acceleration }
    package func altitude(_ elapsed: Double) -> CGFloat {
        origin.y + launch * elapsed - 0.5 * acceleration * elapsed * elapsed
    }
    package mutating func advance(to time: Double, in terrain: Terrain) -> Sample {
        let t = max(last, time - start)
        defer { last = t }
        let next = CGPoint(x: origin.x, y: altitude(t))
        if t >= apex {
            let top = CGPoint(x: origin.x, y: altitude(max(apex, last)))
            if let seat = terrain.below(top, through: next.y) { return .landed(seat) }
            if next.y <= terrain.floor { return .floor(CGPoint(x: next.x, y: terrain.floor)) }
        }
        return .airborne(next)
    }
}
