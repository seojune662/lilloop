import CoreGraphics
import Foundation
import ImageIO
import LoopCore
import simd

/// The soccer player as one whole model made in Tripo (Media/Soccer/Body.glb),
/// bound to the rig the player built in code used: an original young
/// player, not anyone in particular, in a plain red shirt, black shorts
/// and red socks with no marks on them.
///
/// The file is Tripo's rigged model as it came (Mixamo joint names, facing
/// +x, one body height tall), only decoded. Its joints set the rig's
/// shoulders, head and arms (`Fit`, `tune`); its legs and boots are fitted
/// to the rig's, which the simulation plays for. Each of its joints follows
/// one of our bones (`follow`, `place`). Nothing
/// of Tripo's animation is used: the rig moves it as it moved the player
/// made in code, with the same captured gait and the same turns.
///
/// Every kit is painted on its texture (`page`): Media/Soccer/Layout.bin
/// says, for each texel, what it is (skin, shirt, sleeve, collar, cuff,
/// shorts, sock, hair or left alone) and where it is on the body, in the
/// axes the kit's own pages are painted for. The texture's own light and
/// folds are kept under the kit's colours, patterns and numbers. The
/// layout is made from the model by Scripts/SoccerModel; a new model needs
/// a new one. Hair other than its own is reshaped from it (`styled`).
///
/// LILLOOP_SOCCER_MODEL names another file to use, or "off" for the player
/// made in code. LILLOOP_SOCCER_REGIONS=1 paints each region flat, and
/// LILLOOP_SOCCER_DUMP=<folder> writes each kit's pages there.
/// LILLOOP_SOCCER_FINGERS=old keeps each hand one stiff piece, fingers and
/// all; LILLOOP_SOCCER_STRAYS=keep, the weights that tie other skin to a hand.
enum SoccerModel {
    private static let bundle =
        Bundle.main.url(forResource: "LilLoop_LoopArt", withExtension: "bundle").flatMap(Bundle.init(url:)) ?? Bundle.module
    private static let environment = ProcessInfo.processInfo.environment

    /// The file as it is read, before anything is done to it.
    static let raw: RiggedModel? = {
        let choice = environment["LILLOOP_SOCCER_MODEL"]
        guard choice != "off" else { return nil }
        let url = choice.map(URL.init(fileURLWithPath:))
            ?? bundle.url(forResource: "Body", withExtension: "glb", subdirectory: "Media/Soccer")
        guard let url, let data = try? Data(contentsOf: url), let model = try? RiggedModel(glb: data),
            model.texture != nil, Fit(model) != nil
        else { return nil }
        return model
    }()

    static let shared: RiggedModel? = raw.map { model in
        // The sleeves go with the arms and the hands hang loose, as on
        // every Mixamo model on our rig (MixamoBinding); its far thigh lets
        // go of the hand that Tripo's weights tied a patch of it to.
        let own = environment["LILLOOP_SOCCER_STRAYS"] == "keep" ? model : MixamoBinding.ownHands(model)
        return MixamoBinding.relaxed(MixamoBinding.shouldered(own))
    }

    static let fit: Fit? = shared.flatMap(Fit.init)

    /// What the rig takes from the model, in body heights.
    struct Fit {
        /// Height of the hip joints above the soles.
        var hip: Float
        /// Shoulder joints and the head's pivot above the hip joints, and
        /// how far out each shoulder is from the middle.
        var shoulder, head, span: Float
        /// Upper arm and forearm; thigh and shin.
        var arm, leg: UV

        init?(_ model: RiggedModel) {
            func at(_ name: String) -> V? { model.joint("mixamorig:" + name).map(model.position) }
            guard let hipL = at("RightUpLeg"), let hipR = at("LeftUpLeg"), let pivot = at("Head"),
                let armL = at("RightArm"), let armR = at("LeftArm"), let elbowL = at("RightForeArm"),
                let elbowR = at("LeftForeArm"), let wristL = at("RightHand"), let wristR = at("LeftHand"),
                let kneeL = at("RightLeg"), let kneeR = at("LeftLeg"), let ankleL = at("RightFoot"),
                let ankleR = at("LeftFoot")
            else { return nil }
            let low = model.positions.reduce(Float.infinity) { min($0, $1.y) }
            let mid = (hipL + hipR) / 2, shoulders = (armL + armR) / 2
            hip = mid.y - low
            shoulder = simd_length(UV(shoulders.x - mid.x, shoulders.y - mid.y))
            head = pivot.y - mid.y
            span = abs(armL.z - armR.z) / 2
            func both(_ a: V, _ b: V, _ c: V, _ d: V) -> Float { (simd_distance(a, b) + simd_distance(c, d)) / 2 }
            arm = UV(both(armL, elbowL, armR, elbowR), both(elbowL, wristL, elbowR, wristR))
            leg = UV(both(hipL, kneeL, hipR, kneeR), both(kneeL, ankleL, kneeR, ankleR))
        }
    }

    /// How far the boots made in code stand their ankles over their soles.
    static let soleDepth: Float = 0.063

