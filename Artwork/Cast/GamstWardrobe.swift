import CoreGraphics
import Foundation
import LoopCore
import simd

/// 감스트's other two outfits and the two things he brings out with them,
/// all made in Tripo from stills of his broadcasts (Scripts/GamstModel):
///
/// - Media/Cast/gamst-shotgun.glb: him in the red Korea national-team
///   shirt, for his "샷건" on a gaming chair; gamst-korea.glb is the same
///   with its fingers measured and given joints of their own
///   (Scripts/GamstModel/reinforce.py, `Finger`);
/// - Media/Cast/gamst-peach.glb: him in the blue Barcelona shirt and his
///   glasses, for eating a canned peach half whole; gamst-barcelona.glb
///   the same with his hands made round the fork and the can;
/// - Media/Cast/gamst-chair.glb: the gaming chair, cut through its gas
///   column: joint 0 is the base on the floor, joint 1 the seat, which
///   swivels on the column;
/// - Media/Cast/gamst-fork.glb: a fork with the peach half on it: joint 0
///   the fork about where it is held, joint 1 the peach about the tips of
///   the tines, so that it can go smaller and stay on them.
///
/// The outfits are rigged like gamst.glb (Mixamo's joint names) and bound
/// to the same rig, each on a set of spare bones of its own: the turns pose
/// the body's bones, and whichever outfit he has on copies them
/// (`dress`); the others are out of sight. LILLOOP_CAST_MODEL_GAMST_KOREA,
/// _GAMST_BARCELONA, _GAMST_SHOTGUN, _GAMST_PEACH, _GAMST_CHAIR and
/// _GAMST_FORK are `off` or another file (with _GAMST_KOREA off, the
/// Korea shirt is gamst-shotgun.glb as Tripo's rig left it, and so on).
enum GamstWardrobe {
    enum Outfit: Int, CaseIterable {
        /// The green T-shirt and helmet he rides in (gamst.glb).
        case riding
        /// The red Korea shirt.
        case korea
        /// The blue Barcelona shirt.
        case barcelona
    }

    /// The bones each outfit follows, in the order of `body`.
    static let body: [Bone] = [
        .pelvis, .trunk, .head, .armL, .armR, .elbowL, .elbowR, .handL, .handR,
        .thighL, .thighR, .calfL, .calfR, .footL, .footR,
    ]
    static let korea: [Bone] = Array(Bone.cloth[0..<15])
    static let barcelona: [Bone] = Bone.tail + [.wingL, .wingR, .tipL]
    static func bones(_ outfit: Outfit) -> [Bone] {
        switch outfit {
        case .riding: body
        case .korea: korea
        case .barcelona: barcelona
        }
    }

    /// The chair's base and seat, the fork and the peach, and the puffs of
    /// the cloud he changes in.
    enum Part {
        static let base = Bone.prop3, seat = Bone.prop4, fork = Bone.prop5, peach = Bone.prop6
        static let puffs: [Bone] = Array(Bone.prop[7..<15])
    }

    // MARK: Files

    private static let environment = ProcessInfo.processInfo.environment

    private static func url(_ name: String) -> URL? {
        guard environment["LILLOOP_CAST_MODEL"] != "off" else { return nil }
        let key = "LILLOOP_CAST_MODEL_" + name.uppercased().replacingOccurrences(of: "-", with: "_")
        if let own = environment[key] {
            if own == "off" { return nil }
            if !own.isEmpty { return URL(fileURLWithPath: own) }
        }
        return GamstScooter.bundle.url(forResource: name, withExtension: "glb", subdirectory: "Media/Cast")
    }

    private final class Store: @unchecked Sendable {
        let lock = NSLock()
        var outfits: [Outfit: CastFigure.Whole?] = [:]
        var fingers: [Outfit: [Finger]] = [:]
    }
    private static let store = Store()

    /// An outfit's model, read once, or nil when it is off or missing (he
    /// then keeps the green T-shirt on through the turn).
    static func outfit(_ outfit: Outfit) -> CastFigure.Whole? {
        guard outfit != .riding else { return CastFigure.whole(.gamst) }
        store.lock.lock()
        defer { store.lock.unlock() }
        if let known = store.outfits[outfit] { return known }
        // The files reinforce.py made, or (when one is off or missing) the
        // ones it made them from.
        let made = outfit == .korea
            ? load("gamst-korea") ?? load("gamst-shotgun") : load("gamst-barcelona") ?? load("gamst-peach")
        store.outfits[outfit] = made
        return made
    }

