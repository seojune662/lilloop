import CoreGraphics
import Foundation

/// A short strip at the stage floor. It comes from the character's own
/// opaque pixels, including the part of a prop which actually rests on the
/// stage. The free space between two planted feet stays light.
package struct GroundContact: Sendable {
    package let image: CGImage
    package let rect: CGRect
}

extension RenderedFigure {
    /// All inputs and the result use the caller's y-up drawing coordinates.
    /// Sample the existing mask, never the colour buffer or desktop.
    package func groundContact(in box: CGRect, floor: CGFloat, height h: CGFloat) -> GroundContact? {
        guard h > 0, h.isFinite, floor.isFinite, box.width > 0, box.height > 0,
              box.width.isFinite, box.height.isFinite, box.maxY > floor - 0.006 * h,
              box.minY < floor + 0.067 * h else { return nil }
        let columns = image.width, rows = image.height
        let low = max(0, Int((floor - 0.006 * h - box.minY) * CGFloat(rows) / box.height))
        let high = min(rows, Int(ceil((floor + 0.067 * h - box.minY) * CGFloat(rows) / box.height)))
        guard low < high else { return nil }

        // The strip has a bounded cost even in an enlarged film or a
        // very wide frame with a rope running all the way to the corner.
        let width = min(columns, Int(min(352, max(8, ceil(146 * box.width / h)))))
        let scale = CGFloat(width) / box.width
        let pixels = scale * h
        let margin = min(28, max(4, Int(ceil(pixels * 0.086))))
        let count = width + 2 * margin
        var profile = [Float](repeating: 0, count: count)
        let center = (floor - box.minY) / box.height * CGFloat(rows)
        let step = Float(box.height / (CGFloat(rows) * h))
        var any = false
        alpha.withUnsafeBytes { bytes in
            let data = bytes.bindMemory(to: UInt8.self)
            for y in low..<high {
                let distance = max(0, Float(CGFloat(y) + 0.5 - center) * step)
                let q = min(1, distance / 0.064)
                let weight = (1 - q * q * (3 - 2 * q)) / (1 + 51 * distance)
                let base = (rows - 1 - y) * columns
                for x in 0..<columns where data[base + x] > 32 {
                    let j = margin + (x * width + width / 2) / columns
                    let gain = weight * Float(data[base + x]) / 255
                    if gain > profile[j] { profile[j] = gain; any = true }
                }
            }
        }
        guard any else { return nil }

        // A broad penumbra and a short, much darker core. Two sliding
        // averages approximate a tent filter without allocating a blur
        // context per frame. Their scales follow the model, not the prop.
        func blur(_ input: [Float], radius r: Int) -> [Float] {
            var result = input
            let weight = 1 / Float(2 * r + 1)
            var sum = input.prefix(r).reduce(0, +)
            for i in input.indices {
                if i + r < count { sum += input[i + r] }
                if i > r { sum -= input[i - r - 1] }
                result[i] = max(0, sum * weight)
            }
            return result
        }
        let tight = min(margin / 2, max(1, Int((pixels * 0.008).rounded())))
        let wide = min(margin / 2, max(2, Int((pixels * 0.034).rounded())))
        let core = blur(blur(profile, radius: tight), radius: tight)
        let soft = blur(blur(profile, radius: wide), radius: wide)
        let lines = 19
        guard let c = CGContext(
            data: nil, width: count, height: lines, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
            let out = c.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        for y in 0..<lines {
            let t = Float(y - lines / 2)
            let a = 118 * exp(-t * t * 0.335)
            let b = 68 * exp(-t * t * 0.042)
            for x in profile.indices {
                let value = UInt8(clamping: Int(a * core[x] + b * soft[x]))
                let offset = y * c.bytesPerRow + x * 4
                out[offset] = value / 16
                out[offset + 1] = value / 21
                out[offset + 2] = value / 25
                out[offset + 3] = value
            }
        }
        guard let mask = c.makeImage() else { return nil }
        let box = CGRect(x: box.minX - CGFloat(margin) / scale, y: floor - 0.042 * h,
                         width: CGFloat(count) / scale, height: 0.084 * h)
        return GroundContact(image: mask, rect: box)
    }
}
