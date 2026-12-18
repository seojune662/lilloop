import Foundation
import CoreGraphics
import simd
import LoopCore

/// The youngest profile carries its weight between palms and knees.
struct Crawler: Rigging {
    let size: Float
    let ratio: Float
    let shoulder, hip, head, elbow, wrist, knee, heel: UV
    let suit: Bool
    init(side: CGImage, look: Look) {
        ratio = Float(side.width) / Float(side.height)
        size = min(0.728, 1.071 / ratio)
        suit = look.prefersPlaySuit
        let index = look == .classic ? 0 : look.id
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
    }
    private var units: UV { UV(ratio, -1) * size }
    private var pivot: UV { (shoulder + hip) * 0.5 }
    func build(_ mesh: inout Skin) {
        let torso: [Skin.Slice] = [
            (0.162, 0.535, 0.729), (0.28, 0.336, 0.765), (0.517, 0.292, 0.758),
            (shoulder.x, 0.32, 0.73), (shoulder.x + 0.139, 0.44, 0.654),
        ]
        mesh.loft(.trunk, 0, pivot, size, torso, across: true, depth: 0.843, maxDepth: 0.168, rows: 68)
        let face: [Skin.Slice] = [
            (0.009, 0.446, 1), (0.237, 0.455, 1), (0.385, head.x - 0.144, 1),
            (0.464, head.x - 0.059, 1), (0.546, head.x + 0.023, 0.927),
        ]
        mesh.loft(
            .head, 0, head, size, face, depth: 1.013, maxDepth: 0.163,
            face: Skin.Face(1, 0.50, 0.199, 0.97, 0.394, fitted: true), rows: 74, sides: 40)
        mesh.shaft(.neck, 0, shoulder, head, simd_length((head - shoulder) * units), 0.096, 0.083, radius: 0.065)
        mesh.ovoid(.pelvis, 0, xy(0.318, 0.604), xy(0.139, 0.133), V(0.148, 0.127, 0.159))
        for near in [false, true] {
            mesh.shaft(near ? .armL : .armR, 0, shoulder, elbow, 0.17, 0.066, 0.049, radius: 0.058)
            mesh.shaft(near ? .elbowL : .elbowR, 0, elbow, wrist, 0.161, 0.05, 0.036, radius: 0.052)
            mesh.ovoid(
                near ? .handL : .handR, 0, wrist + xy(0.042, 0.04), xy(0.078, 0.029), V(0.07, 0.029, 0.053),
                offset: V(0.031, 0, 0))
            mesh.shaft(near ? .thighL : .thighR, 0, hip, knee, 0.189, 0.092, 0.066, radius: 0.073)
            mesh.shaft(near ? .calfL : .calfR, 0, knee, heel, 0.212, 0.061, 0.042, mid: 0.059, radius: 0.049)
            mesh.ovoid(
                near ? .footL : .footR, 0, heel, xy(0.062, 0.087), V(0.063, 0.042, 0.041), offset: V(-0.026, 0, 0),
                angle: 0.56)
        }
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
        let pelvis = root + turned((hip - pivot) * units, angle)
        let chest = root + turned((shoulder - pivot) * units, angle)
        let neck = chest + turned((head - shoulder) * units, angle + d.gaze * 0.177)
        sk.set(.trunk, root, 0, angle, turn: walk * 0.146 * sin(d.phase))
        sk.set(.pelvis, pelvis, 0, angle, turn: -walk * 0.141 * sin(d.phase))
        sk.length(.neck, chest, neck, 0, simd_length((head - shoulder) * units))
        sk.set(.head, neck, 0, angle * 0.408 + d.gaze * 0.224 + 0.046 * d.breath, turn: -d.yaw, tilt: 0.061 * d.dtail)
        for near in [false, true] {
            let sign: Float = near ? 1 : -1
            let z = 0.114 * sign
            let light: Float = near ? 1 : 0.869
            let stride = 0.76 * (0.69 + 0.31 * d.run)
            let phase = d.cycles + (near ? 0 : 0.5)
            let step = Footfall(phase, duty: 0.539, span: stride, rise: 0.082)
            let rear = Footfall(phase + 0.49, duty: 0.57, span: stride * 0.83, rise: 0.053)
            let extensionX = (shoulder.x - pivot.x) * units.x
            var hand = UV(extensionX + step.offset * walk + 0.051 + sign * 0.013, 0.029 + step.height * walk)
            hand = mix2(hand, chest + UV(0.177 + 0.071 * sign, -0.164 + d.stretch * 0.12), d.air)
            hand = mix2(hand, (near ? d.hand : d.other) + UV(-0.017 * sign, 0.018), d.grip)
            if near {
                hand = mix2(hand, UV(d.aim.x - 0.012, max(0.03, d.aim.y)), d.touch)
                hand.y += 0.072 * sin(d.touch * Float.pi)
            }
            let delta = hand - chest
            if simd_length(delta) > 0.36 { hand = chest + 0.36 * simd_normalize(delta) }
            let elbow = Skeleton.hinge(chest, hand, 0.17, 0.161, -1)
            sk.length(near ? .armL : .armR, chest, elbow, z, 0.17, gain: light)
            sk.length(near ? .elbowL : .elbowR, elbow, hand, z, 0.161, gain: light)
            sk.set(near ? .handL : .handR, hand, z, step.toe * walk * 0.417 + 0.88 * pull, gain: light)
            var leg = UV(-0.109 + rear.offset * walk + 0.018 * sign, 0.065 + rear.height * walk)
            leg = mix2(leg, pelvis + UV(0.073 + 0.099 * sign, -0.105), d.air)
            leg = mix2(leg, pelvis + UV(0.16, -0.118 + 0.08 * sign), pull)
            let ankle = leg + UV(-0.202, 0.009 + 0.031 * rear.height * walk + 0.061 * d.air)
            sk.length(near ? .thighL : .thighR, pelvis, leg, z * 0.79, 0.189, gain: light)
            sk.length(near ? .calfL : .calfR, leg, ankle, z * 0.79, 0.212, gain: light)
            sk.set(near ? .footL : .footR, ankle, z * 0.79, rear.toe * walk * 0.47, gain: light)
        }
        return sk
    }
}
