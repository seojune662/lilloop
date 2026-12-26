import CoreGraphics
import Foundation
import LoopCore
import simd

/// The six birds as whole models made in Tripo (Media/Cast/<actor>.glb),
/// bound to the rig they share (Avian.swift).
///
/// Each file was prepared once, outside the app, from Tripo's rigged model:
/// turned into our axes and units (x ahead, y up, z to the near side, body
/// heights, the ground at y = 0, the rig's hip pivot at x = -0.038), its
/// head turned to look ahead (found from the head's own mirror symmetry),
/// and every point weighted on our own bones (trunk, neck, head, the three
/// parts of each leg, and the wings), Tripo's own weights used only to tell
/// the parts apart. Joints named `mark.*` carry no weight: they are the
/// places the rig is fitted to (`Fit`).
///
/// Wings come two ways. Where Tripo parted them from the body (the
/// penguin's flippers, the chick's stubs) those points hang on one bone at
/// the shoulder; the chick's file also keeps a copy of its open-shelled
/// wings on the body, a little inside, for where a wing lifts away. Where
/// the wing is part of the body (owl, mallard, macaw, puffin) it stays
/// folded there, and the file carries a spread wing made apart, feather by
/// feather: secondaries on the arm, primaries fanned from the hand (an
/// owl's fingered, a duck's and a puffin's pointed, a macaw's long), the
/// coverts over their bases, both faces painted from the species' own wing
/// on a row below the texture. While it is out, a copy of the flank over
/// the folded wing, painted with the plumage round it, covers the folded
/// one (`flank`).
///
/// Each bone is bound where the bird's own rig and turns put it at rest
/// (`bind`), so the bird stands exactly as it was made and every turn moves
/// it from there. The props of the turns are still the ones made in code.
///
/// LILLOOP_CAST_MODEL=off draws every bird made in code, and
/// LILLOOP_CAST_MODEL_<ACTOR>=off one of them (LILLOOP_CAST_MODEL_OWL=off).
/// A missing or unreadable file draws that bird made in code as before.
enum BirdFigure {
    static let birds: [DesktopActor] = [.penguin, .chick, .mallard, .owl, .parrot, .puffin]

    struct Loaded: @unchecked Sendable {
        let model: RiggedModel
        let fit: Fit
        /// Whether its upper neck is a link of its own (`nape`).
        let nape: Bool
        let page: CGImage
    }

    private final class Shelf: @unchecked Sendable {
        let lock = NSLock()
        var loaded: [DesktopActor: Loaded?] = [:]
    }
    private static let shelf = Shelf()

    /// Whether the whole model is wanted for this bird at all.
    static func wanted(_ actor: DesktopActor) -> Bool {
        let env = ProcessInfo.processInfo.environment
        guard birds.contains(actor), env["LILLOOP_CAST_MODEL"]?.lowercased() != "off" else { return false }
        return env["LILLOOP_CAST_MODEL_\(actor.rawValue.uppercased())"]?.lowercased() != "off"
    }

    /// The bird's model and what the rig takes from it, or nil to draw the
    /// bird made in code.
    static func loaded(_ actor: DesktopActor) -> Loaded? {
        // A character received with a code, on this one's body (GuestFigure).
        if let worn = GuestFigure.on(actor) { return guests.model(worn) { read($0, page: GuestFigure.page) } }
        guard wanted(actor) else { return nil }
        shelf.lock.lock()
        defer { shelf.lock.unlock() }
        if let known = shelf.loaded[actor] { return known }
        let found = read(actor)
        shelf.loaded[actor] = found
        return found
    }

    private static let guests = GuestFigure.Shelf<Loaded>()

    private static func read(_ actor: DesktopActor) -> Loaded? {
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
        // Every weight on a bone this binder places.
        for j in model.names where Bone(named: j) == nil && !j.hasPrefix("mark.") { return nil }
        return Loaded(model: model, fit: fit, nape: model.names.contains("\(nape)"), page: page)
    }

    /// The model's colour texture: the first page of the bird's body.
    static func page(_ actor: DesktopActor) -> CGImage? { loaded(actor)?.page }

    /// Whether this bird is drawn as its whole model.
    static func active(_ actor: DesktopActor) -> Bool { loaded(actor) != nil }

