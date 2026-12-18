// Draws the background of the LIL LOOP disk image window, and optionally a preview of the
// window with the two icons laid over it the way Finder places them.
// usage: background <out.png> <scale> [--preview <app.icns>]
import AppKit

let args = CommandLine.arguments
let out = args[1], scale = CGFloat(Double(args[2])!)
let preview = args.count > 4 && args[3] == "--preview" ? args[4] : nil
let size = NSSize(width: 660, height: 420)          // points; the window shows the top 400
let appCentre = NSPoint(x: 170, y: 180), folderCentre = NSPoint(x: 490, y: 180)

func colour(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
}

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = size
let base = NSGraphicsContext(bitmapImageRep: rep)!
// Top-left origin, like Finder's icon positions; text and images know it.
base.cgContext.translateBy(x: 0, y: size.height)
base.cgContext.scaleBy(x: 1, y: -1)  // the rep already maps points to pixels
NSGraphicsContext.current = NSGraphicsContext(cgContext: base.cgContext, flipped: true)

colour(0xf3f4f2).setFill()
NSRect(origin: .zero, size: size).fill()

// The arrow between the two icons.
let arrow = NSBezierPath()
let y: CGFloat = appCentre.y, from: CGFloat = 268, to: CGFloat = 392, head: CGFloat = 9
arrow.move(to: NSPoint(x: from, y: y)); arrow.line(to: NSPoint(x: to, y: y))
arrow.move(to: NSPoint(x: to - head, y: y - head)); arrow.line(to: NSPoint(x: to, y: y)); arrow.line(to: NSPoint(x: to - head, y: y + head))
arrow.lineWidth = 2.5; arrow.lineCapStyle = .round; arrow.lineJoinStyle = .round
colour(0x1b1c1e, 0.32).setStroke()
arrow.stroke()

func centred(_ text: String, _ midY: CGFloat, _ font: NSFont, _ ink: NSColor, x: CGFloat = 330) {
    let p = NSMutableParagraphStyle(); p.alignment = .center
    let s = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: ink, .paragraphStyle: p])
    let h = s.size().height
    s.draw(in: NSRect(x: x - 300, y: midY - h / 2, width: 600, height: h))
}
let hint = NSFont.systemFont(ofSize: 12)
centred("LIL LOOP를 Applications 폴더로 끌어 놓으세요", 330, hint, colour(0x5d6166))
centred("Drag LIL LOOP to the Applications folder", 349, hint, colour(0x5d6166, 0.85))

if let icns = preview {
    // What Finder will draw on top: 128-point icons, 13-point labels below.
    let label = NSFont.systemFont(ofSize: 13)
    for (image, c, name) in [(NSImage(contentsOfFile: icns)!, appCentre, "LIL LOOP"),
                             (NSWorkspace.shared.icon(forFile: "/Applications"), folderCentre, "Applications")] {
        image.draw(in: NSRect(x: c.x - 64, y: c.y - 64, width: 128, height: 128), from: .zero, operation: .sourceOver,
                   fraction: 1, respectFlipped: true, hints: nil)
        centred(name, c.y + 64 + 12, label, colour(0x000000), x: c.x)
    }
    // Where the window ends.
    colour(0xff0000, 0.5).setFill(); NSRect(x: 0, y: 400, width: 660, height: 1).fill()
}
NSGraphicsContext.current = nil
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
