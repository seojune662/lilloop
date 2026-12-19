import CoreGraphics
import Foundation
import ImageIO
import LoopCore
import Testing
import simd

@testable import LoopArt

/// The seven four-legged animals as whole models made in Tripo, bound to the
/// rig they share (Artwork/Cast/QuadrupedFigure.swift). Pictures go straight
/// to files and are drawn only when CAST_LOOK names a folder; nothing here
/// opens a window.
@Suite(.serialized) struct CastQuadrupedModelTests {
    static let animals: [DesktopActor] = [.tuxedo, .siamese, .corgi, .fox, .rabbit, .panda, .raccoon]

    private func chosen() -> [DesktopActor] {
        let names = ProcessInfo.processInfo.environment["CAST_ACTORS"]?.split(separator: ",").map(String.init)
        return names?.compactMap(DesktopActor.init(rawValue:)) ?? Self.animals
    }

    /// Each animal's file is in the bundle and fits the rig: every bone the
    /// rig moves it by has its part, the marks the rig is fitted to are
    /// there, and the rig's measures come from the model.
    @Test func everyModelLoadsAndFitsTheRig() throws {
        guard ProcessInfo.processInfo.environment["LILLOOP_CAST_MODEL"] != "off" else { return }
        for actor in Self.animals {
            let figure = try #require(QuadrupedFigure.loaded(actor), "\(actor) has no model")
            let fit = figure.fit
            #expect(fit.top > 0.6 && fit.top < 0.75, "\(actor) stands \(fit.top) tall")
            #expect(fit.fore.x > 0.05 && fit.hind.x > 0.05, "\(actor) legs \(fit.fore) \(fit.hind)")
            #expect(fit.spread.x > 0.02 && fit.spread.y > 0.02, "\(actor) spread \(fit.spread)")
            // The rig is measured from the model, not the photographs.
            let s = Quadruped(actor).study
            #expect(s.fore == fit.fore && s.hind == fit.hind)
            #expect(abs(fit.study(fit.hip, s).x - s.hip.x) < 1e-5)
            if actor == .rabbit || actor == .corgi || actor == .panda {
                #expect(fit.tail.isEmpty)
            } else {
                #expect(fit.tail.count == 13 && fit.tailLength > 0.05, "\(actor) tail \(fit.tailLength)")
            }
            #expect(figure.page.width >= 512)
        }
    }

    /// Standing, each one's paws are on the floor: nothing under it, and
    /// not standing above it.
    @Test func everyModelStandsOnTheFloor() throws {
        for actor in Self.animals where QuadrupedFigure.loaded(actor) != nil {
            var m = LiveMotion()
            m.seconds = 1.3
            let figure = try #require(Kinetic.shared.draw(m, actor: actor, pixels: 300))
            #expect(figure.visibleOverhang <= 0.012, "\(actor) under the floor by \(figure.visibleOverhang)")
            #expect(lowest(figure) < 0.012, "\(actor) above the floor by \(lowest(figure))")
            // As tall as the model was made (the height of the one made in code).
            #expect(abs(figure.rect.maxY - CGFloat(QuadrupedFigure.loaded(actor)!.fit.top)) < 0.06,
                    "\(actor) top \(figure.rect.maxY)")
        }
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

    /// CAST_POSE=file: each animal's finished bones (origin and axes) at
    /// the moments the pose sheet draws (standing, five of a walk, five of
    /// a run, sitting, crouched, rising, falling), as JSON: to see a model's weights
    /// in motion offline (tools/posed.py), without drawing anything.
    @Test func dumpPoses() throws {
        guard let path = ProcessInfo.processInfo.environment["CAST_POSE"] else { return }
        var all = [String: Any]()
        for actor in chosen() {
            let rig = Performer(base: Quadruped(actor), member: Cast.member(actor, stage: .adult, look: .first), paint: 0)
            var frames = [String: Any]()
            func add(_ name: String, _ m: LiveMotion) {
                let sk = rig.pose(m, view: .wall)
                var bones = [String: [Float]]()
                for bone in Bone.allCases {
                    let o = sk.origin(bone), b = sk.basis(bone)
                    bones["\(bone)"] = [o.x, o.y, o.z, b.columns.0.x, b.columns.0.y, b.columns.0.z,
                                        b.columns.1.x, b.columns.1.y, b.columns.1.z,
                                        b.columns.2.x, b.columns.2.y, b.columns.2.z]
                }
                frames[name] = bones
            }
            func moving(_ speed: CGFloat, _ part: CGFloat) -> LiveMotion {
                var m = LiveMotion()
                m.seconds = 1 + part
                m.pace = 1; m.speed = speed; m.stride = part; m.lean = speed * 0.12
                return m
            }
            var still = LiveMotion(); still.seconds = 1.3
            add("stand", still)
            for k in 0..<5 { add("walk\(k)", moving(0.8, CGFloat(k) / 5)) }
            for k in 0..<5 { add("run\(k)", moving(2.4, CGFloat(k) / 5)) }
            var sit = still; sit.sit = 1; add("sit", sit)
            var crouch = still; crouch.load = 0.9; add("crouch", crouch)
            var up = still; up.air = 1; up.vertical = 2; up.speed = 1.4; add("rise", up)
            var down = still; down.air = 1; down.vertical = -2.4; down.speed = 1.4; add("fall", down)
            all[actor.rawValue] = frames
        }
        let data = try JSONSerialization.data(withJSONObject: all, options: [.sortedKeys])
        try data.write(to: URL(fileURLWithPath: path))
    }

