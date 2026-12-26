import AVFoundation
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import simd
import Testing
@testable import LoopArt
@testable import LoopCore

/// 감스트 as drawn (Artwork/Cast/Gamst.swift): his recorded lines are where
/// the app looks for them, every turn of his can be drawn, and the wheels
/// go round exactly as far as he rides.
@Suite struct GamstLookTests {
    @Test func hisLinesAreThereAndOpen() throws {
        for name in GamstLines.ask + GamstLines.thanks + GamstLines.ride {
            let url = try #require(GamstLines.url(name), "\(name)")
            // Opened, not played.
            let player = try AVAudioPlayer(contentsOf: url)
            #expect(player.duration > 0.8 && player.duration < 4, "\(name): \(player.duration) s")
        }
        // The lines of his turns off the scooter, as long as they were cut
        // (Scripts/GamstModel/README.md): the turns are scripted to them.
        let cut: [(String, ClosedRange<Double>)] = [
            (GamstLines.shotgun, 5.99...6.06), (GamstLines.ppotto, 1.48...1.53),
            (GamstLines.fall.groan, 0.55...0.6), (GamstLines.fall.swear, 1.19...1.24),
        ]
        for (name, seconds) in cut {
            let url = try #require(GamstLines.url(name), "\(name)")
            let player = try AVAudioPlayer(contentsOf: url)
            #expect(seconds.contains(player.duration), "\(name): \(player.duration) s")
        }
    }

    @Test func everyTurnOfHisCanBeDrawn() throws {
        let list = Repertoire.of(.gamst)
        for (index, antic) in list.antics.enumerated() {
            for at: CGFloat in [0.2, 1.2, 2.4] {
                var m = LiveMotion()
                m.seconds = 4 + at
                m.heading = antic.facesViewer ? .pi / 2 : 0
                m.act = Act(index: index, name: antic.name, time: at, length: 3.4, seed: 0.3, presence: 1)
                let figure = try #require(Kinetic.shared.draw(m, actor: .gamst, pixels: 160), "\(antic.name) at \(at)")
                #expect(figure.image.width > 20 && figure.image.height > 20)
            }
        }
    }

