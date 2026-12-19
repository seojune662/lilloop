import CoreGraphics
import Foundation
import LoopCore
import Testing

@testable import LoopArt

/// How long one football player takes to draw at teammate size, and how
/// large its mesh is. Runs only when FOOTBALL_TIMING is set. Nothing here
/// opens a window.
@Suite(.serialized) struct FootballTimingTests {
    @Test func drawTimeAndMeshSize() throws {
        guard ProcessInfo.processInfo.environment["FOOTBALL_TIMING"] != nil else { return }
        var kit = SportsKit()
        kit.teamID = ProcessInfo.processInfo.environment["FOOTBALL_TEAM"] ?? "nfl-ne"
        // The mesh, built the way Kinetic builds it.
        let photos = ActionPhotos.shared
        let side = try #require(photos.shot(DesktopActor.football.rawValue, 11)?.image)
        let front = try #require(photos.shot(DesktopActor.football.rawValue, 12)?.image)
        let study = [0, 8, 9, 1].map { photos.shot(DesktopActor.football.rawValue, $0)?.image ?? side }
        let pages = [side, front] + study
        let member = Cast.member(.football, stage: .adult, look: .first, kit: kit)
        let rig = Performer(base: Biped(.football), member: member, paint: pages.count)
        let textile = try #require(Textiles(pages + member.pages()))
        var mesh = Skin(textile)
        let built = Date()
        rig.build(&mesh)
        let buildTime = Date().timeIntervalSince(built) * 1000
        print(String(format: "football mesh: %d vertices, %d triangles, built in %.0f ms, atlas %dx%d",
                     mesh.vertices.count, mesh.indices.count / 3, buildTime, textile.width, textile.height))

        var m = LiveMotion()
        m.seconds = 1.3
        m.heading = 1.2
        m.stride = 0.61
        let pixels = Int(ProcessInfo.processInfo.environment["FOOTBALL_TIMING_PIXELS"] ?? "") ?? 240
        // Warm up: the body is built and uploaded once.
        for _ in 0..<10 { _ = Kinetic.shared.draw(m, actor: .football, stage: .adult, pixels: pixels, kit: kit) }
        var samples = [Double]()
        let rounds = max(3, Int(ProcessInfo.processInfo.environment["FOOTBALL_TIMING_ROUNDS"] ?? "") ?? 5)
        for round in 0..<rounds {
            let n = 60
            let start = Date()
            for i in 0..<n {
                m.seconds = 1.3 + Double(round * n + i) / 60
                m.heading = 1.2 + 0.4 * sin(Double(i) * 0.1)
                m.pace = i % 2 == 0 ? 0 : 0.6
                _ = Kinetic.shared.draw(m, actor: .football, stage: .adult, pixels: pixels, kit: kit)
            }
            samples.append(Date().timeIntervalSince(start) / Double(n) * 1000)
        }
        samples.sort()
        print(String(format: "football draw at %d px: median %.3f ms, best %.3f ms, worst %.3f ms over %d rounds of 60",
                     pixels, samples[rounds / 2], samples[0], samples[rounds - 1], rounds))
    }
}
