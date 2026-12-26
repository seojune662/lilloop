import CoreGraphics
import Foundation
import ImageIO
import LoopCore
import simd

/// Whole models made in Tripo for the cast members shaped like people,
/// bound to the rig each one already moves by: the astronaut, the robot,
/// the knight, the ninja, the firefighter, the jet mechanic, the rope
/// artist, and the original character as a baby.
///
/// Every file is Tripo's rigged model as it came (Mixamo joint names, one
/// mesh, one texture, facing +x, one body height tall, arms out), only
/// decoded and with its texture made smaller: Media/Cast/<actor>.glb.
/// Nothing of Tripo's animation is used. Each joint of its skin follows one
/// of our bones (`follow`) and each of those bones is placed on it
/// (`place`, `placeCrawler`), so the rig moves the model as it moved the
/// body made in code, with every trick, prop and contact the simulation
/// plays for. Each member keeps its own props and drops what the model
/// already wears (see each member's `build`).
///
/// LILLOOP_CAST_MODEL=off draws every one of them as made in code again;
/// LILLOOP_CAST_MODEL_<ACTOR>=off (LILLOOP_CAST_MODEL_KNIGHT=off, …) only
/// that one, and LILLOOP_CAST_MODEL_<ACTOR>=<path> reads another file. A
/// missing or unreadable file leaves the member as it was made in code.
enum CastFigure {
    private static let bundle =
        Bundle.main.url(forResource: "LilLoop_LoopArt", withExtension: "bundle").flatMap(Bundle.init(url:)) ?? Bundle.module
    private static let environment = ProcessInfo.processInfo.environment

    /// The members that have a whole model to wear.
    static let cast: [DesktopActor] = [.astronaut, .robot, .knight, .ninja, .firefighter, .jet, .silk, .original, .gamst]

    /// The file for a member, unless it is switched off.
    static func file(_ actor: DesktopActor) -> URL? {
        guard cast.contains(actor), environment["LILLOOP_CAST_MODEL"] != "off" else { return nil }
        let own = environment["LILLOOP_CAST_MODEL_" + actor.rawValue.uppercased()]
        if own == "off" { return nil }
        if let own, !own.isEmpty { return URL(fileURLWithPath: own) }
        return bundle.url(forResource: actor.rawValue, withExtension: "glb", subdirectory: "Media/Cast")
    }

    /// One member's model, read once, with what the rig takes from it.
    struct Whole: @unchecked Sendable {
        let actor: DesktopActor
        let model: RiggedModel
        let fit: Fit
        /// What each point is made of (`Paint.Material`, gloss or glow).
        let finish: [UV]
        /// Its texture, at most 1024 square.
        let page: CGImage
    }

    private final class Store: @unchecked Sendable {
        let lock = NSRecursiveLock()
        var known: [DesktopActor: Whole?] = [:]
    }
    private static let store = Store()
    private static let guests = GuestFigure.Shelf<Whole>()

    /// The member's whole model, or nil when it is drawn as made in code.
    static func whole(_ actor: DesktopActor) -> Whole? {
        // A character received with a code, on this one's body (GuestFigure).
        if let worn = GuestFigure.on(actor) { return guests.model(worn) { load(actor, from: $0, own: false) } }
        store.lock.lock()
        defer { store.lock.unlock() }
        if let known = store.known[actor] { return known }
        let made = file(actor).flatMap { load(actor, from: $0) }
        store.known[actor] = made
        return made
    }

    static func uses(_ actor: DesktopActor) -> Bool { whole(actor) != nil }

    /// `own`: the model made for this member, whose colours are known to be
    /// its visor, its skin and its metal. On another all are one plain cloth.
    private static func load(_ actor: DesktopActor, from url: URL, own: Bool = true) -> Whole? {
        guard let data = try? Data(contentsOf: url), var model = try? RiggedModel(glb: data),
            let texture = model.texture, Fit(model) != nil
        else { return nil }
        if own { model = strip(model, actor, Self.albedo(model, texture)) }
        guard let fit = Fit(model), let page = scaled(texture, to: 1024) else { return nil }
        let finish = own ? finishes(model, actor, Self.albedo(model, texture))
            : Array(repeating: UV(Paint.Material.plain.rawValue, 0.2), count: model.positions.count)
        // Standing up, the sleeves go with the arms and the hands hang
        // loose (MixamoBinding); the baby's lie flat on the floor (`crawlHand`).
        if actor != .original { model = MixamoBinding.relaxed(MixamoBinding.shouldered(model)) }
        return Whole(actor: actor, model: model, fit: fit, finish: finish, page: page)
    }

    // MARK: What the rig takes from a model

    /// Landmarks of a model as it stands, in body heights, in its own axes
    /// (x ahead, y up, z its right, the side seen when it faces right).
    struct Fit {
        /// Between the hip joints, and how far out each is.
        var root: V
        var hipSide: Float
        /// Between the shoulder joints, and how far out each is.
        var shoulder: V
        var span: Float
        /// The head's pivot.
        var head: V
        /// Its soles and its crown.
        var low, top: Float
        /// Upper arm and forearm; thigh and shin.
        var arm, leg: UV
        /// The ankle joints over the soles.
        var ankle: Float
        /// How far the hands reach under the wrist joints as they lie on
        /// the floor of a crawl (`crawlHand`), and the shins in front of
        /// the line from knee to ankle.
        var palm: Float = 0, shin: Float = 0

