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
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        guard let surface, surface.permitsDrag else { return }
        down = true
        surface.onGrab?(event.loopScreenPoint)
    }
    override func mouseDragged(with event: NSEvent) {
        if down { surface?.onCarry?(event.loopScreenPoint) }
    }
    override func mouseUp(with event: NSEvent) {
        guard down else { return }
        down = false
        surface?.onRelease?(event.loopScreenPoint, event.clickCount)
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
