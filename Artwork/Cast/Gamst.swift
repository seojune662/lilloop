import CoreGraphics
import Foundation
import LoopCore
import simd

/// 감스트 on his white electric scooter with a seat. Both are Tripo models:
///
/// - Media/Cast/gamst.glb: him in the green T-shirt and helmet, made
///   unrigged in Tripo and rigged outside the app with Mixamo's joint
///   names on his measured landmarks (hips 0.375 and shoulders 0.745 of his
///   height), so CastFigure binds him like the other people.
/// - Media/Cast/scooter.glb: the scooter, its handlebar turned straight
///   (Tripo made it turned as the photograph's perspective showed it) and
///   its wheels split off: a "skinned" file whose joint 0 is the body,
///   1 the front wheel at its axle and 2 the rear wheel, in the scooter's
///   own frame (front +x, y up, ground at 0, one unit long).
///
/// Riding, whatever the simulation plays, he sits on the seat, his hands
/// on the grips and his feet on the deck, and the scooter rolls under him:
/// its wheels turn as far as he goes, and while it moves the whole of it
/// rattles, the rider a beat behind the frame. Off it, see GamstActs.swift
/// and GamstWardrobe.swift (his other clothes, the chair, the fork).
struct GamstCast: CastMember {
    enum Part {
        static let frame = Bone.prop0, front = Bone.prop1, rear = Bone.prop2
    }

    func tune(_ s: inout Biped.Study) {
        // His own proportions, so that nothing of him is drawn out (see
        // Biped.pose: the shoulders stand `hip.y - shoulder.y` over the
        // root, the hips `1 - hip.y - 0.015` over the floor).
        s.head = xy(0.5, 0.16); s.hat = 0.17
        s.shoulder = xy(0.5, 0.266); s.elbow = xy(0.5, 0.393); s.wrist = xy(0.5, 0.496); s.palm = xy(0.5, 0.53)
        s.hip = xy(0.5, 0.636); s.knee = xy(0.5, 0.795); s.heel = xy(0.49, 0.928)
        s.floor = 1; s.large = 1
        s.shoulderSpan = 0.135; s.thigh = 0.08; s.ankle = 0.04
        CastFigure.tune(&s, .gamst)
    }

    func pages() -> [CGImage] {
        // The scooter's texture, his other two outfits', the chair's and
        // the fork's, then his own, which comes last (CastFigure.dress).
        GamstWardrobe.Pages(from: 0).images
    }

    func build(_ mesh: inout Skin, paint: Int) {
        guard let whole = CastFigure.whole(.gamst) else { return }
        let pages = GamstWardrobe.Pages(from: paint)
        if let scooter = GamstScooter.loaded, let page = pages.scooter { GamstScooter.build(&mesh, scooter, page: page) }
        GamstWardrobe.buildProps(&mesh, pages)
        let rest = GamstRide.rest.skeleton
        CastFigure.dress(&mesh, whole, rest: rest)
        GamstWardrobe.bindOutfits(&mesh, pages, rest: rest)
    }

    func finish(_ sk: inout Skeleton, _ m: LiveMotion) {
        GamstRide.pose(&sk, m)
        // Off the scooter (GamstActs.swift), and in whichever clothes.
        let worn = GamstActs.pose(&sk, m)
        GamstWardrobe.dress(&sk, worn)
    }

    var grade: Grade {
        var g = Grade()
        g.light = V4(1.02, 0.98, 1, 1)
        g.tone = V4(1.03, 1.04, 0.012, 1.02)
        return g
    }
}

