import CoreGraphics
import Foundation
import LoopCore
import simd

/// The four-legged animals as whole models made in Tripo, each bound to the
/// rig they share (`Quadruped`), as the ginger kitten is (TabbyModel.swift):
/// the tuxedo and the Siamese, the corgi, the fox, the rabbit, the panda and
/// the raccoon. One file each, `Media/Cast/<actor>.glb`.
///
/// Each file was prepared once, outside the app, from Tripo's rigged model
/// (prep_quad.py, with a few measures for each animal): turned into our axes
/// and units (x ahead, y up, z to the near side, body heights), its head
/// turned to look ahead and its legs set square, as the rig stands them, and
/// every point weighted on our own bones by where it is (the vertebra bands,
/// neck, head, ears, tail links, the parts of each leg), each bone's bind
/// frame the one the rig gives it standing. Joints named `mark.*` carry no
/// weight: they are the places the rig is fitted to (`Fit`).
///
/// Nothing of Tripo's own animation is used: the rig moves the model, so each
/// animal walks, plants its paws and does its turns as before, with the props
/// of its turns made in code. Without the file, or with LILLOOP_CAST_MODEL=off
/// (all of them) or LILLOOP_CAST_MODEL_<ACTOR>=off (one, as
/// LILLOOP_CAST_MODEL_CORGI=off), the animal made in code is drawn instead.
enum QuadrupedFigure {
    struct Loaded {
        let model: RiggedModel
        /// Its colour texture.
        let page: CGImage
        let fit: Fit
        let follow: [Bone?]
        let place: [Bone: BoneOnModel]
    }

    static func loaded(_ actor: DesktopActor) -> Loaded? {
        // A character received with a code, on this one's body (GuestFigure).
        if let worn = GuestFigure.on(actor) { return guests.model(worn) { read($0, page: GuestFigure.page) } }
        return switch actor {
        case .tuxedo: tuxedo
        case .siamese: siamese
        case .corgi: corgi
        case .fox: fox
        case .rabbit: rabbit
        case .panda: panda
        case .raccoon: raccoon
        default: nil
        }
    }

    private static let tuxedo = load(.tuxedo)
    private static let siamese = load(.siamese)
    private static let corgi = load(.corgi)
    private static let fox = load(.fox)
    private static let rabbit = load(.rabbit)
    private static let panda = load(.panda)
    private static let raccoon = load(.raccoon)

    private static let guests = GuestFigure.Shelf<Loaded>()

    private static func load(_ actor: DesktopActor) -> Loaded? {
        let env = ProcessInfo.processInfo.environment
        guard env["LILLOOP_CAST_MODEL"] != "off", env["LILLOOP_CAST_MODEL_\(actor.rawValue.uppercased())"] != "off"
        else { return nil }
        let bundle =
            Bundle.main.url(forResource: "LilLoop_LoopArt", withExtension: "bundle").flatMap(Bundle.init(url:))
            ?? Bundle.module
        return bundle.url(forResource: actor.rawValue, withExtension: "glb", subdirectory: "Media/Cast")
            .flatMap { read($0) { $0 } }
    }

    private static func read(_ url: URL, page size: (CGImage) -> CGImage?) -> Loaded? {
        guard let data = try? Data(contentsOf: url), let model = try? RiggedModel(glb: data),
            let page = model.texture.flatMap(size)
        else { return nil }
        return fitted(model, page)
    }

    static func fitted(_ model: RiggedModel, _ page: CGImage) -> Loaded? {
        guard let fit = Fit(model) else { return nil }
        let follow = Self.follow(model), place = Self.place(model, follow)
        // Every bone the rig moves an animal by must have its part.
        for bone in [Bone.neck, .head, .armL, .armR, .elbowL, .elbowR, .wristL, .wristR, .handL, .handR,
                     .thighL, .thighR, .calfL, .calfR, .shinL, .shinR, .footL, .footR] where place[bone] == nil {
            return nil
        }
        return Loaded(model: model, page: page, fit: fit, follow: follow, place: place)
    }