        init?(_ model: RiggedModel) {
            func at(_ name: String) -> V? { CastFigure.joint(model, name) }
            guard let hipL = at("RightUpLeg"), let hipR = at("LeftUpLeg"), let head = at("Head"),
                let armL = at("RightArm"), let armR = at("LeftArm"), let elbowL = at("RightForeArm"),
                let elbowR = at("LeftForeArm"), let wristL = at("RightHand"), let wristR = at("LeftHand"),
                let kneeL = at("RightLeg"), let kneeR = at("LeftLeg"), let ankleL = at("RightFoot"),
                let ankleR = at("LeftFoot"), !model.positions.isEmpty
            else { return nil }
            root = (hipL + hipR) / 2
            hipSide = abs(hipL.z - hipR.z) / 2
            shoulder = (armL + armR) / 2
            span = abs(armL.z - armR.z) / 2
            self.head = head
            low = model.positions.reduce(Float.infinity) { min($0, $1.y) }
            top = model.positions.reduce(-Float.infinity) { max($0, $1.y) }
            func both(_ a: V, _ b: V, _ c: V, _ d: V) -> Float { (simd_distance(a, b) + simd_distance(c, d)) / 2 }
            arm = UV(both(armL, elbowL, armR, elbowR), both(elbowL, wristL, elbowR, wristR))
            leg = UV(both(hipL, kneeL, hipR, kneeR), both(kneeL, ankleL, kneeR, ankleR))
            ankle = (ankleL.y + ankleR.y) / 2 - low
            palm = ["Right", "Left"].compactMap { CastFigure.crawlHand(model, $0)?.depth }.reduce(0, max)
            let names = model.names.map { $0.replacingOccurrences(of: "mixamorig:", with: "") }
            for (side, knee, ankle) in [("RightLeg", kneeL, ankleL), ("LeftLeg", kneeR, ankleR)] {
                let down = simd_normalize(ankle - knee)
                let front = simd_normalize(V(1, 0, 0) - down * down.x)
                for i in model.positions.indices {
                    let w = model.weights[i]
                    var best = 0
                    for k in 1..<4 where w[k] > w[best] { best = k }
                    guard names[model.joints[i][best]] == side else { continue }
                    shin = max(shin, simd_dot(model.positions[i] - knee, front))
                }
            }
        }
    }

    static func joint(_ model: RiggedModel, _ name: String) -> V? {
        model.joint("mixamorig:" + name).map(model.position)
    }

    /// The rig's shoulders as far apart as the model's, its head as high
    /// over them as on the model (the neck drawn out as the chest is, see
    /// `place`), and its ankles as high over the soles, the legs as much
    /// longer or shorter as that needs, split at the knee as the model's.
    /// The rig keeps its own hips, shoulder height and arms: every trick,
    /// grip and reach was measured from them.
    static func tune(_ s: inout Biped.Study, _ actor: DesktopActor) {
        guard let fit = whole(actor)?.fit else { return }
        let made = s.hip.y - s.shoulder.y, chest = fit.shoulder.y - fit.root.y
        guard made > 0, chest > 0, fit.leg.x > 0, fit.leg.y > 0 else { return }
        s.shoulderSpan = fit.span
        s.head.y = s.shoulder.y - (fit.head.y - fit.shoulder.y) * made / chest
        // Standing, the hips are this high (Biped.pose) and the legs a
        // little longer than from there to the ankles, for a soft knee.
        let standing = 1 - s.hip.y - 0.015, give: Float = 0.028
        let leg = fit.leg * ((standing - fit.ankle + give) / (fit.leg.x + fit.leg.y))
        s.heel.y = 1 - fit.ankle
        s.leg = leg
        s.knee.y = s.hip.y + leg.x - 0.006
        // The model's own arms, drawn out to the rig's only while a hand
        // holds on, touches or climbs, or through a turn whose grip was
        // placed for the rig's reach (Biped.Study.gripArm).
        if let acts = ownArms[actor], fit.arm.x > 0.05, fit.arm.y > 0.05 {
            s.gripArm = s.arm ?? UV(0.166, 0.161)
            s.arm = fit.arm
            s.reachActs = acts
        }
    }

    /// The members whose arms are as long as their model's, with the turns
    /// that still need the rig's reach: the knight's hands on a sword
    /// planted ahead of him, the mechanic's wrench on a jig on the floor,
    /// the ninja's hand to the ground out of a backflip. The robot's
    /// model has the rig's own arms.
    static let ownArms: [DesktopActor: Set<String>] = [
        .astronaut: [], .knight: ["doze"], .ninja: ["backflip"], .firefighter: [], .jet: ["repair"], .silk: [],
        .gamst: [],
    ]