    /// The rig's landmarks where the model has them: the shoulders and
    /// head at the model's heights over the hips the rig had, and arms as
    /// long as its own. The legs and ankles keep the rig's, since the
    /// simulation plants each boot and traps the ball for them
    /// (MotorControl), and split the leg as the model's do: its thighs and
    /// shins are drawn out to them by a few percent, and its boots ride a
    /// little higher (`place`).
    static func tune(_ s: inout Biped.Study) {
        guard let fit else { return }
        let made = (s.knee.y - s.hip.y + 0.006) + (s.heel.y - s.knee.y + 0.007)
        let leg = fit.leg * (made / (fit.leg.x + fit.leg.y))
        s.shoulder.y = s.hip.y - fit.shoulder
        s.head.y = s.hip.y - fit.head
        s.knee.y = s.hip.y + leg.x - 0.006
        s.shoulderSpan = fit.span
        s.arm = fit.arm
        s.leg = leg
    }

    /// Our bone for each joint of its skin. Its right is the side seen when
    /// it faces right, the near (L) one. The neck and collarbones go with
    /// the chest: our neck is a link the rig stretches, not a joint of the skin.
    static func follow(_ model: RiggedModel) -> [Bone?] {
        model.names.map { name in
            let full = name.replacingOccurrences(of: "mixamorig:", with: "")
            let near = full.hasPrefix("Right"), far = full.hasPrefix("Left")
            let part = near ? String(full.dropFirst(5)) : far ? String(full.dropFirst(4)) : full
            func side(_ l: Bone, _ r: Bone) -> Bone { near ? l : r }
            switch part {
            case "Hips": return .pelvis
            case "Spine", "Spine1", "Spine2", "Neck", "Shoulder": return .trunk
            case "Head", "HeadTop_End": return .head
            case "Arm": return side(.armL, .armR)
            case "ForeArm": return side(.elbowL, .elbowR)
            case "UpLeg": return side(.thighL, .thighR)
            case "Leg": return side(.calfL, .calfR)
            case "Foot", "ToeBase", "Toe_End": return side(.footL, .footR)
            default:
                guard part.hasPrefix("Hand") else { return nil }
                // Each finger turns at its knuckle on the spare bone the rig
                // curls it with (SoccerCast.fingers); the thumb stays with the hand.
                if knuckles != nil, let finger = fingerNames.firstIndex(where: { part.hasPrefix("Hand" + $0) }) {
                    return (near ? SoccerCast.Part.fingersL : SoccerCast.Part.fingersR)[finger]
                }
                return side(.handL, .handR)
            }
        }
    }

    /// The fingers our rig curls, in its order: from the little finger to the index.
    static let fingerNames = ["Pinky", "Ring", "Middle", "Index"]

    /// Whether each finger turns on its own bone, or the hand is one piece.
    static let fingered = environment["LILLOOP_SOCCER_FINGERS"] != "old"

    /// How far a finger turns at its knuckle toward the palm for the rig's
    /// curl. It hangs as it was made where the rig's hand hangs loose
    /// (0.3). A finger is one stiff piece: it closes less far than the
    /// rig's own, since past 0.9 its end would fold back along the wrist,
    /// and opens further, to lie nearly straight for a wave.
    static func fingerTurn(_ curl: Float) -> Float {
        let from = curl - 0.3
        return from * (from < 0 ? 2.5 : 0.7)
    }

    /// Where the model's knuckles are in its hand's own axes
    /// (MixamoBinding.hand), one for each of `fingerNames`: the near hand's
    /// and the far one's. Nil where the hands stay one piece.
    static let knuckles: (near: [V], far: [V])? = shared.flatMap { model in
        guard fingered else { return nil }
        var sides = [[V]]()
        for side in ["Right", "Left"] {
            guard let wrist = MixamoBinding.at(model, side + "Hand"), let knuckle = MixamoBinding.at(model, side + "HandMiddle1"),
                let hand = MixamoBinding.hand(model, side, wrist: wrist, knuckle: knuckle)
            else { return nil }
            let roots = fingerNames.compactMap { MixamoBinding.at(model, side + "Hand" + $0 + "1") }
            guard roots.count == fingerNames.count else { return nil }
            sides.append(roots.map { hand.frame.transpose * ($0 - wrist) })
        }
        return (sides[0], sides[1])
    }

