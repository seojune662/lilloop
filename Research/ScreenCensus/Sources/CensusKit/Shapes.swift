import CoreGraphics
import Foundation

/// What the straight steps add up to: hairlines, and closed boxes.
public struct Shapes: Sendable {
    /// A thin drawn line: a separator, an underline, one side of an outline.
    public struct Rule: Sendable, Equatable {
        public let rect: CGRect
        public let horizontal: Bool
    }
    public var rules: [Rule] = []
    public var boxes: [CGRect] = []
}

extension Shapes {
    /// Corners are usually rounded, so the straight part of a side stops
    /// short of the corner by the radius. Sides are matched with that slack.
    public static func find(_ segments: [Segment], in raster: Raster, radius: CGFloat = 14) -> Shapes {
        var shapes = Shapes()
        let scale = raster.scale
        let slack = Int((radius * scale).rounded()) + 2
        let thick = max(2, Int((3 * scale).rounded()))
        let horizontal = segments.filter { $0.axis == .horizontal }.sorted { ($0.at, $0.from) < ($1.at, $1.from) }
        let vertical = segments.filter { $0.axis == .vertical }.sorted { ($0.at, $0.from) < ($1.at, $1.from) }

        // Hairlines: two opposite steps a pixel or two apart.
        func rules(_ lines: [Segment], horizontal flat: Bool) -> [Bool] {
            var used = [Bool](repeating: false, count: lines.count)
            for i in lines.indices where !used[i] {
                for j in (i + 1)..<max(i + 1, lines.count) {
                    let gap = lines[j].at - lines[i].at
                    if gap > thick { break }
                    guard gap >= 1, !used[j], lines[j].sign == -lines[i].sign else { continue }
                    let from = max(lines[i].from, lines[j].from), to = min(lines[i].to, lines[j].to)
                    guard (to - from) * 10 >= max(lines[i].length, lines[j].length) * 8 else { continue }
                    used[i] = true
                    used[j] = true
                    let rect =
                        flat
                        ? raster.points(x0: from, y0: lines[i].at, x1: to, y1: lines[j].at)
                        : raster.points(x0: lines[i].at, y0: from, x1: lines[j].at, y1: to)
                    shapes.rules.append(Rule(rect: rect, horizontal: flat))
                    break
                }
            }
            return used
        }
        _ = rules(horizontal, horizontal: true)
        _ = rules(vertical, horizontal: false)

        // Boxes: a top and a bottom of about the same span, joined by a
        // left and a right side. The outside of a box, filled or outlined,
        // always steps one way at the top and left and the other way at
        // the bottom and right.
        //
        // A side lies at the end of the top or beyond it by the corner's
        // radius, never inside its span. And a corner is as round at one
        // end of a side as at the other, unless the side runs on past the
        // box, as it does when a divider closes a cell. The strokes of
        // letters meet none of this except by accident.
        let even = 2 + Int(scale.rounded())
        func side(near x: Int, outward: Int, from top: Int, to bottom: Int, sign: Int) -> Int? {
            let lowest = outward < 0 ? x - slack : x - 2
            let highest = outward < 0 ? x + 2 : x + slack
            // Binary search for the first column that can match.
            var low = 0, high = vertical.count
            while low < high {
                let mid = (low + high) / 2
                if vertical[mid].at < lowest { low = mid + 1 } else { high = mid }
            }
            var best: (Int, Int)?
            var index = low
            let need = max(4, (bottom - top - 2 * slack) * 7 / 10)
            while index < vertical.count, vertical[index].at <= highest {
                let line = vertical[index]
                index += 1
                guard line.sign == sign else { continue }
                let covered = min(line.to, bottom) - max(line.from, top)
                guard covered >= need, line.from <= top + slack + 2, line.to >= bottom - slack - 2 else { continue }
                let above = line.from - top, below = bottom - line.to
                if above >= -2, below >= -2, abs(above - below) > even { continue }
                let distance = abs(line.at - x)
                if distance < (best?.0 ?? .max) { best = (distance, line.at) }
            }
            return best?.1
        }
        let least = Int((8 * scale).rounded())
        for (i, top) in horizontal.enumerated() {
            // A box cut by dividers closes at every divider and again at
            // its own bottom. The nearest closing is its first cell and the
            // farthest is the box itself; both are kept.
            var nearest: CGRect?
            var farthest: CGRect?
            for bottom in horizontal[(i + 1)...] {
                let height = bottom.at - top.at
                guard height >= least else { continue }
                guard bottom.sign == -top.sign, abs(bottom.from - top.from) <= slack, abs(bottom.to - top.to) <= slack
                else { continue }
                // The sides step the way the top does on the left, and the
                // other way on the right.
                guard
                    let left = side(
                        near: min(top.from, bottom.from), outward: -1, from: top.at, to: bottom.at, sign: top.sign),
                    let right = side(
                        near: max(top.to, bottom.to), outward: 1, from: top.at, to: bottom.at, sign: -top.sign),
                    right - left >= least
                else { continue }
                // Each of the two is as far from one side as from the other.
                guard abs((top.from - left) - (right - top.to)) <= even,
                    abs((bottom.from - left) - (right - bottom.to)) <= even
                else { continue }
                let rect = raster.points(x0: left, y0: top.at, x1: right, y1: bottom.at)
                if nearest == nil { nearest = rect } else { farthest = rect }
            }
            for rect in [nearest, farthest].compactMap({ $0 })
            where !shapes.boxes.contains(where: { $0.similarity(to: rect) > 0.9 }) {
                shapes.boxes.append(rect)
            }
        }
        return shapes
    }
}