    /// Landmarks of a prepared model, in body heights.
    struct Fit {
        /// The rig's hip pivot, the base of the neck, the head's pivot, the
        /// middle of the skull and the tip of the bill.
        var hip, shoulder, head, skull, bill: V
        /// Each leg's heel (top of the bare shank), ankle (where the toes
        /// begin, as high as the rig keeps it over the floor) and the
        /// front of its toes; near (L) and far (R).
        var kneeL, kneeR, ankleL, ankleR, toeL, toeR: V
        /// The rig's leg length (thigh 0.65 of it, shank 0.56).
        var legs: Float
        var top, front, back, width, bottom: Float
        /// Each folded wing: where it hinges on the shoulder, its wrist (the
        /// bend at its front) and the tips of its primaries; near and far.
        /// Nil for a model whose wings are not parted from its body.
        var wingL, wingR: Wing?
        /// For wings that are part of the body: the spread wing made apart
        /// (span, where its hand begins as a part of the span, chord).
        var sheet: V?
        /// The middle of the folded wing's place on the flank, which the
        /// cover over it is drawn in toward to hide it (`flank`).
        var cover: V?

        struct Wing {
            var root, wrist, tip: V
        }

        init?(_ model: RiggedModel) {
            func at(_ name: String) -> V? { model.joint(name).map(model.position) }
            guard let hip = at("mark.hip"), let shoulder = at("mark.shoulder"), let head = at("mark.head"),
                let skull = at("mark.skull"), let bill = at("mark.bill"),
                let kneeL = at("mark.kneeL"), let kneeR = at("mark.kneeR"),
                let ankleL = at("mark.ankleL"), let ankleR = at("mark.ankleR"),
                let toeL = at("mark.toeL"), let toeR = at("mark.toeR"), let legs = at("mark.legs"),
                let top = at("mark.top"), let front = at("mark.front"), let back = at("mark.back"),
                let width = at("mark.width"), let bottom = at("mark.bottom")
            else { return nil }
            self.hip = hip; self.shoulder = shoulder; self.head = head; self.skull = skull; self.bill = bill
            self.kneeL = kneeL; self.kneeR = kneeR; self.ankleL = ankleL; self.ankleR = ankleR
            self.toeL = toeL; self.toeR = toeR
            self.legs = legs.x
            self.top = top.y; self.front = front.x; self.back = back.x; self.width = width.z; self.bottom = bottom.y
            func wing(_ s: String) -> Wing? {
                guard let root = at("mark.wingRoot\(s)"), let wrist = at("mark.wrist\(s)"), let tip = at("mark.wingTip\(s)")
                else { return nil }
                return Wing(root: root, wrist: wrist, tip: tip)
            }
            wingL = wing("L"); wingR = wing("R")
            sheet = at("mark.sheet")
            cover = at("mark.coverL")
        }
    }

    // MARK: Fitting the rig

    /// The rig's study set to the model: the hip pivot, the base of the
    /// neck, the head and the legs where the model has them, and the bill
    /// the rig aims at things with.
    static func tune(_ actor: DesktopActor, _ s: inout Avian.Study) {
        guard let fit = loaded(actor)?.fit else { return }
        s.height = 0.69
        s.aspect = 1
        let ratio = s.ratio
        let hip = UV(0.5, 1 - (fit.hip.y + 0.01) / s.height)
        func study(_ p: V) -> UV { hip + UV(p.x - fit.hip.x, p.y - fit.hip.y) / ratio }
        s.hip = hip
        s.shoulder = study(fit.shoulder)
        s.head = study(fit.head)
        s.leg = UV(hip.x, hip.y + fit.legs / s.height)
        s.toes = study(fit.toeL)
        s.bill = UV(fit.bill.x - fit.head.x, fit.bill.y - fit.head.y)
    }

    // MARK: Binding

    /// The motion the bird is bound in: standing still, looking ahead.
    static var rest: LiveMotion {
        var m = LiveMotion()
        m.seconds = 0
        m.alert = 1
        return m
    }

    /// The bones the model is weighted on that its rig and turns place.
    private static let posed: [Bone] = [.trunk, .neck, .head, .thighL, .thighR, .calfL, .calfR, .footL, .footR]
    /// The two parts of each wing, placed here (`wing`), on bones no bird
    /// uses otherwise: the arm from the shoulder to the wrist, the hand
    /// from the wrist to the tips of the primaries.
    static let arm: [Bone] = [.elbowL, .elbowR], hand: [Bone] = [.wristL, .wristR]
    /// The cover over each folded wing, on another bone no bird uses.
    static let flank: [Bone] = [.handL, .handR]
    /// The owl's upper neck, a link of its own so a head turned past a half
    /// turn wrings three joins a third each, not two by half (`shareTwist`);
    /// on the pelvis slot, which birds do not use.
    static let nape: Bone = .pelvis

