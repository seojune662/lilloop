import CoreGraphics
import Foundation
import ImageIO
import LoopCore
import Testing

@testable import LoopArt

/// The soccer player as Tripo's whole model (SoccerModel): its fit to the
/// rig, and every team's kit, home and away, and every skin tone painted on
/// it. Pictures go straight to files and nothing opens a window; they are
/// drawn only when SOCCER_LOOK names a folder.
///
///     SOCCER_LOOK=<dir> swift test --filter SoccerModelLookTests
///     SOCCER_HEADING=50 SOCCER_PIXELS=300
@Suite(.serialized) struct SoccerModelLookTests {
    @Test func fitsTheRig() throws {
        guard let model = SoccerModel.shared, let fit = SoccerModel.fit else { return }
        // Arms are as long as the model's own; legs as long as the rig's,
        // a few percent more (SoccerModel.tune).
        let rests = Biped(.soccer).pose(LiveMotion(), view: .wall).rests
        let place = try #require(SoccerModel.place(model, rests: rests))
        for bone in [Bone.armL, .armR, .elbowL, .elbowR] {
            let stretch = try #require(place[bone]).stretch
            #expect(abs(stretch - 1) < 0.035, "\(bone) is drawn out \(stretch)")
        }
        for bone in [Bone.thighL, .thighR, .calfL, .calfR] {
            let stretch = try #require(place[bone]).stretch
            #expect(abs(stretch - 1) < 0.06, "\(bone) is drawn out \(stretch)")
        }
        #expect(fit.hip > 0.45 && fit.hip < 0.55)
        #expect(SoccerModel.layout != nil)
    }

    @Test func everyKitPaints() throws {
        guard SoccerModel.shared != nil else { return }
        // Two kits make two different pictures, and each keeps the size of
        // the layout.
        var home = SportsKit(), away = SportsKit()
        home.teamID = "soccer-bra"; away.teamID = "soccer-bra"; away.away = true
        let a = try #require(SoccerCast(kit: home).pages().last)
        let b = try #require(SoccerCast(kit: away).pages().last)
        #expect(a.width == SoccerModel.layout?.width)
        #expect(a.width == b.width)
        #expect(a.dataProvider?.data as Data? != b.dataProvider?.data as Data?)
    }

    private func save(_ image: CGImage, _ url: URL) {
        guard let file = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(file, image, nil)
        CGImageDestinationFinalize(file)
    }

    /// Figures in a grid of `columns`, each in a cell of the same size.
    private func grid(_ figures: [RenderedFigure?], columns: Int, pixels: CGFloat) -> CGImage? {
        let low = CGPoint(x: -0.30, y: -0.04), high = CGPoint(x: 0.30, y: 1.06)
        let cell = CGSize(width: ceil((high.x - low.x) * pixels), height: ceil((high.y - low.y) * pixels))
        let rows = (figures.count + columns - 1) / columns
        let width = Int(cell.width) * columns, height = Int(cell.height) * rows
        guard let c = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        c.interpolationQuality = .high
        c.setFillColor(CGColor(gray: 0.95, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        for (i, figure) in figures.enumerated() {
            guard let figure else { continue }
            let col = i % columns, row = rows - 1 - i / columns
            let x = CGFloat(col) * cell.width - low.x * pixels, y = CGFloat(row) * cell.height - low.y * pixels
            c.draw(figure.image, in: CGRect(
                x: x + figure.rect.minX * pixels, y: y + figure.rect.minY * pixels,
                width: figure.rect.width * pixels, height: figure.rect.height * pixels))
        }
        return c.makeImage()
    }

    @Test func pictures() throws {
        let env = ProcessInfo.processInfo.environment
        guard let folder = env["SOCCER_LOOK"] else { return }
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let heading = Double(env["SOCCER_HEADING"] ?? "") ?? 50
        let size = Int(env["SOCCER_PIXELS"] ?? "") ?? 300
        func figure(_ kit: SportsKit, _ degrees: Double = heading) -> RenderedFigure? {
            var m = LiveMotion()
            m.seconds = 1.3
            m.heading = CGFloat(degrees) * .pi / 180
            m.stride = 0.61
            return Kinetic.shared.draw(m, actor: .soccer, stage: .adult, pixels: size, kit: kit)
        }
        // Any cast sheet, to files: SOCCER_CAST="--poses --pixels 700" (into SOCCER_LOOK).
        if let cast = env["SOCCER_CAST"] {
            let args = cast.split(separator: " ").map(String.init)
            _ = CastSheet.run(["soccer"] + args + ["--out", out.appendingPathComponent("cast.png").path])
            return
        }
        let teams = SportsTeam.all(for: .soccer)
        let headsOnly = env["SOCCER_HEADS_ONLY"] != nil
        for away in [false, true] where !headsOnly {
            let kits = teams.map { team -> SportsKit in
                var kit = SportsKit()
                kit.teamID = team.id; kit.away = away; kit.number = 7 + team.id.count
                return kit
            }
            // Front three-quarter and back of each team.
            let figures = kits.flatMap { [figure($0), figure($0, 180)] }
            if let image = grid(figures, columns: 10, pixels: CGFloat(size)) {
                save(image, out.appendingPathComponent(away ? "away.png" : "home.png"))
            }
        }
        let tones = PlayerTone.allCases.map { tone -> SportsKit in
            var kit = SportsKit()
            kit.tone = tone
            return kit
        }
        var hair = [SportsKit]()
        for style in PlayerHair.allCases {
            var kit = SportsKit()
            kit.hair = style
            hair.append(kit)
        }
        if !headsOnly, let image = grid((tones + hair).map { figure($0) }, columns: 10, pixels: CGFloat(size)) {
            save(image, out.appendingPathComponent("tones.png"))
        }
        // Each hair close up, from ahead, the near side, behind and the far side.
        let near: CGFloat = 1600, low = CGPoint(x: -0.15, y: 0.80), high = CGPoint(x: 0.15, y: 1.05)
        let cell = CGSize(width: (high.x - low.x) * near, height: (high.y - low.y) * near)
        let turns: [Double] = [50, 0, 180, 270]
        if let c = CGContext(
            data: nil, width: Int(cell.width) * turns.count, height: Int(cell.height) * hair.count, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            c.setFillColor(CGColor(gray: 0.95, alpha: 1))
            c.fill(CGRect(x: 0, y: 0, width: c.width, height: c.height))
            for (row, kit) in hair.enumerated() {
                for (col, turn) in turns.enumerated() {
                    var m = LiveMotion()
                    m.seconds = 1.3
                    m.heading = CGFloat(turn) * .pi / 180
                    guard let f = Kinetic.shared.draw(m, actor: .soccer, stage: .adult, pixels: Int(near), kit: kit) else { continue }
                    c.saveGState()
                    let origin = CGPoint(x: CGFloat(col) * cell.width, y: CGFloat(hair.count - 1 - row) * cell.height)
                    c.clip(to: CGRect(origin: origin, size: cell))
                    // The root is under the head, whatever way it faces.
                    let middle: CGFloat = 0
                    c.draw(f.image, in: CGRect(
                        x: origin.x + (f.rect.minX - middle - low.x) * near, y: origin.y + (f.rect.minY - low.y) * near,
                        width: f.rect.width * near, height: f.rect.height * near))
                    c.restoreGState()
                }
            }
            if let image = c.makeImage() { save(image, out.appendingPathComponent("heads.png")) }
        }
    }
}