    /// Our bone for each joint of its skin. Its right is the side seen when
    /// it faces right, the near (L) one. The neck and collarbones go with
    /// the chest: our neck is a link the rig stretches, not a joint of the
    /// skin. Fingers go with the hand.
    static func follow(_ model: RiggedModel, neck: Bone = .trunk) -> [Bone?] {
        model.names.map { name in
            let full = name.replacingOccurrences(of: "mixamorig:", with: "")
            let near = full.hasPrefix("Right"), far = full.hasPrefix("Left")
            let part = near ? String(full.dropFirst(5)) : far ? String(full.dropFirst(4)) : full
            func side(_ l: Bone, _ r: Bone) -> Bone { near ? l : r }
            switch part {
            case "Hips": return .pelvis
            case "Spine", "Spine1", "Spine2", "Shoulder": return .trunk
            case "Neck": return neck
            case "Head", "HeadTop_End": return .head
            case "Arm": return side(.armL, .armR)
            case "ForeArm": return side(.elbowL, .elbowR)
            case "UpLeg": return side(.thighL, .thighR)
            case "Leg": return side(.calfL, .calfR)
            case "Foot", "ToeBase", "Toe_End": return side(.footL, .footR)
            default: return part.hasPrefix("Hand") ? side(.handL, .handR) : nil
            }
        }
    }

    /// Where each of our bones is on a model, for a rig that stands
    /// (Biped). `rest` is the rig as it stands still.
    ///
    /// The chest leans and is drawn out so that the model's shoulders come
    /// where the rig has them over the hips. The head's pivot is where the
    /// chest puts the rig's, so the neck runs on into it. Arms and legs lie
    /// along the model's own, as long as the rig makes them, so a hand or
    /// a sole ends where the rig put it. The legs keep the model's own
    /// width at the hips: each is moved out or in to it, whole.
    static func place(_ whole: Whole, rest: Skeleton) -> [Bone: BoneOnModel]? {
        let model = whole.model, fit = whole.fit
        func at(_ name: String) -> V? { joint(model, name) }
        let trunk = rest.turn(.trunk)
        func inTrunk(_ p: V) -> V { trunk.transpose * (p - rest.origin(.trunk)) }
        let made = (inTrunk(rest.origin(.armL)) + inTrunk(rest.origin(.armR))) / 2
        let rise = fit.shoulder - fit.root
        guard rise.y > 0.05, made.y > 0.05 else { return nil }
        let lean = atan2(rise.x, rise.y) - atan2(made.x, made.y)
        let up = V(sin(lean), cos(lean), 0), ahead = V(cos(lean), -sin(lean), 0)
        let frame = Rotation(columns: (ahead, up, V(0, 0, 1)))
        let stretch = simd_length(UV(made.x, made.y)) / simd_length(UV(rise.x, rise.y))
        var place: [Bone: BoneOnModel] = [
            .pelvis: BoneOnModel(anchor: fit.root),
            .trunk: BoneOnModel(anchor: fit.root, frame: frame, stretch: stretch),
        ]
        // The point of the model the chest puts where the rig's head pivots,
        // and the head's own axes there as the chest turns them.
        let pivot = inTrunk(rest.origin(.head))
        let head = fit.root + frame * V(pivot.x, pivot.y / stretch, pivot.z)
        place[.head] = BoneOnModel(anchor: head, frame: frame * (trunk.transpose * rest.turn(.head)))
        let pelvis = rest.turn(.pelvis)
        let rigSide = abs((pelvis.transpose * (rest.origin(.thighL) - rest.origin(.pelvis))).z)
        for (near, side) in [(true, "Right"), (false, "Left")] {
            guard let shoulder = at(side + "Arm"), let elbow = at(side + "ForeArm"),
                let wrist = at(side + "Hand"), let hip = at(side + "UpLeg"), let knee = at(side + "Leg"),
                let ankle = at(side + "Foot")
            else { return nil }
            let knuckle = at(side + "HandMiddle1") ?? wrist + (wrist - elbow) * 0.35
            func made(_ bone: Bone) -> Float { rest.rests[bone.rawValue] }
            let arm: Bone = near ? .armL : .armR, fore: Bone = near ? .elbowL : .elbowR
            let thigh: Bone = near ? .thighL : .thighR, calf: Bone = near ? .calfL : .calfR
            place[arm] = .segment(shoulder, elbow, made: made(arm))
            place[fore] = .segment(elbow, wrist, made: made(fore))
            place[near ? .handL : .handR] = MixamoBinding.hand(model, side, wrist: wrist, knuckle: knuckle)
                ?? .segment(wrist, knuckle, made: nil)
            let out = V(0, 0, (near ? 1 : -1) * (rigSide - fit.hipSide))
            place[thigh] = .segment(hip + out, knee + out, made: made(thigh))
            place[calf] = .segment(knee + out, ankle + out, made: made(calf))
            // Our soles point straight ahead; the model may stand with its
            // toes turned out.
            var foot = BoneOnModel(anchor: ankle + out)
            if let toe = at(side + "ToeBase") ?? at(side + "Toe_End") {
                let along = V(toe.x - ankle.x, 0, toe.z - ankle.z)
                if simd_length(along) > 1e-4, along.x > 0 {
                    let ahead = simd_normalize(along), up = V(0, 1, 0)
                    foot.frame = Rotation(columns: (ahead, up, simd_cross(ahead, up)))
                }
            }
            place[near ? .footL : .footR] = foot
        }
        return place
    }