    /// The same steps as CastFigure's own models: his colours all as the
    /// green T-shirt has them (plain, a little gloss), sleeves that go with
    /// the arms, hands hanging loose.
    private static func load(_ name: String) -> CastFigure.Whole? {
        guard let url = url(name), let data = try? Data(contentsOf: url), var model = try? RiggedModel(glb: data),
            let texture = model.texture, let fit = CastFigure.Fit(model), let page = CastFigure.scaled(texture, to: 1024)
        else { return nil }
        let finish = CastFigure.finishes(model, .gamst, CastFigure.albedo(model, texture))
        model = MixamoBinding.relaxed(MixamoBinding.shouldered(model))
        return CastFigure.Whole(actor: .gamst, model: model, fit: fit, finish: finish, page: page)
    }

    // MARK: Fingers

    /// A finger (or the thumb) of an outfit's hand that turns on its own:
    /// Scripts/GamstModel/reinforce.py weighs each finger of the Korea
    /// shirt's hands past its knuckle (the thumb past its base) to a joint
    /// of its own ("gamst:RightIndex") and keeps, as a second joint
    /// ("gamst:RightIndexFist"), the same joint as a fist turns it. Each
    /// is drawn on a spare bone, which `dress` turns from where the file
    /// has it (the fingers hooked, as he clutches his hair) toward the
    /// fist, as far as the hand is clenched.
    struct Finger {
        /// Its joint in the file, and the spare bone it is drawn on.
        let joint: Int
        let bone: Bone
        /// The body's hand it goes with (`handL`: the file's "Right").
        let hand: Bone
        /// Where it turns, in the hand's own axes from the wrist; the
        /// fist's turn in those axes; and where it is bound on the model.
        let at: V
        let fist: simd_quatf
        let place: BoneOnModel
    }

    /// The spare bones the Korea shirt's fingers are drawn on: four
    /// fingers and the thumb of each hand.
    static let fingerBones: [Bone] = [.prop15, .prop16, .prop17, .prop18, .prop19, .prop20, .prop21, .prop22, .prop23, .cloth15]

    /// An outfit's fingers that turn, none when its file has none (the
    /// Barcelona shirt's hands are made round the fork and the can).
    static func fingers(_ outfit: Outfit) -> [Finger] {
        guard outfit == .korea, let whole = GamstWardrobe.outfit(outfit) else { return [] }
        store.lock.lock()
        defer { store.lock.unlock() }
        if let known = store.fingers[outfit] { return known }
        let made = fingers(in: whole.model)
        store.fingers[outfit] = made
        return made
    }

    static func fingers(in model: RiggedModel) -> [Finger] {
        var out = [Finger]()
        var spare = fingerBones.makeIterator()
        for (side, hand) in [("Right", Bone.handL), ("Left", Bone.handR)] {
            guard let wrist = MixamoBinding.at(model, side + "Hand"),
                let knuckle = MixamoBinding.at(model, side + "HandMiddle1"),
                let frame = MixamoBinding.hand(model, side, wrist: wrist, knuckle: knuckle)?.frame
            else { continue }
            for name in ["Index", "Middle", "Ring", "Pinky", "Thumb"] {
                guard let joint = model.joint("gamst:" + side + name), let closed = model.joint("gamst:" + side + name + "Fist"),
                    let bone = spare.next()
                else { continue }
                let pivot = model.position(joint)
                let b = model.bound[closed]
                let turn = Rotation(columns: (
                    V(b.columns.0.x, b.columns.0.y, b.columns.0.z), V(b.columns.1.x, b.columns.1.y, b.columns.1.z),
                    V(b.columns.2.x, b.columns.2.y, b.columns.2.z)))
                out.append(Finger(
                    joint: joint, bone: bone, hand: hand, at: frame.transpose * (pivot - wrist),
                    fist: simd_normalize(simd_quatf(frame.transpose * turn * frame)), place: BoneOnModel(anchor: pivot, frame: frame)))
            }
        }
        return out
    }

    /// How an outfit is bound: our bone for each joint of its file, where
    /// each bone is on it, and the spare bone each is drawn on.
    static func binding(_ outfit: Outfit, rest: Skeleton)
        -> (whole: CastFigure.Whole, follow: [Bone?], place: [Bone: BoneOnModel], onto: [Bone: Bone])?
    {
        guard let whole = GamstWardrobe.outfit(outfit), var place = CastFigure.place(whole, rest: rest) else { return nil }
        var follow = CastFigure.follow(whole.model)
        var onto = Dictionary(uniqueKeysWithValues: zip(body, bones(outfit)))
        for finger in fingers(outfit) where finger.joint < follow.count {
            follow[finger.joint] = finger.bone
            place[finger.bone] = finger.place
            onto[finger.bone] = finger.bone
        }
        return (whole, follow, place, onto)
    }

