import CoreGraphics
import Foundation
import LoopCore
import Testing

@testable import LoopArt

/// Compare choices within one run, rather than storing GPU-specific golden
/// images. Serial execution also avoids manufacturing many kit meshes at once.
@Suite(.serialized) struct UniformRenderTests {
    enum Renderer: String, CaseIterable, Sendable {
        case kinetic, studio
    }

    private enum View {
        case portrait, profile
    }

    private struct Sample {
        let rgba: [UInt8]

        var occupied: Int {
            stride(from: 3, to: rgba.count, by: 4).count { rgba[$0] > 32 }
        }

        /// Ignore transparent RGB and small antialiasing/rounding differences.
        func changedPixels(from other: Sample) -> Int {
            var changed = 0
            for pixel in stride(from: 0, to: rgba.count, by: 4) {
                guard max(rgba[pixel + 3], other.rgba[pixel + 3]) >= 24 else { continue }
                if (0..<4).contains(where: { abs(Int(rgba[pixel + $0]) - Int(other.rgba[pixel + $0])) > 8 }) {
                    changed += 1
                }
            }
            return changed
        }
    }

    /// Align by body coordinates, so changing a hair silhouette or the crop
    /// does not rescale the entire figure and create an artificial difference.
    private func sample(_ renderer: Renderer, actor: DesktopActor, kit: SportsKit, view: View = .portrait) throws -> Sample {
        let figure: RenderedFigure?
        switch renderer {
        case .kinetic:
            var motion = LiveMotion()
            motion.seconds = 0.75
            motion.heading = view == .portrait ? 1.22 : 0
            figure = Kinetic.shared.draw(motion, actor: actor, stage: .adult, pixels: 160, kit: kit)
        case .studio:
            let pose = PortraitPose(.adult, .wall, view == .portrait ? .still : .travel, tick: 7)
            figure = Studio.shared.draw(pose, actor: actor, pixels: 160, kit: kit)
        }
        let frame = try #require(figure, "\(renderer.rawValue) did not render \(actor.rawValue)")
        try #require(frame.rect.width > 0 && frame.rect.height > 0)
        let width = 192, height = 208
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue))
        context.clear(CGRect(x: 0, y: 0, width: width, height: height))
        context.interpolationQuality = .none
        context.draw(frame.image, in: CGRect(
            x: 96 + frame.rect.minX * 160, y: 12 + frame.rect.minY * 160,
            width: frame.rect.width * 160, height: frame.rect.height * 160))
        let bytes = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
        let result = Sample(rgba: Array(UnsafeBufferPointer(start: bytes, count: width * height * 4)))
        try #require(result.occupied > 250, "\(renderer.rawValue) produced an empty or clipped \(actor.rawValue)")
        return result
    }

    private func expectSame(_ a: Sample, _ b: Sample, _ label: String) {
        let changed = a.changedPixels(from: b)
        #expect(changed <= max(3, a.occupied / 1_000), "\(label): \(changed) visibly changed pixels")
    }

    @Test func fractionalThreadsKeepTheirCoverageAtEveryClothSize() {
        for size in [256, 512, 1024] {
            let n = Float(size)
            for (count, width) in [(Float(250), Float(0.0009)), (125, 0.0012)] {
                let row = KitWeave.coverage(size, pitch: n / count, width: n * width)
                #expect(row.count == size)
                #expect(row.allSatisfy { (0...1).contains($0) })
                // The half threads at the two edges add up to one full thread.
                #expect(abs(row.reduce(0, +) / n - count * width) < 0.0001)
            }
        }
        let aligned = KitWeave.coverage(6, pitch: 3, width: 0.6, phase: 1)
        let expected: [Float] = [0.3, 0.3, 0, 0.3, 0.3, 0]
        #expect(zip(aligned, expected).allSatisfy { abs($0 - $1) < 0.00001 })
    }

    /// Exercise the actual CPU artwork again, even when the renderer would
    /// reuse an existing model. The GPU can hide small changes in the weave.
    @Test func rebuildingAUniformPreservesItsClothBeforePacking() throws {
        for actor in [DesktopActor.football, .soccer] {
            var kit = SportsKit()
            kit.teamID = actor == .football ? "nfl-gb" : "soccer-kor"
            kit.number = 7
            kit.tone = .porcelain
            func cloth(_ choice: SportsKit) throws -> [Data] {
                let member = Cast.member(actor, stage: .adult, look: .first, kit: choice)
                let pages = member.pages()
                let indices = actor == .football ? [2, 3] : [1, 3, 4, 5]
                return try indices.map { i in
                    try #require(pages.indices.contains(i))
                    return try #require(pages[i].dataProvider?.data) as Data
                }
            }
            let home = try cloth(kit)
            kit.away = true
            let away = try cloth(kit)
            #expect(away != home)
            kit.away = false
            kit.roots = ["대한민국", "브라질"]
            let restored = try cloth(kit)
            #expect(restored == home)
        }
    }

    @Test func soccerBallHasBothDarkAndLightPanels() throws {
        // In profile the stationary ball sits 0.24 body lengths ahead, clear
        // of either boot. A wrong atlas quadrant used to make it all dark.
        let pixels = try sample(.kinetic, actor: .soccer, kit: SportsKit(), view: .profile).rgba
        var light = 0, dark = 0
        for y in 169..<201 {
            for x in 121..<150 {
                let i = (y * 192 + x) * 4
                guard pixels[i + 3] > 220 else { continue }
                if pixels[i...i + 2].min()! > 148 { light += 1 }
                if pixels[i...i + 2].max()! < 113 { dark += 1 }
            }
        }
        #expect(light > 60)
        #expect(dark > 20)
    }

    @Test(arguments: Renderer.allCases, [DesktopActor.football, .soccer])
    func uniformChoicesReachBothRenderers(_ renderer: Renderer, _ actor: DesktopActor) throws {
        try #require(Kinetic.shared.available, "Uniform rendering requires a Metal device")
        let label = "\(renderer.rawValue)/\(actor.rawValue)"
        var original = SportsKit()
        original.teamID = actor == .football ? "nfl-gb" : "soccer-kor"
        original.number = 7
        original.tone = .porcelain
        original.hair = .cropped
        let first = try sample(renderer, actor: actor, kit: original)

        // Change one choice at a time. A combined change could conceal a
        // missing cache-key field or a selection ignored by the artwork.
        var team = original
        team.teamID = actor == .football ? "nfl-lv" : "soccer-bra"
        var away = original
        away.away = true
        var number = original
        number.number = 88
        var tone = original
        tone.tone = .deep
        for (name, choice) in [("team", team), ("away", away), ("number", number), ("skin", tone)] {
            let changed = try sample(renderer, actor: actor, kit: choice)
            let pixels = first.changedPixels(from: changed)
            #expect(pixels >= 12, "\(label) ignored \(name): only \(pixels) visibly changed pixels")
        }

        // A helmet hides most hair from the front. A side pose exposes the
        // nape and tied hair for football, as well as the soccer hairstyle.
        var shaved = original
        shaved.hair = .shaved
        var tied = original
        tied.hair = .tied
        let withoutHair = try sample(renderer, actor: actor, kit: shaved, view: .profile)
        let withHair = try sample(renderer, actor: actor, kit: tied, view: .profile)
        let hairPixels = withoutHair.changedPixels(from: withHair)
        // The photographed NFL home uniform (FootballModel) keeps its own
        // helmet over the head, by the owner's choice on 2026-12-20.
        if !(actor == .football && FootballModel.uses(original)) {
            #expect(hairPixels >= 6, "\(label) ignored visible hair: only \(hairPixels) visibly changed pixels")
        }

        var roots = original
        roots.roots = ["대한민국", "브라질"]
        let heritage = try sample(renderer, actor: actor, kit: roots)
        expectSame(first, heritage, "\(label) changed appearance for roots alone")

        // Revisit a previous choice after an intervening kit, exercising the
        // body cache and Studio's portrait cache in an A -> B -> A sequence.
        _ = try sample(renderer, actor: actor, kit: team)
        let returned = try sample(renderer, actor: actor, kit: original)
        expectSame(first, returned, "\(label) failed to restore the previous kit")
    }
}