    /// Takes away what was built on `bones` and binds the whole model in
    /// its place. Its texture is the member's last page. Call it last in
    /// `build`, with everything that stays already built. With `lift`, a
    /// piece of the model comes off it onto a bone of its own (Lift).
    static func dress(
        _ mesh: inout Skin, _ whole: Whole, rest: Skeleton, removing bones: Set<Bone> = body, lift: Lift? = nil
    ) {
        mesh.remove(bones)
        compact(&mesh)
        guard let place = place(whole, rest: rest) else { return }
        var model = whole.model
        if let lift, let on = place[lift.bone] {
            // What mostly follows the bone follows only it, as the piece
            // does: the two still meet when the skin would have bent.
            let follow = follow(model)
            for i in model.positions.indices {
                let w = model.weights[i]
                var best = 0
                for k in 1..<4 where w[k] > w[best] { best = k }
                guard follow[model.joints[i][best]] == lift.bone else { continue }
                model.joints[i] = SIMD4(model.joints[i][best], 0, 0, 0)
                model.weights[i] = V4(1, 0, 0, 0)
            }
            let taken = copy(&mesh, whole, model: model, place: place, from: lift.bone, onto: lift.prop,
                             origin: lift.origin, every: true) { lift.keep($0, on.bind.local(model.positions[$0])) }
            var indices = [UInt32]()
            indices.reserveCapacity(model.indices.count)
            for t in stride(from: 0, to: model.indices.count - 2, by: 3) where !taken.contains(t / 3) {
                indices += model.indices[t..<t + 3]
            }
            model.indices = indices
        }
        mesh.bind(model, page: mesh.textile.swatches.count - 1, follow: follow(model), place: place,
                  finish: whole.finish)
    }

    /// A piece of the model that moves by itself: the triangles of `bone`
    /// whose points `keep` picks (in that bone's axes as the rig stands),
    /// taken off the model onto `prop`, about `origin`. Hang `prop` on
    /// `bone` at `origin` and it is where it was: the knight's visor.
    struct Lift {
        var bone: Bone
        var prop: Bone
        var origin: V
        var keep: (Int, V) -> Bool
    }

    /// The model's own surface where `keep` says (by point), copied onto
    /// `prop`: the triangles that mostly follow `bone`, with all their
    /// points picked when `every`, any otherwise. They are in `bone`'s
    /// axes as the rig stands, less `origin`, and `lift` out along their
    /// normals. With `paint` they are that; otherwise the model's own
    /// texture and finish. Returns which triangles of the model were copied.
    @discardableResult
    static func copy(
        _ mesh: inout Skin, _ whole: Whole, model: RiggedModel? = nil, place: [Bone: BoneOnModel], from bone: Bone,
        onto prop: Bone,
        origin: V = .zero, lift: Float = 0, paint: Paint? = nil, every: Bool = false, neck: Bone = .trunk,
        keep: (Int) -> Bool
    ) -> Set<Int> {
        guard let on = place[bone] else { return [] }
        let model = model ?? whole.model, follow = follow(model, neck: neck)
        func follows(_ i: Int) -> Bool {
            let w = model.weights[i]
            var best = 0
            for k in 1..<4 where w[k] > w[best] { best = k }
            return follow[model.joints[i][best]] == bone
        }
        let sheet = mesh[paint?.page ?? mesh.textile.swatches.count - 1]
        let axes = on.frame.transpose
        var made = [Int: UInt32]()
        var taken = Set<Int>()
        var bounds = mesh.regions[prop.rawValue]
        for t in stride(from: 0, to: model.indices.count - 2, by: 3) {
            let corners = (0..<3).map { Int(model.indices[t + $0]) }
            guard corners.allSatisfy(follows) else { continue }
            let picked = corners.filter(keep).count
            guard every ? picked == 3 : picked > 0 else { continue }
            taken.insert(t / 3)
            for i in corners {
                if let known = made[i] { mesh.indices.append(known); continue }
                var n = axes * model.normals[i]
                n.y /= max(0.01, on.stretch)
                n = simd_length_squared(n) > 1e-12 ? simd_normalize(n) : front3
                let p = on.bind.local(model.positions[i]) + n * lift - origin
                let uv = sheet.tex(paint?.at ?? model.uvs[i])
                let finish = paint.map { UV($0.material.rawValue, $0.finish) } ?? whole.finish[i]
                made[i] = UInt32(mesh.vertices.count)
                mesh.indices.append(UInt32(mesh.vertices.count))
                mesh.vertices.append(MeshPoint(
                    point: V4(p, Float(prop.rawValue)), normal: V4(n, paint?.light ?? 1),
                    uv: V4(uv.x, uv.y, finish.x, finish.y)))
                bounds.add(p)
            }
        }
        mesh.regions[prop.rawValue] = bounds
        return taken
    }

    /// Where the points of the model that `keep` picks are, in `bone`'s
    /// axes as the rig stands: their middle, their average normal, and
    /// their box.
    static func spot(_ whole: Whole, rest: Skeleton, bone: Bone, keep: (Int, V) -> Bool)
        -> (centre: V, normal: V, low: V, high: V)? {
        guard let on = place(whole, rest: rest)?[bone] else { return nil }
        let model = whole.model, follow = follow(model)
        var sum = V.zero, normal = V.zero, low = V(repeating: .infinity), high = V(repeating: -.infinity), count = 0
        for i in model.positions.indices {
            let w = model.weights[i]
            var best = 0
            for k in 1..<4 where w[k] > w[best] { best = k }
            guard follow[model.joints[i][best]] == bone else { continue }
            let p = on.bind.local(model.positions[i])
            guard keep(i, p) else { continue }
            sum += p
            normal += on.frame.transpose * model.normals[i]
            low = simd_min(low, p); high = simd_max(high, p)
            count += 1
        }
        guard count > 0, simd_length_squared(normal) > 1e-12 else { return nil }
        return (sum / Float(count), simd_normalize(normal), low, high)
    }

