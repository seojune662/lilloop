#if DEBUG
import AppKit
import CoreGraphics
import ImageIO
import LoopArt
import LoopCore
import UniformTypeIdentifiers

/// What a character makes of buttons and writing, drawn as stills.
///
///     LilLoop --inspect-manners <out.png> [--actor tabby] [--stage adult] [--seed 1] [--seconds 60]
///         [--picture window.png --scale 2]
///
/// It plays the real simulation on a drawn window with a few buttons and a
/// line of writing, and keeps one picture of each thing the character does
/// with them: looking, patting, swatting, sitting, going over. With
/// `--picture` the window is a picture the operator supplies, read the way
/// the app reads a window, and the report also says what was stood on. It
/// opens no window, reads nothing from the screen and loads no profile.
enum MannersSheet {
    private static let canvas = CGRect(x: 0, y: 0, width: 960, height: 470)
    private static let window = CGRect(x: 40, y: 40, width: 880, height: 370)
    private static let shelf = CGRect(x: 90, y: 110, width: 780, height: 70)
    private static let low = CGRect(x: 318, y: 186, width: 96, height: 42)
    private static let icon = CGRect(x: 218, y: 186, width: 26, height: 26)
    private static let line = CGRect(x: 540, y: 184, width: 118, height: 15)
    private static let high = CGRect(x: 664, y: 268, width: 118, height: 32)
    private static let caption = CGRect(x: 120, y: 268, width: 150, height: 14)

