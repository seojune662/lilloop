import AppKit
import LoopArt
import LoopCore
import CoreGraphics
import ImageIO

/// Offline replay accepts only a file explicitly provided by the operator.
/// It opens no window and never loads the player's profile.
enum SceneProbe {
    @MainActor static func run(_ args: [String]) throws {
        guard let path = args.first, let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
            let bitmap = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { throw CocoaError(.fileReadCorruptFile) }
        func flag(_ key: String) -> String? {
            guard let index = args.firstIndex(of: key), args.indices.contains(index + 1) else { return nil }
            return args[index + 1]
        }
        let scale = Double(flag("--scale") ?? "1") ?? 1
        guard (0.5...4).contains(scale) else { throw SurfaceDetector.Failure.size }
        let frame = CGRect(x: 0, y: 0, width: CGFloat(bitmap.width) / scale, height: CGFloat(bitmap.height) / scale)
        // A supplied screenshot may also contain the menu bar and unrelated
        // windows. Replay just one window, retaining global screen points.
        var content = bitmap, rect = frame
        if args.contains("--region") {
            guard let region = flag("--region") else { throw SurfaceDetector.Failure.size }
            let v = region.split(separator: ",", omittingEmptySubsequences: false).map { Double($0) ?? .nan }
            guard v.count == 4, v.allSatisfy({ $0.isFinite && $0 >= 0 && $0 <= 32768 }), v[2] > 0, v[3] > 0 else {
                throw SurfaceDetector.Failure.size
            }
            let pixels = CGRect(x: v[0] * scale, y: v[1] * scale, width: v[2] * scale, height: v[3] * scale).integral
            guard pixels.maxX <= CGFloat(bitmap.width), pixels.maxY <= CGFloat(bitmap.height),
                let chosen = bitmap.cropping(to: pixels)
            else { throw SurfaceDetector.Failure.size }
            content = chosen
            rect = CGRect(
                x: pixels.minX / scale, y: frame.maxY - pixels.maxY / scale,
                width: pixels.width / scale, height: pixels.height / scale)
        }
        let platforms = args.contains("--platforms")
        let layout = try SurfaceDetector.read(content, bounds: rect, platforms: platforms)
        let look = Look.natural.first { $0.id + 1 == (Int(flag("--look") ?? "1") ?? 1) } ?? .first
        let stage = Stage(rawValue: Int(flag("--stage") ?? "0") ?? 0) ?? .baby
        let size = Double(flag("--size") ?? "132") ?? 132
        if platforms {
            let boxes = layout.objects.compactMap(\.platform)
            let yard = Playground(visible: frame, height: size)
            let field = Terrain(yard: yard, maps: [layout.landmarks()])
            #if DEBUG
            if let path = flag("--marks") {
                try ElementInk.inspect(content, map: layout.landmarks(), at: URL(fileURLWithPath: path))
            }
            #endif
            func point(_ p: CGPoint) -> [CGFloat] { [p.x, frame.maxY - p.y] }
            var report: [String: Any] = [
                "platforms": boxes.map { [$0.minX, frame.maxY - $0.maxY, $0.width, $0.height] },
                "units": "points", "selector": "local",
            ]
            let parts = layout.objects.filter { $0.platform != nil }
            report["counts"] = Dictionary(grouping: parts, by: { $0.kind.rawValue }).mapValues { $0.count }
            if args.contains("--elements") {
                report["elements"] = parts.map { part -> [String: Any] in
                    let r = part.platform ?? part.rect
                    return ["kind": part.kind.rawValue, "rect": [r.minX, frame.maxY - r.maxY, r.width, r.height]]
                }
            }
            if let input = flag("--drop") {
                let v = input.split(separator: ",").map { Double($0) ?? .nan }
                guard v.count == 2, v.allSatisfy({ $0.isFinite }) else { throw SurfaceDetector.Failure.size }
                let p = CGPoint(x: v[0], y: frame.maxY - v[1])
                guard frame.contains(p) else { throw SurfaceDetector.Failure.size }
                let grip = yard.grip(p)
                let start = CGPoint(
                    x: grip.x,
                    y: max(yard.limits.minY, grip.y - yard.height * (stage == .baby ? 1.19 * 0.123 : 1.03 * 0.03)))
                let aim = field.direct(pointer: p, grip: grip)
                let result = aim ?? field.below(start)
                report["landing"] = point(result?.foot ?? yard.ground(at: p.x))
                if let result { report["target"] = result.detail?.rawValue ?? (result.isWindow ? "window" : "box") }
                report["action"] = aim != nil ? "place" : (result != nil ? "fall" : "ground")
                #if DEBUG
                if let path = flag("--render"), let from = flag("--from") {
                    let a = from.split(separator: ",").map { Double($0) ?? .nan }
                    guard a.count == 2, a.allSatisfy({ $0.isFinite }), stage == .baby else {
                        throw SurfaceDetector.Failure.size
                    }
                    try GravityMovie.record(
                        bitmap: bitmap, world: field, from: CGPoint(x: a[0], y: frame.maxY - a[1]),
                        pointer: p, look: look, scale: scale,
                        actor: DesktopActor(rawValue: flag("--actor") ?? "original") ?? .original,
                        aim: args.contains("--aim"), at: URL(fileURLWithPath: path))
                }
                #endif
            }
            print(
                String(
                    decoding: try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys]), as: UTF8.self)
            )
            return
        }
        let body = ScreenLayout.Body.portrait(stage, look: look)
        let options = layout.visits(body: body, size: size, screen: frame, pointer: nil)
        let selected = options.choose(using: args.contains("--codex") ? CodexSceneSelector() : nil)
        if let output = flag("--render"), let index = selected.index {
            try draw(
                bitmap, screen: frame, choice: options[index], look: look, stage: stage,
                scale: scale, age: Double(flag("--age") ?? "0.23") ?? 0.23, at: URL(fileURLWithPath: output))
        }
        func position(_ p: CGPoint) -> [CGFloat] { [p.x, frame.maxY - p.y] }
        func box(_ r: CGRect) -> [CGFloat] { [r.minX, frame.maxY - r.maxY, r.width, r.height] }
        let rows: [[String: Any]] = layout.objects.map { ["role": $0.kind.rawValue, "rect": box($0.rect)] }
        let visits: [[String: Any]] = options.enumerated().map { i, v in
            [
                "id": i + 1, "action": v.action, "surface": box(v.support.rect), "body": box(v.silhouette),
                "waiting": v.waiting.map(box) ?? [],
                "subject": v.focus.kind.rawValue, "contact": v.contact.map(position) ?? [], "pivot": position(v.pivot),
            ]
        }
        let output: [String: Any] = [
            "detected": rows, "avoid": layout.protected.count, "choices": visits,
            "selector": selected.source, "id": (selected.index ?? -1) + 1, "points": [frame.width, frame.height],
        ]
        print(
            String(decoding: try JSONSerialization.data(withJSONObject: output, options: [.sortedKeys]), as: UTF8.self))
    }

    /// Optional offline diagnostic. Render the real panel's layers over the
    /// operator's input, cropped around the contact. Never used on live data.
    @MainActor private static func draw(
        _ bitmap: CGImage, screen: CGRect, choice: ScreenLayout.Visit, look: Look,
        stage: Stage, scale: CGFloat, age: Double, at url: URL
    ) throws {
        guard !FileManager.default.fileExists(atPath: url.path) else {
            throw CocoaError(.fileWriteFileExists)
        }
        NSApplication.shared.setActivationPolicy(.prohibited)
        let panel = CompanionPanel()
        panel.look = look
        let yard = Playground(visible: screen, height: choice.height, view: .wall)
        let frame = WindowVisit.pose(
            for: choice, stage: stage, age: age.isFinite ? min(max(0, age), WindowVisit.duration) : 0.23, reduced: false
        )
        panel.present(frame, in: yard, scale: scale)
        panel.contentView?.layoutSubtreeIfNeeded()
        let h = choice.height
        var area = choice.silhouette.insetBy(dx: -0.11 * h, dy: -0.26 * h)
        if let touch = choice.contact {
            let extent = min(choice.focus.rect.width + 0.12 * h, h * 2.2)
            area = area.union(
                CGRect(
                    x: touch.x - (choice.flip ? extent : 0), y: touch.y,
                    width: extent, height: h * 0.98))
        }
        area =
            area.intersection(screen).intersection(
                CGRect(
                    x: screen.minX, y: min(choice.pivot.y - 12, choice.silhouette.minY - 8),
                    width: screen.width, height: screen.height + 12)
            ).integral
        let w = Int((area.width * scale).rounded()), height = Int((area.height * scale).rounded())
        #if DEBUG
        if url.pathExtension.lowercased() == "mp4" {
            return try ContactMovie.record(
                bitmap: bitmap, screen: screen, panel: panel, choice: choice, stage: stage,
                field: yard, area: area, scale: scale, url: url)
        }
        #endif
        guard url.pathExtension.lowercased() == "png" else { throw CocoaError(.fileWriteUnsupportedScheme) }
        let color = bitmap.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpaceCreateDeviceRGB()
        guard let layer = panel.contentView?.layer,
            let ctx = CGContext(
                data: nil, width: w, height: height,
                bitsPerComponent: 8, bytesPerRow: w * 4, space: color,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw SurfaceDetector.Failure.size }
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -area.minX, y: -area.minY)
        ctx.draw(bitmap, in: screen)
        ctx.translateBy(x: panel.frame.minX, y: panel.frame.minY)
        layer.render(in: ctx)
        guard let result = ctx.makeImage(),
            let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(destination, result, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    }
}
