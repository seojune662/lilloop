import CoreGraphics
import Foundation
import ImageIO
import LoopCore
import Testing

@testable import LoopArt

/// Tripo's kitten on the rig (Artwork/Cast/TabbyModel.swift): it loads, it
/// is bound whole, its feet meet the floor, and, when TABBY_LOOK names a
/// folder, close pictures of it drawn straight to files. Nothing here opens
/// a window.
@Suite(.serialized) struct TabbyModelLookTests {
    @Test func theModelIsBoundToTheRig() throws {
        let model = try #require(TabbyModel.shared, "Media/TabbyKitten.glb did not load")
        let fit = try #require(TabbyModel.fit)
        let follow = TabbyModel.follow(model)
        // Every bone the rig moves a cat by has its part of the model.
        let bones = Set(follow.compactMap { $0 })
        for bone in Bone.cloth + Bone.tail + [.neck, .head, .earL, .earR, .armL, .armR, .elbowL, .elbowR,
                                             .handL, .handR, .thighL, .thighR, .calfL, .calfR, .shinL, .shinR,
                                             .footL, .footR] {
            #expect(bones.contains(bone), "\(bone) has no joint on the model")
        }
        // Weights add up, and every one is on a bone the model places.
        let place = TabbyModel.place(model)
        for i in stride(from: 0, to: model.weights.count, by: 97) {
            let w = model.weights[i]
            #expect(abs(w.x + w.y + w.z + w.w - 1) < 0.001)
            for k in 0..<4 where w[k] > 0.001 {
                #expect(follow[model.joints[i][k]].flatMap { place[$0] } != nil)
            }
        }
        // The rig is fitted to it: the stride stays the planner's.
        #expect(fit.hip.x < fit.root.x && fit.root.x < fit.shoulder.x)
        #expect(fit.tail.count == 13 && fit.tailLength > 0.3)
    }

    @Test func itStandsOnTheFloor() throws {
        guard TabbyModel.shared != nil else { return }
        var m = LiveMotion()
        m.seconds = 1.3
        let figure = try #require(Kinetic.shared.draw(m, actor: .tabby, pixels: 300))
        // Paws on the floor: nothing under it, and not standing above it.
        #expect(figure.visibleOverhang <= 0.012, "under the floor by \(figure.visibleOverhang)")
        #expect(lowest(figure) < 0.012, "above the floor by \(lowest(figure))")
    }

    /// The height of the lowest visible row, in body heights.
    private func lowest(_ figure: RenderedFigure) -> CGFloat {
        let width = figure.image.width, height = figure.image.height
        let step = figure.rect.height / CGFloat(height)
        for y in 0..<height {
            let row = (height - 1 - y) * width
            var count = 0
            for x in 0..<width where figure.alpha[row + x] > 64 { count += 1 }
            if count >= 2 { return figure.rect.minY + CGFloat(y) * step }
        }
        return .infinity
    }

    private func save(_ image: CGImage, _ url: URL) {
        guard let file = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(file, image, nil)
        CGImageDestinationFinalize(file)
    }

    /// One figure on a floor, cropped to `low`…`high` in body heights.
    private func picture(_ figure: RenderedFigure?, pixels: CGFloat, low: CGPoint, high: CGPoint) -> CGImage? {
        let width = Int(ceil((high.x - low.x) * pixels)), height = Int(ceil((high.y - low.y) * pixels))
        guard width > 0, height > 0, let c = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        c.setFillColor(CGColor(gray: 0.95, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        c.setFillColor(CGColor(gray: 0.87, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: CGFloat(width), height: -low.y * pixels))
        guard let figure else { return c.makeImage() }
        c.draw(figure.image, in: CGRect(
            x: (figure.rect.minX - low.x) * pixels, y: (figure.rect.minY - low.y) * pixels,
            width: figure.rect.width * pixels, height: figure.rect.height * pixels))
        return c.makeImage()
    }

    /// TABBY_LOOK=folder; TABBY_SHOTS="name:heading:sit:pace:speed:stride,…"
    /// and TABBY_BOX="x0:y0:x1:y1:pixels" (body heights).
    @Test func pictures() throws {
        let env = ProcessInfo.processInfo.environment
        guard let folder = env["TABBY_LOOK"] else { return }
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let box = (env["TABBY_BOX"] ?? "-0.6:-0.05:0.65:0.95:700").split(separator: ":").compactMap { Double($0) }
        guard box.count == 5 else { return }
        let low = CGPoint(x: box[0], y: box[1]), high = CGPoint(x: box[2], y: box[3])
        // One moment of a turn, large: TABBY_ACT="loaf:4.5:1400".
        if let act = env["TABBY_ACT"] {
            let p = act.split(separator: ":").map(String.init)
            if p.count == 3 {
                _ = CastSheet.run(["tabby", "--act", p[0], "--at", p[1], "--pixels", p[2],
                                   "--out", out.appendingPathComponent("act-\(p[0])-\(p[1]).png").path])
            }
            if env["TABBY_SHOTS"] == nil { return }
        }
        for shot in (env["TABBY_SHOTS"] ?? "side:0:0:0:0:0").split(separator: ",") {
            let p = shot.split(separator: ":").map(String.init)
            guard p.count == 6, let heading = Double(p[1]), let sit = Double(p[2]), let pace = Double(p[3]),
                let speed = Double(p[4]), let stride = Double(p[5])
            else { continue }
            var m = LiveMotion()
            m.seconds = 1.3 + stride
            m.heading = CGFloat(heading * .pi / 180)
            m.sit = CGFloat(sit); m.pace = CGFloat(pace); m.speed = CGFloat(speed); m.stride = CGFloat(stride)
            let figure = Kinetic.shared.draw(m, actor: .tabby, pixels: Int(box[4]))
            if let image = picture(figure, pixels: CGFloat(box[4]), low: low, high: high) {
                save(image, out.appendingPathComponent("\(p[0]).png"))
            }
        }
    }
}