    @MainActor static func run(_ args: [String]) throws {
        guard let path = args.first else { throw CocoaError(.fileNoSuchFile) }
        func flag(_ key: String) -> String? {
            guard let index = args.firstIndex(of: key), args.indices.contains(index + 1) else { return nil }
            return args[index + 1]
        }
        // A name nobody has is a mistake, not a cat.
        if let name = flag("--actor"), DesktopActor(rawValue: name) == nil {
            print("no actor named", name, "— one of", DesktopActor.allCases.map(\.rawValue).joined(separator: ", "))
            exit(2)
        }
        if let name = flag("--stage"), !Stage.allCases.contains(where: { "\($0)" == name }) {
            print("no stage named", name, "— one of", Stage.allCases.map { "\($0)" }.joined(separator: ", "))
            exit(2)
        }
        let actor = flag("--actor").flatMap(DesktopActor.init(rawValue:)) ?? .tabby
        let stage = flag("--stage").flatMap { name in Stage.allCases.first { "\($0)" == name } } ?? .adult
        let seed = UInt64(flag("--seed") ?? "1") ?? 1
        let seconds = max(5, min(600, Int(flag("--seconds") ?? "60") ?? 60))
        let size = CGFloat(Double(flag("--size") ?? "110") ?? 110)

        var scene = Scene(canvas: canvas, window: window, picture: nil)
        var map = Landmarks(
            window: window, boxes: [shelf], source: 1, number: 1,
            elements: [
                ScreenElement(.button, low), ScreenElement(.icon, icon), ScreenElement(.text, line),
                ScreenElement(.button, high), ScreenElement(.text, caption),
            ])
        if let file = flag("--picture") {
            guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: file) as CFURL, nil),
                let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
            else { throw CocoaError(.fileReadCorruptFile) }
            let scale = Double(flag("--scale") ?? "1") ?? 1
            guard (0.5...4).contains(scale) else { throw CocoaError(.fileReadCorruptFile) }
            let points = CGSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
            // Room at the sides to walk up from, and above to stand on the window.
            let frame = CGRect(x: 150, y: 60, width: points.width, height: points.height)
            scene = Scene(
                canvas: CGRect(x: 0, y: 0, width: points.width + 300, height: points.height + 60 + size * 1.5),
                window: frame, picture: image)
            map = try WindowCensus.read(image, bounds: frame).landmarks(source: 1, number: 1)
            print("read", map.elements.count, "things and", map.boxes.count, "boxes")
        }
        let yard = Playground(visible: scene.canvas, height: size)
        let terrain = Terrain(yard: yard, maps: [map])
        var sim: PlaySimulation
        if scene.picture == nil {
            guard let seat = yard.perch(on: shelf, in: map, x: 470) else { throw CocoaError(.featureUnsupported) }
            sim = PlaySimulation(in: terrain, from: seat.foot, on: seat, actor: actor, stage: stage, seed: seed)
        } else {
            // Let go just above the window, as somebody would put it there.
            // `--from floor` starts it at the bottom of the screen instead.
            let above = CGPoint(x: scene.window.minX + scene.window.width * 0.4, y: scene.window.maxY + 3)
            sim = PlaySimulation(
                in: terrain, from: flag("--from") == "floor" ? yard.home(left: true) : above, actor: actor, stage: stage,
                seed: seed)
        }
        sim.isCurious = true
        // Where a thing is, from the top-left corner of the window, as the
        // fixture that drew it counts.
        func local(_ r: CGRect) -> String {
            String(
                format: "%.0f,%.0f %.0fx%.0f", r.minX - scene.window.minX, scene.window.maxY - r.maxY, r.width, r.height)
        }
        if scene.picture != nil, args.contains("--survey") {
            // Where on this window could this body go over something? It is
            // put on every edge long enough to run along, near each end,
            // and left alone for a few seconds.
            var found = [String: Int](), places = 0
            for rail in Playfield(terrain).rails where !rail.isFloor && rail.high - rail.low >= 1.2 * size {
                guard let frame = rail.perch?.frame else { continue }
                for part in [0.2, 0.8] as [CGFloat] {
                    let x = rail.low + (rail.high - rail.low) * part
                    guard let seat = yard.perch(on: frame, in: map, x: x, detail: rail.perch?.detail) else { continue }
                    places += 1
                    for trial in 1...3 as ClosedRange<UInt64> {
                        var body = PlaySimulation(
                            in: terrain, from: seat.foot, on: seat, actor: actor, stage: stage, right: part < 0.5,
                            seed: seed &+ trial)
                        body.isCurious = true
                        var over: CGRect?
                        for _ in 0..<(8 * 120) where body.hurdles == 0 {
                            body.advance(by: PlaySimulation.step)
                            over = body.crossing?.frame ?? over
                        }
                        if body.hurdles > 0, let over { found["\(local(over)) from \(local(frame))", default: 0] += 1 }
                    }
                }
            }
            print("put down in", places, "places;", found.isEmpty ? "went over nothing" : "went over:")
            for (what, times) in found.sorted(by: { $0.key < $1.key }) { print("   ", what, "×\(times)") }
            return
        }
        let solids = map.elements.filter { $0.kind != .text && $0.kind != .separator && $0.rect.height <= 60 }.map(\.rect)
        var stood = [String: Int](), sunk = [String: Int](), was: Foothold.ID?

        var shots = [(label: String, sample: LiveSample)]()
        var taken = Set<String>()
        var due: (label: String, at: Double)?
        var last: Engagement.Act?
        var hurdled = 0
        let rate = 120
        let trace = args.contains("--trace")
        var intent = PlayIntent.consider, attempts = 0
        for _ in 0..<(seconds * rate) {
            sim.advance(by: PlaySimulation.step)
            let now = sim.engagement
            if trace, sim.intent != intent || sim.hurdles != attempts {
                intent = sim.intent
                attempts = sim.hurdles
                print(
                    String(format: "%6.2f    %@ on %@ at %.0f, %.0f", sim.time, intent.rawValue,
                        sim.support.map { $0.isFloor ? "floor" : ($0.kind?.rawValue ?? "card") } ?? "air", sim.foot.x,
                        sim.foot.y), sim.crossing == nil ? "" : "crossing", "hurdles", attempts)
            }
            if scene.picture != nil, let support = sim.support, support.id != was {
                was = support.id
                let name = support.isFloor ? "floor" : (support.kind?.rawValue ?? (support.perch?.frame == scene.window ? "window" : "card"))
                stood[name, default: 0] += 1
                // Standing halfway down a control is not standing on anything drawn.
                if let inside = solids.first(where: {
                    $0.minX < sim.foot.x && sim.foot.x < $0.maxX && $0.minY + 3 < sim.foot.y && sim.foot.y < $0.maxY - 3
                }) {
                    sunk[local(inside), default: 0] += 1
                }
            }
            if scene.picture == nil { was = sim.support?.id }
            if now?.act != last {
                last = now?.act
                if let now {
                    let name = "\(now.act.rawValue) \(now.kind?.rawValue ?? "card")"
                    print(
                        String(format: "%6.2f  %@  for %.1f s", sim.time, name, now.ends - now.began),
                        scene.picture == nil ? "" : "at \(local(now.subject))")
                    if !taken.contains(now.act.rawValue) {
                        // Far enough in for the pose to have arrived.
                        due = (name, now.began + min((now.ends - now.began) * 0.6, now.act == .sit ? 1.6 : 0.95))
                    }
                }
            }
            if let wait = due, sim.time >= wait.at {
                due = nil
                if sim.engagement != nil {
                    taken.insert(String(wait.label.split(separator: " ")[0]))
                    shots.append((wait.label, sim.sample))
                }
            }
            if sim.hurdles > hurdled, sim.support == nil, let over = sim.crossing?.frame,
                abs(sim.foot.x - over.midX) < over.width * 0.25
            {
                hurdled = sim.hurdles
                print(String(format: "%6.2f  over a line of writing", sim.time))
                if !taken.contains("over") {
                    taken.insert("over")
                    shots.append(("going over", sim.sample))
                }
            }
        }
        print(
            "watch", sim.count(of: .watch), "touch", sim.count(of: .touch), "bat", sim.count(of: .bat), "sit",
            sim.count(of: .sit), "hurdles", sim.hurdles, "arrivals", sim.arrivals)
        if scene.picture != nil {
            print("stood on", stood.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
            print("halfway down a control", sunk.isEmpty ? "never" : sunk.map { "\($0.key) ×\($0.value)" }.joined(separator: "; "))
        }
        guard !shots.isEmpty else {
            print("nothing to draw")
            return
        }
        try draw(shots, in: scene, actor: actor, stage: stage, to: URL(fileURLWithPath: path))
        print("wrote", path)
    }

    private struct Scene {
        var canvas: CGRect
        var window: CGRect
        /// The window as the operator pictured it, in place of the drawn one.
        var picture: CGImage?
    }

    @MainActor private static func draw(
        _ shots: [(label: String, sample: LiveSample)], in scene: Scene, actor: DesktopActor, stage: Stage, to url: URL
    ) throws {
        let window = scene.window
        let cell = CGSize(width: 420, height: 300), scale: CGFloat = 2
        let columns = min(3, shots.count), rows = (shots.count + columns - 1) / columns
        let width = Int(cell.width * CGFloat(columns) * scale), height = Int(cell.height * CGFloat(rows) * scale)
        guard
            let ctx = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw CocoaError(.fileWriteUnknown) }
        ctx.scaleBy(x: scale, y: scale)
        func grey(_ w: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(gray: w, alpha: a) }
        func label(_ string: String, at origin: CGPoint) {
            let text = NSAttributedString(
                string: string,
                attributes: [
                    .font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: NSColor.black,
                    .backgroundColor: NSColor(white: 1, alpha: 0.8),
                ])
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            text.draw(at: CGPoint(x: origin.x + 10, y: origin.y + cell.height - 22))
            NSGraphicsContext.restoreGraphicsState()
        }
        for (index, shot) in shots.enumerated() {
            let column = index % columns, row = index / columns
            let origin = CGPoint(x: CGFloat(column) * cell.width, y: CGFloat(rows - 1 - row) * cell.height)
            ctx.saveGState()
            ctx.clip(to: CGRect(origin: origin, size: cell))
            ctx.setFillColor(grey(0.9))
            ctx.fill(CGRect(origin: origin, size: cell))
            // Keep the character in the middle of its picture.
            let foot = shot.sample.foot
            ctx.translateBy(x: origin.x + cell.width / 2 - foot.x, y: origin.y + 96 - foot.y)
            if let picture = scene.picture {
                ctx.draw(picture, in: window)
                if let sprite = CourseSprite(FreePlay.frame(shot.sample, stage: stage), actor: actor, look: .first, pixels: 300) {
                    ctx.draw(sprite.image, in: sprite.rect)
                }
                ctx.setFillColor(CGColor(srgbRed: 1, green: 0.25, blue: 0.2, alpha: 0.9))
                ctx.fill(CGRect(x: foot.x - 5, y: foot.y - 0.5, width: 10, height: 1))
                ctx.restoreGState()
                label(shot.label, at: origin)
                continue
            }
            ctx.setFillColor(grey(0.985))
            ctx.fill(window)
            ctx.setStrokeColor(grey(0.72))
            ctx.stroke(window, width: 1)
            ctx.setFillColor(grey(0.95))
            ctx.fill(shelf)
            ctx.stroke(shelf, width: 1)
            for button in [low, high] {
                let shape = CGPath(roundedRect: button, cornerWidth: 7, cornerHeight: 7, transform: nil)
                ctx.addPath(shape)
                ctx.setFillColor(CGColor(srgbRed: 0.2, green: 0.47, blue: 0.96, alpha: 1))
                ctx.fillPath()
                ctx.setFillColor(grey(1, 0.9))
                ctx.fill(CGRect(x: button.midX - 22, y: button.midY - 2.5, width: 44, height: 5))
            }
            ctx.setFillColor(grey(0.35))
            ctx.fillEllipse(in: icon)
            for text in [line, caption] {
                // A line of writing, as far as anybody here can tell.
                var x = text.minX
                var word = 0
                while x < text.maxX - 6 {
                    let w = min(text.maxX - x, CGFloat([26, 14, 34, 20, 30][word % 5]))
                    ctx.fill(CGRect(x: x, y: text.minY + 2, width: w, height: text.height - 4))
                    x += w + 6
                    word += 1
                }
            }
            if let sprite = CourseSprite(FreePlay.frame(shot.sample, stage: stage), actor: actor, look: .first, pixels: 300) {
                ctx.draw(sprite.image, in: sprite.rect)
            }
            // Where the simulation says the soles are.
            ctx.setFillColor(CGColor(srgbRed: 1, green: 0.25, blue: 0.2, alpha: 0.9))
            ctx.fill(CGRect(x: foot.x - 5, y: foot.y - 0.5, width: 10, height: 1))
            ctx.restoreGState()
            label(shot.label, at: origin)
        }
        guard let image = ctx.makeImage(),
            let out = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(out, image, nil)
        guard CGImageDestinationFinalize(out) else { throw CocoaError(.fileWriteUnknown) }
    }
}
#endif