    /// A prop made of two rigid parts, each about its joint.
    struct Prop: @unchecked Sendable {
        let model: RiggedModel
        let page: CGImage
        let finish: [UV]
        /// Where the two joints are in the file.
        let pivots: [V]
    }

    static let chair: Prop? = prop("gamst-chair") { c, part in
        let hi = max(c.x, c.y, c.z), lo = min(c.x, c.y, c.z)
        func paint(_ m: Paint.Material, _ gloss: Float) -> UV { UV(m.rawValue, gloss) }
        if hi < 0.25 { return paint(.rubber, part == 0 ? 0.24 : 0.32) }  // black leather and the plastic base
        if hi - lo < 0.12 { return paint(.metal, 0.5) }
        return paint(.plain, 0.3)
    }

    static let fork: Prop? = prop("gamst-fork") { c, part in
        func paint(_ m: Paint.Material, _ gloss: Float) -> UV { UV(m.rawValue, gloss) }
        // Stainless steel, and the peach wet with its syrup.
        return part == 0 ? paint(.metal, 0.62) : paint(.enamel, 0.72)
    }

    private static func prop(_ name: String, finish: (V, Int) -> UV) -> Prop? {
        guard let url = url(name), let data = try? Data(contentsOf: url), let model = try? RiggedModel(glb: data),
            model.names.count == 2, let texture = model.texture, let page = CastFigure.scaled(texture, to: 512)
        else { return nil }
        let albedo = CastFigure.albedo(model, texture)
        let finishes = model.positions.indices.map { finish(albedo[$0], min(1, max(0, model.joints[$0][0]))) }
        return Prop(model: model, page: page, finish: finishes, pivots: [model.position(0), model.position(1)])
    }

    // MARK: Sizes

    /// The chair, from the file's units to body heights: a little wider
    /// than his shoulders and shallow enough for his short thighs, the gas
    /// column cut down so that the cushion is at his knees, and the back
    /// drawn up past where Tripo's stops, to his ears, as his own chair's
    /// is in the broadcast. Heights in the file and where they go, in
    /// between straight: the casters and base, the column, the seat, the back.
    static let chairWidth: Float = 0.95, chairDepth: Float = 0.62
    static let chairHeights: [(file: Float, drawn: Float)] = [(0, 0), (0.1, 0.062), (0.25, 0.1), (0.5, 0.215), (1, 0.815)]

    /// The chair's arms, raised. Tripo left their pads level with the
    /// cushion; in the broadcast they are at the bottom of his belly,
    /// beside his hips, and his fists come down on them in "shotgun". Each
    /// pad goes up whole by `armLift` (body heights) on its post, which is
    /// drawn out between `armPost` (heights in the file); the cushion, the
    /// brackets under it and the back stay where they were.
    static let armLift: Float = 0.168
    static let armPost: (from: Float, to: Float) = (0.39, 0.455)

