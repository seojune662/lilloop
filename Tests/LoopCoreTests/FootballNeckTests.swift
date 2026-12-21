import CoreGraphics
import Foundation
import Testing
import simd

@testable import LoopArt
@testable import LoopCore

/// The football player's head on his neck and shoulders, when the uniform
/// is worn on the whole model (FootballModel.seated). Pictures and the
/// longer measurements are in FootballNeckProbeTests, which draws nothing
/// on screen and runs only when asked.
struct FootballNeckTests {
    private let kit = SportsKit()

    private func motions() -> [(String, LiveMotion)] {
        func standing(_ setup: (inout LiveMotion) -> Void = { _ in }) -> LiveMotion {
            var m = LiveMotion()
            m.seconds = 1.3
            m.stride = 0.61
            setup(&m)
            return m
        }
        var out: [(String, LiveMotion)] = [
            ("rest", standing()),
            ("rest later", standing { $0.seconds = 3.1 }),
            ("gaze up", standing { $0.gaze = 1 }),
            ("gaze down", standing { $0.gaze = -1 }),
            ("leaning", standing { $0.lean = 0.5 }),
            ("crouched", standing { $0.load = 0.9 }),
            ("sitting", standing { $0.sit = 1 }),
            ("reaching", standing { $0.touch = 1; $0.touchAt = CGPoint(x: 0.42, y: 0.5) }),
            ("rising", standing { $0.air = 1; $0.vertical = 2; $0.speed = 1.4 }),
            ("catching", standing { $0.catching = 1 }),
            ("tucked", standing { $0.tumble = -2.6; $0.air = 1 }),
            ("turned left", standing { $0.heading = 2.2 }),
        ]
        for speed in [CGFloat(0.8), 1.6, 2.6] {
            for part in [CGFloat(0.0), 0.25, 0.5, 0.75] {
                var m = LiveMotion()
                m.seconds = 1.3
                m.pace = 1; m.speed = speed; m.stride = part; m.lean = min(0.86, speed * 0.17); m.stance = 1
                out.append(("moving \(speed) \(part)", m))
            }
        }
        return out + passes()
    }

    /// A pass aimed and thrown, flat and lofted, with either hand: the
    /// head looks along it while the chest comes round under it.
    private func passes() -> [(String, LiveMotion)] {
        var out = [(String, LiveMotion)]()
        for left in [false, true] {
            for (loft, draw) in [(CGFloat(0.1), CGFloat(1)), (0.7, 0.5), (1.3, 0.2)] {
                var clock: CGFloat = 0
                while clock < PassPose.recover {
                    var m = LiveMotion()
                    m.heading = left ? .pi : 0
                    m.pass = PassPose(draw: draw, loft: loft, clock: clock, presence: 1)
                    m.hasLooseBall = clock >= PassPose.releaseAt
                    out.append(("pass \(left ? "left" : "right") loft \(loft) at \(clock)", m))
                    clock += 0.04
                }
            }
        }
        return out
    }

