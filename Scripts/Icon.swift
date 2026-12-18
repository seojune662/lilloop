import Foundation
import AppKit
import ImageIO
import UniformTypeIdentifiers

// The loop mark on a graphite tile: the same ∞ the menu bar item shows.
// Render every icon size at its native resolution for the Dock and Finder.
func render(_ size: Int, to url: URL) {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
        CGColor(colorSpace: space, components: [r / 255, g / 255, b / 255, a])!
    }
    let s = CGFloat(size) / 1024
    ctx.scaleBy(x: s, y: s)
    let tile = CGPath(
        roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 189, cornerHeight: 189,
        transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -13 * s), blur: 26 * s, color: color(0, 0, 0, 0.3))
    ctx.setFillColor(color(34, 36, 42))
    ctx.addPath(tile)
    ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(tile); ctx.clip()
    let graphite = CGGradient(
        colorsSpace: space, colors: [color(58, 61, 70), color(24, 25, 30)] as CFArray, locations: nil)!
    ctx.drawLinearGradient(
        graphite, start: CGPoint(x: 509, y: 913), end: CGPoint(x: 509, y: 104),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    // A hairline of light along the top edge, fading out below.
    let rim = CGGradient(
        colorsSpace: space, colors: [color(255, 255, 255, 0.3), color(255, 255, 255, 0.03)] as CFArray,
        locations: nil)!
    ctx.addPath(tile.copy(strokingWithWidth: 12, lineCap: .butt, lineJoin: .miter, miterLimit: 10))
    ctx.clip()
    ctx.drawLinearGradient(
        rim, start: CGPoint(x: 509, y: 924), end: CGPoint(x: 509, y: 420),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()

    let loop = CGMutablePath()
    // A symmetric lemniscate, centred on the tile.
    loop.move(to: CGPoint(x: 512, y: 512))
    loop.addCurve(to: CGPoint(x: 232, y: 512), control1: CGPoint(x: 412, y: 700), control2: CGPoint(x: 232, y: 676))
    loop.addCurve(to: CGPoint(x: 512, y: 512), control1: CGPoint(x: 232, y: 348), control2: CGPoint(x: 412, y: 324))
    loop.addCurve(to: CGPoint(x: 792, y: 512), control1: CGPoint(x: 612, y: 700), control2: CGPoint(x: 792, y: 676))
    loop.addCurve(to: CGPoint(x: 512, y: 512), control1: CGPoint(x: 792, y: 348), control2: CGPoint(x: 612, y: 324))
    loop.closeSubpath()
    let stroke = loop.copy(strokingWithWidth: size < 48 ? 92 : 76, lineCap: .round, lineJoin: .round, miterLimit: 10)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10 * s), blur: 22 * s, color: color(0, 0, 0, 0.45))
    ctx.setFillColor(color(255, 110, 50))
    ctx.addPath(stroke)
    ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(stroke); ctx.clip()
    let orange = CGGradient(
        colorsSpace: space, colors: [color(255, 168, 82), color(255, 88, 52)] as CFArray, locations: nil)!
    ctx.drawLinearGradient(
        orange, start: CGPoint(x: 512, y: 690), end: CGPoint(x: 512, y: 334),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()

    let out = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(out, ctx.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(out))
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        render(
            points * scale, to: folder.appendingPathComponent("icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"))
    }
}
