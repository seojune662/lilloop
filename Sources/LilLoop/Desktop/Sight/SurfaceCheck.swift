#if DEBUG
import AppKit
import LoopCore

/// Draw only known fixture data into an off-screen context. No live desktop,
/// stored profile, AX permission, screen capture permission or network access.
@available(macOS 15.2, *)
extension GravityCheck {
    static func surfaceChecks() throws {
        let window = CGRect(x: -1180, y: 216, width: 826, height: 540)
        let monitor = CGRect(x: -1300, y: 90, width: 1300, height: 850)
        let field = Playground(visible: monitor, height: 94)
        let area = CGRect(origin: .zero, size: window.size)
        let card = CGRect(x: 56, y: 260, width: 450, height: 124)
        let submit = CGRect(x: 582, y: 307, width: 127, height: 34)
        let entry = CGRect(x: 54, y: 79, width: 510, height: 28)
        let icon = CGRect(x: 654, y: 178, width: 22, height: 22)
        let divider = CGRect(x: 41, y: 151, width: 727, height: 1)
        func global(_ rect: CGRect) -> CGRect { rect.offsetBy(dx: window.minX, dy: window.minY) }
        func mid(_ rect: CGRect) -> CGPoint { CGPoint(x: rect.midX, y: rect.midY) }

        for dark in [false, true] {
            for scale in [1, 2] {
                let description = "\(dark ? "dark" : "light") \(scale)x"
                guard
                    let context = CGContext(
                        data: nil, width: Int(area.width) * scale,
                        height: Int(area.height) * scale, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                else { throw Failed(description: "fixture graphics unavailable") }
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
                func label(_ string: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, color: NSColor) {
                    (string as NSString).draw(
                        at: CGPoint(x: x, y: y),
                        withAttributes: [
                            .foregroundColor: color, .font: NSFont.systemFont(ofSize: size, weight: .medium),
                        ])
                }
                label("작업 목록", 61, 449, 23, color: ink)
                label("수요일 오후에 확인할 항목", 79, 335, 15, color: ink)
                label("Desktop · Release 2.4", 79, 305, 14, color: ink)
                label("저장하기", 619, 316, 14, color: .white)
                label("Quick search", 70, 84, 13, color: ink)
                label("다음 줄", 80, 190, 13, color: ink)
                label("새 폴더", 376, 190, 13, color: ink)
                guard let image = context.makeImage() else { throw Failed(description: "missing pixels") }
                let scene = try SurfaceDetector.read(image, bounds: window, platforms: true)
                let map = scene.landmarks(source: 123, number: 345)
                let terrain = Terrain(yard: field, maps: [map])
                let details = map.elements
                func hit(_ kind: VisibleObject.Kind, _ rect: CGRect) -> Bool {
                    let p = mid(global(rect))
                    let seat = terrain.direct(pointer: p, grip: field.grip(p))
                    return seat?.detail == kind && abs((seat?.foot.y ?? 0) - global(rect).maxY) <= 2
                }
                try check(hit(.button, submit) && hit(.field, entry), "\(description) rounded button and search box")
                try check(hit(.icon, icon) && hit(.separator, divider), "\(description) icon and one-point divider")
                try check(
                    map.boxes.contains { abs($0.maxY - global(card).maxY) <= 1.01 },
                    "\(description) card edge within a point")
                let words = details.filter { $0.kind == .text }
                let expected = [(95, 463), (126, 344), (120, 314), (99, 198), (392, 198)]
                for (x, y) in expected {
                    let point = CGPoint(x: window.minX + CGFloat(x), y: window.minY + CGFloat(y))
                    if !words.contains(where: { $0.rect.contains(point) }) {
                        throw Failed(description: "missed \(x),\(y) \(description): \(words.map { $0.rect.integral })")
                    }
                }
                try check(
                    !words.contains { $0.rect.contains(CGPoint(x: window.minX + 235, y: window.minY + 198)) },
                    "\(description) separate neighbouring Korean labels and English rows")
                let cover = global(CGRect(x: 530, y: 230, width: 296, height: 241))
                guard let mask = WindowExposure(frame: window, display: monitor, covers: [cover]) else {
                    throw Failed(description: "missing visible area")
                }
                let clipped = try SurfaceDetector.read(image, bounds: window, platforms: true, exposure: mask)
                try check(
                    !clipped.objects.contains { $0.rect.contains(mid(global(submit))) }
                        && clipped.objects.contains { $0.rect.contains(mid(global(icon))) },
                    "\(description) hidden control removed before detection")
            }
        }
    }
}
#endif