    // MARK: The baby, on all fours

    /// How much larger the rig crawls than the model stands: its arms and
    /// legs, together, as long as the rig's.
    static func crawlScale(_ fit: Fit) -> Float {
        let model = fit.arm.x + fit.arm.y + fit.leg.x + fit.leg.y
        let rig = Crawler.arm.x + Crawler.arm.y + Crawler.leg.x + Crawler.leg.y
        return model > 0.1 ? rig / model : 1
    }

    /// The baby's rig for a look: laid out for the model when the original
    /// character wears one (its trunk and neck as long, its shoulders and
    /// hips as wide, all `crawlScale` times), else as its photographs have it.
    static func crawler(look: Look) -> Crawler? {
        guard let rig = Crawler(look: look) else { return nil }
        guard let fit = whole(.original)?.fit else { return rig }
        let g = crawlScale(fit)
        return rig.wearing(trunk: g * simd_distance(fit.shoulder, fit.root), neck: g * simd_distance(fit.head, fit.shoulder),
                           shoulders: g * fit.span, hips: g * fit.hipSide, palms: g * fit.palm + 0.004, shins: g * fit.shin + 0.004)
    }

    /// Where each of our bones is on a model, for the rig that crawls
    /// (Crawler, laid out by `crawler(look:)`). `rest` is that rig still.
    ///
    /// The model stands and the rig crawls, so here each bone's axes are
    /// the model's own directions that the rig turns to its own: the trunk
    /// lies forward with the back up; the neck rises as the rig's does,
    /// into a head kept upright and looking ahead; the arms come down from
    /// the shoulders turning in, the forearms with the backs of the hands
    /// ahead (the model holds its palms forward), and the hands lie flat,
    /// fingers forward, only bent back at the wrist; the thighs come down to the knees,
    /// the shins lie along the floor, and the feet point back off them.
    /// Everything is `crawlScale` times the model, and each limb as long as
    /// the rig makes it.
    static func placeCrawler(_ whole: Whole, rest: Skeleton) -> [Bone: BoneOnModel]? {
        let model = whole.model, fit = whole.fit, g = crawlScale(fit)
        func at(_ name: String) -> V? { joint(model, name) }
        func rested(_ bone: Bone) -> Float { rest.rests[bone.rawValue] }
        /// The axes `x`, `y`, `z` given in the model; `along` how much our
        /// bone is longer than the model's along its `y`.
        func on(_ anchor: V, _ x: V, _ y: V, _ z: V, along: Float) -> BoneOnModel {
            BoneOnModel(anchor: anchor, frame: Rotation(columns: (x * g, y, z * g)), stretch: along)
        }
        /// A limb from `start` to `end`, its x the model's `ahead` square to it.
        func limb(_ start: V, _ end: V, ahead: V, made: Float) -> BoneOnModel {
            let down = simd_normalize(end - start), y = -down
            var x = ahead - y * simd_dot(ahead, y)
            if simd_length_squared(x) < 1e-6 { x = V(1, 0, 0) - y * y.x }
            x = simd_normalize(x)
            return BoneOnModel(anchor: start, frame: Rotation(columns: (x * g, y, simd_cross(x, y) * g)),
                               stretch: made / max(1e-4, simd_distance(start, end)))
        }
        // The trunk, from the hips to the shoulders, in the rig's trunk axes.
        let trunk = rest.turn(.trunk), origin = rest.origin(.trunk)
        let chest = trunk.transpose * ((rest.origin(.armL) + rest.origin(.armR)) / 2 - origin)
        let hips = trunk.transpose * (rest.origin(.pelvis) - origin)
        let rise = UV(fit.shoulder.x - fit.root.x, fit.shoulder.y - fit.root.y)
        let spine = simd_length(UV(chest.x - hips.x, chest.y - hips.y)), length = simd_length(rise)
        guard spine > 0.05, length > 0.05 else { return nil }
        // Its x and z are drawn out `g` times, its y as needed, and the
        // model's spine is laid at the angle that then meets the rig's.
        let lift = atan2(chest.y - hips.y, chest.x - hips.x)
        let slope = asin(max(-0.9, min(0.9, spine * sin(lift) / (g * length))))
        let along = spine * cos(lift) / (length * cos(slope))
        let a = atan2(rise.y, rise.x) - slope
        let ahead = V(cos(a), sin(a), 0), back = V(-sin(a), cos(a), 0)
        let body = BoneOnModel(anchor: (fit.shoulder + fit.root) / 2,
                               frame: Rotation(columns: (ahead * along, back, V(0, 0, g))), stretch: g)
        var place: [Bone: BoneOnModel] = [.trunk: body]
        var pelvis = body
        pelvis.anchor = fit.root
        place[.pelvis] = pelvis
        // The neck rises from the shoulders to the head's pivot.
        let rising = simd_normalize(fit.head - fit.shoulder)
        let nape = simd_normalize(V(-rising.y, rising.x, 0))
        place[.neck] = BoneOnModel(
            anchor: fit.shoulder, frame: Rotation(columns: (nape * g, -rising, simd_cross(nape, -rising) * g)),
            stretch: rested(.neck) / max(1e-4, simd_distance(fit.head, fit.shoulder)))
        // The head as it was made, upright, turned only as the rig's is.
        let head = rest.turn(.head)
        place[.head] = on(fit.head, head.columns.0, head.columns.1, head.columns.2, along: g)
        for (near, side) in [(true, "Right"), (false, "Left")] {
            guard let shoulder = at(side + "Arm"), let elbow = at(side + "ForeArm"), let wrist = at(side + "Hand"),
                let hip = at(side + "UpLeg"), let knee = at(side + "Leg"), let ankle = at(side + "Foot")
            else { return nil }
            let knuckle = at(side + "HandMiddle1") ?? wrist + (wrist - elbow) * 0.35
            let arm: Bone = near ? .armL : .armR, fore: Bone = near ? .elbowL : .elbowR
            let thigh: Bone = near ? .thighL : .thighR, calf: Bone = near ? .calfL : .calfR
            let hand: Bone = near ? .handL : .handR, foot: Bone = near ? .footL : .footR
            // The forearm turns the back of the hand ahead; the upper arm
            // takes half that turn, so that neither elbow nor shoulder
            // twists by more than an eighth.
            place[arm] = limb(shoulder, elbow, ahead: simd_normalize(V(-1, 1, 0)), made: rested(arm))
            place[fore] = limb(elbow, wrist, ahead: V(-1, 0, 0), made: rested(fore))
            // The hand: fingers ahead, its back up.
            let palm = (crawlHand(model, side)?.axes ?? Rotation(columns: (V(0, 0, 1), V(-1, 0, 0), V(0, -1, 0))))
                * rest.turn(hand)
            place[hand] = on(wrist, palm.columns.0, palm.columns.1, palm.columns.2, along: g)
            // Thighs and shins: the knee and the shin's front go ahead of each.
            place[thigh] = limb(hip, knee, ahead: V(1, 0, 0), made: rested(thigh))
            place[calf] = limb(knee, ankle, ahead: V(1, 0, 0), made: rested(calf))
            // The foot off the end of the shin, pointed, toes back.
            let point = Self.pointed * rest.turn(foot)
            place[foot] = on(ankle, point.columns.0, point.columns.1, point.columns.2, along: g)
        }
        return place
    }

