import CoreGraphics
import Foundation
import Testing
import simd

@testable import LoopArt
@testable import LoopCore

/// The soccer player's fingers on the whole model: each on the spare bone
/// the rig curls it with, turning at the model's own knuckle
/// (SoccerModel.knuckles, SoccerCast.fingers). Pictures and the longer
/// measurements are in SoccerFingerProbeTests, which draws nothing on
/// screen and runs only when asked.
struct SoccerFingerTests {
    private struct Rigged {
        let rig: Performer
        let mesh: Skin
        let model: RiggedModel
        let place: [Bone: BoneOnModel]
        /// The mesh's index for each point of the model, in the model's order.
        let bound: [Int]
        let names: [String]
    }

    /// Nil where there is no whole model, or its hands are kept one piece.
    private func rigged() throws -> Rigged? {
        guard SoccerModel.knuckles != nil else { return nil }
        let kit = SportsKit()
        let member = Cast.member(.soccer, stage: .adult, look: .first, kit: kit)
        let rig = Performer(base: Biped(.soccer), member: member, paint: 0)
        let textile = try #require(Textiles(member.pages()))
        var mesh = Skin(textile)
        rig.build(&mesh)
        let model = try #require(SoccerModel.styled(kit.hair))
        let place = try #require(SoccerModel.place(model, rests: Biped(.soccer).pose(LiveMotion(), view: .wall).rests))
        let bound = mesh.vertices.indices.filter { mesh.vertices[$0].point.w >= Skin.bound }
        try #require(bound.count == model.positions.count)
        return Rigged(rig: rig.fitted(to: mesh), mesh: mesh, model: model, place: place, bound: bound,
                      names: model.names.map { $0.replacingOccurrences(of: "mixamorig:", with: "") })
    }

    private func standing() -> LiveMotion {
        var m = LiveMotion()
        m.seconds = 1.3
        m.stride = 0.61
        return m
    }

    private func running(_ part: CGFloat) -> LiveMotion {
        var m = LiveMotion()
        m.seconds = 1.3
        m.pace = 1; m.speed = 2.6; m.stride = part; m.lean = 0.44; m.stance = 1
        return m
    }

    /// A turn of his own at its full weight, half way through.
    private func turn(_ name: String) throws -> LiveMotion {
        let antics = Repertoire.of(.soccer, stage: .adult).antics
        let index = try #require(antics.firstIndex { $0.name == name })
        let length = CGFloat(antics[index].seconds.lowerBound)
        var m = standing()
        m.act = Act(index: index, name: name, time: length / 2, length: length, presence: 1)
        return m
    }

    private func fingers(_ near: Bool) -> [Bone] { near ? SoccerCast.Part.fingersL : SoccerCast.Part.fingersR }

    /// How far a finger's bone is turned toward the palm from its hand's.
    private func closed(_ sk: Skeleton, _ bone: Bone, near: Bool) -> Float {
        let r = sk.turn(near ? .handL : .handR).transpose * sk.turn(bone)
        return atan2(r.columns.1.z, r.columns.1.y) * (near ? 1 : -1)
    }

    /// Where the skeleton puts each point of the model. `oneHand` puts what
    /// follows a finger where its hand alone would.
    private func posed(_ r: Rigged, _ sk: Skeleton, oneHand: Bool = false) -> [V] {
        let hands: [Int: Int] = Dictionary(uniqueKeysWithValues:
            fingers(true).map { ($0.rawValue, Bone.handL.rawValue) } + fingers(false).map { ($0.rawValue, Bone.handR.rawValue) })
        return r.bound.map { i in
            let v = r.mesh.vertices[i]
            let influence = r.mesh.influences[Int(v.point.w - Skin.bound)]
            let q = V(v.point.x, v.point.y, v.point.z)
            var p = V.zero
            for k in 0..<4 where influence.weights[k] > 0 {
                var b = Int(influence.bones[k])
                if oneHand, let hand = hands[b] { b = hand }
                let j = sk.joints[b]
                p += influence.weights[k] * (j.position + j.rotation * r.mesh.binds[b].local(q))
            }
            return p
        }
    }

    /// The most any edge between two points of a hand, one of them on a
    /// finger, is drawn out against the model as it was made.
    private func drawnOut(_ r: Rigged, _ posed: [V]) -> Float {
        func share(_ k: Int, _ wanted: (String) -> Bool) -> Float {
            (0..<4).reduce(0) { $0 + (wanted(r.names[r.model.joints[k][$1]]) ? r.model.weights[k][$1] : 0) }
        }
        func onFinger(_ k: Int) -> Bool {
            share(k) { name in SoccerModel.fingerNames.contains { name.contains("Hand" + $0) } } > 0.05
        }
        func ofHand(_ k: Int) -> Bool { share(k) { $0.contains("Hand") } > 0.5 }
        var most: Float = 1
        for t in stride(from: 0, to: r.model.indices.count - 2, by: 3) {
            let ks = [Int(r.model.indices[t]), Int(r.model.indices[t + 1]), Int(r.model.indices[t + 2])]
            guard ks.contains(where: onFinger), ks.allSatisfy(ofHand) else { continue }
            for (a, b) in [(ks[0], ks[1]), (ks[1], ks[2]), (ks[2], ks[0])] {
                let was = simd_distance(r.model.positions[a], r.model.positions[b])
                if was > 1e-4 { most = max(most, simd_distance(posed[a], posed[b]) / was) }
            }
        }
        return most
    }

