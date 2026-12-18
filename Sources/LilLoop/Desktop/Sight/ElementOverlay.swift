import AppKit
import LoopCore
import ImageIO

/// The top stroke is the *same* y value as the collision surface. A faint
/// body outline makes the target understandable without covering the UI.
enum ElementInk {
    static func draw(_ maps: [Landmarks], in viewport: CGRect, context c: CGContext) {
        c.saveGState()
        defer { c.restoreGState() }
        c.translateBy(x: -viewport.minX, y: -viewport.minY)
        c.setLineCap(.round)
        c.setLineJoin(.round)
        func edge(_ r: CGRect, _ kind: VisibleObject.Kind?) {
            guard r.width >= 6, r.height > 0, r.intersects(viewport) else { return }
            let color: CGColor
            switch kind {
            case .text: color = CGColor(srgbRed: 0.45, green: 0.29, blue: 0.99, alpha: 1)
            case .icon, .button, .field, .slider: color = CGColor(srgbRed: 0.00, green: 0.64, blue: 0.47, alpha: 1)
            case .separator: color = CGColor(srgbRed: 0.96, green: 0.51, blue: 0.10, alpha: 1)
            default: color = CGColor(srgbRed: 0.02, green: 0.49, blue: 0.99, alpha: 1)
            }
            let radius = min(7, min(r.width, r.height) * 0.22)
            if kind != .separator && kind != .text {
                let path = CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
                c.setStrokeColor(color.copy(alpha: 0.52)!)
                c.setFillColor(color.copy(alpha: 0.042)!)
                c.setLineWidth(1.1)
                c.addPath(path)
                c.drawPath(using: .fillStroke)
            }
            let x = kind == .text || kind == .separator ? 0 : radius
            let points = [CGPoint(x: r.minX + x, y: r.maxY), CGPoint(x: r.maxX - x, y: r.maxY)]
            c.setStrokeColor(CGColor(gray: 1, alpha: 0.86))
            c.setLineWidth(3.2)
            c.strokeLineSegments(between: points)
            c.setStrokeColor(color)
            c.setLineWidth(kind == .text ? 1.45 : 1.9)
            c.strokeLineSegments(between: points)
        }
        for map in maps where map.count > 0 {
            guard let view = WindowExposure(frame: map.window, display: viewport, covers: map.covers) else { continue }
            c.saveGState()
            c.clip(to: view.regions.map { $0.offsetBy(dx: map.window.minX, dy: map.window.minY) })
            for line in map.visibleUprights(in: viewport) {
                let points = [CGPoint(x: line.midX, y: line.minY), CGPoint(x: line.midX, y: line.maxY)]
                c.setStrokeColor(CGColor(gray: 1, alpha: 0.9))
                c.setLineWidth(4)
                c.strokeLineSegments(between: points)
                c.setStrokeColor(CGColor(srgbRed: 0.96, green: 0.36, blue: 0.12, alpha: 1))
                c.setLineWidth(2)
                c.strokeLineSegments(between: points)
            }
            for box in map.boxes { edge(box, nil) }
            for element in map.elements { edge(element.rect, element.kind) }
            c.restoreGState()
        }
    }

    #if DEBUG
    // Test-only replay for an explicitly supplied file. No live capture
    // or screen recording path is allowed to write an image to disk.
    static func inspect(_ image: CGImage, map: Landmarks, at url: URL) throws {
        guard !FileManager.default.fileExists(atPath: url.path), image.width <= 8192, image.height <= 8192,
            let c = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw CocoaError(.fileWriteUnknown) }
        c.scaleBy(x: CGFloat(image.width) / map.window.width, y: CGFloat(image.height) / map.window.height)
        c.draw(image, in: CGRect(origin: .zero, size: map.window.size))
        draw([map], in: map.window, context: c)
        guard let frame = c.makeImage(),
            let out = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(out, frame, nil)
        if !CGImageDestinationFinalize(out) { throw CocoaError(.fileWriteUnknown) }
    }
    #endif
}

/// Only exists during an explicit preview. The panel never takes focus,
/// handles clicks, or enters the set of windows used for physics.
@MainActor final class ElementOverlay: NSView {
    private var marks: [Landmarks] = []
    private var viewport: CGRect = .zero
    private let sheet: NSPanel
    init() {
        sheet = NSPanel(
            contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered, defer: false)
        super.init(frame: .zero)
        sheet.isReleasedWhenClosed = false
        sheet.backgroundColor = .clear
        sheet.isOpaque = false
        sheet.hasShadow = false
        sheet.ignoresMouseEvents = true
        sheet.hidesOnDeactivate = false
        sheet.animationBehavior = .none
        sheet.collectionBehavior = [.fullScreenAuxiliary, .canJoinAllSpaces, .ignoresCycle]
        sheet.level = .init(rawValue: NSWindow.Level.floating.rawValue + 7)
    }
    required init?(coder: NSCoder) { nil }
    func show(_ maps: [Landmarks], in area: CGRect) {
        if sheet.contentView !== self { sheet.contentView = self }
        if area != viewport {
            viewport = area
            sheet.setFrame(area, display: false)
        }
        marks = maps
        needsDisplay = true
        if !sheet.isVisible { sheet.orderFrontRegardless() }
    }
    func dismiss() {
        sheet.orderOut(nil)
        sheet.contentView = nil
        marks = []
    }
    override func draw(_ dirtyRect: NSRect) {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        c.clear(dirtyRect)
        ElementInk.draw(marks, in: viewport, context: c)
    }
}
