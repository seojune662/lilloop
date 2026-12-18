import CoreGraphics

@testable import CensusKit

/// A sheet to draw test pictures on, two pixels to the point, placed
/// somewhere other than the origin so that offsets are exercised too.
struct Canvas {
    let scale: CGFloat = 2
    let origin: CGPoint
    let width: Int
    let height: Int
    var luma: [UInt8]

    init(_ size: CGSize, ground: UInt8 = 244, origin: CGPoint = CGPoint(x: 100, y: 50)) {
        self.origin = origin
        width = Int(size.width * 2)
        height = Int(size.height * 2)
        luma = [UInt8](repeating: ground, count: width * height)
    }

    var frame: CGRect { CGRect(x: origin.x, y: origin.y, width: CGFloat(width) / 2, height: CGFloat(height) / 2) }
    var raster: Raster { Raster(width: width, height: height, scale: scale, origin: origin, luma: luma) }

    private func pixels(_ rect: CGRect) -> (Int, Int, Int, Int) {
        (
            max(0, Int(((rect.minX - origin.x) * scale).rounded())), max(0, Int(((rect.minY - origin.y) * scale).rounded())),
            min(width, Int(((rect.maxX - origin.x) * scale).rounded())),
            min(height, Int(((rect.maxY - origin.y) * scale).rounded()))
        )
    }

    mutating func fill(_ rect: CGRect, _ value: UInt8) {
        let (x0, y0, x1, y1) = pixels(rect)
        guard x1 > x0, y1 > y0 else { return }
        for y in y0..<y1 { for x in x0..<x1 { luma[y * width + x] = value } }
    }

    /// A border drawn just inside the rectangle, `thick` pixels wide.
    mutating func outline(_ rect: CGRect, _ value: UInt8, thick: Int = 1, inside: UInt8? = nil) {
        if let inside { fill(rect, inside) }
        let t = CGFloat(thick) / scale
        fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: t), value)
        fill(CGRect(x: rect.minX, y: rect.maxY - t, width: rect.width, height: t), value)
        fill(CGRect(x: rect.minX, y: rect.minY, width: t, height: rect.height), value)
        fill(CGRect(x: rect.maxX - t, y: rect.minY, width: t, height: rect.height), value)
    }

    /// Cut the four corners back to the ground, as a rounded shape does.
    mutating func round(_ rect: CGRect, radius: CGFloat, ground: UInt8 = 244) {
        let (x0, y0, x1, y1) = pixels(rect)
        let r = Int(radius * scale)
        for y in y0..<y1 {
            for x in x0..<x1 {
                let dx = x < x0 + r ? x0 + r - x : (x >= x1 - r ? x - (x1 - r - 1) : 0)
                let dy = y < y0 + r ? y0 + r - y : (y >= y1 - r ? y - (y1 - r - 1) : 0)
                if dx > 0, dy > 0, dx * dx + dy * dy > r * r { luma[y * width + x] = ground }
            }
        }
    }

    /// A word made of plain blocks for letters, a point apart. As in real
    /// writing the letters are not all one height, so their tops and feet
    /// do not add up to one straight line. The first is full height.
    @discardableResult
    mutating func word(at point: CGPoint, letters: Int, size: CGFloat, value: UInt8 = 30) -> CGRect {
        let wide = (size * 0.5 * scale).rounded() / scale
        var x = point.x
        for letter in 0..<letters {
            let top: CGFloat = letter % 2 == 1 ? 1.5 : 0, foot: CGFloat = letter % 3 == 2 ? 1.5 : 0
            fill(CGRect(x: x, y: point.y + top, width: wide, height: size - top - foot), value)
            x += wide + 1
        }
        return CGRect(x: point.x, y: point.y, width: x - 1 - point.x, height: size)
    }

    /// Words on one line with a space between them. Returns the ink of the
    /// line and of each word.
    @discardableResult
    mutating func line(at point: CGPoint, words: [Int], size: CGFloat, value: UInt8 = 30) -> (CGRect, [CGRect]) {
        var rects = [CGRect]()
        var x = point.x
        for letters in words {
            let rect = word(at: CGPoint(x: x, y: point.y), letters: letters, size: size, value: value)
            rects.append(rect)
            x = rect.maxX + (size * 0.4 * scale).rounded() / scale
        }
        return (rects.dropFirst().reduce(rects[0]) { $0.union($1) }, rects)
    }
}

func near(_ a: CGRect, _ b: CGRect, _ slack: CGFloat = 0.01) -> Bool {
    abs(a.minX - b.minX) <= slack && abs(a.minY - b.minY) <= slack && abs(a.maxX - b.maxX) <= slack
        && abs(a.maxY - b.maxY) <= slack
}