    /// What the rig takes from a model, in body heights.
    struct Fit {
        /// The middle of the back between hip and shoulder (the rig's root
        /// at rest), the hip and shoulder joints on the midline, the head's
        /// pivot on the neck, the nose.
        var root, hip, shoulder, head, nose: V
        /// Where the trunk ends behind and in front, along the back.
        var back: (rear: Float, front: Float)
        /// The ends of the tail's twelve links along its middle, from where
        /// it leaves the rump, and how long it is. Empty without a tail the
        /// rig moves.
        var tail: [V], tailLength: Float
        /// Each leg's three lengths (upper, lower, to the paw's toe point),
        /// how far out from the midline each pair stands, the rest angle of
        /// each leg's last part from straight down, and how far ahead of
        /// its joint each pair's toes stand at rest (beyond the rig's own).
        var fore, hind: V
        var spread, ankles, toes: UV
        /// The toe points of the fore and hind paws, near side.
        var foreToe, hindToe: V
        /// The ear joints, near and far, if the ears move on their own.
        var earL, earR: V?
        /// The rabbit's scut, if it has one on a bone of its own.
        var puff: V?
        /// Half the trunk's width, its lowest point and the highest of all.
        var width, bottom, top: Float
        /// How deep the rump is under the hip joint, if measured: sitting,
        /// the rig keeps the joint that high (`Quadruped.Study.seat`).
        var seat: Float?
        /// Its steps against the animal made in code, and how far its body
        /// comes down walking against that one's, if fitted (`mark.gait`).
        var cadence, walkDrop: Float?
        /// How far its hind paws go toward the code animal's in a leap,
        /// from their stance, across and down, if fitted (`mark.flight`).
        var hindFlight: UV?
        /// The hind ankle's angle sitting, if fitted (`mark.hock`).
        var sitHock: Float?

        init?(_ model: RiggedModel) {
            func at(_ name: String) -> V? { model.joint(name).map(model.position) }
            guard let root = at("mark.root"), let hip = at("mark.hip"), let shoulder = at("mark.shoulder"),
                let head = at("head"), let nose = at("mark.nose"),
                let rear = at("mark.backRear"), let front = at("mark.backFront"),
                let spread = at("mark.spread"), let ankles = at("mark.ankles"), let toes = at("mark.toes"),
                let width = at("mark.width"), let bottom = at("mark.bottom"), let top = at("mark.top"),
                let arm = at("armL"), let elbow = at("elbowL"), let wrist = at("wristL"), let hand = at("handL"),
                let thigh = at("thighL"), let calf = at("calfL"), let shin = at("shinL"), let foot = at("footL")
            else { return nil }
            self.root = root; self.hip = hip; self.shoulder = shoulder; self.head = head; self.nose = nose
            back = (rear.x, front.x)
            if let end = at("tailEnd") {
                var line = [V]()
                for k in 0..<12 {
                    guard let p = at("tail\(k)") else { return nil }
                    line.append(p)
                }
                line.append(end)
                tail = line
                tailLength = zip(line, line.dropFirst()).reduce(0) { $0 + simd_distance($1.0, $1.1) }
            } else {
                tail = []; tailLength = 0
            }
            fore = V(simd_distance(arm, elbow), simd_distance(elbow, wrist), simd_distance(wrist, hand))
            hind = V(simd_distance(thigh, calf), simd_distance(calf, shin), simd_distance(shin, foot))
            self.spread = UV(spread.x, spread.y)
            self.ankles = UV(ankles.x, ankles.y)
            self.toes = UV(toes.x, toes.y)
            foreToe = hand; hindToe = foot
            let ears = (at("earL"), at("earR"))
            if let l = ears.0, let r = ears.1, simd_distance(l, head) > 0.001 { earL = l; earR = r }
            puff = at("mark.puff")
            self.width = width.z; self.bottom = bottom.y; self.top = top.y
            seat = at("mark.seat").map { $0.y }
            if let gait = at("mark.gait") { cadence = gait.x; walkDrop = gait.y }
            if let flight = at("mark.flight") { hindFlight = UV(flight.x, flight.y) }
            sitHock = at("mark.hock").map { $0.x }
        }

        /// A place on the model in the side photograph's fractions the rig
        /// measures this animal in (`Quadruped.Study`, its own size and
        /// aspect), the middle between hip and shoulder at 0.5 across.
        func study(_ p: V, _ s: Quadruped.Study) -> UV {
            UV(0.5 + (p.x - root.x) / (s.aspect * s.size), 1 - (p.y + 0.025) / s.size)
        }

        /// The tail's line for the rig, in the same fractions. A cat's tail
        /// is carried up from its line at rest (Quadruped.catTailLift), so a
        /// cat is given the model's let down by as much: at rest it stands
        /// as the model has it.
        func tailLine(_ s: Quadruped.Study, lift: Float) -> [UV] {
            guard let first = tail.first else { return [] }
            var at = study(first, s)
            var line = [at]
            for (a, b) in zip(tail, tail.dropFirst()) {
                at += turned(UV(b.x - a.x, b.y - a.y), lift) / UV(s.aspect * s.size, -s.size)
                line.append(at)
            }
            return line
        }
    }

