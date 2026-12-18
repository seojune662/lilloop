import Foundation
import CoreGraphics

package extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat { hypot(x - other.x, y - other.y) }
    func interpolate(to other: CGPoint, amount: CGFloat) -> CGPoint {
        CGPoint(x: x + (other.x - x) * amount, y: y + (other.y - y) * amount)
    }
    /// Our orthographic models walk toward -Y at zero rotation.
    func heading(to other: CGPoint) -> CGFloat { atan2(other.x - x, y - other.y) }
}

/// On a top-down floor, zero points toward the viewer. Keep the body
/// aligned with travel, then settle into an upright glance on stopping.
package enum FloorTurn {
    package static func angle(from start: CGFloat, to end: CGFloat, elapsed: Double) -> CGFloat {
        let delta = atan2(sin(end - start), cos(end - start))
        let duration = 0.25 + 0.46 * abs(delta) / .pi
        let t = min(1, max(0, elapsed / duration))
        if t == 1 { return end }
        return start + delta * (t * t * (3 - 2 * t))
    }
}

/// An attachment only exists in memory. No application, window, rectangle or
/// cursor location from Accessibility is included in a save.
package struct Perch: Equatable, Sendable {
    package let frame: CGRect
    package let window: CGRect
    package let isWindow: Bool
    package let detail: VisibleObject.Kind?
    package let source: Int32
    package let number: UInt32?
    package let fraction: CGFloat
    package var foot: CGPoint { CGPoint(x: frame.minX + frame.width * fraction, y: frame.maxY) }
    package var range: ClosedRange<CGFloat> { frame.minX...frame.maxX }
    package init(frame: CGRect, map: Landmarks, x: CGFloat, detail: VisibleObject.Kind? = nil) {
        self.frame = frame; window = map.window; source = map.source; number = map.number;
        isWindow = frame == map.window
        self.detail = detail
        fraction = min(1, max(0, (x - frame.minX) / max(1, frame.width)))
    }

    /// Match by geometry relative to the foreground window, never by a title,
    /// a label, control contents or a persistent accessibility identifier.
    package func following(_ map: Landmarks, in field: Playground) -> Self? {
        guard map.source == source, map.number == number, field.view == .wall else { return nil }
        var next = map.window
        if !isWindow {
            let expected = frame.offsetBy(dx: map.window.minX - window.minX, dy: map.window.maxY - window.maxY)
            func loss(_ r: CGRect) -> CGFloat {
                abs(r.minX - expected.minX) + abs(r.maxY - expected.maxY)
                    + 0.33 * abs(expected.width - r.width) + 0.22 * abs(expected.height - r.height)
            }
            let candidates =
                detail.map { kind in
                    map.elements.compactMap { $0.kind == kind ? $0.rect : nil }
                } ?? map.boxes
            guard let nearest = candidates.min(by: { loss($0) < loss($1) }),
                loss(nearest) < min(27, max(8, 0.18 * frame.height))
            else { return nil }
            next = nearest
        }
        let x = next.minX + next.width * fraction
        return field.perch(on: next, in: map, x: x, detail: detail)
    }
}