/// His own recorded lines (Media/Gamst), cut from his broadcasts, for the
/// app to play as he does his turns and rides (GamstVoice): "ask" asks the
/// way to 상동호수공원, "ye-thanks" and "okay-thanks" thank whoever told
/// him, "ride-1" to "ride-4" are his shaky noises on the way; "shotgun" is
/// "이게 뭐야" and the twelve thumps of his shotgun (GamstCues), "ppotto"
/// "뽀또 개 레전드, 뽀또 레전드" from a snack review, said after the peach;
/// "fall-ayu" and "fall-swear" ("아유", "아유 씨발") are from his answer to
/// a taxi question, not from a fall, and are said after one.
package enum GamstLines {
    package static let ask = ["ask"]
    package static let thanks = ["ye-thanks", "okay-thanks"]
    package static let ride = ["ride-1", "ride-2", "ride-3", "ride-4"]
    package static let shotgun = "shotgun"
    package static let ppotto = "ppotto"
    package static let fall = (groan: "fall-ayu", swear: "fall-swear")
    package static let all = ask + thanks + ride + [shotgun, ppotto, fall.groan, fall.swear]
    package static func url(_ name: String) -> URL? {
        GamstScooter.bundle.url(forResource: name, withExtension: "m4a", subdirectory: "Media/Gamst")
    }
}

/// What he is drawn and heard with: Media/Cast and Media/Gamst.
package enum GamstMedia {
    /// The files that are not here. He goes on without one (in the green
    /// T-shirt through a turn, a line not said) and nothing says so, which
    /// is why a release is asked before it goes out (`--verify-resources`).
    package static var missing: [String] {
        ["gamst", "scooter", "gamst-korea", "gamst-peach", "gamst-chair", "gamst-fork"].filter {
            GamstScooter.bundle.url(forResource: $0, withExtension: "glb", subdirectory: "Media/Cast") == nil
        } + GamstLines.all.filter { GamstLines.url($0) == nil }
    }
}

/// The scooter: read once, laid on three spare bones.
enum GamstScooter {
    /// File units to body heights: a scooter about a metre long (0.6 of
    /// him) with its seat 0.31 and its grips 0.48 of his height up.
    static let scale: Float = 0.6
    /// How far ahead of the point under him its middle is.
    static let ahead: Float = 0.035
    /// Landmarks in the file's units and axes.
    static let seat = V(-0.19, 0.513, 0)
    static let grip = V(0.198, 0.804, 0.202)
    static let deck: Float = 0.205
    /// The bar across the deck in front of the seat that the rider's feet
    /// rest on, as placed (body heights): its top, and how far out it goes
    /// either side, from x 0.084 to 0.135. The deck between is narrower
    /// than a shoe (0.04) and its top higher (0.12); GamstContactTests
    /// measures them on the file.
    static let pegTop: Float = 0.105, pegReach: Float = 0.078
    /// The axles and the tyres' tread radii, fitted to the lower half of
    /// each tyre's outer edge on Tripo's original (the front wheel is the
    /// smaller one). The file's wheel joints sit on these axles.
    static let frontAxle = V(0.3649, 0.1372, 0), rearAxle = V(-0.3479, 0.1492, 0)
    static let frontRadius: Float = 0.1332, rearRadius: Float = 0.1491

    /// A file's point where the frame puts it, on the ground under him.
    static func place(_ p: V) -> V { V(ahead, 0, 0) + p * scale }

    struct Loaded: @unchecked Sendable {
        let model: RiggedModel
        let page: CGImage
        let finish: [UV]
    }

    static let bundle =
        Bundle.main.url(forResource: "LilLoop_LoopArt", withExtension: "bundle").flatMap(Bundle.init(url:)) ?? Bundle.module

