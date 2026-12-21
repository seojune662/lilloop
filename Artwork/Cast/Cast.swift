import CoreGraphics
import Foundation
import LoopCore
import simd

/// What one character is besides the rig it shares with others: corrections
/// to its landmarks, details and props no photograph gives it, and how each
/// turn of its repertoire (LoopCore/Antics) looks. There is one file per
/// character in this folder. Every requirement has a default that does
/// nothing, so a member states only what it has.
///
/// Axes of the body, used throughout: x ahead of it, y up, z to the side
/// the viewer sees when it faces right. Lengths are in body heights and the
/// origin is on the ground under it. "Near" limbs (`armL`, `thighL`, …) are
/// the ones at +z.
protocol CastMember: Sendable {
    /// Corrections to the landmarks measured on its photographs, before the
    /// rig is built from them. Only the one for its own rig is ever called.
    func tune(_ study: inout Biped.Study)
    func tune(_ study: inout Quadruped.Study)
    func tune(_ study: inout Avian.Study)
    /// Pages painted in code, for surfaces no photograph has. They follow
    /// the rig's photographic pages in the same texture.
    func pages() -> [CGImage]
    /// Called once, after the rig has built the body. `paint` is the index
    /// of the first page from `pages()`. Add parts to any bone, usually to
    /// the spare ones (`Bone.prop`), or take a part of the rig's away and
    /// make it again. See Props.swift.
    func build(_ mesh: inout Skin, paint: Int)
    /// Before the rig poses the body: change what it is told. Sitting,
    /// reaching, crouching, flapping, looking and stepping on the spot are
    /// all inputs of `LiveMotion` the rig already understands.
    func direct(_ m: inout LiveMotion)
    /// After the rig has posed the body, on every frame, with a turn in
    /// progress (`m.act`) or without. Place the spare bones and re-pose
    /// what the turn needs. See Stagecraft.swift.
    func finish(_ sk: inout Skeleton, _ m: LiveMotion)
    /// How it is lit and toned.
    var grade: Grade { get }
}

extension CastMember {
    func tune(_ study: inout Biped.Study) {}
    func tune(_ study: inout Quadruped.Study) {}
    func tune(_ study: inout Avian.Study) {}
    func pages() -> [CGImage] { [] }
    func build(_ mesh: inout Skin, paint: Int) {}
    func direct(_ m: inout LiveMotion) {}
    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {}
    var grade: Grade { Grade() }
}

/// Mirrors `Grade` in Kinetic.metal. The defaults are the look every
/// character had before it could choose.
struct Grade: Sendable {
    /// Colour of the light along the far edge, and how much of it.
    var rim = V4(0.031, 0.041, 0.052, 1)
    /// Gains on the key light, on the shading of the far side, on the
    /// darkening of undersides and on the darkening next to the ground.
    var light = V4(1, 1, 1, 1)
    /// Contrast, saturation, warmth (0 is none) and exposure.
    var tone = V4(1, 1, 0, 1)
}

enum Cast {
    static func member(_ actor: DesktopActor, stage: Stage, look: Look, kit: SportsKit = SportsKit()) -> any CastMember {
        switch actor {
        case .original: OriginalCast(stage: stage, look: look)
        case .tabby: TabbyCast()
        case .tuxedo: TuxedoCast()
        case .siamese: SiameseCast()
        case .corgi: CorgiCast()
        case .fox: FoxCast()
        case .rabbit: RabbitCast()
        case .panda: PandaCast()
        case .raccoon: RaccoonCast()
        case .football: FootballCast(kit: kit)
        case .soccer: SoccerCast(kit: kit)
        case .silk: SilkCast()
        case .jet: JetCast()
        case .astronaut: AstronautCast()
        case .robot: RobotCast()
        case .knight: KnightCast()
        case .ninja: NinjaCast()
        case .firefighter: FirefighterCast()
        case .penguin: PenguinCast()
        case .chick: ChickCast()
        case .mallard: MallardCast()
        case .owl: OwlCast()
        case .parrot: ParrotCast()
        case .puffin: PuffinCast()
        case .gamst: GamstCast()
        }
    }
}

/// A rig together with what one character adds to it.
struct Performer: Rigging {
    let base: any Rigging
    let member: any CastMember
    let paint: Int

    func build(_ mesh: inout Skin) {
        // Fully modeled members share joint kinematics, with no photo layer.
        if paint > 0 { base.build(&mesh) }
        member.build(&mesh, paint: paint)
    }

    func fitted(to mesh: Skin) -> Performer {
        guard let biped = base as? Biped else { return self }
        return Performer(base: biped.fitted(to: mesh), member: member, paint: paint)
    }

    func pose(_ m: LiveMotion, view: SurfaceView) -> Skeleton {
        var motion = m
        member.direct(&motion)
        var sk = base.pose(motion, view: view)
        // A spare bone nobody places is out of sight, not at the feet.
        let at = sk.origin(.trunk)
        for bone in Bone.prop { sk.hide(bone, at: at) }
        member.finish(&sk, motion)
        return sk
    }
}
