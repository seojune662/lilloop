#if DEBUG
import CoreGraphics
import LoopCore
import simd

/// Joint positions for measuring a gait without drawing it. Distances are
/// body lengths from the point under the body, in the plane it moves in.
package struct GaitProbe {
    package struct Reading {
        /// Every joint the rig moves, in the order of the skeleton.
        package let joints: [CGPoint]
        /// The parts that carry weight on the ground.
        package let feet: [CGPoint]
    }
    private let rig: any Rigging
    private let soles: [Bone]
    package static let names = Bone.allCases.map { "\($0)" }
    package init?(_ actor: DesktopActor) {
        if actor == .original {
            return nil
        } else if actor.wearsGear {
            rig = Biped(actor); soles = [.footL, .footR]
        } else if actor.isBird {
            rig = Avian(actor); soles = [.footL, .footR]
        } else {
            rig = Quadruped(actor); soles = [.handL, .handR, .footL, .footR]
        }
    }
    package func read(_ motion: LiveMotion) -> Reading {
        let all = rig.pose(motion, view: .wall).joints
        func at(_ j: JointTransform) -> CGPoint { CGPoint(x: CGFloat(j.origin.x), y: CGFloat(j.origin.y)) }
        return Reading(joints: all.map(at), feet: soles.map { at(all[$0.rawValue]) })
    }
}
#endif
