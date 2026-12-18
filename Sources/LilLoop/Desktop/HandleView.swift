import AppKit

extension NSEvent {
    /// Resolve each event before its handler moves the panel. In particular
    /// a fast release must use the recorded position, even after the mouse
    /// has already moved on to another window.
    @MainActor var loopScreenPoint: CGPoint {
        window?.convertPoint(toScreen: locationInWindow) ?? locationInWindow
    }
}

/// The window server continues sending this view its own drag sequence when
/// the cursor moves beyond the panel. No event tap or global monitor is used.
@MainActor final class HandleView: NSView {
    weak var surface: CompanionPanel?
    var down = false
    private(set) var aimFrom: CGPoint?
    private(set) var aimTarget: CGPoint?
    private(set) var trajectory: [CGPoint] = []
    func cancelAim() {
        guard aimFrom != nil else { return }
        aimFrom = nil
        aimTarget = nil
        trajectory.removeAll()
        down = false
        NSCursor.arrow.set()
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        guard let surface, surface.permitsDrag else { return }
        down = true
        if event.modifierFlags.contains(.option), surface.canAim?() == true {
            aimFrom = event.loopScreenPoint
            NSCursor.crosshair.set()
            return
        }
        surface.onGrab?(event.loopScreenPoint)
    }
    override func mouseDragged(with event: NSEvent) {
        guard down else { return }
        let p = event.loopScreenPoint
        if let aimFrom {
            if let aimTarget, hypot(p.x - aimTarget.x, p.y - aimTarget.y) < 1.25 { return }
            aimTarget = hypot(p.x - aimFrom.x, p.y - aimFrom.y) > 5 ? p : nil
            trajectory = aimTarget.flatMap { surface?.throwPath?($0) } ?? []
            NSCursor.crosshair.set()
        } else { surface?.onCarry?(p) }
    }
    override func mouseUp(with event: NSEvent) {
        guard down else { return }
        down = false
        if let aimFrom {
            let point = event.loopScreenPoint
            let moved = hypot(point.x - aimFrom.x, point.y - aimFrom.y) > 5
            cancelAim()
            surface?.onToss?(moved ? point : nil)
        } else {
            surface?.onRelease?(event.loopScreenPoint, event.clickCount)
        }
        surface?.refreshInput()
    }
    override func rightMouseDown(with event: NSEvent) {
        surface?.onMenu?(event, self)
    }
    override func magnify(with event: NSEvent) {
        surface?.onMagnify?(event.magnification, event.phase)
    }
}

struct ImageMask {
    let pixels: [UInt8]
    let side = 128
    init(_ image: CGImage) {
        var alpha = [UInt8](repeating: 0, count: side * side)
        let n = side
        alpha.withUnsafeMutableBytes { bytes in
            let context = CGContext(
                data: bytes.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n, space: nil,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.alphaOnly.rawValue))
            context?.draw(image, in: CGRect(x: 0, y: 0, width: n, height: n))
        }
        pixels = alpha
    }
    func opaque(_ u: CGFloat, _ v: CGFloat) -> Bool {
        guard u >= 0, u < 1, v >= 0, v < 1 else { return false }
        let x = Int(u * CGFloat(side)), y = side - 1 - Int(v * CGFloat(side))
        return pixels[y * side + x] > 42
    }
}
