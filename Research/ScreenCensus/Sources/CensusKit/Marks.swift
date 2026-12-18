import CoreGraphics
import Foundation

/// How much is going on in each small square of a picture: the number of
/// pixels that differ sharply from a neighbour. Writing and icons are busy,
/// a plain surface is not, and a soft shadow never counts.
public struct Activity: Sendable {
    /// Pixels along one side of a square.
    public let tile: Int
    public let columns: Int
    public let rows: Int
    public var counts: [UInt16]

    public static func measure(_ raster: Raster, size: CGFloat = 4, strong: Int = 24) -> Activity {
        let tile = max(2, Int((size * raster.scale).rounded()))
        let w = raster.width, h = raster.height
        let columns = (w + tile - 1) / tile, rows = (h + tile - 1) / tile
        var counts = [UInt16](repeating: 0, count: columns * rows)
        raster.luma.withUnsafeBufferPointer { luma in
            counts.withUnsafeMutableBufferPointer { counts in
                for y in 1..<h {
                    let row = y * w, above = row - w
                    let base = (y / tile) * columns
                    for x in 1..<w {
                        let here = Int(luma[row + x])
                        let across = here - Int(luma[row + x - 1]), down = here - Int(luma[above + x])
                        if across >= strong || across <= -strong || down >= strong || down <= -strong {
                            counts[base + x / tile] &+= 1
                        }
                    }
                }
            }
        }
        return Activity(tile: tile, columns: columns, rows: rows, counts: counts)
    }
}

/// Things that are drawn but that nothing else accounts for: writing the
/// app did not list, an icon, a doodle on a canvas. They are found by
/// taking away everything that is already known and seeing what is left.
public enum Marks {
    public struct Options: Sendable {
        /// Sharp pixels a square needs before it counts as busy.
        public var least = 4
        /// Squares that may be empty between two parts of one mark, along
        /// a line of writing.
        public var bridge = 1
        /// A known edge clears this much on either side of itself, in points.
        public var band: CGFloat = 2.5
        public init() {}
    }

    /// Bounding rectangles of the busy regions, in global points.
    ///
    /// - quiet: areas that are already accounted for.
    /// - outlines: boxes whose drawn border should not be taken for a mark.
    /// - strokes: drawn lines, likewise.
    public static func find(
        _ activity: Activity, in raster: Raster, quiet: [CGRect], outlines: [CGRect], strokes: [CGRect],
        options: Options = Options()
    ) -> [CGRect] {
        let columns = activity.columns, rows = activity.rows, tile = activity.tile
        var busy = activity.counts.map { Int($0) >= options.least }
        func clear(_ rect: CGRect) {
            let x0 = Int(((rect.minX - raster.origin.x) * raster.scale).rounded(.down))
            let y0 = Int(((rect.minY - raster.origin.y) * raster.scale).rounded(.down))
            let x1 = Int(((rect.maxX - raster.origin.x) * raster.scale).rounded(.up))
            let y1 = Int(((rect.maxY - raster.origin.y) * raster.scale).rounded(.up))
            guard x1 > 0, y1 > 0, x1 > x0, y1 > y0 else { return }
            let c0 = max(0, x0 / tile), c1 = min(columns - 1, (x1 - 1) / tile)
            let r0 = max(0, y0 / tile), r1 = min(rows - 1, (y1 - 1) / tile)
            guard c0 <= c1, r0 <= r1 else { return }
            for r in r0...r1 { for c in c0...c1 { busy[r * columns + c] = false } }
        }
        for rect in quiet { clear(rect.insetBy(dx: -1, dy: -1)) }
        let band = options.band
        for box in outlines {
            clear(CGRect(x: box.minX - band, y: box.minY - band, width: box.width + 2 * band, height: 2 * band))
            clear(CGRect(x: box.minX - band, y: box.maxY - band, width: box.width + 2 * band, height: 2 * band))
            clear(CGRect(x: box.minX - band, y: box.minY - band, width: 2 * band, height: box.height + 2 * band))
            clear(CGRect(x: box.maxX - band, y: box.minY - band, width: 2 * band, height: box.height + 2 * band))
        }
        for line in strokes { clear(line.insetBy(dx: -band, dy: -band)) }

        // Join busy squares that touch, and along a row also those with a
        // word-sized gap between them.
        var label = [Int32](repeating: -1, count: busy.count)
        var found = [CGRect]()
        var queue = [Int]()
        for start in busy.indices where busy[start] && label[start] < 0 {
            let id = Int32(found.count)
            var c0 = columns, c1 = -1, r0 = rows, r1 = -1
            var squares = 0, weight = 0
            queue.removeAll(keepingCapacity: true)
            queue.append(start)
            label[start] = id
            while let index = queue.popLast() {
                let r = index / columns, c = index % columns
                c0 = min(c0, c); c1 = max(c1, c); r0 = min(r0, r); r1 = max(r1, r)
                squares += 1
                weight += Int(activity.counts[index])
                for dr in -1...1 {
                    let nr = r + dr
                    guard nr >= 0, nr < rows else { continue }
                    let reach = dr == 0 ? 1 + options.bridge : 1
                    for dc in -reach...reach where dr != 0 || dc != 0 {
                        let nc = c + dc
                        guard nc >= 0, nc < columns else { continue }
                        let next = nr * columns + nc
                        if busy[next], label[next] < 0 {
                            label[next] = id
                            queue.append(next)
                        }
                    }
                }
            }
            let wide = c1 - c0 + 1, tall = r1 - r0 + 1
            // A single speck, a stretch of a line nobody claimed, or the
            // thin tracery of a grid is not a mark.
            let speck = squares == 1 && weight < options.least * 3
            let line = min(wide, tall) == 1 && max(wide, tall) >= 10
            let tracery = wide * tall >= 100 && squares * 5 < wide * tall
            guard !speck, !line, !tracery else {
                found.append(.null)
                continue
            }
            found.append(
                raster.points(
                    x0: c0 * tile, y0: r0 * tile, x1: min(raster.width, (c1 + 1) * tile),
                    y1: min(raster.height, (r1 + 1) * tile)))
        }
        return found.filter { !$0.isNull }
    }
}