    /// A hand of the model ("Right" or "Left") as it lies on the floor of a
    /// crawl: the model's directions turned forward (the fingers), up (the
    /// back of the hand, which it holds forward, −x) and out, and how far
    /// below its wrist joint the hand then reaches. It is rolled a little
    /// onto its outer edge, as the model's thumb stands out in front of
    /// the palm and would go through the floor.
    static func crawlHand(_ model: RiggedModel, _ side: String) -> (axes: Rotation, depth: Float)? {
        guard let wrist = joint(model, side + "Hand"), let elbow = joint(model, side + "ForeArm") else { return nil }
        let knuckle = joint(model, side + "HandMiddle1") ?? wrist + (wrist - elbow) * 0.35
        let fingers = simd_normalize(knuckle - wrist)
        var back = V(-1, 0, 0) - fingers * -fingers.x
        back = simd_length_squared(back) > 1e-6 ? simd_normalize(back) : V(0, 1, 0)
        var thumb = V(0, 1, 0) - fingers * fingers.y - back * back.y
        thumb = simd_length_squared(thumb) > 1e-6 ? simd_normalize(thumb) : simd_cross(back, fingers)
        let roll: Float = 0.45
        let top = simd_normalize(back * cos(roll) + thumb * sin(roll))
        let names = model.names.map { $0.replacingOccurrences(of: "mixamorig:", with: "") }
        var depth: Float = 0
        for i in model.positions.indices {
            let w = model.weights[i]
            var best = 0
            for k in 1..<4 where w[k] > w[best] { best = k }
            guard names[model.joints[i][best]].hasPrefix(side + "Hand") else { continue }
            depth = max(depth, -simd_dot(model.positions[i] - wrist, top))
        }
        return (Rotation(columns: (fingers, top, simd_cross(fingers, top))), depth)
    }

    /// The model's directions that a crawling foot turns forward, up and
    /// out: the shin's turn onto the floor and the foot pointed 0.56 more.
    static let pointed: Rotation = {
        let a = Float.pi - 0.56
        return Rotation(columns: (V(cos(a), sin(a), 0), V(-sin(a), cos(a), 0), V(0, 0, 1)))
    }()

    /// `dress` for the baby on its crawling rig: nothing is built to take
    /// away, and the neck is a joint of its own.
    static func dressCrawler(_ mesh: inout Skin, _ whole: Whole, rest: Skeleton) {
        compact(&mesh)
        guard let place = placeCrawler(whole, rest: rest) else { return }
        mesh.bind(whole.model, page: mesh.textile.swatches.count - 1, follow: follow(whole.model, neck: .neck),
                  place: place, finish: whole.finish)
    }

    /// The body made in code: everything a whole model stands in for.
    static let body: Set<Bone> = [
        .head, .neck, .trunk, .pelvis, .gear, .armL, .armR, .elbowL, .elbowR, .handL, .handR,
        .thighL, .thighR, .calfL, .calfR, .footL, .footR,
    ]

