#if DEBUG
import AppKit
import LoopCore
import LoopArt

/// This review fixture paints its own two windows, then forgets how they
/// were laid out. Only the pixels go into the same detector as BoxSession.
/// The actor gets no cue sheet. A seed simply makes regressions reproducible.
@MainActor enum FreePlayFilm {
    private static let view = CGRect(x: 0, y: 0, width: 1120, height: 672)
    private static let yard = Playground(visible: view, height: 118)
    private static let rate = 60
    private static let length = 11
    private static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
    private static let clips: [(DesktopActor, UInt64)] = [(.tabby, 88), (.football, 17), (.parrot, 40)]
    private static func ink(_ hex: Int, _ a: CGFloat = 1) -> NSColor {
        NSColor(
            srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: a)
    }
    private static func context(_ rect: CGRect, scale: CGFloat) -> CGContext {
        let w = Int(rect.width * scale), h = Int(rect.height * scale)
        let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: sRGB,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: scale, y: scale)
        ctx.interpolationQuality = .high
        return ctx
    }
    static func label(
        _ value: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ weight: NSFont.Weight, _ color: Int,
        align: CGFloat = 0, opacity: CGFloat = 1
    ) {
        let text = NSAttributedString(
            string: value,
            attributes: [
                .font: NSFont.systemFont(ofSize: size, weight: weight),
                .foregroundColor: ink(color, opacity),
            ])
        text.draw(at: CGPoint(x: x - align * text.size().width, y: y - text.size().height / 2))
    }
    private static func rounded(_ rect: CGRect, _ radius: CGFloat, _ color: Int, _ a: CGFloat = 1) {
        ink(color, a).setFill()
        NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
    }
    private static func photo(_ c: CGContext, _ name: String, _ box: CGRect) {
        guard let image = ActionPhotos.shared.sheet(name) else { return }
        c.saveGState()
        c.addPath(CGPath(roundedRect: box, cornerWidth: 9, cornerHeight: 9, transform: nil)); c.clip()
        let k = max(box.width / CGFloat(image.width), box.height / CGFloat(image.height))
        let w = k * CGFloat(image.width), h = k * CGFloat(image.height)
        c.draw(image, in: CGRect(x: box.midX - w / 2, y: box.midY - h / 2, width: w, height: h))
        c.restoreGState()
    }
    private struct Pane {
        let origin: CGRect
        let art: CGImage
        let map: Landmarks
    }
    private static func window(_ box: CGRect, _ id: UInt32) throws -> Pane {
        let r = CGRect(origin: .zero, size: box.size)
        let c = context(r, scale: 2)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        let white = 0xfdfdfd, black = 0x1c2430
        rounded(r, 14, white)
        let bar = r.maxY - 23
        for (i, color) in [0xff6158, 0xffbe39, 0x28c841].enumerated() {
            ink(color).setFill()
            NSBezierPath(ovalIn: CGRect(x: 16 + CGFloat(i) * 18, y: bar - 5.5, width: 11, height: 11)).fill()
        }
        label(id == 1 ? "사진 보관함" : "오늘의 목록", r.midX, bar, 13, .semibold, 0x4c5262, align: 0.5)
        rounded(CGRect(x: 0, y: r.maxY - 46, width: r.width, height: 1), 0, 0xe7e8ec)
        if id == 1 {
            label("주말 산책", 26, 365, 28, .bold, black)
            label("두 장의 사진", 26, 335, 14, .medium, 0x727886)
            rounded(CGRect(x: 402, y: 338, width: 110, height: 35), 17, 0x2867e9)
            label("사진 추가", 457, 356, 14, .semibold, white, align: 0.5)
            photo(c, "woods", CGRect(x: 26, y: 134, width: 234, height: 170))
            photo(c, "harbor", CGRect(x: 276, y: 134, width: 236, height: 170))
            label("아침의 숲길", 26, 111, 16, .semibold, black)
            label("항구의 노을", 276, 111, 16, .semibold, black)
            label("12월 12일", 26, 86, 13, .medium, 0x78808f)
            label("12월 13일", 276, 86, 13, .medium, 0x78808f)
            rounded(CGRect(x: 26, y: 61, width: 486, height: 1), 0, 0xd5d9df)
            label("최근 저장한 사진", 26, 32, 13, .medium, 0x777e8b)
            label("모두 보기", 512, 32, 13, .semibold, 0x2867e9, align: 1)
        } else {
            label("오늘 할 일", 24, 267, 26, .bold, black)
            rounded(CGRect(x: r.maxX - 107, y: 251, width: 82, height: 32), 16, 0x227961)
            label("새 목표", r.maxX - 66, 267, 14, .semibold, white, align: 0.5)
            for (i, text) in ["책 한 장 읽기", "산책하기", "사진 정리하기"].enumerated() {
                let y = CGFloat(176 - 71 * i)
                let box = CGRect(x: 23, y: y, width: r.width - 46, height: 55)
                rounded(box, 11, i == 0 ? 0xe4f2ee : 0xf0f2f5)
                let circle = NSBezierPath(ovalIn: CGRect(x: 39, y: y + 18, width: 19, height: 19))
                circle.lineWidth = 1.55; ink(i == 0 ? 0x227961 : 0x969faa).setStroke(); circle.stroke()
                if i == 0 {
                    ink(0x227961).setFill(); circle.fill()
                    label("✓", 48.5, y + 28, 14, .bold, 0xffffff, align: 0.5)
                }
                label(text, 72, y + 28, 16, .medium, black)
                label(["15분", "30분", "20분"][i], r.width - 41, y + 28, 13, .medium, 0x727886, align: 1)
            }
        }
        let pixels = c.makeImage()!
        let map = try WindowCensus.read(pixels, bounds: box).landmarks(source: Int32(id), number: id)
        return Pane(origin: box, art: pixels, map: map)
    }

    private static func plates() throws -> [Pane] {
        try [
            window(CGRect(x: 61, y: 61, width: 538, height: 449), 1),
            window(CGRect(x: 670, y: 32, width: 386, height: 348), 2),
        ]
    }
    /// The fixture moves one window under load. The player gets only the
    /// changed geometry, exactly as it would during a normal window drag.
    @MainActor private struct Trial {
        let panes: [Pane]
        var rects: [CGRect]
        var sim: PlaySimulation
        var contact: (number: UInt32, frame: Int)?
        var changes = 0
        let actor: DesktopActor
        let seed: UInt64
        init(_ panes: [Pane], _ actor: DesktopActor, _ seed: UInt64) {
            self.panes = panes; self.actor = actor; self.seed = seed
            rects = panes.map(\.origin)
            let terrain = Terrain(yard: yard, maps: panes.map(\.map))
            let right = actor != .football
            sim = PlaySimulation(
                in: terrain, from: yard.ground(at: right ? 152 : 949), actor: actor, right: right, seed: seed)
            sim.isCurious = true
        }
        mutating func advance(_ frame: Int) {
            if let seat = sim.seat, let id = seat.number, contact == nil, frame > 30 { contact = (id, frame) }
            if let (id, t) = contact, frame > t + 2 {
                let i = Int(id) - 1
                let u = max(0, min(1, CGFloat(frame - t - 2) / 36))
                let a = u * u * (3 - 2 * u)
                var rect = panes[i].origin
                rect = rect.offsetBy(dx: (id == 1 ? 52 : -52) * a, dy: (id == 1 ? 29 : 63) * a)
                if frame - t > 47 && actor == .football { rect = .null }
                if rect != rects[i] {
                    rects[i] = rect; changes += 1
                    let maps = zip(panes, rects).compactMap { pane, rect in
                        rect.isNull ? nil : pane.map.aligned(to: rect)
                    }
                    sim.observe(Terrain(yard: yard, maps: maps))
                }
            }
            sim.advance(by: 1 / Double(rate))
        }
    }

    private static func paint(_ trial: Trial, into ctx: CGContext) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        let colors = [0x293c61, 0x637da3, 0xd7c2ba].map { ink($0).cgColor }
        let gradient = CGGradient(colorsSpace: sRGB, colors: colors as CFArray, locations: [0, 0.56, 1])!
        ctx.drawLinearGradient(
            gradient, start: CGPoint(x: 830, y: 652), end: CGPoint(x: 470, y: -65),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        label("∞", 28, 636, 30, .semibold, 0xffffff)
        label("LIL LOOP", 68, 636, 17, .bold, 0xffffff)
        label("자유 놀이", 177, 636, 16, .medium, 0xffffff, opacity: 0.85)
        if let now = trial.sim.engagement {
            let what: String =
                switch now.act {
                case .bat: "앞발로 건드리기"
                case .touch: trial.actor.isBird ? "부리로 톡톡" : "손 뻗기"
                case .watch: "바라보기"
                case .sit: "앉아서 쉬기"
                case .pull: "스크롤 막대 끌기"
                }
            let fade = min(1, max(0, min(now.ends - trial.sim.time, trial.sim.time - now.began) / 0.16))
            label("·   \(what)", 258, 636, 16, .medium, 0xffffff, opacity: fade)
        }
        let n = trial.sim.world.rails.count - 1
        label("\(trial.actor.title)    ·    발판 \(n)곳", 1092, 636, 16, .medium, 0xffffff, align: 1)
        for (window, frame) in zip(trial.panes, trial.rects) where !frame.isNull {
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -9), blur: 22, color: ink(0x0a1730, 0.32).cgColor)
            ctx.draw(window.art, in: frame)
            ctx.restoreGState()
        }
        let sample = trial.sim.sample
        let state = FreePlay.frame(sample, stage: .adult, page: true)
        guard let figure = CourseSprite(state, actor: trial.actor, look: .first, pixels: 277) else { return }
        if let edge = trial.sim.seat {
            let x = edge.foot.x, y = edge.foot.y
            let start = max(x - 35, edge.frame.minX), end = min(x + 35, edge.frame.maxX)
            rounded(CGRect(x: start - 1, y: y - 2, width: end - start + 2, height: 4), 2, 0xffffff, 0.83)
            rounded(CGRect(x: start, y: y - 1, width: end - start, height: 2), 1, 0x3076f5)
        }
        if let shade = figure.shadow {
            ctx.saveGState()
            for p in [shade.cast, shade.contact] {
                ctx.setAlpha(p.opacity)
                ctx.draw(p.image, in: p.rect)
            }
            ctx.restoreGState()
        }
        ctx.saveGState()
        if let outline = figure.shadow?.outline {
            // A shadow is set in pixels, whatever the scale of the drawing.
            // The panel's layer blurs by a radius, this by about twice one.
            let k = ctx.ctm.a
            ctx.setShadow(
                offset: CGSize(width: 0, height: -outline.drop * k), blur: outline.blur * 2 * k,
                color: CGColor(gray: 0, alpha: outline.opacity))
        } else {
            ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 3, color: ink(0x11223a, 0.20).cgColor)
        }
        ctx.draw(figure.image, in: figure.rect)
        ctx.restoreGState()
    }

    static func record(to url: URL, probe: Bool = false) throws {
        let panes = try plates()
        print("free play maps", panes.map { ($0.map.boxes.count, $0.map.elements.count) })
        if probe {
            for pane in panes {
                let images = pane.map.boxes
                let inside = pane.map.elements.filter { item in
                    images.contains { $0.height > 80 && $0.insetBy(dx: -6, dy: -2).contains(item.rect) }
                }
                print(
                    "fixture boxes", images, "interior marks",
                    Dictionary(grouping: inside, by: \.kind).mapValues(\.count))
                let corner = pane.map.elements.filter {
                    $0.rect.maxX < pane.origin.minX + 83 && $0.rect.maxY > pane.origin.maxY - 39
                }
                print("window controls", corner)
            }
            for (actor, selected) in clips {
                var results = [(UInt64, Int, Int, Int, Int, Int, Int, Int, Int, Int)]()
                for seed in 1...90 {
                    var trial = Trial(panes, actor, UInt64(seed))
                    var seen = Set<Foothold.ID>(), kinds = Set<VisibleObject.Kind>(), windows = Set<UInt32>()
                    var maxY = 0
                    var path = [String]()
                    var lastAction: Engagement.Act?
                    var lastSupport: Foothold.ID?
                    for i in 0..<(rate * length) {
                        trial.advance(i)
                        let s = trial.sim
                        maxY = max(maxY, Int(s.foot.y))
                        if lastSupport != s.support?.id, let edge = s.support {
                            path.append("\(i) \(edge.kind?.rawValue ?? "floor")")
                        }
                        if lastAction != s.engagement?.act, let e = s.engagement {
                            path.append("\(i) \(e.act.rawValue)")
                        }
                        lastAction = s.engagement?.act
                        lastSupport = s.support?.id
                        if let edge = s.support, !edge.isFloor {
                            seen.insert(edge.id)
                            if let k = edge.kind { kinds.insert(k) }
                            if let id = edge.perch?.number { windows.insert(id) }
                        }
                    }
                    let s = trial.sim
                    let acts = s.count(of: .bat) + s.count(of: .touch)
                    var score =
                        seen.count * 6 + kinds.count * 3 + windows.count * 3 + min(2, s.catches) * 5 + min(
                            1, s.releases) * 6 + maxY / 121
                    score += min(1, acts) * 18 + min(1, s.hurdles) * 8
                    if UInt64(seed) == selected || (s.catches > 0 && s.count(of: .sit) > 0) || score >= 70 {
                        print(actor, seed, s.catches, path.joined(separator: ", "))
                    }
                    results.append(
                        (
                            UInt64(seed), score, seen.count, kinds.count, s.catches, s.releases,
                            acts, s.hurdles, s.count(of: .watch), s.count(of: .sit)
                        ))
                }
                print("coverage", actor, results.sorted { $0.1 > $1.1 }.prefix(6))
            }
            return
        }
        let scale: CGFloat = 1.5
        let ctx = context(view, scale: scale)
        let w = ctx.width, h = ctx.height
        let encoder = Process(), input = Pipe()
        encoder.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        encoder.arguments = [
            "ffmpeg", "-n", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgba", "-s", "\(w)x\(h)",
            "-framerate", "\(rate)", "-i", "pipe:0", "-an", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-preset", "fast",
            "-crf", "15",
            "-movflags", "+faststart", url.path,
        ]
        encoder.standardInput = input
        try encoder.run()
        defer { if encoder.isRunning { encoder.terminate() } }
        for (actor, seed) in clips {
            var trial = Trial(panes, actor, seed)
            var previous: PlayIntent?
            var activity: Engagement.Act?
            for i in 0..<(rate * length) {
                try autoreleasepool {
                    trial.advance(i)
                    if activity != trial.sim.engagement?.act {
                        activity = trial.sim.engagement?.act
                        print(
                            String(format: "%5.2f", trial.sim.time), actor, activity?.rawValue ?? "done",
                            trial.sim.engagement?.kind?.rawValue ?? "-")
                    }
                    if previous != trial.sim.intent {
                        print(
                            String(format: "%5.2f", trial.sim.time), actor, trial.sim.intent.rawValue,
                            trial.sim.support?.kind?.rawValue ?? "-", Int(trial.sim.foot.x), Int(trial.sim.foot.y))
                        previous = trial.sim.intent
                    }
                    paint(trial, into: ctx)
                    try input.fileHandleForWriting.write(
                        contentsOf: Data(bytesNoCopy: ctx.data!, count: w * h * 4, deallocator: .none))
                }
            }
            print(
                "contacts", actor, trial.sim.arrivals, "face catches", trial.sim.catches, "releases", trial.sim.releases
            )
        }
        try input.fileHandleForWriting.close()
        encoder.waitUntilExit()
        guard encoder.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
        print("Rendered", url.path)
    }
}
#endif