    /// Where each of our bones is on the model. The trunk leans so that the
    /// model's shoulders come where the rig puts them over the hips; limbs
    /// lie along the model's own, as long as the rig makes them (`rests`).
    static func place(_ model: RiggedModel, rests: [Float]) -> [Bone: BoneOnModel]? {
        func at(_ name: String) -> V? { model.joint("mixamorig:" + name).map(model.position) }
        guard let hipL = at("RightUpLeg"), let hipR = at("LeftUpLeg"), let head = at("Head"),
            let armL = at("RightArm"), let armR = at("LeftArm")
        else { return nil }
        let root = (hipL + hipR) / 2
        let low = model.positions.reduce(Float.infinity) { min($0, $1.y) }
        // The rig sets the shoulders 0.002 ahead of the hips (Biped.pose).
        let rise = (armL + armR) / 2 - root
        let lean = atan2(rise.x, rise.y) - atan2(0.002, rise.y)
        let up = V(sin(lean), cos(lean), 0), ahead = V(cos(lean), -sin(lean), 0)
        var place: [Bone: BoneOnModel] = [
            .pelvis: BoneOnModel(anchor: root),
            .trunk: BoneOnModel(anchor: root, frame: Rotation(columns: (ahead, up, V(0, 0, 1)))),
            .head: BoneOnModel(anchor: head),
        ]
        for (near, side) in [(true, "Right"), (false, "Left")] {
            guard let shoulder = at(side + "Arm"), let elbow = at(side + "ForeArm"),
                let wrist = at(side + "Hand"), let knuckle = at(side + "HandMiddle1"),
                let hip = at(side + "UpLeg"), let knee = at(side + "Leg"), let ankle = at(side + "Foot")
            else { return nil }
            func made(_ bone: Bone) -> Float { rests[bone.rawValue] }
            let arm: Bone = near ? .armL : .armR, elbowBone: Bone = near ? .elbowL : .elbowR
            let thigh: Bone = near ? .thighL : .thighR, calf: Bone = near ? .calfL : .calfR
            place[arm] = .segment(shoulder, elbow, made: made(arm))
            place[elbowBone] = .segment(elbow, wrist, made: made(elbowBone))
            let palm = MixamoBinding.hand(model, side, wrist: wrist, knuckle: knuckle) ?? .segment(wrist, knuckle, made: nil)
            place[near ? .handL : .handR] = palm
            if knuckles != nil {
                // Each finger about its own knuckle, in the hand's axes: as
                // the hand holds it until the rig turns it.
                for (finger, bone) in zip(fingerNames, near ? SoccerCast.Part.fingersL : SoccerCast.Part.fingersR) {
                    guard let root = at(side + "Hand" + finger + "1") else { return nil }
                    place[bone] = BoneOnModel(anchor: root, frame: palm.frame)
                }
            }
            place[thigh] = .segment(hip, knee, made: made(thigh))
            place[calf] = .segment(knee, ankle, made: made(calf))
            // The model stands with its toes turned out; our boots point
            // straight ahead, so turn its boot to the way it points. Its
            // soles are a little deeper under the ankles than the boots
            // made in code, which the simulation traps and steps on the
            // ball for: the boot rides that much higher on our ankle.
            var foot = BoneOnModel(anchor: ankle - V(0, max(0, ankle.y - low - Self.soleDepth), 0))
            if let toe = at(side + "Toe_End") ?? at(side + "ToeBase") {
                let along = V(toe.x - ankle.x, 0, toe.z - ankle.z)
                if simd_length(along) > 1e-4 {
                    let ahead = simd_normalize(along), up = V(0, 1, 0)
                    foot.frame = Rotation(columns: (ahead, up, simd_cross(ahead, up)))
                }
            }
            place[near ? .footL : .footR] = foot
        }
        return place
    }

    /// What each point is made of with this hair: a shaved scalp is skin.
    static func finish(_ hair: PlayerHair) -> [UV]? {
        guard hair == .shaved, let finish, let model = shared, let layout else { return finish }
        return zip(finish, model.uvs).map { finish, uv in
            [.hair, .forehead, .hairline].contains(layout.region(at: uv)) ? UV(Paint.Material.skin.rawValue, 0.16) : finish
        }
    }

