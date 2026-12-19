import CoreGraphics
import Foundation
import LoopCore
import simd

/// The ginger kitten as one whole model made in Tripo (Media/TabbyKitten.glb),
/// bound to the rig the cat shares with the other four-legged animals.
///
/// The file was prepared once, outside the app, from Tripo's rigged model:
/// turned into our axes and units (x ahead, y up, z to the near side, one
/// body height), its head turned to look ahead and its legs set square, and
/// every point weighted on our own bones (the vertebra bands, neck, head,
/// ears, tail links, legs and paws), each bone's bind frame the one the rig
/// gives it at rest. Joints named `mark.*` carry no weight: they are the
/// places the rig and the turns are fitted to (`Fit`).
///
/// Nothing of Tripo's own animation is used: the rig moves the kitten, so it
/// walks, plants its paws and does each of its turns as before.
/// LILLOOP_TABBY_MODEL=off draws the cat made in code instead.
enum TabbyModel {
    static let shared: RiggedModel? = {
        guard ProcessInfo.processInfo.environment["LILLOOP_TABBY_MODEL"] != "off" else { return nil }
        let bundle =
            Bundle.main.url(forResource: "LilLoop_LoopArt", withExtension: "bundle").flatMap(Bundle.init(url:))
            ?? Bundle.module
        guard let url = bundle.url(forResource: "TabbyKitten", withExtension: "glb", subdirectory: "Media"),
            let data = try? Data(contentsOf: url), let model = try? RiggedModel(glb: data), model.texture != nil
        else { return nil }
        return Fit(model) != nil ? model : nil
    }()

    /// Its colour texture.
    static let page: CGImage? = shared?.texture

    /// What the rig and the turns take from the model, in body heights.
    static let fit: Fit? = shared.flatMap(Fit.init)

    struct Fit {
        /// The middle of the back between hip and shoulder (the rig's root
        /// at rest), the hip and shoulder joints on the midline, the head's
        /// pivot on the neck, the nose and chin.
        var root, hip, shoulder, head, nose, chin: V
        /// Where the trunk ends behind and in front, along the back.
        var back: (rear: Float, front: Float)
        /// Where the tail leaves the rump, the ends of its twelve links
        /// along its middle, and how long it is.
        var tailRoot: V, tail: [V], tailLength: Float
        /// Each leg's three lengths (upper, lower, to the paw's toe point),
        /// how far out each pair stands, the rest angle of each leg's last
        /// part from straight down.
        var fore, hind: V
        var spread, ankles: UV
        /// The toe points of the fore and hind paws, near side.
        var foreToe, hindToe: V
        /// The ear joints, near and far, and half the trunk's width.
        var earL, earR: V
        var width: Float
        /// The lowest point of the trunk, the belly's fur, standing.
        var bottom: Float
        /// The eyes as the texture has them: the middle of each, the way
        /// each looks, how big they are; where on the texture the fur over
        /// each is, and a dark for the edge of a lid.
        var eyeL, eyeR, lookL, lookR: V
        var eyeSize: Float
        var lidL, lidR, lash, stripe: UV
        /// The pads the whiskers grow from (the model's own are folded
        /// away), the jaw's hinge, where the lips meet in front and where
        /// the corners of the mouth are. Nil in a model without them.
        var padL, padR, hinge, gape, corner: V?