    /// The model on the rig as `performer` stands at rest (see `rest`).
    static func bind(_ mesh: inout Skin, actor: DesktopActor, page: Int, rest sk: Skeleton) {
        guard let loaded = loaded(actor) else { return }
        let model = loaded.model
        // The rig's own axes for a bone at rest, kept in the body's upright
        // plane: a glance or a cock of the head at that moment is not made
        // part of the bird.
        func rest(_ bone: Bone) -> Rest {
            let m = sk.basis(bone)
            return Rest(
                origin: sk.origin(bone), rot: rz(atan2(m.columns.0.y, m.columns.0.x)),
                scale: V(simd_length(m.columns.0), simd_length(m.columns.1), simd_length(m.columns.2)))
        }
        var frames = [Bone: BindFrame]()
        for bone in posed {
            let r = rest(bone)
            guard r.scale.x > 1e-4, r.scale.y > 1e-4, r.scale.z > 1e-4 else { continue }
            frames[bone] = frame(at: r.origin, rot: r.rot, scale: r.scale)
        }
        if loaded.nape { frames[nape] = frames[.neck] }
        for side in 0..<2 {
            // The wings' bones as the model has them: at the shoulder and
            // the wrist, in the model's own axes (`wing`).
            guard let wing = side == 0 ? loaded.fit.wingL : loaded.fit.wingR else { continue }
            frames[arm[side]] = frame(at: wing.root, rot: eye3, scale: V(repeating: 1))
            frames[hand[side]] = frame(at: wing.wrist, rot: eye3, scale: V(repeating: 1))
            if let cover = loaded.fit.cover {
                frames[flank[side]] = frame(at: cover, rot: eye3, scale: V(repeating: 1))
            }
        }
        rests.lock.lock()
        rests.bones[GuestFigure.mark(actor)] =
            Dictionary(uniqueKeysWithValues: [Bone.trunk, .head, .footL, .footR].map { ($0, rest($0)) })
        rests.lock.unlock()
        bindWhole(&mesh, model, page: page, frames: frames, gain: exposure(actor))
    }

    /// How much brighter than its texture each model is drawn, so it is
    /// about as bright as the same bird made in code. Tripo's owl, penguin
    /// and puffin came out darker (the mean light of the standing figure,
    /// BirdModelLookTests `measure`: 0.28 against 0.41, 0.28 against 0.40,
    /// 0.31 against 0.44); the others were close.
    ///
    /// A received character's texture is drawn as it is.
    static func exposure(_ actor: DesktopActor) -> Float {
        guard GuestFigure.on(actor) == nil else { return 1 }
        return switch actor {
        case .owl: 1.48
        case .penguin: 1.45
        case .puffin: 1.46
        case .chick: 1.05
        case .mallard: 1.03
        default: 1
        }
    }

    /// Rows that take a point on the model into a bone's own axes, for a
    /// bone at `at` with axes `rot` stretched by `scale`.
    private static func frame(at o: V, rot r: Rotation, scale: V) -> BindFrame {
        let x = r.columns.0 / scale.x, y = r.columns.1 / scale.y, z = r.columns.2 / scale.z
        return BindFrame(
            x: V4(x, -simd_dot(x, o)), y: V4(y, -simd_dot(y, o)), z: V4(z, -simd_dot(z, o)))
    }

