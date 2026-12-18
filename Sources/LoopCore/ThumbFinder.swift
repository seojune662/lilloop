import CoreGraphics
import Foundation

/// A picture of part of a window: eight bits each of red, green, blue and
/// alpha, rows from the top. It lives for one reading and is then dropped.
package struct Bitmap: Sendable {
    package let width: Int
    package let height: Int
    /// Pixels to a point.
    package let scale: CGFloat
    package let pixels: [UInt8]

    package init?(width: Int, height: Int, scale: CGFloat, pixels: [UInt8]) {
        guard width > 0, height > 0, scale > 0, pixels.count == width * height * 4 else { return nil }
        self.width = width
        self.height = height
        self.scale = scale
        self.pixels = pixels
    }
}

/// A scroll bar's knob as it is drawn, for apps that do not say where
/// theirs is. Points from the top-left corner of the picture.
package struct Thumb: Sendable, Equatable {
    package let axis: Handle.Axis
    package let knob: CGRect
    /// The bare lane the knob lies in, knob included.
    package let track: CGRect
}

/// Finds drawn scroll bar knobs by shape alone: a thin, evenly coloured
/// bar with clean ends, lying in a bare lane of one colour, with the edge
/// of its pane or of the window right beside it. No model and no text.
package enum ThumbFinder {
    private struct Colour: Equatable {
        var r: Int, g: Int, b: Int
        func far(from o: Colour) -> Int { max(abs(r - o.r), abs(g - o.g), abs(b - o.b)) }
    }

    /// The picture as a bar standing upright would see it: `along` runs
    /// down the bar and `across` over it.
    private struct View {
        let image: Bitmap
        let upright: Bool
        var across: Int { upright ? image.width : image.height }
        var along: Int { upright ? image.height : image.width }
        func at(_ a: Int, _ l: Int) -> Colour {
            let x = upright ? a : l, y = upright ? l : a
            let i = (y * image.width + x) * 4
            return image.pixels.withUnsafeBufferPointer { p in Colour(r: Int(p[i]), g: Int(p[i + 1]), b: Int(p[i + 2])) }
        }
    }

    private static let same = 9
    private static let distinct = 20

    /// Every knob of this direction that crosses `near`, a rectangle in
    /// points. The whole picture is used to follow a knob to its ends.
    package static func find(_ axis: Handle.Axis, in image: Bitmap, near: CGRect) -> [Thumb] {
        let view = View(image: image, upright: axis == .vertical)
        let s = image.scale
        let region = axis == .vertical ? near : CGRect(x: near.minY, y: near.minX, width: near.height, height: near.width)
        let a0 = max(0, Int((region.minX * s).rounded(.down))), a1 = min(view.across - 1, Int((region.maxX * s).rounded(.up)))
        let l0 = max(0, Int((region.minY * s).rounded(.down))), l1 = min(view.along - 1, Int((region.maxY * s).rounded(.up)))
        guard a1 - a0 >= 4, l1 - l0 >= 4 else { return [] }
        let thin = Int((3.5 * s).rounded()), thick = Int((16 * s).rounded())
        var found = [(a0: Int, a1: Int, l0: Int, l1: Int, t0: Int, t1: Int)]()
        // A few lines across the region are enough to meet every knob in it.
        let stride = max(2, Int(5 * s))
        var line = l0 + stride / 2
        while line <= l1 {
            defer { line += stride }
            var a = a0
            while a <= a1 {
                // A run of one colour, as wide as a knob is thick.
                let colour = view.at(a, line)
                var end = a
                while end + 1 < view.across, end - a <= thick, view.at(end + 1, line).far(from: colour) <= same { end += 1 }
                defer { a = end + 1 }
                let width = end - a + 1
                guard width >= thin, width <= thick, a >= 3, end + 3 < view.across else { continue }
                if found.contains(where: { $0.a0 <= end && $0.a1 >= a && $0.l0 <= line && $0.l1 >= line }) { continue }
                if let knob = trace(view, from: a, to: end, at: line, colour: colour, scale: s) { found.append(knob) }
            }
        }
        return found.map { k in
            let knob = CGRect(
                x: CGFloat(k.a0) / s, y: CGFloat(k.l0) / s, width: CGFloat(k.a1 - k.a0 + 1) / s,
                height: CGFloat(k.l1 - k.l0 + 1) / s)
            let track = CGRect(x: knob.minX, y: CGFloat(k.t0) / s, width: knob.width, height: CGFloat(k.t1 - k.t0 + 1) / s)
            func turned(_ r: CGRect) -> CGRect {
                axis == .vertical ? r : CGRect(x: r.minY, y: r.minX, width: r.height, height: r.width)
            }
            return Thumb(axis: axis, knob: turned(knob), track: turned(track))
        }
    }

    /// Follows a candidate both ways from one line across it. Nil unless
    /// everything about it is as a knob would be.
    private static func trace(_ view: View, from a0: Int, to a1: Int, at line: Int, colour: Colour, scale s: CGFloat)
        -> (a0: Int, a1: Int, l0: Int, l1: Int, t0: Int, t1: Int)?
    {
        let middle = (a0 + a1) / 2, width = a1 - a0 + 1
        // The lane on either side, past the soft edge of the bar.
        let gap = max(2, Int(s))
        guard a0 - gap - 1 >= 0, a1 + gap + 1 < view.across else { return nil }
        let lane = view.at(a0 - gap, line)
        guard lane.far(from: colour) >= distinct, view.at(a1 + gap, line).far(from: lane) <= same,
            view.at(a0 - gap - 1, line).far(from: lane) <= same
        else { return nil }
        // Along the bar while its middle keeps its colour and the lane
        // stays bare on both sides.
        func bare(_ l: Int) -> Bool {
            view.at(a0 - gap, l).far(from: lane) <= same && view.at(a1 + gap, l).far(from: lane) <= same
        }
        var top = line, bottom = line
        while top > 0, view.at(middle, top - 1).far(from: colour) <= same, bare(top - 1) { top -= 1 }
        while bottom + 1 < view.along, view.at(middle, bottom + 1).far(from: colour) <= same, bare(bottom + 1) { bottom += 1 }
        let length = bottom - top + 1
        guard CGFloat(length) >= 16 * s, length >= 3 * width else { return nil }
        // Each end gives way to the lane within the length of a rounded cap.
        // Anything else is the side of a larger shape.
        func ends(_ from: Int, _ step: Int) -> Int? {
            var l = from
            for _ in 0...(width / 2 + gap + 2) {
                l += step
                guard l >= 0, l < view.along else { return nil }
                let here = view.at(middle, l)
                if here.far(from: lane) <= same { return l }
                // Still fading from the bar's colour towards the lane's.
                guard here.far(from: colour) < colour.far(from: lane) + same, bare(l) else { return nil }
            }
            return nil
        }
        // A knob that reaches the very end of the picture has an end that
        // cannot be seen. Leave it.
        guard let above = ends(top, -1), let below = ends(bottom, 1) else { return nil }
        // Straight sides and one colour all the way along.
        for part in 1...5 {
            let l = top + length * part / 6
            guard view.at(a0 + 1, l).far(from: colour) <= same + 6, view.at(a1 - 1, l).far(from: colour) <= same + 6,
                view.at(middle, l).far(from: colour) <= same
            else { return nil }
            var left = middle, right = middle
            while left > 0, view.at(left - 1, l).far(from: colour) <= same + 6 { left -= 1 }
            while right + 1 < view.across, view.at(right + 1, l).far(from: colour) <= same + 6 { right += 1 }
            guard abs(left - a0) <= 2, abs(right - a1) <= 2 else { return nil }
        }
        // A scroll bar hugs the far edge of what it scrolls: within a few
        // points past it the lane ends, at the same place all along it, or
        // the picture does. A stroke of a letter or a rule in the middle
        // of a page has nothing of the kind.
        let reach = Int(14 * s)
        func edge(_ l: Int) -> Int? {
            var a = a1 + gap
            while a < view.across, a - a1 <= reach {
                if view.at(a, l).far(from: lane) > same { return a }
                a += 1
            }
            return a >= view.across ? view.across : nil
        }
        guard let wall = edge(line) else { return nil }
        for part in 0...6 {
            let l = top + (length - 1) * part / 6
            guard let here = edge(l), abs(here - wall) <= 1 else { return nil }
        }
        // The bare lane beyond each end is where the knob can go.
        func stretch(_ from: Int, _ step: Int) -> Int {
            var l = from
            while l + step >= 0, l + step < view.along, view.at(middle, l + step).far(from: lane) <= same, bare(l + step),
                edge(l + step).map({ abs($0 - wall) <= 1 }) ?? false
            {
                l += step
            }
            return l
        }
        let t0 = stretch(above, -1), t1 = stretch(below, 1)
        // The soft ends belong to the knob.
        return (a0, a1, above + 1, below - 1, t0, t1)
    }
}