    /// How much of `armLift` a point of the file gets, and how fast that
    /// grows with its height in the file: all of it on the pads, none inside
    /// the cushion's width (the arms stand 0.2 out) or on the back.
    static func armShare(_ p: V) -> (share: Float, rate: Float) {
        func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
            let u = max(0, min(1, (x - a) / (b - a)))
            return u * u * (3 - 2 * u)
        }
        let out = smooth(0.19, 0.205, abs(p.z)) * smooth(-0.075, -0.055, p.x)
        guard out > 0 else { return (0, 0) }
        let span = armPost.to - armPost.from
        let u = (p.y - armPost.from) / span
        if u <= 0 { return (0, 0) }
        if u >= 1 { return (out, 0) }
        return (out * u, out / span)
    }

    /// A point of the chair where it is drawn, and how its normals scale.
    static func chairPoint(_ p: V) -> (V, V) {
        let knots = chairHeights
        var k = 0
        while k < knots.count - 2 && p.y > knots[k + 1].file { k += 1 }
        let a = knots[k], b = knots[k + 1]
        let slope = (b.drawn - a.drawn) / (b.file - a.file)
        let arm = armShare(p)
        let y = a.drawn + (p.y - a.file) * slope + armLift * arm.share
        let rise = slope + armLift * arm.rate
        return (V(p.x * chairDepth, y, p.z * chairWidth), V(1 / chairDepth, 1 / rise, 1 / chairWidth))
    }
    /// The cushion's top in body heights.
    static var seatTop: Float { chairPoint(V(0, 0.5, 0)).0.y }
    /// How far the seat's swivel is above the base's joint.
    static var seatRise: Float {
        guard let chair else { return 0 }
        return chairPoint(chair.pivots[1]).0.y - chairPoint(chair.pivots[0]).0.y
    }
    /// The fork, about as long as a real one in his hand. Tripo made the
    /// peach half as wide as the fork is long; it is drawn smaller, still
    /// half as big again as a real one, so that it can be seen.
    static let forkScale: Float = 0.16, peachScale: Float = 0.095

    // MARK: Pages and building

    /// Where each texture page is, after the rig's own (`paint`): the
    /// scooter, the two outfits, the chair, the fork, and last his green
    /// T-shirt (CastFigure.dress binds the last page).
    struct Pages {
        var scooter, korea, barcelona, chair, fork: Int?
        var images: [CGImage] = []

        init(from first: Int) {
            func add(_ image: CGImage?) -> Int? {
                guard let image else { return nil }
                images.append(image)
                return first + images.count - 1
            }
            scooter = add(GamstScooter.loaded?.page)
            korea = add(GamstWardrobe.outfit(.korea)?.page)
            barcelona = add(GamstWardrobe.outfit(.barcelona)?.page)
            chair = add(GamstWardrobe.chair?.page)
            fork = add(GamstWardrobe.fork?.page)
            if let main = CastFigure.whole(.gamst)?.page { images.append(main) }
        }
    }

    /// The chair, the fork and the cloud. Before CastFigure.dress, like the
    /// scooter, so that they are kept as it tidies the mesh.
    static func buildProps(_ mesh: inout Skin, _ pages: Pages) {
        if let chair, let page = pages.chair {
            build(&mesh, chair, page: page, bones: [Part.base, Part.seat]) { _, p in chairPoint(p) }
        }
        if let fork, let page = pages.fork {
            build(&mesh, fork, page: page, bones: [Part.fork, Part.peach]) { part, p in
                (p * (part == 0 ? forkScale : peachScale), V(1, 1, 1))
            }
        }
        // A cloud of round puffs, each a few lumps of smoke over one another
        // (thick enough to hide him as he changes), drawn at its bone's size.
        for (k, bone) in Part.puffs.enumerated() {
            let turn = ry(Float(k) * 1.3) * rz(Float(k) * 0.7)
            for (at, r) in puffLumps { mesh.volume(bone, .vapor, at: turn * at, radii: V(repeating: r)) }
        }
    }

    /// One puff of smoke at size 1, in body heights.
    static let puffLumps: [(V, Float)] = [
        (V(0, 0, 0), 0.1), (V(0.07, 0.02, 0.015), 0.07), (V(-0.06, 0.03, -0.02), 0.066),
        (V(0.012, 0.068, 0.018), 0.078), (V(-0.02, -0.045, 0.045), 0.052),
    ]

    /// A two-part prop's triangles on two bones, each about its joint.
    /// `shape` says where a point of the file is drawn, in body heights, and
    /// how its normal scales.
    private static func build(
        _ mesh: inout Skin, _ prop: Prop, page: Int, bones: [Bone], shape: (Int, V) -> (V, V)
    ) {
        let model = prop.model
        let sheet = mesh[page]
        var made = [Int: UInt32]()
        var bounds = bones.map { mesh.regions[$0.rawValue] }
        for t in stride(from: 0, to: model.indices.count - 2, by: 3) {
            for k in 0..<3 {
                let i = Int(model.indices[t + k])
                if let known = made[i] { mesh.indices.append(known); continue }
                let part = min(1, max(0, model.joints[i][0]))
                let (q, bend) = shape(part, model.positions[i])
                let pivot = shape(part, prop.pivots[part]).0
                let p = q - pivot
                let n = simd_normalize(model.normals[i] * bend)
                let uv = sheet.tex(model.uvs[i])
                let f = prop.finish[i]
                made[i] = UInt32(mesh.vertices.count)
                mesh.indices.append(UInt32(mesh.vertices.count))
                mesh.vertices.append(MeshPoint(
                    point: V4(p, Float(bones[part].rawValue)), normal: V4(n, 1), uv: V4(uv.x, uv.y, f.x, f.y)))
                bounds[part].add(p)
            }
        }
        for (k, bone) in bones.enumerated() { mesh.regions[bone.rawValue] = bounds[k] }
    }

    /// The other two outfits, each on its spare bones. After CastFigure.dress,
    /// which binds the green T-shirt to the body's own.
    static func bindOutfits(_ mesh: inout Skin, _ pages: Pages, rest: Skeleton) {
        for (outfit, page) in [(Outfit.korea, pages.korea), (.barcelona, pages.barcelona)] {
            guard let page, let bound = binding(outfit, rest: rest) else { continue }
            mesh.bindAlso(bound.whole.model, page: page, follow: bound.follow, place: bound.place,
                          finish: bound.whole.finish, onto: bound.onto)
        }
    }

    /// Whether he can be shown in an outfit.
    static func has(_ outfit: Outfit) -> Bool {
        switch outfit {
        case .riding: true
        case .korea, .barcelona: GamstWardrobe.outfit(outfit) != nil
        }
    }

    // MARK: Every frame

    /// What he has on, and how far each hand is clenched (`handL`, `handR`).
    struct Worn {
        var outfit: Outfit = .riding
        var clench = SIMD2<Float>.zero
    }

    /// The outfit he has on: its bones take the body's pose, its fingers
    /// close as far as each hand is clenched, and the others go out of
    /// sight (the body's own too, when it is not the green T-shirt).
    static func dress(_ sk: inout Skeleton, _ worn: Worn) {
        let wearing = has(worn.outfit) ? worn.outfit : .riding
        let aside = sk.origin(.trunk)
        for other in [Outfit.korea, .barcelona] where other != wearing {
            for bone in bones(other) { sk.hide(bone, at: aside) }
            for finger in fingers(other) { sk.hide(finger.bone, at: aside) }
        }
        guard wearing != .riding else { return }
        for (from, to) in zip(body, bones(wearing)) { sk.joints[to.rawValue] = sk.joints[from.rawValue] }
        let open = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
        for finger in fingers(wearing) {
            // The hand as it is drawn (scale and all); the finger turned in
            // its axes about where it turns.
            let h = sk.joints[finger.hand.rawValue]
            let m = Rotation(columns: (V(h.x.x, h.x.y, h.x.z), V(h.y.x, h.y.y, h.y.z), V(h.z.x, h.z.y, h.z.z)))
            let c = max(0, min(1, finger.hand == .handL ? worn.clench.x : worn.clench.y))
            let r = m * Rotation(simd_slerp(open, finger.fist, c))
            sk.joints[finger.bone.rawValue] = JointTransform(
                x: V4(r.columns.0, 0), y: V4(r.columns.1, 0), z: V4(r.columns.2, 0),
                origin: V4(h.position + m * finger.at, h.origin.w))
        }
        for bone in body { sk.hide(bone, at: aside) }
    }
}