    /// `Skin.bind` with each bone's frame given whole (it may be stretched
    /// along any of its axes, as the rig's bones at rest are).
    private static func bindWhole(
        _ mesh: inout Skin, _ model: RiggedModel, page: Int, frames: [Bone: BindFrame], gain: Float
    ) {
        precondition(mesh.influences.isEmpty, "one bound model per body")
        for (bone, f) in frames { mesh.binds[bone.rawValue] = f }
        let follow = model.names.map { Bone(named: $0) }
        let sheet = mesh[page]
        let base = UInt32(mesh.vertices.count)
        for i in model.positions.indices {
            var share = [Bone: Float]()
            for k in 0..<4 where model.weights[i][k] > 0.001 {
                let joint = model.joints[i][k]
                guard joint < follow.count, let bone = follow[joint], frames[bone] != nil else { continue }
                share[bone, default: 0] += model.weights[i][k]
            }
            if share.isEmpty { share[.trunk] = 1 }
            let top = share.sorted { $0.value > $1.value }.prefix(4)
            let total = top.reduce(0) { $0 + $1.value }
            var influence = Influence(weights: .zero)
            for (k, item) in top.enumerated() {
                influence.bones[k] = UInt32(item.key.rawValue)
                influence.weights[k] = item.value / total
            }
            let p = model.positions[i]
            for (bone, _) in top { mesh.regions[bone.rawValue].add(mesh.binds[bone.rawValue].local(p)) }
            let uv = sheet.tex(model.uvs[i])
            mesh.vertices.append(MeshPoint(
                point: V4(p, Skin.bound + Float(mesh.influences.count)), normal: V4(model.normals[i], gain),
                uv: V4(uv.x, uv.y, -0.25, -1)))
            mesh.influences.append(influence)
        }
        mesh.indices += model.indices.map { base + $0 }
    }

    // MARK: Wings

    /// How one wing is held: from folded as the bird was made (0) to spread
    /// (1); in the beat, from the bottom of the downstroke (-1) to the top
    /// of the upstroke (1); and how far the hand is folded back at the
    /// wrist (0 straight out, 1 folded).
    struct WingHold {
        var open: Float = 0
        var raise: Float = 0
        var fold: Float = 0
        /// Swung forward with its upper face turned to the front, as an
        /// owl holds its wings round itself like a shield (0 not at all).
        var forward: Float = 0
    }

    /// Where the trunk and the head were when the model was bound (`bind`):
    /// every place on the model is carried from there to where they now are.
    private struct Rest {
        let origin: V, rot: Rotation, scale: V
        /// A point on the model in the bone's own axes.
        func local(_ p: V) -> V { (rot.transpose * (p - origin)) / scale }
    }
    private final class Rests: @unchecked Sendable {
        let lock = NSLock()
        /// By whose model it is (GuestFigure.mark).
        var bones: [String: [Bone: Rest]] = [:]
    }
    private static let rests = Rests()

    private static func rest(_ actor: DesktopActor, _ bone: Bone = .trunk) -> Rest? {
        rests.lock.lock()
        defer { rests.lock.unlock() }
        return rests.bones[GuestFigure.mark(actor)]?[bone]
    }

    /// The top of the model's head in the head bone's own axes, for a turn
    /// that puts something on it; nil for a bird made in code (or not yet
    /// bound).
    static func crown(_ actor: DesktopActor) -> V? {
        guard let fit = loaded(actor)?.fit else { return nil }
        return rest(actor, .head)?.local(V(fit.skull.x, fit.top, 0))
    }

    /// How high the underside of the model's body is when it stands, for a
    /// turn that sits it down on the ground; nil for a bird made in code.
    static func belly(_ actor: DesktopActor) -> Float? { loaded(actor)?.fit.bottom }

    /// Feet on the ground stay above it. The rig keeps the ankles off the
    /// floor for the feet it made; the model's own feet are longer, and a
    /// foot turned toes-down in a sit would go through. Each foot is turned
    /// about its ankle, as little as it takes, until its toes are clear.
    static func clearFeet(_ sk: inout Skeleton, actor: DesktopActor) {
        guard let fit = loaded(actor)?.fit else { return }
        // Toes standing flat may brush the floor; only those through it move.
        let floor: Float = 0, through: Float = -0.003
        for (bone, ankle, toe) in [(Bone.footL, fit.ankleL, fit.toeL), (.footR, fit.ankleR, fit.toeR)] {
            guard let rest = rest(actor, bone) else { continue }
            let at = sk.origin(bone), basis = sk.basis(bone)
            // The toes and the back of the foot, ahead of and behind the ankle.
            var worst: (d: V, y: Float)?
            for p in [toe, ankle + (ankle - toe) * 0.25] {
                let d = basis * rest.local(p)
                if at.y + d.y < through, worst.map({ at.y + d.y < $0.y }) ?? true { worst = (d, at.y + d.y) }
            }
            guard let (d, _) = worst, at.y > floor else { continue }
            let length = simd_length(d)
            guard length > 1e-4 else { continue }
            let flat = V(d.x, 0, d.z)
            let reach = max(-length, floor - at.y)
            let across = sqrt(max(0, length * length - reach * reach))
            let to = (simd_length(flat) > 1e-5 ? simd_normalize(flat) : V(1, 0, 0)) * across + V(0, reach, 0)
            let turn = Rotation(simd_quatf(from: simd_normalize(d), to: simd_normalize(to)))
            let stretch = V(simd_length(basis.columns.0), simd_length(basis.columns.1), simd_length(basis.columns.2))
            sk.put(bone, at: at, rot: turn * sk.turn(bone), scale: stretch)
        }
    }

