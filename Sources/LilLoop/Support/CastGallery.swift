#if DEBUG
import AppKit
import LoopCore
import LoopArt

/// A studio contact sheet rendered from the gameplay meshes. Each performer
/// faces the softbox at an angle that shows both the face and the silhouette.
@MainActor enum CastGallery {
    private static let lineup: [(DesktopActor, CGFloat)] = [
        (.football, 1.94), (.soccer, 1.85), (.silk, 1.82), (.jet, 2.16),
        (.firefighter, 1.90), (.astronaut, 2.16), (.knight, 2.07), (.ninja, 2.15),
        (.robot, 2.03), (.original, 1.12), (.chick, 2.32), (.penguin, 2.04),
        (.owl, 1.31), (.parrot, 0.61), (.mallard, 2.85), (.puffin, 2.43),
        (.tabby, 0.90), (.tuxedo, 1.24), (.siamese, 2.25), (.fox, 2.52),
        (.corgi, 0.84), (.rabbit, 1.02), (.panda, 1.99), (.raccoon, 2.32),
    ]

    static func outfit(_ actor: DesktopActor) -> SportsKit {
        var kit = SportsKit()
        if actor == .football {
            kit.teamID = "nfl-buf"
            kit.number = 17
            kit.tone = .brown
        } else if actor == .soccer {
            kit.teamID = "soccer-kor"
            kit.number = 7
            kit.hair = .cropped
            kit.tone = .warm
        }
        return kit
    }

    // Hidden props and the padded skin bounds should not affect framing.
    static func silhouette(_ f: RenderedFigure) throws -> CGRect {
        let w = f.image.width, h = f.image.height
        var low = CGPoint(x: w, y: h), high = CGPoint.zero
        for y in stride(from: 0, to: h, by: 2) {
            for x in stride(from: 0, to: w, by: 2)
            where f.opaque(u: (Double(x) + 0.5) / Double(w), v: (Double(y) + 0.5) / Double(h)) {
                low.x = min(low.x, CGFloat(x))
                low.y = min(low.y, CGFloat(y))
                high.x = max(high.x, CGFloat(x + 1))
                high.y = max(high.y, CGFloat(y + 1))
            }
        }
        guard high.x > low.x && high.y > low.y else { throw CocoaError(.coderInvalidValue) }
        return CGRect(x: low.x, y: low.y, width: high.x - low.x, height: high.y - low.y)
    }

    static func draw(to url: URL) throws {
        precondition(lineup.count == 24 && Set(lineup.map(\.0)) == Set(DesktopActor.allCases))
        let w = 2400, h = 3180
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard
            let c = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw CocoaError(.coderInvalidValue) }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        c.interpolationQuality = .high
        c.setFillColor(CGColor(srgbRed: 0.97, green: 0.964, blue: 0.945, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let ink = 0x152c35
        FreePlayFilm.label("LIL LOOP", 74, 3088, 63, .heavy, 0x0d6c62)
        FreePlayFilm.label("캐릭터 도감", 414, 3088, 59, .bold, ink)
        FreePlayFilm.label("스토어에서 만나는 24가지 캐릭터", 2326, 3081, 33, .medium, 0x496166, align: 1)
        let wall = CGGradient(
            colorsSpace: space,
            colors: [
                CGColor(srgbRed: 0.91, green: 0.926, blue: 0.92, alpha: 1),
                CGColor(srgbRed: 0.995, green: 0.994, blue: 0.982, alpha: 1),
                CGColor(srgbRed: 0.947, green: 0.948, blue: 0.935, alpha: 1),
            ] as CFArray, locations: [0, 0.74, 1])!
        for (i, (actor, heading)) in lineup.enumerated() {
            try autoreleasepool {
                let cell = CGRect(x: 72 + (i % 4) * 564, y: 57 + (5 - i / 4) * 491, width: 564, height: 491)
                let floor = cell.minY + 81
                c.saveGState()
                defer { c.restoreGState() }
                c.clip(to: cell)
                c.drawLinearGradient(
                    wall, start: CGPoint(x: cell.midX, y: cell.maxY), end: CGPoint(x: cell.midX, y: cell.minY),
                    options: [])
                var motion = LiveMotion()
                motion.heading = heading
                motion.seconds = actor == .owl ? 2.15 : 0.73
                let stage: Stage = actor == .original ? .baby : .adult
                guard
                    let figure = Kinetic.shared.draw(
                        motion, actor: actor, stage: stage, look: .tenth, pixels: 700, kit: outfit(actor))
                else { throw CocoaError(.coderInvalidValue) }
                let visible = try silhouette(figure)
                let k = min(495 / visible.width, 364 / visible.height)
                let rect = CGRect(
                    x: cell.midX - k * visible.midX, y: floor - k * visible.minY,
                    width: k * CGFloat(figure.image.width), height: k * CGFloat(figure.image.height))
                let span = max(98, min(390, visible.width * k * 0.84))
                c.saveGState()
                c.setAlpha(0.20)
                c.draw(FootShadow.falloff,
                       in: CGRect(x: cell.midX + 28 - (span + 145) / 2,
                                  y: floor - 26, width: span + 145, height: 52))
                c.restoreGState()
                let bodyHeight = rect.height / figure.rect.height
                if let mark = figure.groundContact(in: rect, floor: floor, height: bodyHeight) {
                    c.draw(mark.image, in: mark.rect)
                }
                c.draw(figure.image, in: rect)
                FreePlayFilm.label(actor.title, cell.midX, cell.minY + 33, 26, .semibold, ink, align: 0.5)
            }
        }
        let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
        try rep.representation(using: .png, properties: [:])!.write(to: url, options: .atomic)
        print("Rendered", url.path)
    }
}
#endif