        init?(_ model: RiggedModel) {
            func at(_ name: String) -> V? { model.joint(name).map(model.position) }
            guard let root = at("mark.root"), let hip = at("mark.hip"), let shoulder = at("mark.shoulder"),
                let head = at("head"), let nose = at("mark.nose"), let chin = at("mark.chin"),
                let rear = at("mark.backRear"), let front = at("mark.backFront"),
                let tail0 = at("tail0"), let tailEnd = at("tailEnd"), let spread = at("mark.spread"),
                let ankles = at("mark.ankles"), let width = at("mark.width"), let bottom = at("mark.bottom"),
                let arm = at("armL"), let elbow = at("elbowL"), let wrist = at("wristL"), let hand = at("handL"),
                let thigh = at("thighL"), let calf = at("calfL"), let shin = at("shinL"), let foot = at("footL"),
                let earL = at("earL"), let earR = at("earR"),
                let eyeL = at("mark.eyeL"), let eyeR = at("mark.eyeR"), let lookL = at("mark.lookL"),
                let lookR = at("mark.lookR"), let eyeSize = at("mark.eyeSize"), let lidL = at("mark.lidL"),
                let lidR = at("mark.lidR"), let lash = at("mark.lash"), let stripe = at("mark.stripe")
            else { return nil }
            var line = [tail0]
            for k in 1...12 {
                guard let next = k < 12 ? at("tail\(k)") : tailEnd else { return nil }
                line.append(next)
            }
            self.root = root; self.hip = hip; self.shoulder = shoulder; self.head = head
            self.nose = nose; self.chin = chin
            back = (rear.x, front.x)
            tailRoot = tail0; tail = line
            tailLength = zip(line, line.dropFirst()).reduce(0) { $0 + simd_distance($1.0, $1.1) }
            fore = V(simd_distance(arm, elbow), simd_distance(elbow, wrist), simd_distance(wrist, hand))
            hind = V(simd_distance(thigh, calf), simd_distance(calf, shin), simd_distance(shin, foot))
            self.spread = UV(spread.x, spread.y)
            self.ankles = UV(ankles.x, ankles.y)
            foreToe = hand; hindToe = foot
            self.earL = earL; self.earR = earR
            self.width = width.z
            self.bottom = bottom.y
            self.eyeL = eyeL; self.eyeR = eyeR
            self.lookL = simd_normalize(lookL); self.lookR = simd_normalize(lookR)
            self.eyeSize = eyeSize.x
            self.lidL = UV(lidL.x, lidL.y); self.lidR = UV(lidR.x, lidR.y); self.lash = UV(lash.x, lash.y)
            self.stripe = UV(stripe.x, stripe.y)
            padL = at("mark.padL"); padR = at("mark.padR")
            hinge = at("mark.hinge"); gape = at("mark.gape"); corner = at("mark.corner")
        }

        /// Where each lid hangs, in the head's own axes: from the top of
        /// its eye, x across it, y up, z the way the eye looks.
        func lid(_ side: Float) -> (at: V, axes: Rotation) {
            let n = side > 0 ? lookL : lookR
            let up = simd_normalize(V(0, 1, 0) - n * n.y)
            let eye = side > 0 ? eyeL : eyeR
            return (eye - head + up * eyeSize * 1.05, Rotation(columns: (simd_cross(up, n), up, n)))
        }

        /// A place on the model in the side photograph's fractions the rig
        /// measures in (Quadruped.Study, size 0.69 and aspect 1.765), with
        /// the middle between hip and shoulder at 0.5 across.
        func study(_ p: V) -> UV {
            UV(0.5 + (p.x - root.x) / (1.765 * 0.69), 1 - (p.y + 0.025) / 0.69)
        }
        func study(x: Float) -> Float { 0.5 + (x - root.x) / (1.765 * 0.69) }

        /// The tail's line for the rig, in the same fractions. The rig
        /// carries a cat's tail up from its line at rest (catTailLift), so
        /// it is given the model's let down by as much: at rest it stands
        /// as the model has it. Across the body (z) it is the rig's.
        var tailLine: [UV] {
            var at = study(tailRoot)
            var line = [at]
            for (a, b) in zip(tail, tail.dropFirst()) {
                at += turned(UV(b.x - a.x, b.y - a.y), Quadruped.catTailLift) / UV(1.765 * 0.69, -0.69)
                line.append(at)
            }
            return line
        }

        /// The mouth, in the head's own axes: just under and behind the nose.
        var lips: V { nose - head + V(-0.022, -0.03, 0) }
    }

    /// Our bone for each joint of its skin; the marks follow none.
    static func follow(_ model: RiggedModel) -> [Bone?] {
        let named = Dictionary(uniqueKeysWithValues: Bone.allCases.map { ("\($0)", $0) })
        return model.names.map { named[$0] }
    }

    /// Where each of our bones is on the model, as it was bound.
    static func place(_ model: RiggedModel) -> [Bone: BoneOnModel] {
        var place = [Bone: BoneOnModel]()
        for (joint, bone) in follow(model).enumerated() {
            guard let bone else { continue }
            let m = model.bound[joint]
            func axis(_ c: V4) -> V { simd_normalize(V(c.x, c.y, c.z)) }
            place[bone] = BoneOnModel(
                anchor: V(m.columns.3.x, m.columns.3.y, m.columns.3.z),
                frame: Rotation(columns: (axis(m.columns.0), axis(m.columns.1), axis(m.columns.2))))
        }
        return place
    }
}