    static let loaded: Loaded? = {
        let env = ProcessInfo.processInfo.environment["LILLOOP_CAST_MODEL_SCOOTER"]
        if env == "off" { return nil }
        let url = env.flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
            ?? bundle.url(forResource: "scooter", withExtension: "glb", subdirectory: "Media/Cast")
        guard let url, let data = try? Data(contentsOf: url), let model = try? RiggedModel(glb: data),
            model.names.count == 3, let texture = model.texture, let page = CastFigure.scaled(texture, to: 1024)
        else { return nil }
        let albedo = CastFigure.albedo(model, texture)
        let finish = albedo.map { c -> UV in
            let hi = max(c.x, c.y, c.z), lo = min(c.x, c.y, c.z)
            func paint(_ m: Paint.Material, _ gloss: Float) -> UV { UV(m.rawValue, gloss) }
            if c.x > 0.45 && c.x > c.y + 0.2 && c.x > c.z + 0.2 { return paint(.glass, 0.7) }  // the red reflector
            if hi < 0.2 { return paint(.rubber, 0.28) }  // tyres, seat, grips, mudguards
            if lo > 0.62 && hi - lo < 0.12 { return paint(.enamel, 0.62) }  // the white frame
            if hi - lo < 0.12 { return paint(.metal, 0.55) }  // hubs, bolts, the motor's face
            return paint(.plain, 0.3)
        }
        return Loaded(model: model, page: page, finish: finish)
    }()

    /// Its triangles on the frame and the two wheels, each wheel about its
    /// axle, in body heights.
    static func build(_ mesh: inout Skin, _ scooter: Loaded, page: Int) {
        let model = scooter.model
        let sheet = mesh[page]
        let bones = [GamstCast.Part.frame, GamstCast.Part.front, GamstCast.Part.rear]
        let pivots = [V.zero, frontAxle, rearAxle]
        var made = [Int: UInt32]()
        var bounds = bones.map { mesh.regions[$0.rawValue] }
        for t in stride(from: 0, to: model.indices.count - 2, by: 3) {
            for k in 0..<3 {
                let i = Int(model.indices[t + k])
                if let known = made[i] { mesh.indices.append(known); continue }
                let part = min(2, max(0, model.joints[i][0]))
                let p = (model.positions[i] - pivots[part]) * scale
                let uv = sheet.tex(model.uvs[i])
                let f = scooter.finish[i]
                made[i] = UInt32(mesh.vertices.count)
                mesh.indices.append(UInt32(mesh.vertices.count))
                mesh.vertices.append(MeshPoint(
                    point: V4(p, Float(bones[part].rawValue)), normal: V4(model.normals[i], 1),
                    uv: V4(uv.x, uv.y, f.x, f.y)))
                bounds[part].add(p)
            }
        }
        for (k, bone) in bones.enumerated() { mesh.regions[bone.rawValue] = bounds[k] }
    }
}

/// Him on the scooter, on every frame, and his three turns on it:
///
/// - "ask" and "askYou": pulled up, he asks the way, his head turned to
///   whoever is watching (in "askYou" the scooter turns to them too), the
///   near hand off its grip, palm up.
/// - "thanks": "예, 감사드리고", with two nods and a little bow.
/// - "rattle": the motor shakes the whole of it as hard as a rough road
///   does, and he shivers with it.
enum GamstRide {
    /// How far the trunk leans to the grips, in radians.
    static let lean: Float = 0.36