    /// What each point is made of: skin, hair, the knit of the kit and the
    /// boots, read from the region of the layout under it, or from what it
    /// follows and its colour where there is no layout.
    static let finish: [UV]? = shared.map { model in
        let names = model.names.map { $0.replacingOccurrences(of: "mixamorig:", with: "") }
        let regions = layout.map { layout in model.uvs.map { layout.region(at: $0) } }
        let colors = model.texture.map { albedo(model, $0) } ?? []
        return model.positions.indices.map { i in
            let w = model.weights[i]
            var best = 0
            for k in 1..<4 where w[k] > w[best] { best = k }
            let name = names[model.joints[i][best]]
            func paint(_ m: Paint.Material, _ gloss: Float) -> UV { UV(m.rawValue, gloss) }
            switch regions?[i] {
            case .skin?, .bare?, .forehead?, .hairline?: return paint(.skin, 0.16)
            case .shirt?, .sleeve?, .collar?, .cuff?: return paint(.woven, 0.10)
            case .shorts?, .shortsFar?: return paint(.woven, 0.16)
            case .hair?: return paint(.hair, 0.20)
            case .sock?: return paint(.woven, 0.03)
            default: break
            }
            let c = colors.isEmpty ? V(0.5, 0.5, 0.5) : colors[i]
            let dark = max(c.x, c.y, c.z) < 0.22
            if name.hasPrefix("Head") || name == "Neck" { return dark ? paint(.hair, 0.20) : paint(.skin, 0.16) }
            if name.contains("Foot") || name.contains("Toe") { return paint(.plain, dark ? 0.34 : 0.2) }
            return paint(.woven, 0.08)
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

    // MARK: - The kit on the texture

    /// What a texel is. `shorts` is the near leg's, `shortsFar` the far
    /// one's; `bare` is skin the texture has in the wrong colour, painted
    /// anew; `hair` is the scalp's; `forehead` is above the brows, where
    /// the tips of the fringe lie, skin with hair on and scalp with none;
    /// `hairline` is the dark edge the rest of the hair fades out in, the
    /// sideburns and the nape, likewise.
    enum Region: UInt16 {
        case kept = 0, skin, shirt, sleeve, collar, cuff, shorts, sock, shortsFar, hair, bare, forehead, hairline
    }

    /// Media/Soccer/Layout.bin, read once: "SLA4", width and height (two
    /// little-endian UInt32), then raw DEFLATE of four little-endian
    /// UInt16 per texel, row by row from the top, the size of the texture.
    ///
    /// 1. The region, plus 0x100 in the gutters between the texture's
    ///    pieces (filled from the nearest texel of a piece).
    /// 2. The angle round the trunk or the limb, from straight behind (0)
    ///    through ahead (0.5) toward the near side, in 65535ths.
    /// 3. On the shirt and collar, the height above the hip joints; on the
    ///    shorts and socks, how far below the hip or knee joint along the
    ///    limb; each as 0.5 + value in 65535ths and scaled so the model's
    ///    collar, hems and sock tops fall where the kit made in code has
    ///    them. On a sleeve or cuff, how far along the sleeve or across the
    ///    cuff, 0...1.
    /// 4. How light the texture is there against the middle of its
    ///    region, in 16384ths: its own light and folds, which the kit's
    ///    colours are multiplied by. Thin dark strokes are already out.
    struct Layout {
        let width, height: Int
        let cells: [UInt16]

        func region(at uv: UV) -> Region {
            let x = min(width - 1, max(0, Int(uv.x * Float(width)))), y = min(height - 1, max(0, Int(uv.y * Float(height))))
            return Region(rawValue: cells[4 * (y * width + x)] & 0xFF) ?? .kept
        }
    }

    static let layout: Layout? = {
        let url = environment["LILLOOP_SOCCER_LAYOUT"].map(URL.init(fileURLWithPath:))
            ?? bundle.url(forResource: "Layout", withExtension: "bin", subdirectory: "Media/Soccer")
        guard shared != nil, let url, let data = try? Data(contentsOf: url), data.count > 12,
            data.prefix(4) == Data("SLA4".utf8)
        else { return nil }
        func u32(_ at: Int) -> Int {
            (0..<4).reduce(0) { $0 | Int(data[data.startIndex + at + $1]) << (8 * $1) }
        }
        let w = u32(4), h = u32(8)
        guard w > 0, h > 0, let body = try? (data.dropFirst(12) as NSData).decompressed(using: .zlib) as Data,
            body.count == w * h * 8
        else { return nil }
        let cells = body.withUnsafeBytes { raw in
            (0..<(w * h * 4)).map { UInt16(littleEndian: raw.loadUnaligned(fromByteOffset: 2 * $0, as: UInt16.self)) }
        }
        return Layout(width: w, height: h, cells: cells)
    }()
}

extension SoccerModel {
    /// A kit as the pages the kit made in code is drawn from (Soccer.swift).
    struct Kit {
        var body, number, sleeve, shorts, sock, shortsNumber: CGImage?
        /// The colour of the collar, and how many of the cuff's bands on
        /// the sleeve page go round the model's cuff.
        var collar: Int
        var cuffs: Int
        /// The skin's colour, and whether the scalp is shaved.
        var skin: Int
        var shaved: Bool
        /// What makes this kit different from another (`SportsKit.appearanceID`).
        var id: String
    }

    private final class Painted: @unchecked Sendable {
        let lock = NSLock()
        var pages: [String: CGImage] = [:]
    }
    private static let painted = Painted()

    /// The texture in this kit, at the layout's size; the model's own
    /// texture where there is no layout.
    static func page(_ kit: Kit) -> CGImage? {
        guard let model = shared, let texture = model.texture else { return nil }
        guard let layout, let base = Pixels(texture, width: layout.width, height: layout.height) else {
            return Pixels(texture, width: 1024, height: 1024)?.image
        }
        painted.lock.lock()
        defer { painted.lock.unlock() }
        if let known = painted.pages[kit.id] { return known }
        let image = paint(kit, layout, base)
        if let image { painted.pages[kit.id] = image }
        if let folder = environment["LILLOOP_SOCCER_DUMP"] {
            // Each page this kit was painted from, and the result.
            for (name, page) in [("body", kit.body), ("sleeve", kit.sleeve), ("shorts", kit.shorts), ("sock", kit.sock),
                                 ("number", kit.number), ("painted", image)] {
                guard let page, let file = CGImageDestinationCreateWithURL(
                    URL(fileURLWithPath: folder).appendingPathComponent(name + ".png") as CFURL, "public.png" as CFString, 1, nil)
                else { continue }
                CGImageDestinationAddImage(file, page, nil)
                CGImageDestinationFinalize(file)
            }
        }
        return image
    }

    /// An RGBA picture as linear colours.
    private struct Pixels {
        let width, height: Int
        var rgb: [V]
        var alpha: [Float]

        init?(_ image: CGImage?, width: Int? = nil, height: Int? = nil) {
            guard let image else { return nil }
            let w = width ?? image.width, h = height ?? image.height
            var bytes = [UInt8](repeating: 0, count: w * h * 4)
            guard let c = CGContext(
                data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return nil }
            c.interpolationQuality = .high
            c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            self.width = w; self.height = h
            rgb = []; alpha = []
            rgb.reserveCapacity(w * h); alpha.reserveCapacity(w * h)
            for i in 0..<(w * h) {
                let a = Float(bytes[4 * i + 3]) / 255
                let c = V(Float(bytes[4 * i]), Float(bytes[4 * i + 1]), Float(bytes[4 * i + 2])) / 255 / max(a, 1e-3)
                rgb.append(SoccerModel.linear(simd_min(c, V(1, 1, 1)))); alpha.append(a)
            }
        }

        /// Bilinear, at 0...1 from the top left; across wraps round.
        func at(_ u: Float, _ v: Float, wrap: Bool = true) -> (V, Float) {
            let x = (wrap ? u - floor(u) : min(1, max(0, u))) * Float(width) - 0.5
            let y = min(1, max(0, v)) * Float(height) - 0.5
            let x0 = Int(floor(x)), y0 = Int(floor(y)), fx = x - floor(x), fy = y - floor(y)
            func index(_ x: Int, _ y: Int) -> Int {
                let xx = wrap ? ((x % width) + width) % width : min(width - 1, max(0, x))
                return min(height - 1, max(0, y)) * width + xx
            }
            let a = index(x0, y0), b = index(x0 + 1, y0), c = index(x0, y0 + 1), d = index(x0 + 1, y0 + 1)
            let top = rgb[a] * (1 - fx) + rgb[b] * fx, bottom = rgb[c] * (1 - fx) + rgb[d] * fx
            let at = alpha[a] * (1 - fx) + alpha[b] * fx, ab = alpha[c] * (1 - fx) + alpha[d] * fx
            return (top * (1 - fy) + bottom * fy, at * (1 - fy) + ab * fy)
        }

        var image: CGImage? {
            var bytes = [UInt8](repeating: 255, count: width * height * 4)
            for i in 0..<(width * height) {
                let c = SoccerModel.encoded(rgb[i])
                bytes[4 * i] = UInt8(c.x * 255 + 0.5); bytes[4 * i + 1] = UInt8(c.y * 255 + 0.5)
                bytes[4 * i + 2] = UInt8(c.z * 255 + 0.5)
            }
            guard let c = CGContext(
                data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return nil }
            return c.makeImage()
        }
    }

    static func linear(_ c: V) -> V {
        V(c.x <= 0.04045 ? c.x / 12.92 : pow((c.x + 0.055) / 1.055, 2.4),
          c.y <= 0.04045 ? c.y / 12.92 : pow((c.y + 0.055) / 1.055, 2.4),
          c.z <= 0.04045 ? c.z / 12.92 : pow((c.z + 0.055) / 1.055, 2.4))
    }
    static func encoded(_ c: V) -> V {
        func one(_ v: Float) -> Float {
            let v = min(1, max(0, v))
            return v <= 0.0031308 ? v * 12.92 : 1.055 * pow(v, 1 / 2.4) - 0.055
        }
        return V(one(c.x), one(c.y), one(c.z))
    }
    private static func rgb(_ hex: Int) -> V {
        linear(V(Float(hex >> 16 & 255), Float(hex >> 8 & 255), Float(hex & 255)) / 255)
    }
    private static func luma(_ c: V) -> Float { simd_dot(c, V(0.2126, 0.7152, 0.0722)) }

    /// The middle colour of the model's own skin, which a skin tone is
    /// measured against; `lit`, of its lighter half, as the face is.
    private static func skinReference(_ layout: Layout, _ base: Pixels, lit: Bool = false) -> V {
        var skins = [V]()
        for i in stride(from: 0, to: layout.width * layout.height, by: 3) where layout.cells[4 * i] == Region.skin.rawValue {
            skins.append(base.rgb[i])
        }
        guard !skins.isEmpty else { return V(0.5, 0.3, 0.2) }
        let sorted = skins.sorted { luma($0) < luma($1) }
        let middle = lit ? sorted[(sorted.count / 2)..<(sorted.count * 9 / 10)] : sorted[(sorted.count / 4)..<(sorted.count * 3 / 4)]
        return middle.reduce(V.zero, +) / Float(middle.count)
    }

    /// LILLOOP_SOCCER_REGIONS=1 paints each region in one flat colour.
    private static let debugRegions = environment["LILLOOP_SOCCER_REGIONS"] != nil

    /// Where the side seams of the shirt begin, on the trunk (Layout).
    private static let seamTop: Float = 0.225

    private static func paint(_ kit: Kit, _ layout: Layout, _ base: Pixels) -> CGImage? {
        let body = Pixels(kit.body), number = Pixels(kit.number), sleeve = Pixels(kit.sleeve)
        let shorts = Pixels(kit.shorts), sock = Pixels(kit.sock), shortsNumber = Pixels(kit.shortsNumber)
        let collar = rgb(kit.collar), skin = rgb(kit.skin)
        let tone = simd_clamp(skin / simd_max(skinReference(layout, base), V(repeating: 1e-3)), V(repeating: 0.05), V(repeating: 4))
        // A shaved scalp: lit skin, as the face's is, in this tone and a
        // shade cooler for the stubble.
        let scalp = skinReference(layout, base, lit: true) * tone * V(0.92, 0.93, 0.98)
        var out = base
        let pi = Float.pi
        for i in 0..<(layout.width * layout.height) {
            let raw = layout.cells[4 * i]
            guard let region = Region(rawValue: raw & 0xFF), region != .kept else { continue }
            let outside = raw & 0x100 != 0
            if outside && !debugRegions { continue }
            let u = Float(layout.cells[4 * i + 1]) / 65535, h = Float(layout.cells[4 * i + 2]) / 65535
            let light = Float(layout.cells[4 * i + 3]) / 16384
            let a = (u - 0.5) * 2 * pi, y = h - 0.5
            let original = base.rgb[i]
            /// The light and folds of the model's own texture here.
            func shade(_ softness: Float = 1) -> Float {
                min(1.7, max(0.28, pow(light, softness)))
            }
            func over(_ c: V, _ page: Pixels?, _ pu: Float, _ pv: Float, inside: Bool) -> V {
                guard inside, let page else { return c }
                let (n, alpha) = page.at(pu, pv, wrap: false)
                return c * (1 - alpha) + n * alpha
            }
            var c: V
            if debugRegions {
                let flat: [Int] = [0x333333, 0xF0C0A0, 0xE01010, 0xFF8000, 0x00C030, 0x0030FF, 0x4040E0, 0xFFFF00,
                                   0x9030E0, 0x603010, 0xFF00FF, 0x00E0E0, 0xA0FF60]
                out.rgb[i] = rgb(flat[Int(region.rawValue)]) * (outside ? 0.5 : 1)
                continue
            }
            switch region {
            case .kept: continue
            case .skin:
                c = original * tone
            case .forehead, .hairline:
                c = kit.shaved ? scalp : original * tone
            case .bare:
                c = skin * shade()
            case .hair:
                guard kit.shaved else { continue }
                c = scalp
            case .shirt:
                let s = sin(a), co = cos(a)
                let hem = -0.019 - 0.0040 * pow(max(0, co), 2) - 0.0100 * pow(max(0, -co), 2) + 0.003 * s * s
                // The side seams run from the armpits down. Above them the
                // model's shoulders, not its sides, are what lies straight
                // out from the middle, so step round the seam there.
                var su = u
                if y > seamTop {
                    for seam: Float in [0.25, 0.75] where abs(su - seam) < 0.022 { su = seam + (su < seam ? -0.022 : 0.022) }
                }
                c = body?.at(su, (0.320 - y) / (0.320 - hem)).0 ?? collar
                // A small number on the chest and a large one on the back.
                let back = a > 0 ? a - pi : a + pi
                c = over(c, number, 0.5 - back / 1.65, (0.261 - y) / (0.261 - 0.052),
                         inside: abs(back) < 0.825 && y < 0.261 && y > 0.052)
                c = over(c, number, 0.5 - a / 0.66, (0.236 - y) / (0.236 - 0.158),
                         inside: abs(a) < 0.33 && y < 0.236 && y > 0.158)
                c *= shade()
            case .collar:
                c = collar * shade(0.8)
            case .sleeve:
                c = (sleeve?.at(u, 0.80 * h).0 ?? collar) * shade()
            case .cuff:
                c = (sleeve?.at(u, 0.82 + 0.048 * Float(max(1, kit.cuffs)) * min(0.999, h)).0 ?? collar) * shade(0.6)
            case .shorts, .shortsFar:
                c = shorts?.at(u, (0.028 - y) / (0.028 + 0.176)).0 ?? collar
                let outer: Float = region == .shorts ? pi / 2 : -pi / 2
                c = over(c, shortsNumber, 0.5 - (a - outer) / 0.7, (-0.088 - y) / (0.146 - 0.088),
                         inside: abs(a - outer) < 0.35 && y < -0.088 && y > -0.146)
                c *= shade(0.75)
            case .sock:
                c = (sock?.at(u, min(1, (-0.045 - y) / 0.173)).0 ?? collar) * shade()
            }
            out.rgb[i] = c
        }
        fillGutters(&out, layout)
        return out.image
    }

    /// The gutters between the texture's pieces take the colour of the
    /// nearest texel of a piece, so that a filtered or smaller sample at
    /// the edge of a piece never reaches into Tripo's grey between them.
    private static func fillGutters(_ out: inout Pixels, _ layout: Layout) {
        let w = layout.width, h = layout.height
        var done = [Bool](repeating: false, count: w * h)
        var queue = [Int]()
        queue.reserveCapacity(w * h)
        for i in 0..<(w * h) where layout.cells[4 * i] & 0x100 == 0 { done[i] = true; queue.append(i) }
        var head = 0
        while head < queue.count {
            let i = queue[head]; head += 1
            let x = i % w, y = i / w
            for (nx, ny) in [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)] where nx >= 0 && nx < w && ny >= 0 && ny < h {
                let n = ny * w + nx
                guard !done[n] else { continue }
                done[n] = true
                out.rgb[n] = out.rgb[i]
                queue.append(n)
            }
        }
    }
}

// MARK: - Hair

extension SoccerModel {
    private final class Styled: @unchecked Sendable {
        let lock = NSLock()
        var models: [PlayerHair: RiggedModel] = [:]
    }
    private static let styledModels = Styled()