package extension Playground {
    /// Keep the released point (including Y) for a whole-screen floor.
    /// A wall with no perch and an edge-only floor share the low edge.
    func unsupportedDrop(_ point: CGPoint, options: DesktopOptions) -> CGPoint {
        if view == .floor && options.usesWholeFloor { return clamp(point) }
        return ground(at: point.x)
    }

    /// No support under the character means the bottom of the usable
    /// display. Preserve the chosen horizontal position, never an old Y.
    func ground(at x: CGFloat) -> CGPoint {
        CGPoint(x: min(limits.maxX, max(limits.minX, x.isFinite ? x : limits.midX)), y: limits.minY)
    }
    func saved(_ p: CGPoint, display: UInt32?) -> SavedPlace {
        let safe = clamp(p), box = limits
        return SavedPlace(x: (safe.x - box.minX) / box.width, y: (safe.y - box.minY) / box.height, display: display)
    }
    func restore(_ saved: SavedPlace) -> CGPoint {
        clamp(CGPoint(x: limits.minX + saved.x * limits.width, y: limits.minY + saved.y * limits.height))
    }
    /// held sprites hang below the fingers. Keep the face and the diaper
    /// visible even when dragging at the edge of a second display.
    func grip(_ pointer: CGPoint) -> CGPoint {
        let minY = visible.minY + min(height * 0.42, visible.height * 0.34) + 3
        let maxY = visible.maxY - height - 4
        return CGPoint(x: clamp(pointer).x, y: max(minY, min(maxY, pointer.y - height * 0.52)))
    }
    func perch(on r: CGRect, in map: Landmarks, x: CGFloat, detail: VisibleObject.Kind? = nil) -> Perch? {
        let h = supportHeight(r, detail: detail)
        let usable = detail.map { ScreenElement($0, r).usable } ?? (r.width >= max(45, height * 0.48) && r.height >= 18)
        guard view == .wall, usable, x.isFinite,
            r.maxY <= visible.maxY - h * 0.50 - 5, r.maxY > visible.minY + (detail == nil ? height * 0.345 : 4) + 4,
            r.minX.isFinite, r.minY.isFinite, r.maxY.isFinite, r.maxX.isFinite
        else { return nil }
        let margin = min(r.width * 0.26, h * 0.24)
        let edge = detail == nil ? limits : visible.insetBy(dx: h * 0.49 + 3, dy: 0)
        let lo = max(edge.minX, r.minX + margin), hi = min(edge.maxX, r.maxX - margin)
        guard lo <= hi else { return nil }
        let anchor = max(lo, min(hi, x))
        // Dangle legs only on the outer window. Keep the entire figure
        // above an internal card's own text and controls.
        let outer = r == map.window
        let occupied = CGRect(
            x: anchor - 0.44 * h, y: r.maxY - (outer ? 0.35 * h : 0),
            width: h * 0.88, height: (outer ? 1.15 : 1.0) * h)
        let contact = CGRect(x: anchor - margin * 0.84, y: r.maxY - 4, width: margin * 1.68, height: 5)
        guard !map.covers.contains(where: { $0.intersects(contact) || $0.intersects(occupied) }),
            detail != nil || !map.blocked.contains(where: { $0.intersects(occupied) }),
            !map.buttons.contains(where: { $0 != r && $0.intersects(occupied) && !$0.contains(r) })
        else { return nil }
        return Perch(frame: r, map: map, x: anchor, detail: detail)
    }

    func supportHeight(_ r: CGRect, detail: VisibleObject.Kind?) -> CGFloat {
        guard let detail else { return height }
        // Keep small targets usable near a display edge without shifting
        // the contact away from the actual control.
        let limit: CGFloat = detail == .text ? 0.70 : (detail == .icon ? 0.56 : 0.91)
        return min(height, max(38, min(height * limit, r.width * 1.7)))
    }

    /// A user can put the hand cursor on a box or align the feet with the rim.
    /// Prefer a nearby child over a containing panel. Large panes only accept
    /// drops near the edge, so the middle of an editor never counts as support.
    func landing(pointer: CGPoint, grip: CGPoint, in map: Landmarks?) -> Perch? {
        guard view == .wall, let map else { return nil }
        var best: (CGFloat, Perch)?
        for item in map.elements {
            guard let cost = item.score(at: pointer), cost < (best?.0 ?? .infinity),
                let seat = perch(on: item.rect, in: map, x: pointer.x, detail: item.kind)
            else { continue }
            best = (cost, seat)
        }
        if let best { return best.1 }
        for r in map.boxes + [map.window] {
            guard pointer.x >= r.minX - 12, pointer.x <= r.maxX + 12,
                let seat = perch(on: r, in: map, x: pointer.x)
            else { continue }
            let edge = min(abs(grip.y - r.maxY), abs(pointer.y - r.maxY))
            let small = r != map.window && r.height < height * 1.61 && r.width < visible.width * 0.89
            let inside = small && r.contains(pointer)
            let tolerance = max(18, min(51, height * 0.30))
            guard inside || edge <= tolerance else { continue }
            let horizontal = abs(seat.foot.x - pointer.x)
            let score =
                (inside ? min(edge * 0.32, 25) : edge) + horizontal * 0.36 + (r == map.window ? 13 : 0) + r.width
                * 0.013
            if best == nil || score < best!.0 { best = (score, seat) }
        }
        return best?.1
    }
    /// Deterministic input makes the entire usable area and all quadrants
    /// testable. Bias away from very short steps without excluding any edge.
    func nextFloor(from foot: CGPoint, u: CGFloat, v: CGFloat, corner: Bool = false, left: Bool = false) -> CGPoint {
        let box = limits
        let sx = corner ? min(box.width * 0.28, height * 1.77) : box.width
        let sy = corner ? min(box.height * 0.33, height * 1.44) : box.height
        let x0 = corner && !left ? box.maxX - sx : box.minX
        var p = CGPoint(x: x0 + u * sx, y: box.minY + v * sy)
        if p.distance(to: foot) < min(height * 0.85, sx * 0.31, sy * 0.31) {
            p.x = x0 + (u < 0.5 ? u + 0.5 : u - 0.5) * sx
            p.y = box.minY + (v < 0.5 ? v + 0.5 : v - 0.5) * sy
        }
        return clamp(p)
    }
}

package struct Settle: Sendable {
    package let from: CGPoint
    package let foot: CGPoint
    package let starts: Double
    package let duration: Double
    package let hop: CGFloat
    package init(from: CGPoint, to foot: CGPoint, start: Double, height: CGFloat, reduce: Bool = false,
                 minimumDuration: Double = 0) {
        self.from = from; self.foot = foot; starts = start
        duration = reduce ? 0 : max(minimumDuration, min(0.64, 0.30 + from.distance(to: foot) / 820))
        hop = reduce ? 0 : min(height * 0.23, 9 + abs(from.y - foot.y) * 0.33)
    }
    package func fraction(_ time: Double) -> Double { duration > 0 ? min(1, max(0, (time - starts) / duration)) : 1 }
    package func point(_ time: Double) -> CGPoint {
        let t = fraction(time)
        var p = from.interpolate(to: foot, amount: t * t * (3 - 2 * t))
        if t > 0 && t < 1 { p.y += hop * 4 * t * (1 - t) }
        return p
    }
}
