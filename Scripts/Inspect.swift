import Foundation
import CoreGraphics
import ImageIO

for file in CommandLine.arguments.dropFirst() {
    let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: file) as CFURL, nil)!
    let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
    let w = image.width, h = image.height
    let ctx = CGContext(
        data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    let pixels = ctx.data!.bindMemory(to: UInt8.self, capacity: w * h * 4)
    var alpha = [Int](repeating: 0, count: 256), xs = [Int](repeating: 0, count: w), ys = [Int](repeating: 0, count: h)
    for i in 0..<w * h {
        let a = Int(pixels[i * 4 + 3]); alpha[a] += 1
        if a > 35 { xs[i % w] += 1; ys[i / w] += 1 }
    }
    func regions(_ counts: [Int]) -> [(Int, Int)] {
        var start: Int?; var pairs: [(Int, Int)] = []
        for (i, v) in (counts + [0]).enumerated() {
            if v < 3, let s = start { if i - s > 4 { pairs.append((s, i)) }; start = nil }
            if v >= 3 && start == nil { start = i }
        }
        return pairs
    }
    print(
        file, w, h, "opaque\u{0020}%", 100 * alpha[255] / (w * h), "clear %", 100 * alpha[0] / (w * h), "corners",
        pixels[3], pixels[w * 4 - 1], pixels[w * h * 4 - 1], "regions", regions(xs), regions(ys))
    for (y0, y1) in regions(ys) {
        var hist = [Int](repeating: 0, count: w)
        for y in y0..<y1 {
            for x in 0..<w where pixels[(y * w + x) * 4 + 3] > 38 { hist[x] += 1 }
        }
        var bounds: [String] = []
        for (x0, x1) in regions(hist) {
            var top = y1, bottom = 0
            for x in x0..<x1 {
                for y in y0..<y1 where pixels[(y * w + x) * 4 + 3] > 44 {
                    top = min(top, y)
                    bottom = max(bottom, y)
                }
            }
            bounds.append("[\(x0) \(top) \(x1) \(bottom)]")
        }
        print(" ", bounds.joined(separator: " "))
    }
}