    /// Puts one wing of the model where `hold` has it, on the trunk as it
    /// now is. Called last, after the rig and the bird's turns.
    ///
    /// A wing Tripo parted from the body (the penguin's flippers, the
    /// chick's stubs) swings on its shoulder: lifted out from the side and
    /// up in the beat. A wing that is part of the body stays folded on it,
    /// and the spread wing grows from under it as the rig's own spread wing
    /// does: swung out from along the flank to straight out from the
    /// shoulder, its outer face up, beating about the body's long axis,
    /// the hand sweeping back on the upstroke. While it is out, the cover
    /// over the folded wing on the flank comes out over it.
    static func wing(_ sk: inout Skeleton, actor: DesktopActor, side: Int, hold: WingHold) {
        guard let fit = loaded(actor)?.fit, let w = side == 0 ? fit.wingL : fit.wingR else { return }
        let arm = Self.arm[side], hand = Self.hand[side], flank = Self.flank[side]
        guard let rest = rest(actor) else {
            // Not bound yet (the bird being posed to bind it): out of sight.
            sk.hide(arm)
            sk.hide(hand)
            sk.hide(flank)
            return
        }
        let basis = sk.basis(.trunk), now = sk.turn(.trunk)
        let stretch = V(simd_length(basis.columns.0), simd_length(basis.columns.1), simd_length(basis.columns.2))
        let k = simd_reduce_add(stretch / rest.scale) / 3
        let toNow = now * rest.rot.transpose
        func place(_ p: V) -> V { sk.origin(.trunk) + basis * rest.local(p) }
        let m: Float = side == 0 ? 1 : -1
        let open = sat(hold.open), raise = max(-1, min(1, hold.raise))
        let root = place(w.root)

        guard fit.sheet != nil else {
            // Hinged at the shoulder: swung out from the side, then lifted.
            let lift = open * mixf(0.3, 1.25, 0.5 + 0.5 * raise)
            let out = open * (actor == .penguin ? 0.25 : 0.55)
            let back: Float = actor == .penguin ? -0.35 * open * (0.5 + 0.5 * raise) : 0
            sk.put(arm, at: root, rot: toNow * rx(-m * lift) * ry(m * out) * rz(back), scale: k)
            sk.hide(hand, at: root)
            return
        }
        guard open > 0.015 else {
            sk.hide(arm, at: root)
            sk.hide(hand, at: root)
            sk.hide(flank, at: root)
            return
        }
        let e = ease(open)
        // The cover: the flank as it is now (every point carried as the
        // trunk carries it), drawn in toward the folded wing's middle by a
        // tenth while the wing is closed, so it lies inside the body, and
        // out over the folded wing as soon as the spread one starts to show.
        if let middle = fit.cover {
            let carry = basis * Rotation(diagonal: V(repeating: 1) / rest.scale) * rest.rot.transpose
            let out = mixf(0.9, 1, ease(open / 0.12))
            sk.set(flank, place(middle), rot: carry * out, scale: V(repeating: 1), gain: sk.brightness(.trunk))
        }
        // Forward like a shield: swung ahead and turned on its own length
        // so the upper face looks to the front, held up enough that the
        // model's long wings stay off the ground.
        let ahead = sat(hold.forward)
        let free = mixf(-0.6, 1.0, 0.5 + 0.5 * raise)
        let beat = mixf(free, max(free, -0.1), ahead)
        let sweep = 0.10 + 0.22 * max(0, raise) + 0.5 * sat(hold.fold)
        let spread = rx(-m * beat) * ry(-m * sweep + m * 0.55 * ahead) * rz(-1.2 * ahead)
        // Closed: raised over the back and swept back, as a bird lifts its
        // wings to open them, not lying along the flank.
        let folded = rx(-m * 1.45) * ry(-m * 0.6)
        let turn = Rotation(simd_slerp(simd_quatf(folded), simd_quatf(spread), e))
        let size = V(mixf(0.55, 1, e), 1, mixf(0.3, 1, e)) * k
        let armRot = toNow * turn
        sk.put(arm, at: root, rot: armRot, scale: size)
        let wrist = root + armRot * ((w.wrist - w.root) * size)
        // The hand unfolds at the wrist as the wing opens.
        let fold = max(sat(hold.fold), 1 - e)
        let bend = ry(-m * (0.12 + 0.45 * max(0, raise) + 1.3 * fold)) * rx(-m * 0.22 * raise)
        sk.put(hand, at: wrist, rot: armRot * bend, scale: size)
    }

