import CoreGraphics
import Foundation
import LoopCore

/// A detector for right-pointing poses in the *bundled* side-view atlases.
/// Cache the result by Photograph.key, never by age alone. It deliberately
/// requires a reach pose and never accepts a personal image or desktop pixels.
package extension Photograph {
    func pointingTip(for pose: PortraitPose) -> CGPoint? {
        guard pose.view == .wall, pose.motion == .reach else { return nil }
        let w = image.width, h = image.height
        guard w >= 8, h >= 16, w <= 2048, h <= 2048,
            let mask = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                space: nil, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.alphaOnly.rawValue)),
            let data = mask.data?.assumingMemoryBound(to: UInt8.self)
        else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: w, height: h)
        mask.clear(bounds)
        mask.draw(image, in: bounds)
        // Memory rows run from the top. The camera rect is bottom-up.
        let first = Int(Double(h) * 0.015)
        let last = Int(Double(h) * (pose.stage == .baby ? 0.6 : 0.42))
        for x in stride(from: w - 1, through: w * 2 / 3, by: -1) {
            let ys = (first...last).filter { data[w * $0 + x] > 42 }
            guard !ys.isEmpty else { continue }
            // The open infant hand sometimes has two extended fingertips.
            // Select the longest *contiguous* run so the midpoint is on ink.
            var lo = ys[0], hi = lo, start = lo, prev = lo
            for y in ys.dropFirst() {
                if prev + 1 != y { start = y }
                if y - start > hi - lo { lo = start; hi = y }
                prev = y
            }
            guard hi - lo < h / 10, lo > first, hi < last else { return nil }
            // A stray pixel or a neighbouring cell is not a hand. Look
            // for an unbroken extension back toward the palm.
            let length = min(x, max(3, h / 30))
            for i in 1...length {
                let band = max(first, lo - i - 1)...min(last, hi + i + 1)
                guard band.contains(where: { data[w * $0 + x - i] > 42 }) else { return nil }
            }
            let middle = Double(lo + hi + 1) / 2
            let local = CGPoint(
                x: rect.minX + rect.width * (Double(x) + 0.5) / Double(w),
                y: rect.minY + rect.height * (1 - middle / Double(h)))
            guard local.x > 0.08 else { return nil }
            return local
        }
        return nil
    }
}
