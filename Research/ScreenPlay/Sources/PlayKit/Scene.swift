import CoreGraphics
import Foundation
import LoopCore
import LoopArt

/// A geometry probe for the AppKit fixture, with no UI or dialogue.
package struct Scene: Sendable {
    package let contact: Contact
    package let action: Action
    package let source: CGPoint
    package let points: Bool

    package static func frame(
        _ visit: Visit, mark: Mark, now: Double, screen: CGRect, size: CGFloat,
        stage: Stage, reduced: Bool = false, inside: CGFloat = 0
    ) -> Scene? {
        guard visit.active(mark, at: now) else { return nil }
        let tick = reduced ? 0 : Int((now - visit.start) * 14) % 24
        let reach = mark.kind.points
        let pose = PortraitPose(stage, .wall, reach ? .reach : .sit, tick: tick)
        guard let body = Studio.shared.draw(pose, features: .preset(.first), pixels: 384) else { return nil }
        let start = visit.point(on: mark)
        if visit.action == .click && !mark.visible.intersection(screen).insetBy(dx: -0.1, dy: -0.1).contains(start) {
            return nil
        }
        guard
            let landing = Contact.place(
                mark, near: visit.local, in: screen, size: size, body: body.rect,
                tip: reach ? body.indexTip : nil, inside: inside)
        else { return nil }
        return Scene(contact: landing, action: visit.action, source: start, points: reach)
    }
}