    /// Every joint of a finger follows that finger's own bone, laid on the
    /// model at its first joint in the hand's own axes; the thumb and the
    /// palm stay with the hand, and nothing of a hand is left to the chest.
    @Test func eachFingerFollowsItsOwnBone() throws {
        guard let r = try rigged() else { return }
        let follow = SoccerModel.follow(r.model)
        var used = Set<Bone>()
        for (near, side) in [(true, "Right"), (false, "Left")] {
            let hand: Bone = near ? .handL : .handR
            let palm = try #require(r.place[hand])
            for (finger, bone) in zip(SoccerModel.fingerNames, fingers(near)) {
                used.insert(bone)
                for k in 1...4 {
                    guard let joint = r.model.joint("mixamorig:\(side)Hand\(finger)\(k)") else { continue }
                    #expect(follow[joint] == bone, "\(side) \(finger)\(k)")
                }
                let root = try #require(MixamoBinding.at(r.model, "\(side)Hand\(finger)1"))
                let on = try #require(r.place[bone])
                #expect(simd_distance(on.anchor, root) < 1e-6, "\(side) \(finger) turns at its first joint")
                #expect(simd_distance(on.frame.columns.0, palm.frame.columns.0) < 1e-6
                        && simd_distance(on.frame.columns.1, palm.frame.columns.1) < 1e-6, "\(side) \(finger) lies in the hand's axes")
                #expect(on.stretch == 1 && on.girth == 1)
            }
            for name in ["Hand", "HandThumb1", "HandThumb2", "HandThumb3", "HandThumb4"] {
                guard let joint = r.model.joint("mixamorig:\(side)\(name)") else { continue }
                #expect(follow[joint] == hand, "\(side)\(name) stays with the hand")
            }
        }
        #expect(used.count == 8, "eight fingers, eight bones")
        // What mostly follows a finger in the file follows a finger or its hand on the rig.
        let ours = Set((fingers(true) + fingers(false) + [.handL, .handR]).map { UInt32($0.rawValue) })
        var checked = 0
        for (k, i) in r.bound.enumerated() {
            var best = 0
            for c in 1..<4 where r.model.weights[k][c] > r.model.weights[k][best] { best = c }
            guard SoccerModel.fingerNames.contains(where: { r.names[r.model.joints[k][best]].contains("Hand" + $0) }) else { continue }
            let influence = r.mesh.influences[Int(r.mesh.vertices[i].point.w - Skin.bound)]
            var share: Float = 0
            for c in 0..<4 where ours.contains(influence.bones[c]) { share += influence.weights[c] }
            #expect(share > 0.99, "point \(k) of a finger follows the hand")
            checked += 1
        }
        #expect(checked > 1000, "the fingers have skin of their own: \(checked) points")
    }

    /// Standing, every point of the model is where the hand held as one
    /// piece had it, and in every motion each finger's bone is on its
    /// knuckle: turning the fingers moved nothing else.
    @Test func theHandHangsAsItDid() throws {
        guard let r = try rigged(), let knuckles = SoccerModel.knuckles else { return }
        let rest = r.rig.pose(standing(), view: .wall)
        let now = posed(r, rest), one = posed(r, rest, oneHand: true)
        var most: Float = 0
        for k in now.indices { most = max(most, simd_distance(now[k], one[k])) }
        #expect(most < 2e-5, "standing, a point is \(most) from where the one-piece hand had it")
        var motions = [standing(), running(0), running(0.25), running(0.5), running(0.75)]
        for name in ["wave", "goal", "breather", "keepups"] { motions.append(try turn(name)) }
        for m in motions {
            let sk = r.rig.pose(m, view: .wall)
            for near in [true, false] {
                let hand: Bone = near ? .handL : .handR
                for (bone, knuckle) in zip(fingers(near), near ? knuckles.near : knuckles.far) {
                    #expect(simd_distance(sk.origin(bone), sk.point(hand, knuckle)) < 1e-5, "\(bone) is on its knuckle")
                    // It turns about the line across the knuckles and nothing else.
                    let across = sk.turn(hand).transpose * (sk.turn(bone) * right3)
                    #expect(simd_distance(across, right3) < 1e-4, "\(bone) turns about the line across the knuckles")
                }
            }
            // What does not follow a finger is where it was.
            let now = posed(r, sk), one = posed(r, sk, oneHand: true)
            for (k, i) in r.bound.enumerated() {
                let influence = r.mesh.influences[Int(r.mesh.vertices[i].point.w - Skin.bound)]
                let onFinger = (0..<4).contains { c in
                    influence.weights[c] > 0 && (fingers(true) + fingers(false)).contains { UInt32($0.rawValue) == influence.bones[c] }
                }
                if !onFinger { #expect(simd_distance(now[k], one[k]) < 1e-6) }
            }
        }
    }

    /// The hand closes as he runs and for a fist, opens for a wave, both
    /// hands alike, and all four fingers of a hand together.
    @Test func theFingersOpenAndClose() throws {
        guard let r = try rigged() else { return }
        func turns(_ m: LiveMotion) -> [Float] {
            let sk = r.rig.pose(m, view: .wall)
            return [true, false].flatMap { near in fingers(near).map { closed(sk, $0, near: near) } }
        }
        for turn in turns(standing()) { #expect(abs(turn) < 1e-4, "standing, the fingers hang as made") }
        let run = turns(running(0.25)), wave = turns(try turn("wave")), fist = turns(try turn("goal"))
        for k in 0..<8 {
            #expect(run[k] > 0.3 && run[k] < 0.6, "running closes the hand: \(run[k])")
            #expect(wave[k] < -0.3 && wave[k] > -0.6, "a wave opens it: \(wave[k])")
            #expect(fist[k] > 0.8 && fist[k] < 0.95, "a fist closes it: \(fist[k])")
            #expect(abs(run[k] - run[0]) < 1e-4 && abs(wave[k] - wave[0]) < 1e-4)
        }
    }

    /// A finger is one stiff piece: it never turns so far that its end
    /// folds back along the wrist or bends over the back of the hand, and
    /// the skin at the knuckles is not drawn out far.
    @Test func aStiffFingerStaysInItsRange() throws {
        #expect(SoccerModel.fingerTurn(0.3) == 0)
        var last = SoccerModel.fingerTurn(0)
        for step in 1...160 {
            let turn = SoccerModel.fingerTurn(Float(step) / 100)
            #expect(turn > last, "more curl closes further")
            #expect(turn - last < 0.03, "and never jumps")
            last = turn
        }
        #expect(SoccerModel.fingerTurn(0) >= -0.8)
        #expect(SoccerModel.fingerTurn(1.6) <= 0.95)
        guard let r = try rigged() else { return }
        for (name, m) in [("running", running(0.25)), ("wave", try turn("wave")), ("goal", try turn("goal"))] {
            let most = drawnOut(r, posed(r, r.rig.pose(m, view: .wall)))
            #expect(most < 2.6, "\(name): an edge of the hand's skin is drawn out \(most) times")
        }
    }

    /// Nothing but an arm follows its hand: the patch of the far thigh
    /// that Tripo's weights tied to a finger has let go (MixamoBinding.ownHands).
    @Test func onlyAnArmFollowsItsHand() throws {
        guard ProcessInfo.processInfo.environment["LILLOOP_SOCCER_STRAYS"] != "keep", let r = try rigged() else { return }
        for (hand, arm) in [(Bone.handL, [Bone.armL, .elbowL, .handL] + fingers(true)), (.handR, [.armR, .elbowR, .handR] + fingers(false))] {
            let whole = Set(arm.map { UInt32($0.rawValue) }), pieces = Set(([hand] + arm.dropFirst(3)).map { UInt32($0.rawValue) })
            var strays = 0
            for i in r.bound {
                let influence = r.mesh.influences[Int(r.mesh.vertices[i].point.w - Skin.bound)]
                var onHand: Float = 0, onArm: Float = 0
                for c in 0..<4 {
                    if pieces.contains(influence.bones[c]) { onHand += influence.weights[c] }
                    if whole.contains(influence.bones[c]) { onArm += influence.weights[c] }
                }
                if onHand > 0, onArm < 0.5 { strays += 1 }
            }
            #expect(strays == 0, "\(strays) points that are not of the arm follow \(hand)")
        }
        // The file has them, so the check above is of something.
        if let raw = SoccerModel.raw {
            let cleaned = MixamoBinding.ownHands(raw)
            let changed = raw.weights.indices.filter { raw.weights[$0] != cleaned.weights[$0] }.count
            print("soccer model: \(changed) points let go of a hand")
            for i in raw.weights.indices {
                let sum = cleaned.weights[i].x + cleaned.weights[i].y + cleaned.weights[i].z + cleaned.weights[i].w
                let was = raw.weights[i].x + raw.weights[i].y + raw.weights[i].z + raw.weights[i].w
                #expect(abs(sum - was) < 1e-4, "a point's weights still add up")
            }
        }
    }
}
