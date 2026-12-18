import CoreGraphics
import Foundation
import Testing
import simd

@testable import LoopArt
@testable import LoopCore

/// The skeleton's side of a pass aimed by the player. See AimedThrow.swift
/// and the end of Artwork/Cast/Football.swift.
struct AimedThrowRigTests {
    private let rig = Performer(base: Biped(.football), member: FootballCast(kit: SportsKit()), paint: 6)

    private func motion(_ clock: CGFloat, loft: CGFloat, draw: CGFloat, left: Bool, presence: CGFloat = 1) -> LiveMotion {
        var m = LiveMotion()
        m.heading = left ? .pi : 0
        m.pass = PassPose(draw: draw, loft: loft, clock: clock, presence: presence)
        return m
    }

    /// The simulation starts the loose ball at `PassPose.release`. The ball
    /// in the hand has to be there at that moment, or it is seen to jump.
    @Test func theHandLetsGoWhereTheFlightBegins() {
        for left in [false, true] {
            for loft: CGFloat in [-0.3, 0.1, 0.55, 1.0, 1.4] {
                for draw: CGFloat in [0.1, 0.6, 1] {
                    let m = motion(PassPose.releaseAt, loft: loft, draw: draw, left: left)
                    let p = rig.pose(m, view: .wall).joints[Bone.ball.rawValue].position
                    let from = PassPose.release(loft: loft)
                    let wanted = CGPoint(x: (left ? -1 : 1) * from.x, y: from.y)
                    let off = CGPoint(x: CGFloat(p.x), y: CGFloat(p.y)).distance(to: wanted)
                    #expect(off < 0.03, "loft \(loft) draw \(draw) left \(left): \(off) body lengths off; ball \(p) wanted \(wanted)")
                }
            }
        }
    }

    /// From the ball coming up, through the throw, to the body given back:
    /// fast, and never a cut.
    @Test func theArmComesThroughWithoutACut() {
        let keys: [Bone] = [.head, .trunk, .handL, .handR, .footL, .footR, .elbowL, .elbowR, .calfL, .calfR]
        for left in [false, true] {
            for (loft, draw) in [(CGFloat(0.1), CGFloat(1)), (0.7, 0.5), (1.3, 0.2)] {
                var frames = [LiveMotion]()
                // Up, held, thrown, and let go of again.
                for i in 0...40 { frames.append(motion(0, loft: loft, draw: draw, left: left, presence: CGFloat(i) / 40)) }
                var clock: CGFloat = 0
                while clock < PassPose.recover {
                    clock += 1 / 120
                    var m = motion(clock, loft: loft, draw: draw, left: left)
                    m.hasLooseBall = clock >= PassPose.releaseAt
                    frames.append(m)
                }
                for i in 0...60 {
                    clock += 1 / 120
                    var m = motion(clock, loft: loft, draw: draw, left: left, presence: 1 - CGFloat(i) / 60)
                    m.hasLooseBall = true
                    frames.append(m)
                }
                var old = rig.pose(frames[0], view: .wall).joints
                var worst: Float = 0
                for frame in frames.dropFirst() {
                    let new = rig.pose(frame, view: .wall).joints
                    for key in keys {
                        worst = max(worst, simd_distance(old[key.rawValue].position, new[key.rawValue].position))
                    }
                    old = new
                }
                #expect(worst < 0.12, "loft \(loft) draw \(draw) left \(left): \(worst) body lengths in one step")
            }
        }
    }
}