    static func pose(_ sk: inout Skeleton, _ m: LiveMotion) {
        let t = Float(m.seconds)
        let take = Take(m)
        func turn(_ names: String...) -> Float { take.map { names.contains($0.name) ? $0.w : 0 } ?? 0 }
        let aside = turn("ask"), facing = turn("askYou"), thanks = turn("thanks"), shaking = turn("rattle")
        let busy = sat(aside + facing + thanks + shaking)
        // Rolling: the simulation's own measure of moving, and how fast.
        let rolling = ease(Float(m.pace)) * (1 - Float(m.air))
        let fast = sat(Float(abs(m.speed)) / 1.6)
        // The rattle: a few unrelated quick beats, so it never settles into
        // a hum, much stronger rolling than standing (the motor alone).
        func beats(_ a: Float, _ b: Float, _ c: Float, _ phase: Float) -> Float {
            0.55 * sin(2 * .pi * a * t + phase) + 0.3 * sin(2 * .pi * b * t + 1.7 * phase + 1.1)
                + 0.25 * sin(2 * .pi * c * t + 0.4)
        }
        let strength = max(rolling * (0.55 + 0.45 * fast) + 0.08 * (1 - rolling), 1.35 * shaking)
        let bump = strength * 0.0042 * beats(12.7, 18.9, 7.4, 0)
        let rock = strength * 0.011 * beats(10.3, 15.1, 5.9, 0.8)
        // The rider is a beat behind the frame and shakes a little more;
        // in the rattle turn his shoulders and head go from side to side.
        let lag = strength * 0.0055 * beats(12.7, 18.9, 7.4, -1.1)
        let jiggle = strength * 0.02 * beats(9.1, 13.6, 4.2, 2.3) + shaking * 0.05 * beats(11.3, 16.1, 6.3, 0.4)
        let shiver = shaking * 0.09 * beats(8.3, 12.2, 5.1, 1.9)
        // A hop lifts the nose a little going up and lowers it coming down.
        let hop = Float(m.air) * min(0.1, max(-0.07, 0.05 * Float(m.vertical)))

        // The scooter.
        let frameAt = V(0, bump, 0), frameTurn = rz(rock + hop)
        func onFrame(_ p: V) -> V { frameAt + frameTurn * GamstScooter.place(p) }
        sk.put(GamstCast.Part.frame, at: frameAt + frameTurn * V(GamstScooter.ahead, 0, 0), rot: frameTurn)
        let wheels = wheelTurns(m)
        sk.put(GamstCast.Part.front, at: onFrame(GamstScooter.frontAxle), rot: frameTurn * rz(wheels.front))
        sk.put(GamstCast.Part.rear, at: onFrame(GamstScooter.rearAxle), rot: frameTurn * rz(wheels.rear))

        // Him: the body above the legs as it stands still (none of the
        // rig's walk: no sway, no bob), set on the seat and leaned to the
        // grips, the pelvis half as much. Thanking, he bows a little more.
        let seatTop = onFrame(GamstScooter.seat)
        let root = seatTop + V(0, 0.062 + lag, 0)
        let bow = thanks * 0.12 * (take?.during(0.08, 0.62, soft: 0.12) ?? 0)
        let lean = Self.lean + 0.03 * rolling * fast + jiggle * 0.3 + bow
        let still: Skeleton = rest.skeleton
        let standing = still.origin(Bone.pelvis)
        func carry(_ bones: [Bone], _ r: Rotation) {
            for bone in bones {
                let b = still.basis(bone)
                let size = V(simd_length(b.columns.0), simd_length(b.columns.1), simd_length(b.columns.2))
                sk.put(bone, at: root + r * (still.origin(bone) - standing), rot: r * still.turn(bone), scale: size)
            }
        }
        carry([.trunk, .neck, .head, .armL, .armR, .elbowL, .elbowR, .handL, .handR], frameTurn * rx(shiver * 0.35) * rz(-lean))
        carry([.pelvis, .thighL, .thighR], frameTurn * rz(-lean * 0.45))
        // The head comes back up to look ahead, and looks about a little;
        // it leads the body round a turn and looks at whoever is watching
        // (the simulation's head lead), and its pitch follows the eyes.
        // Asking aside, it turns to the viewer; thanking, it nods twice.
        let about = 0.16 * sin(0.31 * t + 0.7 * sin(0.13 * t)) * (1 - 0.5 * rolling)
        let lead = -min(1.1, max(-1.1, Float(m.headLead)))
        let yaw = (about + lead) * (1 - busy) - 1.1 * aside + shiver * 0.8
        let since = max(0, (take?.t ?? 0) - 0.35)
        let nods = since < 1.45 ? 0.24 * max(0, sin(2 * .pi * 1.4 * since)) : 0
        let pitch = lean * 0.75 + jiggle * 0.5 + 0.18 * Float(m.gaze) * (1 - busy) - thanks * nods
        sk.swivel(.head, ry(yaw) * rz(pitch) * rx(shiver * 0.5))

        // Hands on the grips, wrists a little behind and over the bar, the
        // fingers forward and down round it, palms down. Asking, the near
        // hand comes up in front of his chest, palm up, and goes back.
        let gesture = (aside + facing) * (take?.during(0.1, 0.78, soft: 0.1) ?? 0)
        for side: Float in [1, -1] {
            let near = side > 0
            let arm: Bone = near ? .armL : .armR, fore: Bone = near ? .elbowL : .elbowR
            let hand: Bone = near ? .handL : .handR
            let bar = onFrame(V(GamstScooter.grip.x, GamstScooter.grip.y, side * GamstScooter.grip.z))
            let shoulder = sk.origin(arm)
            let up = near ? gesture : 0
            let beat = V(0, 0.012 * sin(2 * .pi * 2.3 * t), 0.006 * sin(2 * .pi * 1.15 * t))
            let open = shoulder + frameTurn * (V(0.15, -0.11, side * 0.1) + beat)
            let wrist = bar + frameTurn * V(-0.062, 0.022, -side * 0.004)
            let pole = V(-0.2, -0.35, side * 1) + (V(0.1, -1, side * 0.6) - V(-0.2, -0.35, side * 1)) * up
            let reach = sk.limb(arm, fore, from: shoulder, to: wrist + (open - wrist) * up, pole: pole)
            let holding = simd_normalize(bar - reach.end + V(0, -0.012, 0))
            let fingers = simd_normalize(holding + (frameTurn * simd_normalize(V(0.8, 0.3, side * 0.5)) - holding) * up)
            // The back of the hand: up on the grip, down and in when open.
            let back = simd_normalize(V(0, 1, 0) + (frameTurn * V(-0.25, -1, -side * 0.35) - V(0, 1, 0)) * up)
            // Hand axes (MixamoBinding.hand): fingers along -y, x from the
            // little finger to the index, palm -z on the near hand.
            let y = -fingers
            var x = V(0, 0, -side)
            x = simd_normalize(x - simd_dot(x, y) * y)
            var z = simd_cross(x, y)
            if simd_dot(z, back) * side < 0 { z = -z; x = -x }
            sk.put(hand, at: reach.end, rot: Rotation(columns: (x, y, z)))
        }

        // Feet flat on the foot bar either side of the deck (GamstActs.onPeg),
        // turned a little out, knees forward and out round his belly.
        for side: Float in [1, -1] {
            let near = side > 0
            let thigh: Bone = near ? .thighL : .thighR, calf: Bone = near ? .calfL : .calfR
            let foot: Bone = near ? .footL : .footR
            let ankle = frameAt + frameTurn * GamstActs.onPeg(side) + V(0, lag * 0.3, 0)
            let reach = sk.limb(thigh, calf, from: sk.origin(thigh), to: ankle, pole: V(1, 0.15, side * 0.55))
            sk.put(foot, at: reach.end, rot: frameTurn * GamstActs.footFrame(toes: GamstActs.pegToes(side), up: V(0, 1, 0)))
        }
    }

    /// How far round each wheel is: as far as he has gone, the body
    /// heights the simulation has him travel, or (in a walk drawn as a loop
    /// of portraits) the loop's phase over the stride a loop stands for.
    static func wheelTurns(_ m: LiveMotion) -> (front: Float, rear: Float) {
        let k = GamstScooter.scale
        let gone = m.travel != 0 ? m.travel : m.stride * 1.02
        let travel = Float(gone.truncatingRemainder(dividingBy: 4096))
        return (-travel / (GamstScooter.frontRadius * k), -travel / (GamstScooter.rearRadius * k))
    }

    /// Him standing still on the rig, as he was bound (CastFigure.dress).
    final class Rest: @unchecked Sendable {
        let skeleton = Biped(.gamst).pose(LiveMotion(), view: .wall)
    }
    static let rest = Rest()
}
