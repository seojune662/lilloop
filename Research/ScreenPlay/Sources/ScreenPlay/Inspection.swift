#if DEBUG
import AppKit
import PlayKit
import LoopCore
import LoopArt

@MainActor extension Controller {
    func bitmap(_ size: CGSize, scale: CGFloat = 2, paint: () -> Void) -> NSBitmapImageRep {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale),
            pixelsHigh: Int(size.height * scale), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: Int(size.width * scale) * 4, bitsPerPixel: 32)!
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)!
        let base = Ink.cg.ctm
        Ink.cg.scaleBy(x: scale / abs(base.a), y: scale / abs(base.d))
        paint()
        return rep
    }

    /// Read back only our off-screen RGBA test surface. Find the last visible
    /// fingertip column after CoreGraphics resampling, independently of
    /// Contact.position and the source texture's alpha lookup.
    func visibleTip(
        _ image: NSBitmapImageRep, mirror: Bool, scale: Int, body: CGRect, interval: ClosedRange<CGFloat> = 0.47...0.84
    ) -> CGPoint? {
        guard let bytes = image.bitmapData, image.samplesPerPixel == 4, image.bitsPerSample == 8 else { return nil }
        let xs = stride(
            from: mirror ? 0 : image.pixelsWide - 1, through: mirror ? image.pixelsWide - 1 : 0,
            by: mirror ? 1 : -1)
        let low = max(0, Int(body.at(0, interval.lowerBound).y * CGFloat(scale)))
        let high = min(image.pixelsHigh - 1, Int(body.at(0, interval.upperBound).y * CGFloat(scale)))
        guard high >= low else { return nil }
        for x in xs {
            let xx = CGFloat(x) / CGFloat(scale)
            guard xx >= body.minX - 1 && xx <= body.maxX + 1 else { continue }
            var sum = 0.0, n = 0.0
            for y in low...high {
                let j = (image.pixelsHigh - 1 - y) * image.bytesPerRow + x * 4 + 3
                if bytes[j] > 42 {
                    sum += CGFloat(y) + 0.5
                    n += 1
                }
            }
            if n > 0 { return CGPoint(x: (CGFloat(x) + 0.5) / CGFloat(scale), y: sum / n / CGFloat(scale)) }
        }
        return nil
    }

}
#endif