    /// The rig's measures of an animal, fitted to its model: where its
    /// joints, back, paws and tail are, its own legs, and its ears where
    /// the model has them. Called last in each animal's `tune`.
    static func tune(_ actor: DesktopActor, _ s: inout Quadruped.Study) {
        guard let fit = loaded(actor)?.fit else { return }
        s.hip = fit.study(fit.hip, s); s.shoulder = fit.study(fit.shoulder, s); s.ear = fit.study(fit.head, s)
        // Only where the back begins and ends matters to a model: the
        // vertebrae are spaced along it.
        if let first = s.back.first?.0, let last = s.back.last?.0, last > first {
            let a = fit.study(V(fit.back.rear, 0, 0), s).x, b = fit.study(V(fit.back.front, 0, 0), s).x
            s.back = s.back.map { (a + ($0.0 - first) / (last - first) * (b - a), $0.1, $0.2) }
        }
        s.paws = (fit.study(fit.hindToe, s), fit.study(fit.foreToe, s))
        s.fore = fit.fore; s.hind = fit.hind
        s.spread = fit.spread; s.ankles = fit.ankles; s.toes = fit.toes
        // Standing, each knee where the model has it: the rig's own legs
        // straighten at rest, a model's are already as it stands.
        s.flex = .zero
        if let l = fit.earL, let r = fit.earR { s.modelEars = (l - fit.head, r - fit.head) }
        s.puff = fit.puff.map { fit.study($0, s) }
        s.tail = fit.tailLine(s, lift: actor.isCat ? Quadruped.catTailLift : 0)
        s.tailRoot = nil; s.tailGrowth = 1
        // A kitten's or a cub's rump is deep under its hip joint: sitting on
        // it, the joint stays higher than the rig keeps its own animal's.
        if let seat = fit.seat { s.seat = seat }
        // A young animal's legs are long for its hips: stepping back under
        // them, its heels come up before its knees reach the floor.
        s.kneeFloor = 0.03
        s.cadence = fit.cadence; s.walkDrop = fit.walkDrop
        s.hindFlight = fit.hindFlight
        s.sitHock = fit.sitHock
    }

    /// Our bone for each joint of its skin; the marks follow none.
    static func follow(_ model: RiggedModel) -> [Bone?] {
        let named = Dictionary(uniqueKeysWithValues: Bone.allCases.map { ("\($0)", $0) })
        return model.names.map { named[$0] }
    }

    /// Where each of our bones is on the model, as it was bound.
    static func place(_ model: RiggedModel, _ follow: [Bone?]) -> [Bone: BoneOnModel] {
        var place = [Bone: BoneOnModel]()
        for (joint, bone) in follow.enumerated() {
            guard let bone else { continue }
            let m = model.bound[joint]
            func axis(_ c: V4) -> V { simd_normalize(V(c.x, c.y, c.z)) }
            place[bone] = BoneOnModel(
                anchor: V(m.columns.3.x, m.columns.3.y, m.columns.3.z),
                frame: Rotation(columns: (axis(m.columns.0), axis(m.columns.1), axis(m.columns.2))))
        }
        return place
    }

    /// The whole model on the rig, its texture the page `page`.
    static func bind(_ mesh: inout Skin, _ figure: Loaded, page: Int) {
        mesh.bind(figure.model, page: page, follow: figure.follow, place: figure.place)
    }

    /// The tip of the model's nose in the head's own axes, for what a turn
    /// holds in the mouth or puts to the nose.
    static func nose(_ actor: DesktopActor) -> V? {
        loaded(actor).map { $0.fit.nose - $0.fit.head }
    }

    /// Where the model holds things in its mouth, in the head's own axes:
    /// just behind and under the tip of its nose, as the tabby's lips.
    static func lips(_ actor: DesktopActor) -> V? {
        nose(actor).map { $0 + V(-0.022, -0.03, 0) }
    }

    /// The points of a bound model by the bone each mostly follows, in that
    /// bone's own axes: what a code-made body records of its parts (its
    /// points carry their bone), for one made whole.
    static func points(_ mesh: Skin) -> [Bone: [V]] {
        var all = [Bone: [V]]()
        for v in mesh.vertices where v.point.w >= Skin.bound {
            let influence = mesh.influences[Int(v.point.w - Skin.bound)]
            guard influence.weights.x > 0.5, let bone = Bone(rawValue: Int(influence.bones.x)) else { continue }
            all[bone, default: []].append(mesh.binds[bone.rawValue].local(V(v.point.x, v.point.y, v.point.z)))
        }
        return all
    }
}
