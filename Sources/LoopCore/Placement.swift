import Foundation
import CoreGraphics

/// No live accessibility handles, titles or strings ever leave the probe.
package struct Landmarks: Equatable, Sendable {
    package let window: CGRect
    package let buttons: [CGRect]
    package let boxes: [CGRect]
    /// Fine supports are kept distinct from their enclosing panels.
    package let elements: [ScreenElement]
    /// Drawn vertical dividers. They can be gripped or hit, never landed on.
    package let uprights: [CGRect]
    package let blocked: [CGRect]
    package let source: Int32
    /// Ephemeral WindowServer identity. Two windows can have a common owner.
    package let number: UInt32?
    package let covers: [CGRect]
    package init(
        window: CGRect, buttons: [CGRect] = [], boxes: [CGRect] = [], blocked: [CGRect] = [], source: Int32 = 0,
        number: UInt32? = nil, covers: [CGRect] = [], elements: [ScreenElement] = [], uprights: [CGRect] = []
    ) {
        self.window = window
        self.buttons = buttons
        self.boxes = boxes
        self.blocked = blocked
        self.elements = elements
        self.uprights = Array(uprights.lazy.filter {
            $0.minX.isFinite && $0.minY.isFinite && $0.maxY.isFinite && (0.4...12).contains($0.size.width)
                && $0.size.height >= 28 && $0.height >= 6 * $0.width && window.intersects($0)
        }.prefix(96))
        self.source = source; self.number = number; self.covers = covers
    }
    /// AX uses the top-left corner of the primary screen as (0,0).
    /// AppKit uses its bottom-left corner, even for a display above it.
    package func inAppKit(primaryTop: CGFloat) -> Landmarks {
        func convert(_ rect: CGRect) -> CGRect {
            CGRect(x: rect.minX, y: primaryTop - rect.maxY, width: rect.width, height: rect.height)
        }
        return Landmarks(
            window: convert(window), buttons: buttons.map(convert), boxes: boxes.map(convert),
            blocked: blocked.map(convert), source: source, number: number, covers: covers.map(convert),
            elements: elements.map { ScreenElement($0.kind, convert($0.rect)) }, uprights: uprights.map(convert))
    }
}

package struct Destination: Equatable, Sendable {
    package enum Pose: Equatable, Sendable {
        case idle, reach, ledge
    }
    package let foot: CGPoint
    package let faceRight: Bool
    package let pose: Pose
    package let target: CGPoint?
    package init(_ point: CGPoint, pose: Pose = .idle, faceRight: Bool = true, target: CGPoint? = nil) {
        self.foot = point
        self.pose = pose
        self.faceRight = faceRight
        self.target = target
    }
}

