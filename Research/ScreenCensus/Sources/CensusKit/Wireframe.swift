import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A drawing of what was recognised: outlines only, on a blank sheet. No
/// pixel of the screen is copied into it.
public enum Wireframe {
    public struct Mark: Sendable {
        public var rect: CGRect
        public var red: CGFloat, green: CGFloat, blue: CGFloat
        public var width: CGFloat
        public var dashed: Bool
        public var fill: CGFloat
        public init(
            _ rect: CGRect, red: CGFloat, green: CGFloat, blue: CGFloat, width: CGFloat = 1, dashed: Bool = false,
            fill: CGFloat = 0
        ) {
            self.rect = rect
            self.red = red
            self.green = green
            self.blue = blue
            self.width = width
            self.dashed = dashed
            self.fill = fill
        }
    }

    static func colour(_ kind: Kind) -> (CGFloat, CGFloat, CGFloat) {
        switch kind {
        case .button: (0.10, 0.62, 0.30)
        case .toggle: (0.00, 0.60, 0.62)
        case .link: (0.10, 0.40, 0.90)
        case .menu, .tab: (0.50, 0.30, 0.85)
        case .field: (0.92, 0.52, 0.08)
        case .slider, .knob, .scrollbar, .progress: (0.86, 0.22, 0.55)
        case .text, .heading: (0.30, 0.30, 0.34)
        case .image: (0.60, 0.40, 0.20)
        case .separator, .rule: (0.86, 0.16, 0.16)
        case .box: (0.80, 0.10, 0.75)
        case .mark: (0.95, 0.55, 0.00)
        case .window: (0.05, 0.05, 0.05)
        default: (0.70, 0.72, 0.76)
        }
    }

    /// Marks for one reading of a window.
    public static func marks(_ census: Census) -> [Mark] {
        var marks = [Mark]()
        for item in census.items where !item.flags.contains(.covered) {
            let (r, g, b) = colour(item.kind)
            let rect = item.contact
            switch item.kind {
            case .text, .heading: continue
            case .separator, .rule:
                marks.append(Mark(rect, red: r, green: g, blue: b, width: 1, fill: 0.9))
            case .box:
                marks.append(Mark(rect, red: r, green: g, blue: b, width: 1.5, dashed: true, fill: 0.05))
            case .mark:
                marks.append(Mark(rect, red: r, green: g, blue: b, width: 1, dashed: true, fill: 0.10))
            default:
                marks.append(
                    Mark(
                        rect, red: r, green: g, blue: b, width: item.kind.isControl ? 1.5 : 0.75,
                        fill: item.kind.isControl ? 0.12 : 0))
            }
        }
        for line in census.lines {
            marks.append(Mark(line.rect, red: 0.30, green: 0.30, blue: 0.34, width: 0.5, fill: 0.10))
            for word in line.words { marks.append(Mark(word, red: 0.30, green: 0.30, blue: 0.34, width: 0, fill: 0.28)) }
        }
        return marks
    }

    public static func draw(_ marks: [Mark], in frame: CGRect, scale: CGFloat = 2) -> CGImage? {
        let w = Int((frame.width * scale).rounded()), h = Int((frame.height * scale).rounded())
        guard w > 0, h > 0,
            let context = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: w, height: h))
        // Top-left origin, in points.
        context.translateBy(x: 0, y: CGFloat(h))
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -frame.minX, y: -frame.minY)
        for mark in marks {
            if mark.fill > 0 {
                context.setFillColor(CGColor(red: mark.red, green: mark.green, blue: mark.blue, alpha: mark.fill))
                context.fill(mark.rect)
            }
            guard mark.width > 0 else { continue }
            context.setStrokeColor(CGColor(red: mark.red, green: mark.green, blue: mark.blue, alpha: 1))
            context.setLineWidth(mark.width)
            context.setLineDash(phase: 0, lengths: mark.dashed ? [4, 3] : [])
            context.stroke(mark.rect.insetBy(dx: mark.width / 2, dy: mark.width / 2))
        }
        return context.makeImage()
    }

    @discardableResult
    public static func write(_ image: CGImage, to url: URL) -> Bool {
        guard
            let target = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { return false }
        CGImageDestinationAddImage(target, image, nil)
        return CGImageDestinationFinalize(target)
    }
}