    /// The wings as the rig left them on `wingL` and `wingR` (its own beat:
    /// a size from `folded` to 1 spread, an angle in the body's plane),
    /// read back as a hold for the model's wings.
    /// A head turned far round on its neck (an owl's) wrings the skin where
    /// the head's points meet the neck's. Half the turn is given to the
    /// neck, so each join takes half. `turn`, when the bird's turns know it,
    /// is how far round the head is (it may be past a half turn); otherwise
    /// it is read from the head's axes, and near a half turn, where the way
    /// round is about to flip, the share fades out again.
    static func shareTwist(_ sk: inout Skeleton, turn: Float? = nil, nape: Bool = false) {
        let neck = sk.turn(.neck), basis = sk.basis(.neck)
        let stretch = V(simd_length(basis.columns.0), simd_length(basis.columns.1), simd_length(basis.columns.2))
        let twist: Float, share: Float
        if let turn {
            twist = turn
            share = nape ? 1 / 3 : 0.5
        } else {
            var q = simd_quatf(neck.transpose * sk.turn(.head))
            if q.real < 0 { q = -q }
            twist = 2 * atan2(q.imag.y, q.real)
            share = 0.5 * (1 - ease((abs(twist) - 2.85) / 0.29))
        }
        if nape {
            // The upper link takes two shares, the lower one; the head the rest.
            sk.set(Self.nape, sk.origin(.neck), rot: neck * ry(2 * twist * share), scale: stretch,
                gain: sk.brightness(.neck))
        }
        guard abs(twist * share) > 0.01 else { return }
        sk.put(.neck, at: sk.origin(.neck), rot: neck * ry(twist * share), scale: stretch)
    }

    /// The rig shows a little of its spread wings in a walk or a wobble;
    /// below `from` the model's wings stay folded.
    static func heldByRig(_ sk: Skeleton, side: Int, folded: Float = 0.06, from: Float = 0) -> WingHold {
        let bone: Bone = side == 0 ? .wingL : .wingR
        let m = sk.basis(bone)
        let size = simd_length(m.columns.0)
        let shown = sat((size - folded) / (1 - folded))
        let open = sat((shown - from) / (1 - from))
        let span = -simd_normalize(m.columns.0)
        var hold = WingHold(open: open)
        if abs(span.z) > 0.6 {
            // Held out to the side: how high its tip is, and whether it is
            // swung well ahead of the shoulder (a shield).
            hold.raise = max(-1, min(1, span.y * 1.6))
            hold.forward = sat((span.x - 0.15) / 0.2)
        } else {
            let angle = atan2(m.columns.0.y, m.columns.0.x) - 0.13
            let stroke = ((1.3 - angle) / max(0.08, shown) - 0.795) / 0.768
            hold.raise = max(-1, min(1, stroke))
        }
        return hold
    }

    /// The last thing done to a bird drawn as its whole model, on every
    /// frame: its wings, as the rig and its turns have them. `twist` is how
    /// far round its head is turned, for a bird whose turns know it (the
    /// owl's swivel goes past a half turn).
    static func finish(
        _ sk: inout Skeleton, _ m: LiveMotion, actor: DesktopActor, holds: [WingHold]? = nil, twist: Float? = nil
    ) {
        guard let loaded = loaded(actor) else { return }
        shareTwist(&sk, turn: twist, nape: loaded.nape)
        clearFeet(&sk, actor: actor)
        for side in 0..<2 {
            let hold = holds?[side]
                ?? (actor == .penguin
                    ? heldByRig(sk, side: side, folded: 0.82) : heldByRig(sk, side: side, folded: 0.06, from: 0.3))
            wing(&sk, actor: actor, side: side, hold: hold)
        }
    }
}

extension Bone {
    /// The bone a prepared model names for one of its joints.
    init?(named name: String) {
        guard let bone = Bone.allCases.first(where: { "\($0)" == name }) else { return nil }
        self = bone
    }
}