    /// CAST_DUMP=file: the rig's measures of each animal and where its
    /// bones are, standing still, as JSON, for the offline preparation.
    @Test func dumpTheRig() throws {
        guard let path = ProcessInfo.processInfo.environment["CAST_DUMP"] else { return }
        var all = [String: Any]()
        for actor in chosen() {
            let rig = Quadruped(actor)
            let s = rig.study
            var m = LiveMotion()
            m.seconds = 0
            let sk = rig.pose(m, view: .wall)
            var bones = [String: [Float]]()
            for bone in Bone.allCases {
                let o = sk.origin(bone), b = sk.basis(bone)
                bones["\(bone)"] = [o.x, o.y, o.z, b.columns.0.x, b.columns.0.y, b.columns.0.z,
                                    b.columns.1.x, b.columns.1.y, b.columns.1.z]
            }
            let figure = Kinetic.shared.draw({ var m = LiveMotion(); m.seconds = 1.3; return m }(), actor: actor, pixels: 300)
            all[actor.rawValue] = [
                "size": s.size, "aspect": s.aspect, "hip": [s.hip.x, s.hip.y], "shoulder": [s.shoulder.x, s.shoulder.y],
                "ear": [s.ear.x, s.ear.y], "thickness": s.thickness, "tail": s.tail.map { [$0.x, $0.y] },
                "rect": figure.map { [$0.rect.minX, $0.rect.minY, $0.rect.maxX, $0.rect.maxY] } ?? [],
                "bones": bones,
            ] as [String: Any]
        }
        let data = try JSONSerialization.data(withJSONObject: all, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: URL(fileURLWithPath: path))
    }

    /// CAST_LOOK=folder: for each animal (CAST_ACTORS, all seven by
    /// default) its body from five sides, walking, running and the rest
    /// (`<actor>-poses.png`), and every turn of its repertoire as a strip
    /// (`<actor>-acts.png`). CAST_WHAT=poses or acts draws only one.
    /// CAST_ACT="name:seconds" draws one moment of one turn large.
    @Test func pictures() throws {
        let env = ProcessInfo.processInfo.environment
        guard let folder = env["CAST_LOOK"] else { return }
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        let what = env["CAST_WHAT"] ?? "poses,acts"
        for actor in chosen() {
            let name = actor.rawValue
            if what.contains("poses") {
                _ = CastSheet.run([name, "--poses", "--pixels", env["CAST_PIXELS"] ?? "200",
                                   "--out", "\(folder)/\(name)-poses.png"])
            }
            if what.contains("acts") {
                _ = CastSheet.run([name, "--frames", "6", "--pixels", "150", "--out", "\(folder)/\(name)-acts.png"])
            }
            if let act = env["CAST_ACT"] {
                let p = act.split(separator: ":").map(String.init)
                if p.count == 2 {
                    _ = CastSheet.run([name, "--act", p[0], "--at", p[1], "--pixels", "520",
                                       "--out", "\(folder)/\(name)-\(p[0])-\(p[1]).png"])
                }
            }
            if let turn = env["CAST_TURN"] {
                _ = CastSheet.run([name, "--act", turn, "--frames", "8", "--pixels", "220",
                                   "--out", "\(folder)/\(name)-\(turn).png"])
            }
        }
    }
}
