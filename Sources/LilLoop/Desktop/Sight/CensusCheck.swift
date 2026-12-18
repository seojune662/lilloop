#if DEBUG
import AppKit
import LoopCensus
import LoopCore

/// The joined window reading, checked on a window that is only drawn.
///
///     LilLoop --check-census
///
/// It draws a card, a round button, a search box, an icon, a hairline and
/// seven labels into memory, light and dark, at one, two and three pixels
/// to the point, and reads the picture the way a captured window is read.
/// Nothing is taken from the screen, so it runs with the screen locked and
/// without any permission.
enum CensusCheck {
    private struct Failed: Error, CustomStringConvertible { let description: String }

    static func run() throws {
        let window = CGRect(x: -1180, y: 216, width: 826, height: 540)
        let monitor = CGRect(x: -1300, y: 90, width: 1300, height: 850)
        let field = Playground(visible: monitor, height: 94)
        let area = CGRect(origin: .zero, size: window.size)
        let card = CGRect(x: 56, y: 260, width: 450, height: 124)
        let submit = CGRect(x: 582, y: 307, width: 127, height: 34)
        let entry = CGRect(x: 54, y: 79, width: 510, height: 28)
        let icon = CGRect(x: 654, y: 178, width: 22, height: 22)
        let divider = CGRect(x: 41, y: 151, width: 727, height: 1)
        // Text, where its first glyph starts, and its size.
        let labels: [(String, CGFloat, CGFloat, CGFloat)] = [
            ("작업 목록", 61, 449, 23), ("수요일 오후에 확인할 항목", 79, 335, 15), ("Desktop · Release 2.4", 79, 305, 14),
            ("다음 줄", 80, 190, 13), ("새 폴더", 376, 190, 13),
        ]
        func global(_ rect: CGRect) -> CGRect { rect.offsetBy(dx: window.minX, dy: window.minY) }
        func mid(_ rect: CGRect) -> CGPoint { CGPoint(x: rect.midX, y: rect.midY) }
        func font(_ size: CGFloat) -> NSFont { .systemFont(ofSize: size, weight: .medium) }
        var checks = 0
        func check(_ condition: Bool, _ description: @autoclosure () -> String) throws {
            guard condition else { throw Failed(description: description()) }
            checks += 1
        }

        for dark in [false, true] {
            for scale in [1, 2, 3] {
                let name = "\(dark ? "dark" : "light") \(scale)x"
                guard
                    let context = CGContext(
                        data: nil, width: Int(area.width) * scale, height: Int(area.height) * scale,
                        bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                else { throw Failed(description: "no graphics context") }
                context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
                let old = NSGraphicsContext.current
                NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
                defer { NSGraphicsContext.current = old }
                let ink = NSColor(white: dark ? 0.94 : 0.08, alpha: 1)
                NSColor(white: dark ? 0.09 : 0.99, alpha: 1).setFill()
                area.fill()
                NSColor(white: dark ? 0.23 : 0.88, alpha: 1).setFill()
                NSBezierPath(roundedRect: card, xRadius: 12, yRadius: 12).fill()
                NSColor(srgbRed: 0.07, green: 0.43, blue: 0.94, alpha: 1).setFill()
                NSBezierPath(roundedRect: submit, xRadius: 15, yRadius: 15).fill()
                ink.setStroke()
                let border = NSBezierPath(roundedRect: entry.insetBy(dx: 1, dy: 1), xRadius: 5, yRadius: 5)
                border.lineWidth = 2
                border.stroke()
                ink.setFill()
                NSBezierPath(ovalIn: icon).fill()
                NSColor(white: 0.5, alpha: 1).setFill()
                divider.fill()
                func draw(_ string: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: NSColor) {
                    (string as NSString).draw(
                        at: CGPoint(x: x, y: y), withAttributes: [.foregroundColor: color, .font: font(size)])
                }
                for (string, x, y, size) in labels { draw(string, x, y, size, ink) }
                draw("저장하기", 619, 316, 14, .white)
                draw("Quick search", 70, 84, 13, ink)
                guard let image = context.makeImage() else { throw Failed(description: "no picture") }

                let read = try WindowCensus.read(image, bounds: window)
                let map = read.landmarks(source: 123, number: 345)
                let terrain = Terrain(yard: field, maps: [map])
                func hit(_ kind: VisibleObject.Kind, _ rect: CGRect, within: CGFloat = 2) -> Bool {
                    let p = mid(global(rect))
                    let seat = terrain.direct(pointer: p, grip: field.grip(p))
                    return seat?.detail == kind && abs((seat?.foot.y ?? 0) - global(rect).maxY) <= within
                }
                let found = map.elements.map { "\($0.kind.rawValue) \($0.rect.integral)" }.joined(separator: ", ")
                // Each thing is what it is, with its top where it was drawn.
                try check(hit(.button, submit), "\(name): the round button. \(found)")
                try check(hit(.field, entry), "\(name): the search box. \(found)")
                try check(hit(.icon, icon), "\(name): the icon. \(found)")
                try check(hit(.separator, divider), "\(name): the hairline. \(found)")
                try check(
                    map.boxes.contains { abs($0.maxY - global(card).maxY) <= 1.01 && abs($0.minX - global(card).minX) <= 1.01 },
                    "\(name): the card, top and left within a point. \(map.boxes)")
                // Nothing is there twice: one thing to stand on for each
                // thing that was drawn.
                for (kind, rect) in [(VisibleObject.Kind.button, submit), (.field, entry), (.icon, icon)] {
                    let twice = map.elements.filter { $0.kind == kind && $0.rect.intersects(global(rect).insetBy(dx: 4, dy: 4)) }
                    try check(twice.count == 1, "\(name): one \(kind.rawValue), not \(twice.count). \(found)")
                }
                // Every line of writing, each on its own, ending where its
                // last glyph ends.
                let lines = map.elements.filter { $0.kind == .text }
                var worst: CGFloat = 0
                for (string, x, y, size) in labels {
                    let advance = (string as NSString).size(withAttributes: [.font: font(size)])
                    let drawn = global(CGRect(x: x, y: y, width: advance.width, height: advance.height))
                    let over = lines.filter { $0.rect.intersects(drawn.insetBy(dx: 0, dy: advance.height * 0.3)) }
                    try check(over.count == 1, "\(name): “\(string)” is \(over.count) lines. \(found)")
                    let line = over[0].rect
                    let off = max(abs(line.minX - drawn.minX), abs(line.maxX - drawn.maxX))
                    worst = max(worst, off)
                    try check(off <= 4, "\(name): “\(string)” ends \(off) pt from where it was drawn. \(line) \(drawn)")
                    try check(
                        line.minY >= drawn.minY - 1 && line.maxY <= drawn.maxY + 1,
                        "\(name): “\(string)” is taller than its line. \(line) \(drawn)")
                }
                try check(
                    !lines.contains { $0.rect.contains(CGPoint(x: window.minX + 235, y: window.minY + 198)) },
                    "\(name): two labels side by side stay two")
                // The label on the button is part of the button: nobody
                // stands on it, and there is no glyph of its own in there.
                let rails = Playfield(terrain).rails.compactMap { $0.perch?.frame }
                try check(
                    !rails.contains { $0 != global(submit) && global(submit).insetBy(dx: -1, dy: -1).contains($0) }
                        && !map.elements.contains {
                            $0.kind != .button && $0.kind != .text && global(submit).insetBy(dx: 3, dy: 3).contains($0.rect)
                        },
                    "\(name): the label on the button is no foothold of its own. \(found)")

                // What another window covers is not read.
                let cover = global(CGRect(x: 530, y: 230, width: 296, height: 241))
                guard let mask = WindowExposure(frame: window, display: monitor, covers: [cover]) else {
                    throw Failed(description: "no visible area")
                }
                let clipped = try WindowCensus.read(image, bounds: window, exposure: mask).landmarks()
                try check(
                    !clipped.elements.contains { $0.rect.contains(mid(global(submit))) }
                        && !clipped.elements.contains { $0.rect.intersects(cover.insetBy(dx: 3, dy: 3)) }
                        && clipped.elements.contains { $0.rect.contains(mid(global(icon))) },
                    "\(name): what is covered is not read. \(clipped.elements.map { $0.rect.integral })")
                print(
                    "ok", name, "—", map.elements.count, "things,", map.boxes.count, "boxes; line ends within",
                    String(format: "%.1f pt; read in %.0f ms", worst, read.seconds * 1000))
            }
        }
        print("ok", checks, "checks")
    }
}
#endif