package struct Playground: Sendable {
    package let visible: CGRect
    package let height: CGFloat
    package let view: SurfaceView
    package init(visible: CGRect, height: CGFloat, view: SurfaceView = .wall) {
        self.visible = visible
        self.height = max(1, min(height, visible.height * 0.8, visible.width * 0.6))
        self.view = view
    }
    package var limits: CGRect {
        let inset = min(visible.width * 0.48, height * 0.59 + 6)
        if view == .floor {
            let vertical = min(visible.height * 0.48, height * 0.59 + 6)
            return visible.insetBy(dx: inset, dy: vertical)
        }
        return CGRect(
            x: visible.minX + inset, y: visible.minY + 6,
            width: max(1, visible.width - 2 * inset), height: max(1, visible.height - height - 12))
    }
    package func clamp(_ p: CGPoint) -> CGPoint {
        CGPoint(x: max(limits.minX, min(limits.maxX, p.x)), y: max(limits.minY, min(p.y, limits.maxY)))
    }
    package func home(left: Bool) -> CGPoint {
        CGPoint(
            x: left ? limits.minX + limits.width * 0.05 : limits.maxX - limits.width * 0.05,
            y: limits.minY)
    }

    /// Place the fingertip near the target. The point is only used for drawing
    /// a ripple. Reject inaccessible positions instead of covering a menu bar.
    package func reach(_ button: CGRect, stage: Stage = .baby, tip: CGPoint? = nil) -> Destination? {
        guard button.width >= 8, button.height >= 8, button.width < 360, button.height <= 110,
            visible.contains(button)
        else { return nil }
        let preferredRight = button.midX > visible.midX
        // The fingertip is measured in the silhouette's local coordinates,
        // relative to the point of contact with the floor. Use the original
        // stage estimate when the hand is occluded or the image is missing.
        let arm: CGFloat = tip?.x ?? [0.46, 0.21, 0.20, 0.22, 0.22, 0.21, 0.215][stage.rawValue]
        let chest: CGFloat = tip?.y ?? [0.75, 0.74, 0.78, 0.80, 0.83, 0.80, 0.80][stage.rawValue]
        for right in [preferredRight, !preferredRight] {
            let target = CGPoint(x: right ? button.minX : button.maxX, y: button.midY)
            let desired = CGPoint(x: target.x + (right ? -arm : arm) * height, y: target.y - chest * height)
            let foot = clamp(desired)
            if hypot(foot.x - desired.x, foot.y - desired.y) < height * 0.2 {
                return Destination(foot, pose: .reach, faceRight: right, target: target)
            }
        }
        return nil
    }
    package func ledge(_ window: CGRect, fraction: CGFloat) -> Destination? {
        let onScreen = visible.intersection(window)
        guard !onScreen.isNull, onScreen.width >= height, onScreen.height >= 50 else { return nil }
        // When there isn't room above the window, use its lower inside edge.
        let y = window.maxY < limits.maxY ? window.maxY : max(window.minY, limits.minY)
        let margin = height * 0.45
        let x = onScreen.minX + margin + max(0, onScreen.width - 2 * margin) * min(1, max(0, fraction))
        return Destination(clamp(CGPoint(x: x, y: y)), pose: .ledge)
    }

    /// A move to a different floor starts beside the destination after a
    /// short fade. Walking diagonally through a document looks like flying.
    package func approach(from foot: CGPoint, to end: Destination, window: CGRect?) -> CGPoint {
        if abs(foot.y - end.foot.y) <= height * 0.20 { return clamp(foot) }
        var low = limits.minX, high = limits.maxX
        if let window, end.pose == .ledge {
            low = min(end.foot.x, max(low, window.minX + height * 0.45))
            high = max(end.foot.x, min(high, window.maxX - height * 0.45))
        }
        let left = end.pose == .reach ? end.faceRight : end.foot.x >= (low + high) / 2
        let x = end.foot.x + (left ? -1 : 1) * min(370, height * 2.3)
        return clamp(CGPoint(x: min(high, max(low, x)), y: end.foot.y))
    }
}

/// Geometry and gait share one distance parameter. If a frame is delayed,
/// the pose and the travelled distance still agree.
package struct Journey: Sendable {
    package let origin: CGPoint
    package let end: Destination
    package let start: TimeInterval
    package let duration: TimeInterval
    package let length: CGFloat
    package let fadesIn: Bool

    package init(from: CGPoint, to: Destination, start: TimeInterval, speed: CGFloat, fadesIn: Bool = false) {
        origin = from
        end = to
        self.start = start
        self.fadesIn = fadesIn
        length = hypot(to.foot.x - from.x, to.foot.y - from.y)
        duration = max(0.28, min(14, length / max(1, speed)))
    }

    package func fraction(_ time: TimeInterval) -> CGFloat {
        let t = min(1, max(0, (time - start) / duration))
        // Cruise at nearly constant velocity with a short acceleration at each end.
        let ramp = 0.12
        if t < ramp { return 0.5 * t * t / (ramp * (1 - ramp)) }
        if t > 1 - ramp { return 1 - 0.5 * (1 - t) * (1 - t) / (ramp * (1 - ramp)) }
        return (t - ramp / 2) / (1 - ramp)
    }

    package func point(_ time: TimeInterval) -> CGPoint {
        let u = fraction(time)
        return CGPoint(x: origin.x + (end.foot.x - origin.x) * u, y: origin.y + (end.foot.y - origin.y) * u)
    }
}