extension Skin {
    /// Another whole model bound to the rig alongside the first (`bind`),
    /// each of its bones moved `onto` a spare one: the same placing, the
    /// spare bone's own bind frame. Pose the spare bones like the body's
    /// and it is drawn there; hide them and it is not.
    mutating func bindAlso(
        _ model: RiggedModel, page: Int, follow: [Bone?], place: [Bone: BoneOnModel], finish: [UV]?,
        onto: [Bone: Bone]
    ) {
        for (bone, on) in place { if let spare = onto[bone] { binds[spare.rawValue] = on.bind } }
        let sheet = self[page]
        let base = UInt32(vertices.count)
        for i in model.positions.indices {
            var share = [Bone: Float]()
            for k in 0..<4 where model.weights[i][k] > 0.001 {
                let joint = model.joints[i][k]
                guard joint < follow.count, let bone = follow[joint], place[bone] != nil, let spare = onto[bone]
                else { continue }
                share[spare, default: 0] += model.weights[i][k]
            }
            if share.isEmpty, let trunk = onto[.trunk] { share[trunk] = 1 }
            let top = share.sorted { $0.value > $1.value }.prefix(4)
            let total = top.reduce(0) { $0 + $1.value }
            var influence = Influence(weights: .zero)
            for (k, item) in top.enumerated() {
                influence.bones[k] = UInt32(item.key.rawValue)
                influence.weights[k] = item.value / max(1e-6, total)
            }
            let p = model.positions[i]
            for (bone, _) in top { regions[bone.rawValue].add(binds[bone.rawValue].local(p)) }
            let uv = sheet.tex(model.uvs[i])
            let material = finish?[i] ?? UV(-0.25, -1)
            vertices.append(MeshPoint(
                point: V4(p, Self.bound + Float(influences.count)), normal: V4(model.normals[i], 1),
                uv: V4(uv.x, uv.y, material.x, material.y)))
            influences.append(influence)
        }
        indices += model.indices.map { base + $0 }
    }
}
