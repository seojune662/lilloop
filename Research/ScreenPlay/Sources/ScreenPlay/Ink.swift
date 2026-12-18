import AppKit
import PlayKit

extension NSColor {
    convenience init(_ value: Int, _ alpha: CGFloat = 1) {
        self.init(
            srgbRed: CGFloat(value >> 16 & 255) / 255, green: CGFloat(value >> 8 & 255) / 255,
            blue: CGFloat(value & 255) / 255, alpha: alpha)
    }
    static var paper: NSColor { NSColor(0xF5F6F8) }
    static var ink: NSColor { NSColor(0x26344A) }
    static var faded: NSColor { NSColor(0x657184) }
    static var orange: NSColor { NSColor(0xFF784E) }
    static var sun: NSColor { NSColor(0xFFDC77) }
}

@MainActor enum Ink {
    static var cg: CGContext { NSGraphicsContext.current!.cgContext }
    static func group(at p: CGPoint = .zero, scale: CGFloat = 1, angle: CGFloat = 0, _ draw: () -> Void) {
        let c = cg
        c.saveGState()
        c.translateBy(x: p.x, y: p.y)
        c.rotate(by: angle)
        c.scaleBy(x: scale, y: scale)
        draw()
        c.restoreGState()
    }
    static func box(_ r: CGRect, _ radius: CGFloat, _ color: NSColor, line: CGFloat = 0) {
        let path = NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius)
        if line == 0 { color.setFill(); path.fill() } else { color.setStroke(); path.lineWidth = line; path.stroke() }
    }
    static func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: NSColor) {
        color.setFill()
        NSBezierPath(ovalIn: CGRect(x: x - w, y: y - h, width: w * 2, height: h * 2)).fill()
    }
    static func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: NSColor) {
        oval(x, y, r, r, color)
    }
    static func path(_ points: [CGPoint], _ color: NSColor, width: CGFloat = 0, closed: Bool = false) {
        guard let first = points.first else { return }
        let line = NSBezierPath()
        line.move(to: first)
        for p in points.dropFirst() { line.line(to: p) }
        if closed { line.close() }
        if width == 0 {
            color.setFill(); line.fill()
        } else {
            line.lineCapStyle = .round
            line.lineJoinStyle = .round
            line.lineWidth = width
            color.setStroke()
            line.stroke()
        }
    }
    static func text(
        _ string: String, _ x: CGFloat, _ midY: CGFloat, _ size: CGFloat,
        _ color: NSColor = .ink, weight: NSFont.Weight = .medium, center: Bool = false, spacing: CGFloat = 0
    ) {
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        let style: [NSAttributedString.Key: Any] = [.foregroundColor: color, .font: font, .kern: spacing]
        let t = string as NSString
        let bounds = t.size(withAttributes: style)
        t.draw(
            at: CGPoint(x: x - (center ? bounds.width / 2 : 0), y: midY - bounds.height / 2),
            withAttributes: style)
    }

}
