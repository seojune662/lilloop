import Foundation
import CoreGraphics
import LoopCore
import Vision

/// A bounded on-device analysis. Never recognizes, copies or transcribes
/// characters. The only outputs are classified rectangles in screen points.
enum SurfaceDetector {
    static func read(_ frame: CGImage, bounds: CGRect, platforms: Bool = false, exposure: WindowExposure? = nil) throws
        -> ScreenLayout
    {
        guard bounds.width.isFinite, bounds.height.isFinite, bounds.width >= 60, bounds.height >= 60,
            bounds.width <= 16384, bounds.height <= 16384
        else { throw Failure.size }
        let scale = min(1, 1600 / max(bounds.width, bounds.height))
        let w = Int((bounds.width * scale).rounded()), h = Int((bounds.height * scale).rounded())
        guard w > 2, h > 2,
            let raster = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
            let bytes = raster.data?.assumingMemoryBound(to: UInt8.self)
        else { throw Failure.size }
        raster.interpolationQuality = .medium
        if let exposure {
            let dx = CGFloat(w) / bounds.width, dy = CGFloat(h) / bounds.height
            raster.clear(CGRect(x: 0, y: 0, width: w, height: h))
            raster.clip(
                to: exposure.regions.map {
                    CGRect(x: $0.minX * dx, y: $0.minY * dy, width: $0.width * dx, height: $0.height * dy)
                })
        }
        raster.draw(frame, in: CGRect(x: 0, y: 0, width: w, height: h))
        let sx = bounds.width / CGFloat(w), sy = bounds.height / CGFloat(h)
        // A spatial mask is enough to avoid faces of controls and text.
        // Heavy images such as photos are allowed to have dark pixels.
        var avoid = [CGRect]()
        if !platforms {
            let text = VNDetectTextRectanglesRequest()
            text.reportCharacterBoxes = false
            guard let scaled = raster.makeImage() else { throw Failure.size }
            try VNImageRequestHandler(cgImage: scaled, options: [:]).perform([text])
            avoid = (text.results ?? []).map { observation in
                let r = observation.boundingBox
                return CGRect(
                    x: bounds.minX + bounds.width * r.minX, y: bounds.minY + bounds.height * r.minY,
                    width: bounds.width * r.width, height: bounds.height * r.height)
            }
        }
        var bg = [Int](repeating: 0, count: 32768)
        for i in stride(from: 0, to: w * h, by: 5) where bytes[i * 4 + 3] >= 235 {
            let k = i * 4
            let bucket = Int(bytes[k] >> 3) * 1024 + Int(bytes[k + 1] >> 3) * 32 + Int(bytes[k + 2] >> 3)
            bg[bucket] += 1
        }
        guard let dominant = bg.indices.max(by: { bg[$0] < bg[$1] }), bg[dominant] > w * h / 260 else {
            throw Failure.size
        }
        let red = (dominant >> 10) * 8 + 4, green = ((dominant >> 5) & 31) * 8 + 4, blue = (dominant & 31) * 8 + 4
        var contrast = [UInt8](repeating: 0, count: w * h)
        for i in contrast.indices where bytes[i * 4 + 3] > 220 {
            let j = i * 4
            contrast[i] = UInt8(
                max(abs(Int(bytes[j]) - red), abs(Int(bytes[j + 1]) - green), abs(Int(bytes[j + 2]) - blue)))
        }
        var items = [VisibleObject]()
        for threshold: UInt8 in [10, 36, 82] {
            try Task.checkCancellation()
            var active = contrast.map { $0 >= threshold }
            var stack = [Int]()
            for i in active.indices where active[i] {
                active[i] = false
                stack.append(i)
                var left = w, right = 0, top = h, bottom = 0, n = 0, detail = 0, rough = 0
                while let pos = stack.popLast() {
                    let x = pos % w, y = pos / w
                    left = min(x, left); right = max(x, right); top = min(y, top); bottom = max(y, bottom)
                    n += 1
                    if contrast[pos] >= 78 { detail += 1 }
                    if x > 0 && abs(Int(contrast[pos]) - Int(contrast[pos - 1])) > 14 { rough += 1 }
                    if x > 0 && active[pos - 1] { active[pos - 1] = false; stack.append(pos - 1) }
                    if x + 1 < w && active[pos + 1] { active[pos + 1] = false; stack.append(pos + 1) }
                    if y > 0 && active[pos - w] { active[pos - w] = false; stack.append(pos - w) }
                    if y + 1 < h && active[pos + w] { active[pos + w] = false; stack.append(pos + w) }
                }
                let width = right - left + 1, height = bottom - top + 1
                if width < 4 || height < 5 { continue }
                let r = CGRect(
                    x: bounds.minX + CGFloat(left) * sx, y: bounds.maxY - CGFloat(bottom + 1) * sy,
                    width: CGFloat(width) * sx, height: CGFloat(height) * sy)
                if !platforms && threshold == 82 && n >= 10 && r.height < 42 && r.width < 110 && avoid.count < 2400 {
                    avoid.append(r)
                }
                guard left > 0, top > 0, right < w - 1, bottom < h - 1, r.width >= (platforms ? 16 : 52),
                    r.height >= (platforms ? 13 : 22),
                    r.width < bounds.width * 0.94, r.height < bounds.height * 0.82,
                    width < height * (platforms ? 45 : 20), height < width * 3, n * 100 > width * height * 64
                else { continue }
                let photo = r.height >= 84 && r.width >= 90 && detail * 4 > n && rough * 55 > n
                let kind: VisibleObject.Kind
                if !platforms {
                    kind = photo ? .image : (r.height < 53 ? .button : .card)
                } else if photo {
                    kind = .image
                } else if r.width < 43 && r.height < 50 {
                    guard !(r.minX < bounds.minX + 78 && r.maxY > bounds.maxY - 42) else { continue }
                    kind = .icon
                } else if r.height <= 53 {
                    kind = r.width > r.height * 9 ? .field : .button
                } else {
                    kind = .card
                }
                func measure() -> VisibleObject {
                    // A coarse grid of cell averages, never OCR or an image
                    // crop. Used only in memory to reject stale decisions.
                    var colors = [UInt8]()
                    for y in 0..<4 {
                        for x in 0..<5 {
                            var cr = 0, cg = 0, cb = 0
                            for v in 0..<6 {
                                let sy = top + height * (12 * y + 2 * v + 1) / 48
                                for u in 0..<6 {
                                    let sx = left + width * (12 * x + 2 * u + 1) / 60
                                    let p = 4 * (sy * w + sx)
                                    cr += Int(bytes[p]); cg += Int(bytes[p + 1]); cb += Int(bytes[p + 2])
                                }
                            }
                            colors.append(contentsOf: [UInt8(cr / 36), UInt8(cg / 36), UInt8(cb / 36)])
                        }
                    }
                    // Require ink at the measured edge, allowing a single
                    // antialiased pixel. A circular avatar has no flat seat.
                    func ink(_ x: Int, _ y: Int) -> Bool { contrast[y * w + x] >= threshold }
                    let edges = VisibleObject.Edges(
                        top: (left...right).map { ink($0, top) || ink($0, top + 1) },
                        left: (top...bottom).map { ink(left, $0) || ink(left + 1, $0) },
                        right: (top...bottom).map { ink(right, $0) || ink(right - 1, $0) })
                    return VisibleObject(kind, r, colors: colors, edges: edges)
                }
                // Do not promote a coincident component at a higher threshold
                // into a separate support. Preserve truly nested controls.
                if let index = items.firstIndex(where: {
                    let a = $0.rect.intersection(r)
                    return !a.isNull
                        && a.width * a.height > 0.79 * max($0.rect.width * $0.rect.height, r.width * r.height)
                }) {
                    if kind == .image && items[index].kind != .image { items[index] = measure() }
                } else if items.count < (platforms ? 120 : 48) {
                    items.append(measure())
                }
            }
        }
        if platforms {
            let outlines = try BoxEdges.outlined(UnsafePointer(bytes), width: w, height: h, bounds: bounds)
            let textures = items.filter { $0.kind == .image }
            for r in outlines {
                // A partly translucent header can fragment the top of a
                // real image. Recover it only with independently measured
                // opposing edges and a matching bottom, width and centre.
                if let index = items.firstIndex(where: {
                    $0.kind == .image && abs($0.rect.midX - r.midX) < 9
                        && abs($0.rect.minY - r.minY) <= 5 && abs($0.rect.maxY - r.maxY) <= 24
                        && r.width >= $0.rect.width * 0.70 && r.width <= $0.rect.width * 1.05
                }) {
                    if items[index].platform == nil { items[index] = VisibleObject(.image, r) }
                    continue
                }
                guard
                    !items.contains(where: { object in
                        let box = object.rect
                        if object.kind == .image && box.insetBy(dx: -6, dy: -15).contains(CGPoint(x: r.midX, y: r.midY))
                        {
                            return true
                        }
                        guard abs(r.midX - box.midX) < 10 && abs(r.width - box.width) < 42 else { return false }
                        // Do not pair the bottom of a nested button with the
                        // bottom of its parent to invent a new intermediate row.
                        return abs(r.maxY - box.maxY) < 4
                            || (abs(r.minY - box.minY) < 4 && r.maxY < box.maxY && box.contains(r))
                    })
                else { continue }
                let kind: VisibleObject.Kind
                if r.height <= 78 && r.width > r.height * (r.height > 36 ? 11 : 8) {
                    kind = .field
                } else if r.height <= 52 {
                    kind = .button
                } else {
                    kind = .row
                }
                items.append(VisibleObject(kind, r))
            }
            guard let image = raster.makeImage() else { throw Failure.size }
            let details = try DetailDetector.read(
                UnsafePointer(bytes), image: image, bounds: bounds, objects: items + textures)
            // A filled letter in a detected word is not a separate icon.
            let labels = details.filter { $0.kind == .text }.map(\.rect)
            items.removeAll { item in
                item.kind == .icon && labels.contains { $0.insetBy(dx: -1.5, dy: -1.5).contains(item.rect) }
            }
            items += details
        }
        return ScreenLayout(in: bounds, objects: items, protected: avoid)
    }
    enum Failure: Error { case size }
}