    /// The model with the kit's hair. Cropped is the hair it came with, and
    /// tied keeps it under a tail of ours (`tie`, Soccer.swift). Shaved,
    /// the hair is smoothed and drawn in to the skull, and painted as the
    /// scalp (`paint`); curls are round tufts raised over it.
    static func styled(_ hair: PlayerHair) -> RiggedModel? {
        guard let model = shared else { return nil }
        guard hair == .shaved || hair == .curls else { return model }
        styledModels.lock.lock()
        defer { styledModels.lock.unlock() }
        if let known = styledModels.models[hair] { return known }
        guard let scalp = Scalp(model, forehead: hair == .shaved) else { return model }
        var styled = model
        scalp.apply(hair == .shaved ? scalp.shaved() : scalp.curled(), to: &styled)
        styledModels.models[hair] = styled
        return styled
    }

    /// Where a tied tail goes, from the head joint: the knot just behind
    /// the back of the hair a little below the crown, and where its band
    /// and the tail hanging from it start.
    static let tie: (bun: V, band: V, root: V)? = {
        guard let model = shared, let layout, let joint = model.joint("mixamorig:Head") else { return nil }
        let pivot = model.position(joint)
        var back = Float.infinity, heights = [Float]()
        for (i, p) in model.positions.enumerated() where layout.region(at: model.uvs[i]) == .hair {
            let q = p - pivot
            guard abs(q.z) < 0.012, q.y > 0.078, q.y < 0.096 else { continue }
            back = min(back, q.x); heights.append(q.y)
        }
        guard back.isFinite, !heights.isEmpty else { return nil }
        let bun = V(back + 0.010, heights.reduce(0, +) / Float(heights.count), 0)
        return (bun, bun + V(-0.016, -0.0035, 0), bun + V(-0.015, -0.0043, 0))
    }()
}

/// The hair of the model as one surface: its points joined where the
/// texture splits them, and how much each is hair, from the layout.
private struct Scalp {
    /// The joined point of each vertex, and the joined points.
    let ids: [Int]
    let points: [V]
    let normals: [V]
    let neighbours: [[Int]]
    /// 1 well inside the hair, easing to 0 at the hairline and beyond.
    let weight: [Float]
    /// The middle of the head.
    let centre: V
    let triangles: [SIMD3<Int>]