    /// GAMST_FILM=folder [GAMST_FILM_SECONDS=100]: him riding about the
    /// free play test's window, frame by frame to JPEGs at 30 a second
    /// (nothing on screen), and `cues.txt`: when each of his lines starts,
    /// as the app's GamstVoice starts it, run by GamstStage as free play runs
    /// it. Turns are asked for as the 개인기 menu asks and pokes made along
    /// the way, so that every one of them comes up. GAMST_FILM_SCENE=high
    /// [GAMST_FILM_SEED=n]: instead, put on a high window and left alone, as
    /// in GamstEdgeTests, to see him ride off it by himself.
    @MainActor
    @Test func film() throws {
        let env = ProcessInfo.processInfo.environment
        guard let folder = env["GAMST_FILM"] else { return }
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let seconds = Double(env["GAMST_FILM_SECONDS"] ?? "") ?? 100
        let screen = CGRect(x: 0, y: 0, width: 1280, height: 800)
        let yard = GamstStage.yard
        let high = env["GAMST_FILM_SCENE"] == "high"
        let terrain = high
            ? Terrain(yard: yard, maps: [Landmarks(window: CGRect(x: 380, y: 80, width: 520, height: 520), boxes: [], elements: [])])
            : GamstStage.scene
        let seed = UInt64(env["GAMST_FILM_SEED"] ?? "") ?? 41
        let stage = GamstStage(terrain, from: high ? CGPoint(x: 640, y: 600) : yard.home(left: true), seed: seed, start: 0)
        stage.rude = true
        let maps = terrain.maps
        let rate = 30.0, scale: CGFloat = 0.75, h = yard.height
        let w = Int(screen.width * scale), ht = Int(screen.height * scale)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        func text(_ c: CGContext, _ value: String, at p: CGPoint, size: CGFloat, gray: CGFloat) {
            let font = CTFontCreateWithName("AppleSDGothicNeo-Medium" as CFString, size, nil)
            let attributes: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: gray, alpha: 1),
            ]
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: value, attributes: attributes))
            c.textPosition = p
            CTLineDraw(line, c)
        }
        // What is asked for, and when (seconds): a turn by name, or a poke.
        var asks: [(Double, String)] = high ? [] : [
            (6, "ask"), (17, "poke"), (27, "rattle"), (36, "poke"), (44, "dismount"), (54, "shotgun"), (73, "peach"),
            (92, "crash"),
        ]
        let total = Int(seconds * rate)
        var places = [String]()
        for frame in 0..<total {
            let t = Double(frame) / rate
            // Not in the middle of a turn of his own.
            if let next = asks.first, t >= next.0, stage.sim.antic == nil {
                if next.1 == "poke" { stage.sim.acknowledge(1, touch: true) } else { _ = stage.sim.play(.turn(next.1)) }
                asks.removeFirst()
            }
            stage.frame(1 / rate)
            let m = stage.sim.sample.motion
            // The picture.
            guard let c = CGContext(
                data: nil, width: w, height: ht, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { continue }
            c.interpolationQuality = .high
            c.setFillColor(CGColor(srgbRed: 0.33, green: 0.42, blue: 0.56, alpha: 1))
            c.fill(CGRect(x: 0, y: 0, width: w, height: ht))
            c.scaleBy(x: scale, y: scale)
            for map in maps {
                c.setFillColor(CGColor(gray: 0.985, alpha: 1))
                c.addPath(CGPath(roundedRect: map.window, cornerWidth: 12, cornerHeight: 12, transform: nil)); c.fillPath()
                for box in map.boxes {
                    c.setFillColor(CGColor(srgbRed: 0.9, green: 0.92, blue: 0.95, alpha: 1))
                    c.addPath(CGPath(roundedRect: box, cornerWidth: 8, cornerHeight: 8, transform: nil)); c.fillPath()
                    c.setStrokeColor(CGColor(gray: 0.72, alpha: 1)); c.setLineWidth(1.5)
                    c.addPath(CGPath(roundedRect: box, cornerWidth: 8, cornerHeight: 8, transform: nil)); c.strokePath()
                }
                for item in map.elements {
                    c.setFillColor(item.kind == .button ? CGColor(srgbRed: 0.16, green: 0.4, blue: 0.91, alpha: 1)
                        : CGColor(gray: 0.83, alpha: 1))
                    c.addPath(CGPath(roundedRect: item.rect, cornerWidth: 6, cornerHeight: 6, transform: nil)); c.fillPath()
                }
            }
            let foot = stage.sim.sample.foot
            places.append(String(format: "%05d %.1f %.1f %@ %.2f", frame, foot.x, foot.y, m.act?.name ?? "-", Double(m.act?.time ?? 0)))
            if let figure = Kinetic.shared.draw(m, actor: .gamst, pixels: 200) {
                if stage.sim.support != nil {
                    c.setFillColor(CGColor(gray: 0, alpha: 0.16))
                    c.fillEllipse(in: CGRect(x: foot.x - 0.36 * h, y: foot.y - 0.025 * h, width: 0.72 * h, height: 0.05 * h))
                }
                c.draw(figure.image, in: CGRect(
                    x: foot.x + figure.rect.minX * h, y: foot.y + figure.rect.minY * h,
                    width: figure.rect.width * h, height: figure.rect.height * h))
            }
            let status = stage.sim.antic.map(\.title) ?? (stage.sim.support == nil ? "공중" : (abs(stage.sim.velocity.x) > 0.2 * h
                ? "스쿠터 타고 달리는 중" : "스쿠터에 앉아 덜덜거리는 중"))
            text(c, "감스트 · \(status)", at: CGPoint(x: 24, y: 770), size: 22, gray: 1)
            if let deck = stage.decks.last(where: \.heard) {
                text(c, "♪ \(deck.name).m4a", at: CGPoint(x: 24, y: 740), size: 18, gray: 0.92)
            }
            guard let image = c.makeImage() else { continue }
            let url = out.appendingPathComponent(String(format: "frame-%05d.jpg", frame))
            guard let file = CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil) else { continue }
            CGImageDestinationAddImage(file, image, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
            CGImageDestinationFinalize(file)
        }
        // Each line as the players had it: where the start of its file fell,
        // from how far into it it was begun, and when it was faded out.
        let cues = stage.decks.map { deck in
            var line = String(format: "%.3f %@", deck.origin ?? deck.opened, deck.name)
            if let origin = deck.origin, origin < deck.opened - 0.005 { line += String(format: " from %.2f s", deck.opened - origin) }
            if let quiet = deck.silenced { line += String(format: " faded at %.3f", quiet) }
            return line
        }
        try cues.joined(separator: "\n").write(to: out.appendingPathComponent("cues.txt"), atomically: true, encoding: .utf8)
        // Where his feet were in each frame (screen points), and his turn.
        try places.joined(separator: "\n").write(to: out.appendingPathComponent("feet.txt"), atomically: true, encoding: .utf8)
        print("gamst film: \(total) frames, cues:", cues)
    }

    @Test func theWheelsGoRoundAsFarAsHeRides() {
        func wheels(_ travel: CGFloat) -> (front: Rotation, rear: Rotation) {
            var m = LiveMotion()
            m.travel = travel; m.pace = 1; m.speed = 2
            var sk = Biped(.gamst).pose(m, view: .wall)
            GamstRide.pose(&sk, m)
            return (sk.turn(GamstCast.Part.front), sk.turn(GamstCast.Part.rear))
        }
        func angle(_ a: Rotation, _ b: Rotation) -> Float {
            // The turn between two rotations about the same axle.
            let r = a.transpose * b
            return acos(min(1, max(-1, (r.columns.0.x + r.columns.1.y + r.columns.2.z - 1) / 2)))
        }
        let k = GamstScooter.scale
        let front = CGFloat(2 * Float.pi * GamstScooter.frontRadius * k)
        let rear = CGFloat(2 * Float.pi * GamstScooter.rearRadius * k)
        let start = wheels(1)
        // A whole tread's length along, each wheel is back where it was;
        // a quarter of it along, a quarter of a turn round.
        #expect(angle(start.front, wheels(1 + front).front) < 0.01)
        #expect(angle(start.rear, wheels(1 + rear).rear) < 0.01)
        #expect(abs(angle(start.front, wheels(1 + front / 4).front) - .pi / 2) < 0.01)
        #expect(abs(angle(start.rear, wheels(1 + rear / 4).rear) - .pi / 2) < 0.01)
    }
}
