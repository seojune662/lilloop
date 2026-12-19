import Foundation
import CoreGraphics
import simd
import LoopCore

/// The youngest profile carries its weight between palms and knees.
struct Crawler: Rigging {
    let size: Float
    let ratio: Float
    let shoulder, hip, head, elbow, wrist, knee, heel: UV
    private let frontHeight: Float
    private let look: Look
    /// Upper arm and forearm, thigh and shin, as the rig makes them.
    static let arm = UV(0.17, 0.161), leg = UV(0.189, 0.212)
    /// From the root to the hips and to the shoulders, and from the
    /// shoulders to the head's pivot, as the rig stands still.
    private(set) var pelvisRest, chestRest, neckRest: UV
    /// How far out the shoulders and the hips are, and where the knees rest.
    private(set) var shoulderZ: Float = 0.114, hipZ: Float = 0.114 * 0.79
    private var kneeX: Float = -0.109
    /// How high the wrists and the knees are over the floor with the
    /// hands and the knees down.
    private var palmHeight: Float = 0.029, kneeHeight: Float = 0.065
    init(side: CGImage, look: Look) {
        self.look = look
        ratio = Float(side.width) / Float(side.height)
        size = min(0.728, 1.071 / ratio)
        let index = look == .classic ? 0 : look.id
        // The seated studies have different inclinations. Measure crown
        // to chin separately so a bowed head keeps the mouth and jaw.
        let chin: [Float] = [0.418, 0.428, 0.461, 0.464, 0.432, 0.512, 0.433, 0.430, 0.441, 0.433, 0.44, 0.45]
        frontHeight = chin[index]
        let shoulderX: [Float] = [0.662, 0.689, 0.676, 0.748, 0.669, 0.731, 0.612, 0.685, 0.673, 0.742, 0.665, 0.683]
        let limbX: [Float] = [0.678, 0.708, 0.709, 0.809, 0.702, 0.752, 0.554, 0.709, 0.646, 0.806, 0.693, 0.672]
        let angle: [Float] = [0, 0, -0.04, 0.01, -0.02, 0, -0.06, 0, -0.06, 0, -0.03, -0.03]
        let x = shoulderX[index]
        shoulder = xy(x, 0.512 + angle[index])
        hip = xy(0.326, 0.638)
        head = xy(max(0.696, min(0.832, x + 0.065)), 0.365)
        elbow = xy(0.5 * (x + limbX[index]), 0.723)
        wrist = xy(limbX[index], 0.905)
        knee = xy(0.421, 0.861)
        heel = xy(0.131, 0.87)
        let units = UV(ratio, -1) * size, pivot = (shoulder + hip) * 0.5
        pelvisRest = (hip - pivot) * units
        chestRest = (shoulder - pivot) * units
        neckRest = (head - shoulder) * units
    }
    /// The same rig laid out for a whole model (Cast/CastFigure.swift): a
    /// trunk and neck as long, and shoulders and hips as wide, as given,
    /// and the wrists and the knees as high as the hands and the shins
    /// under them need.
    /// The chest and the hips stay as high, and the knees as far ahead of
    /// the hips, as the photographed rig has them.
    func wearing(trunk: Float, neck: Float, shoulders: Float, hips: Float, palms: Float, shins: Float) -> Crawler {
        var c = self
        let half = max(0.06, trunk / 2), rise = min(chestRest.y, half * 0.8)
        c.chestRest = UV((half * half - rise * rise).squareRoot(), rise)
        c.pelvisRest = -c.chestRest
        c.neckRest = simd_normalize(neckRest) * neck
        c.shoulderZ = shoulders
        c.hipZ = hips
        c.kneeX = kneeX + (c.pelvisRest.x - pelvisRest.x)
        c.palmHeight = max(palmHeight, palms)
        c.kneeHeight = min(kneeHeight, max(0.02, shins))
        return c
    }
    /// The rig as the look's photographed side study measures it.
    init?(look: Look) {
        guard let side = Art.photo(PortraitPose(.baby, .wall, .travel, tick: 6), look: look)?.image else { return nil }
        self.init(side: side, look: look)
    }
    private var units: UV { UV(ratio, -1) * size }
    private var pivot: UV { (shoulder + hip) * 0.5 }
    func build(_ mesh: inout Skin) {
        let face: [Skin.Slice] = [
            (0.009, 0.446, 1), (0.237, 0.455, 1), (0.385, head.x - 0.144, 1),
            (0.464, head.x - 0.059, 1), (0.494, head.x + 0.021, 0.928), (0.513, head.x + 0.068, 0.884),
        ]
        mesh.loft(
            .head, 0, head, size, face, depth: 1.013, maxDepth: 0.163,
            face: Skin.Face(1, 0.50, frontHeight * 0.5 + 0.002, 0.97, frontHeight, fitted: true), rows: 74, sides: 48)
        InfantTailoring.finishHead(
            &mesh, head: head, size: size, look: look,
            frontHeight: frontHeight, span: face.last!.0 - face.first!.0)
        InfantTailoring.build(
            &mesh, shoulder: shoulder, hip: hip, head: head,
            units: units, pivot: pivot, frontHeight: frontHeight)
    }
    func pose(_ m: LiveMotion, view: SurfaceView) -> Skeleton {
        let d = Drive(m, run: 1.22)
        var sk = Skeleton(m, view: view)
        let walk = d.pace * (1 - d.air) * (1 - d.grip)
        let pull = d.grip * ease((d.hand.y - 0.21) / 0.52)
        let low = d.touch * ease((0.38 - d.aim.y) / 0.3)
        let angle = 0.021 * d.breath + 0.076 * d.wobble + pull * 0.831 + 0.28 * d.air * d.stretch - 0.134 * low
        let root = UV(
            -0.017 - pull * 0.12 + 0.058 * d.touch,
            0.268 + 0.013 * sin(d.phase * 2) * walk - 0.077 * d.load + 0.148 * pull + 0.054 * d.air - 0.021 * low)
        let pelvis = root + turned(pelvisRest, angle)
        let chest = root + turned(chestRest, angle)
        let neck = chest + turned(neckRest, angle + d.gaze * 0.177)
        sk.set(.trunk, root, 0, angle, turn: walk * 0.146 * sin(d.phase))
        sk.set(.pelvis, pelvis, 0, angle, turn: -walk * 0.141 * sin(d.phase))
        sk.length(.neck, chest, neck, 0, simd_length(neckRest))
        sk.set(.head, neck, 0, angle * 0.408 + d.gaze * 0.224 + 0.046 * d.breath, turn: -d.yaw, tilt: 0.061 * d.dtail)
        for near in [false, true] {
            let sign: Float = near ? 1 : -1
            let z = shoulderZ * sign, side = hipZ * sign
            let light: Float = near ? 1 : 0.869
            let stride = 0.76 * (0.69 + 0.31 * d.run)
            let phase = d.cycles + (near ? 0 : 0.5)
            let step = Footfall(phase, duty: 0.539, span: stride, rise: 0.082)
            let rear = Footfall(phase + 0.49, duty: 0.57, span: stride * 0.83, rise: 0.053)
            let extensionX = chestRest.x
            var hand = UV(extensionX + step.offset * walk + 0.051 + sign * 0.013, palmHeight + step.height * walk)
            hand = mix2(hand, chest + UV(0.177 + 0.071 * sign, -0.164 + d.stretch * 0.12), d.air)
            hand = mix2(hand, (near ? d.hand : d.other) + UV(-0.017 * sign, 0.018), d.grip)
            if near {
                hand = mix2(hand, UV(d.aim.x - 0.012, max(0.03, d.aim.y)), d.touch)
                hand.y += 0.072 * sin(d.touch * Float.pi)
            }
            let delta = hand - chest
            if simd_length(delta) > 0.36 { hand = chest + 0.36 * simd_normalize(delta) }
            let elbow = Skeleton.hinge(chest, hand, Self.arm.x, Self.arm.y, -1)
            sk.length(near ? .armL : .armR, chest, elbow, z, Self.arm.x, gain: light)
            sk.length(near ? .elbowL : .elbowR, elbow, hand, z, Self.arm.y, gain: light)
            sk.set(near ? .handL : .handR, hand, z, step.toe * walk * 0.417 + 0.88 * pull, gain: light)
            var leg = UV(kneeX + rear.offset * walk + 0.018 * sign, kneeHeight + rear.height * walk)
            leg = mix2(leg, pelvis + UV(0.073 + 0.099 * sign, -0.105), d.air)
            leg = mix2(leg, pelvis + UV(0.16, -0.118 + 0.08 * sign), pull)
            let ankle = leg + UV(-0.202, 0.009 + 0.031 * rear.height * walk + 0.061 * d.air)
            sk.length(near ? .thighL : .thighR, pelvis, leg, side, Self.leg.x, gain: light)
            sk.length(near ? .calfL : .calfR, leg, ankle, side, Self.leg.y, gain: light)
            sk.set(near ? .footL : .footR, ankle, side, rear.toe * walk * 0.47, gain: light)
        }
        return sk
    }
}