    /// `forehead`: the forehead above the brows goes with the hair.
    init?(_ model: RiggedModel, forehead: Bool) {
        guard let layout = SoccerModel.layout, let joint = model.joint("mixamorig:Head") else { return nil }
        let bare: Set<SoccerModel.Region> = forehead ? [.hair, .forehead] : [.hair]
        var index = [SIMD3<Int32>: Int](), ids = [Int](), points = [V](), sums = [V](), hair = [Float](), count = [Float]()
        ids.reserveCapacity(model.positions.count)
        for (i, p) in model.positions.enumerated() {
            let key = SIMD3<Int32>((p * 100_000).rounded(.toNearestOrAwayFromZero))
            let id: Int
            if let known = index[key] { id = known } else {
                id = points.count; index[key] = id
                points.append(p); sums.append(.zero); hair.append(0); count.append(0)
            }
            ids.append(id)
            sums[id] += model.normals[i]
            hair[id] += bare.contains(layout.region(at: model.uvs[i])) ? 1 : 0
            count[id] += 1
        }
        var links = Array(repeating: Set<Int>(), count: points.count), triangles = [SIMD3<Int>]()
        for t in stride(from: 0, to: model.indices.count - 2, by: 3) {
            let a = ids[Int(model.indices[t])], b = ids[Int(model.indices[t + 1])], c = ids[Int(model.indices[t + 2])]
            triangles.append(SIMD3(a, b, c))
            links[a].formUnion([b, c]); links[b].formUnion([a, c]); links[c].formUnion([a, b])
        }
        let neighbours = links.map(Array.init)
        var h = zip(hair, count).map { $0 / max(1, $1) }
        for _ in 0..<4 {
            h = h.indices.map { i in
                let n = neighbours[i]
                return n.isEmpty ? h[i] : 0.5 * h[i] + 0.5 * n.reduce(0) { $0 + h[$1] } / Float(n.count)
            }
        }
        let headPoints = points.indices.filter { h[$0] > 0.5 }
        guard !headPoints.isEmpty else { return nil }
        // Across and front to back, the middle of the hair; up and down,
        // the head joint's height plus half the hair's.
        var low = V(repeating: .infinity), high = V(repeating: -.infinity)
        for i in headPoints { low = simd_min(low, points[i]); high = simd_max(high, points[i]) }
        let pivot = model.position(joint)
        centre = V((low.x + high.x) / 2, (pivot.y + high.y) / 2 - 0.012, (low.z + high.z) / 2)
        self.ids = ids; self.points = points; self.neighbours = neighbours; self.triangles = triangles
        normals = sums.map { simd_length_squared($0) > 1e-12 ? simd_normalize($0) : V(0, 1, 0) }
        weight = h.map { v in let t = min(1, max(0, (v - 0.5) / 0.45)); return t * t * (3 - 2 * t) }
    }