    /// In every pose the head is where the chest holds the model's own
    /// neck, and the arms begin near the chest's own shoulder joints. With
    /// the chest tipped back as the uniform made in code has it, the head
    /// was 0.02 of his height ahead of the neck standing and 0.07 moving,
    /// and the neck was drawn out between them.
    @Test func theHeadSitsOnTheChestsOwnNeck() throws {
        guard FootballModel.seated, FootballModel.uses(kit), let model = FootballModel.shared else { return }
        let rig = Performer(base: Biped(.football, kit: kit), member: FootballCast(kit: kit), paint: 6)
        let rest = Biped(.football, kit: kit).pose(LiveMotion(), view: .wall)
        let place = try #require(FootballModel.place(model, rest: rest))
        let chest = try #require(place[.trunk]?.bind), head = try #require(place[.head]?.bind)
        let neck = try #require(model.joint("mixamorig:Head").map(model.position))
        // The model's right is our near side (FootballModel.follow).
        let sockets: [(Bone, V)] = [
            (Bone.armL, try #require(model.joint("mixamorig:RightArm").map(model.position))),
            (Bone.armR, try #require(model.joint("mixamorig:LeftArm").map(model.position))),
        ]
        for (name, m) in motions() {
            let sk = rig.pose(m, view: .wall)
            func through(_ bone: Bone, _ frame: BindFrame, _ p: V) -> V {
                let j = sk.joints[bone.rawValue]
                return j.position + j.rotation * frame.local(p)
            }
            let apart = simd_distance(through(.head, head, neck), through(.trunk, chest, neck))
            #expect(apart < 0.001, "\(name): the head is \(apart) of his height from the chest's neck")
            for (arm, socket) in sockets {
                // An arm begins at its own origin; the chest carries the model's shoulder joint.
                let off = simd_distance(sk.joints[arm.rawValue].position, through(.trunk, chest, socket))
                #expect(off < 0.025, "\(name): \(arm) begins \(off) of his height from the chest's shoulder joint")
            }
        }
    }

    /// A hard helmet nods and tips only as far as the pads let it. A lofted
    /// pass asks the head to look up 77 degrees against the chest and to
    /// lie 38 over to one side; with the helmet all of one piece that put
    /// its rim in his back.
    @Test func theHelmetStopsAtThePads() throws {
        guard FootballModel.seated, FootballModel.uses(kit) else { return }
        let rig = Performer(base: Biped(.football, kit: kit), member: FootballCast(kit: kit), paint: 6)
        var highest: Float = 0
        for (name, m) in motions() {
            let sk = rig.pose(m, view: .wall)
            func axes(_ bone: Bone) -> Rotation {
                let r = sk.joints[bone.rawValue].rotation
                return Rotation(columns: (simd_normalize(r.columns.0), simd_normalize(r.columns.1), simd_normalize(r.columns.2)))
            }
            // The head's own axes as the chest sees them.
            let own = axes(.trunk).transpose * axes(.head)
            let ahead = own.columns.0
            let level = simd_length(V(ahead.x, 0, ahead.z))
            let rise = atan2(ahead.y, level)
            let range = FootballModel.nod(far: -ahead.z / max(level, 1e-4))
            #expect(rise < range.upperBound + 0.001 && rise > range.lowerBound - 0.001,
                    "\(name): the helmet nods \(rise) against the chest, outside \(range)")
            let square = simd_normalize(up3 - ahead.y * ahead)
            let tipped = atan2(simd_dot(own.columns.1, simd_cross(ahead, square)), simd_dot(own.columns.1, square))
            #expect(FootballModel.tip.contains(tipped), "\(name): the helmet tips \(tipped) to one side")
            highest = max(highest, rise)
        }
        // The lofted pass still has him look well up.
        #expect(highest > 0.7, "the highest look is \(highest)")
        // An ordinary look is left as it was, and the stop is eased into.
        let range = FootballModel.nod(far: 0)
        for rise in stride(from: Float(-0.1), through: 0.6, by: 0.05) {
            #expect(FootballModel.held(rise, in: range) == rise)
        }
        var last = FootballModel.held(-2, in: range)
        for rise in stride(from: Float(-2), through: 2, by: 0.01) {
            let kept = FootballModel.held(rise, in: range)
            #expect(range.contains(kept) && kept >= last && kept - last < 0.0101, "held(\(rise)) = \(kept) after \(last)")
            last = kept
        }
    }

    /// The helmet and its mask follow the head alone, so that they keep
    /// their shape when it turns; the chest and the arms follow it not at
    /// all, and nothing else about the model changes.
    @Test func theHelmetIsOneHardPiece() throws {
        guard FootballModel.seated, let model = FootballModel.shared else { return }
        let hard = FootballModel.helmeted(model)
        #expect(hard.positions.count == model.positions.count && hard.indices == model.indices)
        let names = model.names.map { $0.replacingOccurrences(of: "mixamorig:", with: "") }
        var helmet = 0, changed = 0, crown = 0
        let top = model.positions.map(\.y).max() ?? 1
        for i in model.positions.indices {
            var main = 0
            for k in 1..<4 where model.weights[i][k] > model.weights[i][main] { main = k }
            let ofHead = names[model.joints[i][main]].hasPrefix("Head")
            var share: Float = 0
            for k in 0..<4 where names[hard.joints[i][k]].hasPrefix("Head") { share += hard.weights[i][k] }
            if ofHead {
                helmet += 1
                #expect(share > 0.999, "a point of the helmet at \(model.positions[i]) follows the head by \(share)")
                if model.positions[i].y > top - 0.08 { crown += 1 }
            } else if hard.joints[i] != model.joints[i] || hard.weights[i] != model.weights[i] {
                changed += 1
            }
        }
        #expect(changed == 0, "\(changed) points that are not the helmet's were given other joints")
        // The helmet is a real part of the model, crown and all.
        #expect(helmet > 3000 && crown > 300, "helmet \(helmet) points, crown \(crown)")
    }
}
