import AppKit
import LoopCore
@preconcurrency import ScreenCaptureKit

/// A picture of one window, or of a strip of it, for finding a scroll bar
/// knob that the app does not report. The picture is held for one reading
/// of shapes and dropped; only rectangles leave this file.
@available(macOS 15.2, *)
enum PrankSight {
    enum Failure: Error { case changed }

    static func filter(for box: WindowStack.Box) async throws -> SCContentFilter {
        try await WindowStudy.filter(for: box)
    }

    /// `size` is the window's in points. `part` is in points from its
    /// top-left corner; nil is the whole window.
    static func picture(_ filter: SCContentFilter, size: CGSize, part: CGRect? = nil) async throws -> Bitmap {
        let area = (part ?? CGRect(origin: .zero, size: size)).intersection(CGRect(origin: .zero, size: size))
        guard area.width >= 4, area.height >= 4 else { throw Failure.changed }
        let configuration = SCStreamConfiguration()
        configuration.showsCursor = false
        configuration.includeChildWindows = false
        configuration.ignoreShadowsSingleWindow = true
        configuration.capturesAudio = false
        let native = max(1, min(3, CGFloat(filter.pointPixelScale)))
        let k = min(native, WindowCensus.longest / max(area.width, area.height))
        if part != nil { configuration.sourceRect = area }
        configuration.width = Int((area.width * k).rounded())
        configuration.height = Int((area.height * k).rounded())
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
        try Task.checkCancellation()
        guard image.width == configuration.width, image.height == configuration.height,
            let bitmap = bitmap(image, scale: k)
        else { throw Failure.changed }
        return bitmap
    }

    private static func bitmap(_ image: CGImage, scale: CGFloat) -> Bitmap? {
        let w = image.width, h = image.height
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = bytes.withUnsafeMutableBytes { raw -> Bool in
            guard
                let context = CGContext(
                    data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.interpolationQuality = .none
            context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return drawn ? Bitmap(width: w, height: h, scale: scale, pixels: bytes) : nil
    }
}