    /// Drops points no triangle uses any more and measures every bone's
    /// box again, keeping the boxes of the air volumes (flames, mist) on
    /// bones that have nothing else.
    static func compact(_ mesh: inout Skin) {
        var remap = [UInt32](repeating: .max, count: mesh.vertices.count)
        var vertices = [MeshPoint]()
        vertices.reserveCapacity(mesh.vertices.count)
        var bounds = [Region](repeating: Region(), count: Bone.allCases.count)
        for i in mesh.indices.indices {
            let old = Int(mesh.indices[i])
            if remap[old] == .max {
                remap[old] = UInt32(vertices.count)
                let vertex = mesh.vertices[old]
                vertices.append(vertex)
                let bone = Int(vertex.point.w)
                if bone >= 0, bone < bounds.count { bounds[bone].add(V(vertex.point.x, vertex.point.y, vertex.point.z)) }
            }
            mesh.indices[i] = remap[old]
        }
        for volume in mesh.volumes {
            let bone = Int(volume.center.w)
            guard bone >= 0, bone < bounds.count else { continue }
            let c = V(volume.center.x, volume.center.y, volume.center.z), r = V(volume.radii.x, volume.radii.y, volume.radii.z)
            bounds[bone].add(c - r)
            bounds[bone].add(c + r)
        }
        mesh.vertices = vertices
        mesh.regions = bounds
    }

    // MARK: Props the model was made with

    /// What a model brought that a member draws as a prop of its own: the
    /// knight's sword and scabbard at its hip.
    static func strip(_ model: RiggedModel, _ actor: DesktopActor, _ albedo: [V]) -> RiggedModel {
        switch actor {
        case .knight: withoutSword(model, albedo)
        default: model
        }
    }

    /// The knight was made with a sword hanging at its left hip. Ours is
    /// drawn from a scabbard of its own on the other hip, so the model's
    /// goes: its gilt hilt and leather scabbard, read from their colour
    /// outside the hip and the leg, and whatever else lies along the line
    /// they make (the grip, the blade's end) outside the leg. What is left
    /// loose of it goes too; the body is the largest piece.
    static func withoutSword(_ model: RiggedModel, _ albedo: [V]) -> RiggedModel {
        guard let hip = joint(model, "LeftUpLeg"), let knee = joint(model, "LeftLeg"), albedo.count == model.positions.count
        else { return model }
        func fromSegment(_ p: V, _ a: V, _ b: V) -> Float {
            let d = b - a, t = max(0, min(1, simd_dot(p - a, d) / max(1e-9, simd_dot(d, d))))
            return simd_distance(p, a + d * t)
        }
        func fromLeg(_ p: V) -> Float { fromSegment(p, hip, hip + (knee - hip) * 1.5) }
        func gilt(_ c: V) -> Bool { c.x > 0.35 && c.y > 0.25 && c.z < 0.7 * c.y && c.x - c.z > 0.15 }
        func leather(_ c: V) -> Bool { c.x > c.z + 0.06 && c.x >= c.y && max(c.x, c.y, c.z) < 0.55 && c.x - c.z < 0.35 }
        var gone = model.positions.indices.map { i -> Bool in
            let p = model.positions[i], c = albedo[i]
            guard p.z < hip.z, p.y > 0.1, p.y < 0.68 else { return false }
            if gilt(c) { return p.y > 0.42 || fromLeg(p) > 0.075 }
            return leather(c) && p.y < hip.y + 0.02 && p.z < hip.z - 0.035 && fromLeg(p) > 0.075
        }
        // The line of the scabbard, from what was found of it below the belt.
        let low = model.positions.indices.filter { gone[$0] && model.positions[$0].y < 0.46 }
        guard low.count > 40 else { return model }
        let centre = low.reduce(V.zero) { $0 + model.positions[$1] } / Float(low.count)
        var axis = V(0, -1, 0)
        for _ in 0..<40 {
            var next = V.zero
            for i in low {
                let q = model.positions[i] - centre
                next += q * simd_dot(q, axis)
            }
            guard simd_length(next) > 1e-9 else { break }
            axis = simd_normalize(next)
        }
        if axis.y > 0 { axis = -axis }
        guard axis.y < -0.5 else { return model }
        let top = centre + axis * ((0.68 - centre.y) / axis.y), tip = centre + axis * ((0.1 - centre.y) / axis.y)
        for i in model.positions.indices where !gone[i] {
            let p = model.positions[i]
            if p.z < hip.z, fromSegment(p, top, tip) < 0.016, fromLeg(p) > 0.07 || p.y > 0.47 { gone[i] = true }
        }
        var kept = [UInt32]()
        for t in stride(from: 0, to: model.indices.count - 2, by: 3) {
            let corners = model.indices[t...t + 2].map(Int.init)
            if corners.contains(where: { gone[$0] }) { continue }
            kept += model.indices[t...t + 2]
        }
        var result = model
        result.indices = kept
        return result.largestPiece()
    }

    // MARK: Materials

