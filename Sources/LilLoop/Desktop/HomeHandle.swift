import AppKit
import SwiftUI
import LoopCore

/// A native drag surface over the large home portrait. The underlying
/// SwiftUI button remains available to VoiceOver and keyboard navigation.
struct HomeHandle: NSViewRepresentable {
    let model: Model
    let tap: () -> Void

    final class Surface: NSView {
        weak var model: Model?
        var tap: (() -> Void)?
        private var start: CGPoint?
        private var last: CGPoint?
        private var holdingCursor = false
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .openHand)
        }

        override func mouseDown(with event: NSEvent) {
            begin(event.loopScreenPoint)
        }
        override func mouseDragged(with event: NSEvent) {
            move(event.loopScreenPoint)
        }
        override func mouseUp(with event: NSEvent) {
            end(event.loopScreenPoint, clicks: event.clickCount)
        }
        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if newWindow == nil, let last { end(last) }
            super.viewWillMove(toWindow: newWindow)
        }

        func begin(_ point: CGPoint) {
            start = point
            last = nil
        }
        func move(_ point: CGPoint) {
            guard let start, last != nil || start.distance(to: point) >= 4 else { return }
            if last == nil, window?.isVisible == true {
                NSCursor.closedHand.push()
                holdingCursor = true
            }
            last = point
            model?.moveFromHome?(point, false)
        }
        func end(_ point: CGPoint, clicks: Int = 1) {
            guard start != nil else { return }
            move(point)
            start = nil
            if last != nil {
                last = nil
                if holdingCursor {
                    holdingCursor = false
                    NSCursor.pop()
                }
                model?.moveFromHome?(point, true)
            } else if clicks > 1 {
                model?.react(.play)
            } else {
                tap?()
            }
        }
    }

    func makeNSView(context: Context) -> Surface {
        let view = Surface()
        view.setAccessibilityElement(false)
        return view
    }
    func updateNSView(_ view: Surface, context: Context) {
        view.model = model
        view.tap = tap
    }
}
