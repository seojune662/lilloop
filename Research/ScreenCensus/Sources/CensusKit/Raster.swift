import CoreGraphics
import Foundation

/// Brightness of one captured window, kept only while it is measured. It is
/// never written to disk, and nothing in it is read as text.
public struct Raster: Sendable {
    public let width: Int
    public let height: Int
    /// Pixels per point.
    public let scale: CGFloat
    /// Global position of the top-left pixel, in points.
    public let origin: CGPoint
    public var luma: [UInt8]

    public init(width: Int, height: Int, scale: CGFloat, origin: CGPoint, luma: [UInt8]) {
        precondition(luma.count == width * height)
        self.width = width
        self.height = height
        self.scale = scale
        self.origin = origin
        self.luma = luma
    }

    /// One conversion to grey does the colour maths for every pixel.
    public init?(_ image: CGImage, frame: CGRect) {
        let w = image.width, h = image.height
        guard w > 1, h > 1, frame.width > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: w * h)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return false }
            context.interpolationQuality = .none
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }
        self.init(width: w, height: h, scale: CGFloat(w) / frame.width, origin: frame.origin, luma: bytes)
    }

    /// A rectangle in global points, as whole pixels inside the raster.
    func pixels(_ rect: CGRect) -> (x0: Int, y0: Int, x1: Int, y1: Int)? {
        let x0 = max(0, Int(((rect.minX - origin.x) * scale).rounded()))
        let y0 = max(0, Int(((rect.minY - origin.y) * scale).rounded()))
        let x1 = min(width, Int(((rect.maxX - origin.x) * scale).rounded()))
        let y1 = min(height, Int(((rect.maxY - origin.y) * scale).rounded()))
        return x1 > x0 && y1 > y0 ? (x0, y0, x1, y1) : nil
    }

    func points(x0: Int, y0: Int, x1: Int, y1: Int) -> CGRect {
        CGRect(
            x: origin.x + CGFloat(x0) / scale, y: origin.y + CGFloat(y0) / scale, width: CGFloat(x1 - x0) / scale,
            height: CGFloat(y1 - y0) / scale)
    }
}

/// A straight step in brightness: one side of a box, or one side of a line.
public struct Segment: Sendable, Equatable {
    public enum Axis: Sendable { case horizontal, vertical }
    public let axis: Axis
    /// The boundary lies between pixel `at - 1` and pixel `at`.
    public let at: Int
    public let from: Int
    public let to: Int
    /// +1 when it gets brighter going down or right.
    public let sign: Int
    /// Mean step, out of 255.
    public let strength: Int
    public var length: Int { to - from }
}

public enum Edges {
    public struct Options: Sendable {
        /// The smallest step in brightness that counts, out of 255.
        public var threshold = 5
        /// The shortest run that counts, in points.
        public var minimum: CGFloat = 10
        /// A run may be interrupted by this many pixels, for a glyph or a
        /// rounded corner that crosses it.
        public var gap = 2
        public init() {}
    }

    /// Every straight horizontal and vertical step in the raster.
    public static func segments(in raster: Raster, options: Options = Options()) -> [Segment] {
        let w = raster.width, h = raster.height
        let least = max(6, Int((options.minimum * raster.scale).rounded()))
        let t = options.threshold
        var found = [Segment]()
        found.reserveCapacity(4096)
        // Vertical runs are followed down each column while the rows are
        // walked once, so memory is read in order.
        var start = [Int32](repeating: -1, count: w)
        var total = [Int32](repeating: 0, count: w)
        var sign = [Int8](repeating: 0, count: w)
        var pause = [Int8](repeating: 0, count: w)
        raster.luma.withUnsafeBufferPointer { luma in
            for y in 0..<h {
                let row = y * w
                // Horizontal: this row against the one above.
                if y > 0 {
                    let above = row - w
                    var x = 0
                    while x < w {
                        let d = Int(luma[row + x]) - Int(luma[above + x])
                        if d >= t || d <= -t {
                            let positive = d > 0
                            let begin = x
                            var sum = 0
                            var last = x
                            var holes = 0
                            while x < w {
                                let e = Int(luma[row + x]) - Int(luma[above + x])
                                if (positive && e >= t) || (!positive && e <= -t) {
                                    sum += abs(e)
                                    last = x
                                    holes = 0
                                } else {
                                    holes += 1
                                    if holes > options.gap { break }
                                }
                                x += 1
                            }
                            let end = last + 1
                            if end - begin >= least {
                                found.append(
                                    Segment(
                                        axis: .horizontal, at: y, from: begin, to: end, sign: positive ? 1 : -1,
                                        strength: sum / (end - begin)))
                            }
                            x = max(end, begin + 1)
                        } else {
                            x += 1
                        }
                    }
                }
                // Vertical: each pixel against its left neighbour.
                var x = 1
                while x < w {
                    let d = Int(luma[row + x]) - Int(luma[row + x - 1])
                    let s: Int8 = d >= t ? 1 : (d <= -t ? -1 : 0)
                    if start[x] >= 0 {
                        if s == sign[x] {
                            total[x] += Int32(abs(d))
                            pause[x] = 0
                        } else {
                            pause[x] += 1
                            if Int(pause[x]) > options.gap {
                                let end = y - Int(pause[x]) + 1
                                let length = end - Int(start[x])
                                if length >= least {
                                    found.append(
                                        Segment(
                                            axis: .vertical, at: x, from: Int(start[x]), to: end, sign: Int(sign[x]),
                                            strength: Int(total[x]) / length))
                                }
                                start[x] = -1
                            }
                        }
                    }
                    if start[x] < 0, s != 0 {
                        start[x] = Int32(y)
                        sign[x] = s
                        total[x] = Int32(abs(d))
                        pause[x] = 0
                    }
                    x += 1
                }
            }
            for x in 1..<w where start[x] >= 0 {
                let end = h - Int(pause[x])
                let length = end - Int(start[x])
                if length >= least {
                    found.append(
                        Segment(
                            axis: .vertical, at: x, from: Int(start[x]), to: end, sign: Int(sign[x]),
                            strength: Int(total[x]) / length))
                }
            }
        }
        return sharpest(found)
    }

    /// A soft shadow is a ramp: the same step again on the next row, and the
    /// next. Keep the strongest of each such stack and drop the rest.
    static func sharpest(_ segments: [Segment]) -> [Segment] {
        var kept = [Segment]()
        kept.reserveCapacity(segments.count)
        for axis in [Segment.Axis.horizontal, .vertical] {
            let lines = segments.filter { $0.axis == axis }.sorted { ($0.at, $0.from) < ($1.at, $1.from) }
            var dropped = [Bool](repeating: false, count: lines.count)
            var first = 0
            for i in lines.indices {
                while first < i, lines[first].at < lines[i].at - 1 { first += 1 }
                for j in first..<i where lines[j].at == lines[i].at - 1 && lines[j].sign == lines[i].sign {
                    let shared = min(lines[i].to, lines[j].to) - max(lines[i].from, lines[j].from)
                    guard shared * 10 >= min(lines[i].length, lines[j].length) * 7 else { continue }
                    if lines[j].strength >= lines[i].strength { dropped[i] = true } else { dropped[j] = true }
                }
            }
            for i in lines.indices where !dropped[i] { kept.append(lines[i]) }
        }
        return kept
    }
}
