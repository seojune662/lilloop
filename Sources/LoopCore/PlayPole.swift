import CoreGraphics
import Foundation

package extension Landmarks {
    /// Preserve gaps. Two collinear strokes separated by another window
    /// cannot be climbed as one pole, or bounce a ball in the gap.
    func visibleUprights(in screen: CGRect) -> [CGRect] {
        guard !uprights.isEmpty else { return [] }
        let view = window.intersection(screen)
        guard !view.isNull else { return [] }
        var obstructions = covers + blocked + buttons
        for item in elements where [.field, .slider, .button].contains(item.kind) {
            obstructions.append(item.rect)
        }
        var parts: [CGRect] = []
        for line in uprights {
            guard line.minX.isFinite, line.maxX.isFinite, line.minY.isFinite, line.maxY.isFinite,
                line.height >= 4 * line.width, line.width <= 24
            else { continue }
            let inside = line.intersection(view)
            guard !inside.isNull, inside.height >= 24, inside.width >= 0.35 else { continue }
            var spans = [inside]
            for cover in obstructions where cover.intersects(inside) {
                spans = spans.flatMap { area -> [CGRect] in
                    guard cover.intersects(area) else { return [area] }
                    var kept: [CGRect] = []
                    if cover.minY - area.minY >= 24 {
                        kept.append(
                            CGRect(x: area.minX, y: area.minY, width: area.width, height: cover.minY - area.minY))
                    }
                    if area.maxY - cover.maxY >= 24 {
                        kept.append(
                            CGRect(x: area.minX, y: cover.maxY, width: area.width, height: area.maxY - cover.maxY))
                    }
                    return kept
                }
                if spans.isEmpty { break }
            }
            for span in spans {
                // Full-resolution edges and AX splitters can describe the
                // same divider. Keep a single collision face for that pair.
                if let i = parts.firstIndex(where: {
                    abs($0.midX - span.midX) <= 3 && min($0.maxY, span.maxY) > max($0.minY, span.minY)
                }) {
                    parts[i] = parts[i].union(span)
                } else {
                    parts.append(span)
                }
            }
        }
        return parts
    }
}

package struct PlayPole: Equatable, Sendable {
    package let rect: CGRect
    let source: Int32
    let number: UInt32?
    let window: CGRect
    var x: CGFloat { rect.midX }
    init(rect: CGRect, map: Landmarks) {
        self.rect = rect
        source = map.source
        number = map.number
        window = map.window
    }

    /// Translate in the owning window, require both the current grip and
    /// the new segment to be close. Never carry across monitors or a gap.
    func match(in world: Playfield, at grip: CGPoint?) -> PlayPole? {
        let h = world.scale
        return world.poles.first { line in
            guard source == line.source, number == line.number else { return false }
            let dy = line.window.maxY - window.maxY
            guard abs(line.x - x) < 0.23 * h, abs(dy) < 0.23 * h,
                abs((line.x - line.window.minX) - (x - window.minX)) < max(5, 0.07 * h),
                min(rect.maxY + dy, line.rect.maxY) - max(rect.minY + dy, line.rect.minY) > 0.2 * h
            else { return false }
            guard let grip else { return true }
            return (line.rect.minY...line.rect.maxY).contains(grip.y + dy)
        }
    }
}

/// Distances are in screen points. A ride can start part-way up the
/// divider. Its direction depends on the reachable span above and below.
struct PoleRide: Sendable {
    var line: PlayPole
    let side: CGFloat
    var bottom: CGFloat
    var top: CGFloat
    var descending: Bool
    var pause: CGFloat = 0
    var origin: CGFloat

    static func limits(_ line: PlayPole, in world: Playfield, reach: CGFloat) -> (CGFloat, CGFloat)? {
        let h = world.scale
        let low = max(world.ground.y, line.rect.minY + (0.08 - reach) * h)
        let high = min(world.top - 1.04 * h, line.rect.maxY - reach * h)
        return high - low >= h * 0.34 ? (low, high) : nil
    }

    static let turnaround: CGFloat = 0.34

    /// Stagger the planted hands by half a stroke. Each hand stays put
    /// while the torso passes it, with a short recovery to the next grip.
    func hold(_ offset: CGFloat, height: CGFloat, reach: CGFloat, foot: CGPoint) -> CGPoint {
        let pitch = 0.32 * height
        let at = (foot.y - origin) / pitch + offset
        let step = floor(at)
        let t = min(1, max(0, (at - step - 0.48) / 0.52))
        let climb = origin + height * reach + (step - offset + t * t * (3 - 2 * t)) * pitch
        let slide = foot.y + height * (reach - 0.13 * offset)
        // At the top, plant the first hand where it will slide, then
        // the second. Neither wrist should teleport to its sliding pose.
        let rest = descending ? min(1, max(0, 2 * (1 - pause / Self.turnaround - offset))) : 0
        let align = rest * rest * (3 - 2 * rest)
        let y = climb + (slide - climb) * align
        let lift = 0.042 * height * sin(.pi * t) * (1 - align)
        return CGPoint(x: line.x - side * lift, y: max(line.rect.minY, min(line.rect.maxY, y)))
    }
}
