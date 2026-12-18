import CoreGraphics
import Foundation
import LoopArt
import LoopCore

/// Only the miniature's *own* transparent Metal render is examined. The
/// camera already cropped it and registered the bottom to the feet.
package extension RenderedFigure {
    var indexTip: CGPoint? {
        let w = CGFloat(image.width), h = CGFloat(image.height)
        // Exclude feet & hair. In the side-on reach the extended index is
        // the rightmost exposed part of the hand. Average the last column.
        for x in stride(from: image.width - 1, through: image.width / 2, by: -1) {
            let u = (CGFloat(x) + 0.5) / w
            var sum = 0.0, count = 0
            for y in Int(h * 0.47)...Int(h * 0.84) {
                let v = (CGFloat(y) + 0.5) / h
                if opaque(u: u, v: v) { sum += v; count += 1 }
            }
            if count > 0 {
                guard count < max(4, Int(h * 0.07)) else { return nil }
                return CGPoint(x: rect.minX + u * rect.width, y: rect.minY + sum / CGFloat(count) * rect.height)
            }
        }
        return nil
    }
}

package extension CGRect {
    var validBox: Bool {
        !isNull && !isInfinite && origin.x.isFinite && origin.y.isFinite && maxX.isFinite && maxY.isFinite
            && size.width >= 1 && size.height >= 1
    }
    var middle: CGPoint { CGPoint(x: midX, y: midY) }
    func at(_ u: CGFloat, _ v: CGFloat) -> CGPoint { CGPoint(x: minX + u * width, y: minY + v * height) }
    func unitPoint(_ p: CGPoint) -> CGPoint {
        CGPoint(x: min(1, max(0, (p.x - minX) / width)), y: min(1, max(0, (p.y - minY) / height)))
    }
}

/// A reflection is its own inverse. Screen geometry is in points, including
/// on a display above or left of the primary and across mixed Retina scales.
package struct DesktopSpace: Sendable {
    package let primaryTop: CGFloat
    package init(primaryTop: CGFloat) { self.primaryTop = primaryTop }
    package func reflect(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x, y: primaryTop - point.y) }
    package func reflect(_ box: CGRect) -> CGRect {
        CGRect(x: box.minX, y: primaryTop - box.maxY, width: box.width, height: box.height)
    }
}

package enum Surface: Sendable, Equatable {
    case button, check, link, thumbnail, row, thumb, slider, scroll, region, window
    package var points: Bool { self == .button || self == .check || self == .link }
}

/// The token is unique only inside a live session. No titles, values, URLs
/// or saved identifiers are needed, even when two nearby rows look alike.
package struct Mark: Equatable, Sendable {
    package var token: Int
    package var kind: Surface
    package var rect: CGRect
    package var clip: CGRect
    package var visible: CGRect { rect.intersection(clip) }
    package init(_ token: Int, _ kind: Surface, rect: CGRect, clip: CGRect) {
        self.token = token
        self.kind = kind
        self.rect = rect
        self.clip = clip
    }
}

/// A fixed contact and an oriented, normalized body. Flip around the pivot,
/// never the center of the cropped texture.
package struct Contact: Sendable, Equatable {
    package let point: CGPoint
    package let pivot: CGPoint
    package let mirror: Bool
    package let size: CGFloat
    package func position(_ local: CGPoint) -> CGPoint {
        CGPoint(x: pivot.x + (mirror ? -1 : 1) * size * local.x, y: pivot.y + size * local.y)
    }
    package func bounds(_ r: CGRect) -> CGRect {
        let a = position(r.origin), b = position(CGPoint(x: r.maxX, y: r.maxY))
        return CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: r.width * size, height: r.height * size)
    }

    /// Try both sides, then smaller sizes. Never clamp a hand away from the
    /// contact point to fit it on-screen. Reject clipped and ghost edges.
    package static func place(
        _ mark: Mark, near u: CGPoint, in screen: CGRect, size: CGFloat, body: CGRect, tip: CGPoint?,
        preferLeft: Bool? = nil, inside: CGFloat = 0
    ) -> Contact? {
        let r = mark.rect, clip = mark.visible.intersection(screen)
        guard screen.validBox, r.validBox, clip.validBox, !body.isEmpty, !body.isInfinite, size.isFinite, size > 0,
            u.x.isFinite, u.y.isFinite
        else { return nil }
        let safe = screen.insetBy(dx: 3, dy: 3)
        let left = preferLeft ?? (r.midX >= screen.midX)
        for scale in [1.0, 0.84, 0.68] {
            let height = size * scale
            if mark.kind.points {
                guard let tip, tip.x > 0, tip.y > 0, clip.height >= 6, clip.width >= 6 else { return nil }
                for onLeft in [left, !left] {
                    // AX hit regions can extend beyond the painted bezel. Stay
                    // just inside the edge, never extrapolate through a clip.
                    let padding = min(0.2, max(0, inside) / r.width)
                    let p = r.at(onLeft ? padding : 1 - padding, 0.5)
                    guard clip.insetBy(dx: -0.01, dy: -0.01).contains(p) else { continue }
                    let origin = CGPoint(x: p.x + (onLeft ? -1 : 1) * tip.x * height, y: p.y - tip.y * height)
                    let result = Contact(point: p, pivot: origin, mirror: !onLeft, size: height)
                    if safe.contains(result.bounds(body)) { return result }
                }
            } else {
                guard abs(clip.maxY - r.maxY) < 0.01, clip.height >= 4 else { return nil }
                let inset = min(height * 0.15, clip.width * 0.25)
                let minX = max(clip.minX + inset, safe.minX - body.minX * height)
                let maxX = min(clip.maxX - inset, safe.maxX - body.maxX * height)
                guard minX <= maxX else { continue }
                let x = r.minX + (mark.kind == .thumb ? 0.5 : min(1, max(0, u.x))) * r.width
                if mark.kind == .thumb && (x < minX || x > maxX) { continue }
                let p = CGPoint(x: min(maxX, max(minX, x)), y: r.maxY)
                let result = Contact(point: p, pivot: p, mirror: false, size: height)
                if safe.contains(result.bounds(body)) { return result }
            }
        }
        return nil
    }
}