    /// What each point is made of, read from its colour and what it
    /// follows, as each member is dressed.
    static func finishes(_ model: RiggedModel, _ actor: DesktopActor, _ albedo: [V]) -> [UV] {
        let names = model.names.map { $0.replacingOccurrences(of: "mixamorig:", with: "") }
        return model.positions.indices.map { i in
            let w = model.weights[i]
            var best = 0
            for k in 1..<4 where w[k] > w[best] { best = k }
            let name = names[model.joints[i][best]]
            let c = albedo[i]
            let hi = max(c.x, c.y, c.z), lo = min(c.x, c.y, c.z), chroma = hi - lo
            let skin = c.x > c.y && c.y > c.z && c.x - c.z > 0.10 && c.x > 0.30 && c.z < 0.72 && chroma < 0.45
            let head = name.hasPrefix("Head") || name == "Neck"
            func paint(_ m: Paint.Material, _ gloss: Float) -> UV { UV(m.rawValue, gloss) }
            switch actor {
            case .astronaut:
                if head && c.x > 0.35 && c.y > 0.22 && c.z < 0.5 * c.x && chroma > 0.2 { return paint(.goldVisor, 0.96) }
                if hi < 0.2 { return paint(.rubber, 0.3) }
                if head { return paint(.enamel, 0.56) }
                if lo > 0.55 && chroma < 0.12 { return paint(.woven, 0.06) }
                return paint(.plain, 0.3)
            case .robot:
                if c.z > 0.6 && c.z > c.x + 0.25 { return UV(Paint.Material.plain.rawValue, 2.75) }
                if hi < 0.16 { return head ? paint(.glass, 0.9) : paint(.rubber, 0.35) }
                if chroma < 0.1 && lo > 0.5 { return paint(.enamel, 0.62) }
                return paint(.metal, 0.5)
            case .knight:
                if c.x > 0.45 && c.y < 0.25 && c.z < 0.25 { return paint(.woven, 0.08) }
                if skin { return paint(.skin, 0.14) }
                if chroma < 0.12 && hi > 0.32 { return paint(.metal, 0.62) }
                if c.x > c.z + 0.12 && hi < 0.5 { return paint(.rubber, 0.18) }
                if c.x > 0.5 && c.y > 0.4 && c.z < 0.35 { return paint(.metal, 0.75) }
                return paint(.woven, 0.06)
            case .ninja:
                if skin && head { return paint(.skin, 0.14) }
                if c.x > 0.35 && c.y < 0.2 && c.z < 0.2 { return paint(.woven, 0.1) }
                if name.contains("Foot") || name.contains("Toe") { return paint(.rubber, 0.12) }
                return paint(.woven, 0.05)
            case .firefighter:
                if skin && (head || name.contains("Neck")) { return paint(.skin, 0.14) }
                if head && c.x > 0.6 && c.y > 0.45 && c.z < 0.35 { return paint(.enamel, 0.7) }
                if head && hi < 0.25 { return paint(.glass, 0.6) }
                if c.x > 0.6 && c.y > 0.6 && c.z < 0.45 && chroma > 0.25 { return paint(.plain, 0.4) }
                if lo > 0.62 && chroma < 0.1 { return paint(.plain, 0.45) }
                if hi < 0.18 { return paint(.rubber, 0.2) }
                return paint(.woven, 0.05)
            case .jet:
                if head && c.y > c.x + 0.12 && c.z > c.x + 0.08 { return paint(.glass, 0.92) }
                if c.y > c.x + 0.15 && c.z > c.x + 0.1 && hi > 0.45 { return UV(Paint.Material.plain.rawValue, 2.45) }
                if hi < 0.14 { return paint(.rubber, 0.3) }
                if chroma < 0.1 && lo > 0.55 { return paint(.enamel, 0.6) }
                return paint(.metal, 0.55)
            case .silk:
                if head && c.x > 0.3 && c.z > 0.4 && c.y < 0.3 { return paint(.glass, 0.9) }
                if skin { return paint(.skin, 0.14) }
                if c.z > c.y + 0.12 && c.x > c.y { return paint(.woven, 0.22) }
                if hi < 0.12 { return paint(.rubber, 0.24) }
                return paint(.woven, 0.16)
            case .original:
                if skin { return paint(.skin, 0.16) }
                if head && hi < 0.45 { return paint(.hair, 0.2) }
                return paint(.woven, 0.05)
            default:
                return paint(.plain, 0.2)
            }
        }
    }

    /// The colour of the texture under each point, 0...1.
    static func albedo(_ model: RiggedModel, _ texture: CGImage) -> [V] {
        let w = texture.width, h = texture.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        guard let c = CGContext(
            data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return Array(repeating: .zero, count: model.uvs.count) }
        c.draw(texture, in: CGRect(x: 0, y: 0, width: w, height: h))
        return model.uvs.map { uv in
            let x = min(w - 1, max(0, Int(uv.x * Float(w)))), y = min(h - 1, max(0, Int(uv.y * Float(h))))
            let o = (y * w + x) * 4
            return V(Float(bytes[o]), Float(bytes[o + 1]), Float(bytes[o + 2])) / 255
        }
    }

    static func scaled(_ image: CGImage, to size: Int) -> CGImage? {
        guard image.width > size || image.height > size else { return image }
        let w = image.width >= image.height ? size : size * image.width / image.height
        let h = image.width >= image.height ? size * image.height / image.width : size
        guard let c = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        c.interpolationQuality = .high
        c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return c.makeImage()
    }
}