    /// The bare skull under the hair. Its distance from the middle of the
    /// head is the hair's own, blurred over a couple of centimetres and
    /// less its thickness, with whatever that misses the skin round the
    /// hairline by spread smoothly over the scalp, so the two meet; the
    /// fringe and the locks fold down onto it.
    func shaved(thickness: Float = 0.009, blur: Float = 0.010) -> [V] {
        let hair = points.indices.filter { weight[$0] > 0 }
        let samples = Swift.stride(from: 0, to: hair.count, by: 3).map { points[hair[$0]] }
        func blurred(_ p: V) -> Float {
            var sum: Float = 0, total: Float = 0
            for q in samples {
                let d2 = simd_distance_squared(p, q)
                guard d2 < 9 * blur * blur else { continue }
                let k = exp(-d2 / (2 * blur * blur))
                sum += k * simd_distance(q, centre); total += k
            }
            return total > 0 ? sum / total : simd_distance(p, centre)
        }
        // The skin round the hairline, and how far it is off the blurred
        // hair less its thickness (ears and the like left out).
        var fixed = [Int: Float]()
        for i in hair {
            for n in neighbours[i] where weight[n] == 0 && fixed[n] == nil {
                let off = simd_distance(points[n], centre) - (blurred(points[n]) - thickness)
                fixed[n] = min(0.004, max(-0.014, off))
            }
        }
        var base = [Int: Float](), offset = [Int: Float]()
        for i in hair { base[i] = blurred(points[i]) - thickness; offset[i] = 0 }
        for (n, off) in fixed { offset[n] = off }
        for _ in 0..<300 {
            var next = offset
            for i in hair {
                let n = neighbours[i]
                guard !n.isEmpty else { continue }
                next[i] = n.reduce(0) { $0 + (offset[$1] ?? 0) } / Float(n.count)
            }
            offset = next
        }
        var p = points
        for i in hair {
            let out = simd_normalize(points[i] - centre)
            let shell = centre + out * (base[i]! + offset[i]!)
            p[i] = points[i] + (shell - points[i]) * min(1, weight[i] * 2)
        }
        return p
    }

