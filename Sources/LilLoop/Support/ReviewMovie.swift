#if DEBUG
import CoreGraphics
import Foundation

/// A fixed-size offscreen surface for the two deterministic play previews.
final class ReviewMovie {
    let context: CGContext
    private let url: URL
    private let encoder = Process()
    private let input = Pipe()

    init(url: URL, width: Int, height: Int, rate: Int) throws {
        self.url = url
        guard
            let c = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw CocoaError(.fileWriteUnknown) }
        context = c
        encoder.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        encoder.arguments = [
            "ffmpeg", "-n", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgba", "-s", "\(width)x\(height)",
            "-framerate", "\(rate)", "-i", "pipe:0", "-an", "-c:v", "libx264", "-pix_fmt", "yuv420p",
            "-preset", "fast", "-crf", "16", "-movflags", "+faststart", url.path,
        ]
        encoder.standardInput = input
        try encoder.run()
    }

    func writeFrame() throws {
        let bytes = Data(bytesNoCopy: context.data!, count: context.bytesPerRow * context.height, deallocator: .none)
        try input.fileHandleForWriting.write(contentsOf: bytes)
    }

    func finish() throws {
        try input.fileHandleForWriting.close()
        encoder.waitUntilExit()
        guard encoder.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
        print("Rendered", url.path)
    }

    deinit {
        if encoder.isRunning { encoder.terminate() }
    }
}
#endif
