import CoreGraphics
import Foundation
import ImageIO
import LoopCore
import Testing
import simd

@testable import LoopArt

/// Single pictures of the soccer player at one fixed scale, for laying
/// beside reference photographs, plus a few measurements and the time of
/// one desktop-sized draw. Nothing here opens a window. It runs only when
/// SOCCER_STUDY names a folder (pictures) or SOCCER_TIMING is set.
///
///     SOCCER_STUDY=<dir> swift test --filter SoccerStudyTests
///     SOCCER_TEAM=soccer-bra SOCCER_AWAY=1 SOCCER_TONE=deep SOCCER_HAIR=curls
///     SOCCER_HEADINGS=90,50,0,-90 SOCCER_PIXELS=640 SOCCER_STRIDE=0.61 SOCCER_SECONDS=1.3
///     SOCCER_POSE=walk|run (moving at that pace)
@Suite(.serialized) struct SoccerStudyTests {
    private func kit(_ env: [String: String]) -> SportsKit {
        var kit = SportsKit()
        kit.teamID = env["SOCCER_TEAM"] ?? "soccer-kor"
        kit.away = env["SOCCER_AWAY"] != nil
        if let tone = env["SOCCER_TONE"].flatMap(PlayerTone.init(rawValue:)) { kit.tone = tone }
        if let hair = env["SOCCER_HAIR"].flatMap(PlayerHair.init(rawValue:)) { kit.hair = hair }
        if let number = env["SOCCER_NUMBER"].flatMap(Int.init) { kit.number = number }
        return kit
    }

    private func motion(_ env: [String: String], heading: Double) -> LiveMotion {
        var m = LiveMotion()
        m.seconds = CGFloat(Double(env["SOCCER_SECONDS"] ?? "") ?? 1.3)
        m.heading = CGFloat(heading * .pi / 180)
        m.stride = CGFloat(Double(env["SOCCER_STRIDE"] ?? "") ?? 0.61)
        switch env["SOCCER_POSE"] {
        case "walk": m.pace = 0.45; m.speed = 0.9
        case "run": m.pace = 1; m.speed = 3.1
        default: break
        }
        return m
    }

    private func save(_ image: CGImage, _ url: URL) {
        guard let file = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(file, image, nil)
        CGImageDestinationFinalize(file)
    }

    /// The figure on paper, in a frame of fixed size in body heights.
    private func framed(_ figure: RenderedFigure, pixels: CGFloat) -> CGImage? {
        let low = CGPoint(x: -0.30, y: -0.03), high = CGPoint(x: 0.30, y: 1.02)
        let width = Int((high.x - low.x) * pixels), height = Int((high.y - low.y) * pixels)
        guard let c = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        c.interpolationQuality = .high
        c.setFillColor(CGColor(gray: 0.95, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        c.setFillColor(CGColor(gray: 0.86, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: CGFloat(width), height: -low.y * pixels))
        c.draw(figure.image, in: CGRect(
            x: (figure.rect.minX - low.x) * pixels, y: (figure.rect.minY - low.y) * pixels,
            width: figure.rect.width * pixels, height: figure.rect.height * pixels))
        return c.makeImage()
    }

    @Test func pictures() throws {
        let env = ProcessInfo.processInfo.environment
        guard let folder = env["SOCCER_STUDY"] else { return }
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let kit = kit(env)
        let pixels = Int(env["SOCCER_PIXELS"] ?? "") ?? 640
        let headings = (env["SOCCER_HEADINGS"] ?? "90,50,0,-90,130").split(separator: ",").compactMap { Double($0) }
        for heading in headings {
            let m = motion(env, heading: heading)
            guard let figure = Kinetic.shared.draw(m, actor: .soccer, stage: .adult, pixels: pixels, kit: kit),
                  let image = framed(figure, pixels: CGFloat(pixels)) else { continue }
            let name = heading < 0 ? "hm\(Int(-heading))" : "h\(Int(heading))"
            save(image, out.appendingPathComponent("\(name).png"))
            if heading == 90 {
                // Silhouette width (body heights) at a few heights, front view.
                var line = "front widths:"
                for y in stride(from: 0.04, through: 0.98, by: 0.02) {
                    var left = Double.infinity, right = -Double.infinity
                    for i in 0..<400 {
                        let x = -0.3 + 0.6 * Double(i) / 399
                        let u = (x - figure.rect.minX) / figure.rect.width, v = (y - figure.rect.minY) / figure.rect.height
                        if figure.opaque(u: u, v: v) { left = min(left, x); right = max(right, x) }
                    }
                    line += String(format: " %.2f:%.3f", y, right > left ? right - left : 0)
                }
                print(line)
                print(String(format: "figure top %.3f bottom %.3f", figure.rect.maxY, figure.rect.minY))
            }
        }
        // Where the joints are when he stands, in body heights.
        let member = SoccerCast(kit: kit)
        let rig = Performer(base: Biped(.soccer), member: member, paint: 0)
        let sk = rig.pose(motion(env, heading: 0), view: .wall)
        var report = "joints (heading 0):"
        for bone in [Bone.head, .neck, .trunk, .pelvis, .thighL, .calfL, .footL, .armL, .elbowL, .handL] {
            let p = sk.origin(bone)
            report += String(format: " %@=(%.3f,%.3f,%.3f)", "\(bone)", p.x, p.y, p.z)
        }
        print(report)
        // The arms against the chest at rest, as quaternions (x, y, z, w).
        let chest = simd_quatf(sk.turn(.trunk))
        for bone in [Bone.armL, .armR] {
            let q = (chest.inverse * simd_quatf(sk.turn(bone))).normalized
            print(String(format: "rest %@ = (%.4f, %.4f, %.4f, %.4f) shoulder in chest (%.4f, %.4f, %.4f)", "\(bone)",
                         q.vector.x, q.vector.y, q.vector.z, q.vector.w,
                         (sk.turn(.trunk).transpose * (sk.origin(bone) - sk.origin(.trunk))).x,
                         (sk.turn(.trunk).transpose * (sk.origin(bone) - sk.origin(.trunk))).y,
                         (sk.turn(.trunk).transpose * (sk.origin(bone) - sk.origin(.trunk))).z))
        }
    }

    @Test func timing() throws {
        let env = ProcessInfo.processInfo.environment
        guard env["SOCCER_TIMING"] != nil else { return }
        let kit = kit(env)
        let member = SoccerCast(kit: kit)
        if let textile = Textiles(member.pages()) {
            var mesh = Skin(textile)
            Performer(base: Biped(.soccer), member: member, paint: 0).build(&mesh)
            print("mesh: \(mesh.vertices.count) vertices, \(mesh.indices.count / 3) triangles")
        }
        var m = motion(env, heading: 50)
        _ = Kinetic.shared.draw(m, actor: .soccer, stage: .adult, pixels: 240, kit: kit)
        var times = [Double]()
        for i in 0..<240 {
            m.heading = CGFloat(Double(i % 12) * 0.5)
            m.stride = CGFloat(Double(i) * 0.037)
            m.seconds = 1.3 + CGFloat(i) * 0.016
            let start = DispatchTime.now().uptimeNanoseconds
            _ = Kinetic.shared.draw(m, actor: .soccer, stage: .adult, pixels: 240, kit: kit)
            times.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
        }
        let sorted = times.sorted()
        let mean = times.reduce(0, +) / Double(times.count)
        print(String(format: "draw at 240 px: mean %.3f ms, median %.3f ms, p90 %.3f ms",
                     mean, sorted[sorted.count / 2], sorted[sorted.count * 9 / 10]))
    }
}