    /// Round tufts a centimetre across, packed over the hair and raised
    /// over a little more of it.
    func curled(spacing: Float = 0.0075, radius: Float = 0.0064, height: Float = 0.0042, lift: Float = 0.0022) -> [V] {
        func hash(_ i: Int) -> UInt64 {
            var x = UInt64(i) &* 0x9E37_79B9_7F4A_7C15
            x = (x ^ (x >> 30)) &* 0xBF58_476D_1CE4_E5B9
            return x ^ (x >> 27)
        }
        let candidates = points.indices.filter { weight[$0] > 0.3 }.sorted { hash($0) < hash($1) }
        var tufts = [V]()
        for i in candidates where !tufts.contains(where: { simd_distance_squared($0, points[i]) < spacing * spacing }) {
            tufts.append(points[i])
        }
        var p = points
        for i in p.indices where weight[i] > 0 {
            var bump: Float = 0
            for t in tufts {
                let d2 = simd_distance_squared(t, points[i])
                if d2 < radius * radius { bump = max(bump, (1 - d2 / (radius * radius)).squareRoot()) }
            }
            p[i] += normals[i] * weight[i] * (lift + height * bump)
        }
        return p
    }

    /// The model with its joined points moved to `moved`, and the normals
    /// of the hair made anew from its surface.
    func apply(_ moved: [V], to model: inout RiggedModel) {
        var sums = Array(repeating: V.zero, count: moved.count)
        var outward: Float = 0
        for t in triangles {
            let n = simd_cross(moved[t.y] - moved[t.x], moved[t.z] - moved[t.x])
            sums[t.x] += n; sums[t.y] += n; sums[t.z] += n
            outward += simd_dot(n, normals[t.x])
        }
        // Whichever way round the model's triangles are wound.
        if outward < 0 { sums = sums.map { -$0 } }
        for v in model.positions.indices {
            let id = ids[v]
            model.positions[v] = moved[id]
            let near = weight[id] > 0 || neighbours[id].contains { weight[$0] > 0 }
            if near, simd_length_squared(sums[id]) > 1e-16 { model.normals[v] = simd_normalize(sums[id]) }
        }
    }
}
