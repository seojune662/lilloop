import CoreGraphics
import Foundation
import LoopCore

/// Thin strokes on a pale or dark background are not filled components.
/// Match long upper and lower transitions, then demand evidence of *both*
/// sides. This keeps runs of text, shadows and one-off separators out.
enum BoxEdges {
    struct Run {
        let start: Int, end: Int, y: Int, sign: Int
        var width: Int { end - start }
    }
    static func outlined(_ bytes: UnsafePointer<UInt8>, width w: Int, height h: Int, bounds: CGRect) throws -> [CGRect]
    {
        let sx = bounds.width / CGFloat(w), sy = bounds.height / CGFloat(h)
        let minWidth = max(14, Int(26 / sx)), minHeight = max(9, Int(13 / sy))
        guard w > minWidth, h > minHeight else { return [] }
        @inline(__always) func changed(_ p: Int, _ q: Int, _ threshold: Int) -> Bool {
            abs(Int(bytes[p]) - Int(bytes[q])) >= threshold || abs(Int(bytes[p + 1]) - Int(bytes[q + 1])) >= threshold
                || abs(Int(bytes[p + 2]) - Int(bytes[q + 2])) >= threshold
        }
        @inline(__always) func transition(_ p: Int, _ step: Int) -> Bool {
            if changed(p, p - step, 7) { return true }
            return changed(p, p - step, 3) && changed(p + step, p - 2 * step, 6)
        }
        // Textures can generate long noisy runs. A real lip has a
        // consistent transition direction and color along its length.
        func tone(_ p: Int) -> Int { Int(bytes[p]) + Int(bytes[p + 1]) + Int(bytes[p + 2]) }
        func direction(_ p: Int, _ step: Int) -> Int {
            let first = tone(p) - tone(p - step)
            let delta = abs(first) >= 14 ? first : tone(p + step) - tone(p - 2 * step)
            return delta > 0 ? 1 : -1
        }
        func edgeSign(_ left: Int, _ right: Int, _ y: Int) -> Int? {
            let mid = 4 * (y * w + (left + right) / 2)
            let sign = direction(mid, 4 * w)
            let color = tone(mid)
            var n = 0
            for i in 1...21 {
                let p = 4 * (y * w + left + (right - left) * i / 22)
                if direction(p, 4 * w) == sign && abs(tone(p) - color) < 42 { n += 1 }
            }
            return n >= 18 ? sign : nil
        }
        var runs = [Run]()
        var boxes = [CGRect]()
        for y in 2..<(h - 1) {
            if y % 32 == 0 { try Task.checkCancellation() }
            var left = -1
            for x in 0...w {
                let p = 4 * (y * w + x)
                if x < w && bytes[p + 3] > 216 && transition(p, 4 * w) {
                    if left < 0 { left = x }
                } else if left >= 0 {
                    if x - left >= minWidth && x - left < w - 5 && runs.count < 512, let sign = edgeSign(left, x, y) {
                        runs.append(Run(start: left, end: x, y: y, sign: sign))
                    }
                    left = -1
                }
            }
        }
        let tolerance = max(5, Int(19 / sx))
        func hasSide(_ x: Int, _ a: Int, _ b: Int, _ sign: Int) -> Bool {
            // In a capsule the ends of the long top stroke are almost half
            // a control height away from the sides. Validate a short curved
            // arc near the centre as well as long straight vertical edges.
            let inset = max(3, (b - a) / 6)
            let radius = min(Int(38 / sx), (b - a) / 2 + 4)
            let reach = max(tolerance, radius)
            let lo = max(2, x - reach), hi = min(w - 2, x + reach)
            guard lo <= hi else { return false }
            for col in lo...hi {
                var changes = 0
                for i in 0..<9 {
                    let p = 4 * (w * (a + inset + (b - a - inset * 2) * i / 8) + col)
                    if transition(p, 4) && direction(p, 4) == sign { changes += 1 }
                }
                if changes >= 8 { return true }
            }
            if b - a < 16 || b - a > Int(80 / sy) { return false }
            let center = (a + b) / 2
            let step = max(2, (b - a) / 10)
            for col in lo...hi {
                let middle = 4 * (w * center + col)
                guard transition(middle, 4), direction(middle, 4) == sign else { continue }
                var hits = 0
                for delta in [-2, -1, 1, 2] {
                    let deviation = max(2, (b - a) * delta * delta / 55)
                    for sample in max(2, col - deviation)...min(w - 2, col + deviation) {
                        let p = 4 * (w * (center + delta * step) + sample)
                        if transition(p, 4) && direction(p, 4) == sign { hits += 1; break }
                    }
                }
                if hits == 4 { return true }
            }
            return false
        }
        for (i, top) in runs.enumerated() {
            for base in runs.dropFirst(i + 1) {
                guard base.y - top.y >= minHeight else { continue }
                if base.y - top.y > min(h * 4 / 5, top.width * 2) { break }
                guard top.sign != base.sign, abs(top.start - base.start) <= tolerance,
                    abs(top.end - base.end) <= tolerance,
                    hasSide(top.start, top.y, base.y, top.sign), hasSide(top.end, top.y, base.y, -top.sign)
                else { continue }
                let r = CGRect(
                    x: bounds.minX + CGFloat(top.start) * sx, y: bounds.maxY - CGFloat(base.y) * sy,
                    width: CGFloat(top.width) * sx, height: CGFloat(base.y - top.y) * sy)
                if !boxes.contains(where: {
                    abs($0.maxY - r.maxY) <= 6 && abs($0.midX - r.midX) < 8 && abs($0.width - r.width) < 32
                }) {
                    boxes.append(r)
                }
                if boxes.count >= 90 { return boxes }
                break
            }
        }
        return boxes
    }
}
