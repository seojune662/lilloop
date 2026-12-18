import CoreGraphics
import Foundation
import LoopCore
import Vision

/// Find writing by its shape, without transcribing the contents. Vision can
/// split one line at a language change and miss short labels. Small connected
/// strokes fill those gaps and also give us the bounds of icon-only controls.
enum DetailDetector {
    private struct Run {
        var box: CGRect
        var strokes: Int
        var vision: Bool
    }

    static func read(
        _ bytes: UnsafePointer<UInt8>, image: CGImage, bounds: CGRect, objects: [VisibleObject]
    ) throws -> [VisibleObject] {
        let w = image.width, h = image.height
        let sx = bounds.width / CGFloat(w), sy = bounds.height / CGFloat(h)
        guard w >= 12, h >= 12 else { return [] }
        func screen(_ r: CGRect) -> CGRect {
            CGRect(
                x: bounds.minX + r.minX * sx, y: bounds.maxY - r.maxY * sy,
                width: r.width * sx, height: r.height * sy)
        }
        let request = VNDetectTextRectanglesRequest()
        request.reportCharacterBoxes = false
        // The pixel pass below still works if Vision is unavailable.
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        try Task.checkCancellation()
        var runs = (request.results ?? []).prefix(480).compactMap { observation -> Run? in
            let r = observation.boundingBox
            let rect = CGRect(
                x: r.minX * CGFloat(w), y: (1 - r.maxY) * CGFloat(h),
                width: r.width * CGFloat(w), height: r.height * CGFloat(h))
            guard rect.height >= 5, rect.width >= 9, rect.height * sy < 100,
                rect.height <= rect.width * 1.3
            else { return nil }
            return Run(box: rect, strokes: 0, vision: true)
        }
        // Local edges, not a global ink colour. This keeps light text in a
        // sidebar, dark text on a card and labels on tinted buttons together.
        var mask = [UInt8](repeating: 0, count: w * h)
        var last = [Int](repeating: 0, count: w)
        var rules = [CGRect]()
        func line(_ x0: Int, _ x1: Int, _ y: Int) {
            let length = x1 - x0
            guard length >= max(72, w / 11), length < w - 4, y > 3, y < h - 4, rules.count < 100 else { return }
            // An independent rule has similar pixels above and below. A
            // shift from one background colour to another isn't a platform.
            var good = 0
            for i in 1...15 {
                let p = 4 * (y * w + x0 + length * i / 16)
                let a = Int(bytes[p - 12 * w + 1]), b = Int(bytes[p + 12 * w + 1])
                if abs(a - b) <= 6 && (abs(Int(bytes[p + 1]) - a) >= 11 || abs(Int(bytes[p - 4 * w + 1]) - a) >= 11) {
                    good += 1
                }
            }
            if good >= 14 {
                let r = screen(CGRect(x: x0, y: y, width: length, height: 1))
                if !rules.contains(where: { abs($0.midX - r.midX) < 6 && abs($0.maxY - r.maxY) < 4 }) {
                    rules.append(r)
                }
            }
        }
        for y in 0..<h {
            if y.isMultiple(of: 64) { try Task.checkCancellation() }
            var start = -1
            var left = 0
            for x in 0..<w {
                let i = y * w + x, p = 4 * i
                let tone = (Int(bytes[p]) * 3 + Int(bytes[p + 1]) * 6 + Int(bytes[p + 2])) / 10
                let vertical = abs(tone - last[x])
                if x > 0 && y > 0 && bytes[p + 3] > 225 {
                    if max(abs(tone - left), vertical) >= 26 { mask[i] = 1 }
                    if vertical >= 11 {
                        if start < 0 { start = x }
                    } else if start >= 0 {
                        if x - start >= 64 { line(start, x, y) }
                        start = -1
                    }
                }
                last[x] = tone
                left = tone
            }
        }

        // A detailed picture can contain thousands of tiny edges. Ignore
        // those as individual glyphs, retaining Vision's lines in pictures.
        let photos = objects.filter { $0.kind == .image }.map(\.rect)
        for r in photos {
            let x0 = max(0, Int((r.minX - bounds.minX) / sx)), x1 = min(w, Int(ceil((r.maxX - bounds.minX) / sx)))
            let y0 = max(0, Int((bounds.maxY - r.maxY) / sy)), y1 = min(h, Int(ceil((bounds.maxY - r.minY) / sy)))
            guard x1 > x0, y1 > y0 else { continue }
            for y in y0..<y1 { for x in x0..<x1 { mask[y * w + x] = 0 } }
        }
        var stack = [Int]()
        var candidates = [CGRect]()
        for n in mask.indices where mask[n] == 1 {
            mask[n] = 0
            stack.append(n)
            var l = w, r = 0, t = h, b = 0, count = 0
            while let i = stack.popLast() {
                let x = i % w, y = i / w
                l = min(l, x); r = max(r, x); t = min(t, y); b = max(b, y); count += 1
                for row in max(y - 1, 0)...min(h - 1, y + 1) {
                    let lo = row * w + max(x - 1, 0), hi = row * w + min(w - 1, x + 1)
                    for j in lo...hi where mask[j] != 0 { mask[j] = 0; stack.append(j) }
                }
            }
            guard l > 1, t > 1, r < w - 1, b < h - 1, count >= 7 else { continue }
            let dx = r - l, dy = b - t
            guard dy >= 4, dy <= 80, dx >= 1, count >= max(dx, dy) else { continue }
            let box = CGRect(x: l, y: t, width: dx, height: dy)
            // At 1x, adjacent letters often touch and a word becomes one
            // component. Check for repeated transitions *inside* the word
            // on several scan lines, so a long border is never a word.
            if dy >= 6 && dy <= 36 && dx >= max(14, dy * 3 / 2) && dx <= 360 && dx <= dy * 34
                && count * 5 >= dx * dy && runs.count < 6000
            {
                var detailedRows = 0
                for line in 1...5 {
                    let row = w * (t + dy * line / 6)
                    var changes = 0
                    for x in (l + 1)..<r {
                        let p = 4 * (row + x)
                        if abs(Int(bytes[p + 1]) - Int(bytes[p - 3])) >= 29 { changes += 1 }
                    }
                    if changes >= max(5, dx / 9) { detailedRows += 1 }
                }
                if detailedRows >= 3 {
                    runs.append(Run(box: box, strokes: 2, vision: false))
                    continue
                }
            }
            guard dx <= 90, dx <= dy * 4 else { continue }
            if dx >= 10 && dy >= 10 && dx * 5 >= dy * 3 && dx * 3 <= dy * 5 && count >= 17 && candidates.count < 1400 {
                candidates.append(box)
            }
            if dy <= 44 && dx <= max(7, dy * 2) && runs.count < 6000 {
                runs.append(Run(box: box, strokes: 1, vision: false))
            }
        }
        try Task.checkCancellation()
        // Sweep from left to right. A baseline can be shared between
        // neighbouring controls, so do not bridge a column-sized gap.
        runs.sort { $0.box.minX == $1.box.minX ? $0.box.width > $1.box.width : $0.box.minX < $1.box.minX }
        var grouped = [Run](), open = [Int]()
        for run in runs {
            let b = run.box
            open.removeAll { grouped[$0].box.maxX < b.minX - 16 }
            var best: Int?, bestCost = CGFloat.infinity
            for j in open {
                let a = grouped[j].box
                let height = max(a.height, b.height), small = min(a.height, b.height)
                let gap = b.minX - a.maxX
                let words = a.width > height * 1.65 && b.width > height * 1.65
                guard gap <= min(15, max(3, height * (words ? 1.06 : 0.81))), small >= height * 0.39,
                    abs(a.midY - b.midY) <= max(2.5, height * 0.32), a.union(b).height < height * 1.36
                else { continue }
                let cost = abs(a.midY - b.midY) + max(0, gap) * 0.2
                if cost < bestCost { best = j; bestCost = cost }
            }
            if let j = best {
                grouped[j].box = grouped[j].box.union(b)
                grouped[j].strokes += run.strokes
                grouped[j].vision = grouped[j].vision || run.vision
            } else {
                open.append(grouped.count); grouped.append(run)
            }
        }
        let controls = objects.filter { $0.kind == .button || $0.kind == .field || $0.kind == .icon }
        let sorted = grouped.filter { $0.vision || ($0.strokes >= 2 && $0.box.width >= $0.box.height * 1.23) }
            .sorted { a, b in
                if a.vision != b.vision { return a.vision }
                if a.box.minY != b.box.minY { return a.box.minY < b.box.minY }
                return a.box.minX < b.box.minX
            }
        var text = [CGRect]()
        for entry in sorted {
            let r = screen(entry.box).intersection(bounds)
            guard ScreenElement(.text, r).usable,
                !(r.maxX < bounds.minX + 83 && r.maxY > bounds.maxY - 39 && r.height <= 19),
                !text.contains(where: {
                    let overlap = $0.intersection(r)
                    return !overlap.isNull && overlap.width > r.width * 0.67 && overlap.height > r.height * 0.58
                })
            else { continue }
            text.append(r)
            if text.count >= 320 { break }
        }
        // Small filled controls are already known. An outline, a text
        // glyph or a traffic light must not become a second icon.
        var icons = [CGRect]()
        for r in candidates.map(screen).sorted(by: { $0.width * $0.height > $1.width * $1.height }) {
            let mid = CGPoint(x: r.midX, y: r.midY)
            guard ScreenElement(.icon, r).usable, !(r.minX < bounds.minX + 78 && r.maxY > bounds.maxY - 42),
                !text.contains(where: { $0.insetBy(dx: -2, dy: -2).contains(mid) }),
                !controls.contains(where: { $0.rect.insetBy(dx: -3, dy: -3).contains(mid) }),
                !icons.contains(where: { $0.insetBy(dx: -4, dy: -4).contains(mid) })
            else { continue }
            icons.append(r)
            if icons.count >= 100 { break }
        }
        let bars = rules.filter { r in
            !objects.contains { panel in
                let box = panel.rect
                return box.minX <= r.midX && box.maxX >= r.midX
                    && (abs(box.minY - r.maxY) < 5 || abs(box.maxY - r.maxY) < 5)
            } && !photos.contains { $0.contains(r) }
        }
        return text.map { VisibleObject(.text, $0) } + icons.map { VisibleObject(.icon, $0) }
            + bars.map { VisibleObject(.separator, $0) }
    }
}
