import CoreGraphics
import Foundation
import LoopCore
import simd

/// The ginger tabby's head, measured on its own two photographs at one
/// scale. The older skull (FelinePortrait.tabbySkull) took its depth from
/// one photograph and its height from the other at different scales: the
/// muzzle came out half as long as the cat's, the face flat, and the jaw
/// hung so far below the eyes that the white of the chest was painted
/// onto it. Here every place on the head is one place on each photograph.
///
/// Axes are the head bone's: x to the nose from where the neck meets the
/// skull, y up, z to the near (left) side.
enum TabbyHead {
    /// Head units to one photograph cell, the same on both photographs
    /// and along every axis.
    static let scale: Float = 0.42
    /// The eye in the profile study and on the head; everything else on
    /// the head is measured from it.
    static let profileEye = UV(0.650, 0.480)
    static let frontEyes = (left: UV(0.376, 0.492), right: UV(0.660, 0.489))
    static var frontMiddle: UV {
        UV((frontEyes.left.x + frontEyes.right.x) * 0.5, (frontEyes.left.y + frontEyes.right.y) * 0.5)
    }
    static let eyeLevel = V(0.1575, 0.055, 0)

    // MARK: A young cat's head

    /// A young cat's head is large for its body, its muzzle short and its
    /// eyes big. The skull measured on the photographs is grown about the
    /// joint with the neck, and the face in front of the eyes drawn back;
    /// each photograph still lands where it was measured.
    static let grow: Float = 1.2
    /// Where the muzzle begins to be drawn back, how much of its length it
    /// keeps, and over how long the change is eased in.
    private static let snout: (from: Float, keep: Float, ease: Float) = (0.15, 0.88, 0.025)
    /// The eye, larger than the photographed one against the head.
    private static let eyeGrowth: Float = 1.1
    private static func drawn(_ x: Float) -> Float {
        let d = x - snout.from, w = snout.ease
        let ramp = d <= -w ? 0 : d >= w ? d : (d + w) * (d + w) / (4 * w)
        return x - (1 - snout.keep) * ramp
    }
    /// From a point measured on the photographs to the same point on the head.
    static func place(_ p: V) -> V { V(drawn(p.x), p.y, p.z) * grow }
    /// From a point on the head back to where it was measured.
    static func measured(_ q: V) -> V {
        let p = q / grow
        var x = p.x
        for _ in 0..<6 {
            let d = x - snout.from, w = snout.ease
            let slope: Float = d <= -w ? 1 : d >= w ? snout.keep : 1 - (1 - snout.keep) * (d + w) / (2 * w)
            x -= (drawn(x) - p.x) / slope
        }
        return V(x, p.y, p.z)
    }

    // MARK: Landmarks, in the head's axes

    /// Where each eye looks from: the middle of the photographed eye, set
    /// on the surface along its line of sight when the head is made.
    static func eye(_ side: Float) -> V { place(measuredEye(side)) }
    private static func measuredEye(_ side: Float) -> V {
        let z = (frontMiddle.x - (side > 0 ? frontEyes.left.x : frontEyes.right.x)) * scale
        return V(0.166, eyeLevel.y, z * 0.93)
    }
    /// A cat's eyes look ahead, a little apart.
    static func eyeAxes(_ side: Float) -> Rotation { ry(side > 0 ? 1.2 : .pi - 1.2) }
    /// Half the width and height of an open eye: as round as the photograph's.
    static let eyeRadii = UV(0.0238, 0.0202) * (grow * eyeGrowth)
    /// The pupil, opened wide and nearly round, as a young cat's is indoors.
    static let pupilRadii = UV(0.0098, 0.0146) * (grow * eyeGrowth)
    /// The leather of the nose, its tip just proud of the fur.
    static let nose = place(V(0.2205, -0.0115, 0))
    /// The lower jaw's hinge, and the middle of the lips.
    static let hinge = place(V(0.146, -0.037, 0))
    static let lips = place(V(0.212, -0.035, 0))
    /// The root of each fan of whiskers on its pad.
    static func whiskers(_ side: Float) -> V { place(V(0.203, -0.022, 0.03 * side)) }

    // MARK: Sections

    /// Horizontal sections from the crown down: height, the back and the
    /// front of the head in profile, and the half width seen from in front.
    /// Profile outlines are traced on the profile photograph; widths on the
    /// front one, less the loose fur of the cheeks, which the guard hairs
    /// grow back. Under the jaw they are drawn in a little more, so that a
    /// young cat's small chin rounds into its throat.
    private static let sections: [(y: Float, rear: Float, front: Float, half: Float)] = [
        (0.1690, 0.0850, 0.0870, 0.0004),
        (0.1640, 0.0500, 0.1260, 0.0560),
        (0.1407, 0.0280, 0.1449, 0.0880),
        (0.1180, 0.0120, 0.1676, 0.1050),
        (0.0886, 0.0030, 0.1861, 0.1150),
        (0.0620, 0.0000, 0.1985, 0.1200),
        (0.0340, 0.0040, 0.2092, 0.1215),
        (0.0151, 0.0120, 0.2188, 0.1210),
        (-0.0101, 0.0260, 0.2281, 0.1160),
        (-0.0219, 0.0350, 0.2255, 0.1090),
        (-0.0332, 0.0440, 0.2163, 0.0950),
        (-0.0500, 0.0800, 0.2010, 0.0700),
        (-0.0634, 0.1180, 0.1800, 0.0440),
        (-0.0710, 0.1500, 0.1520, 0.0004),
    ]
    /// Half the width of the photographed face at each height of the front
    /// study, in cells, from the crown between the ears down to the chin:
    /// inside the ears above, and inside the white tufts of the cheeks.
    private static let faceWidths: [(Float, Float)] = [
        (0.20, 0.10), (0.25, 0.145), (0.30, 0.175), (0.35, 0.22), (0.40, 0.31), (0.50, 0.325), (0.60, 0.325),
        (0.70, 0.30), (0.76, 0.25), (0.82, 0.2),
    ]
    /// The lowest the profile photograph's head goes at each place along
    /// it: chin, jaw and throat. Below is background.
    private static let chin: [(Float, Float)] = [
        (0.5, 0.99), (0.6, 0.79), (0.66, 0.785), (0.72, 0.762), (0.76, 0.73), (0.79, 0.69), (0.81, 0.665),
        (0.83, 0.64),
    ]
    /// Where the background begins in front of the face on the profile
    /// photograph, at each height on it.
    private static let outline: [(Float, Float)] = [
        (0.20, 0.565), (0.24, 0.575), (0.28, 0.63), (0.32, 0.68), (0.36, 0.72), (0.40, 0.74), (0.46, 0.75),
        (0.50, 0.755), (0.54, 0.77), (0.58, 0.795), (0.62, 0.81), (0.66, 0.805), (0.70, 0.745), (0.74, 0.66),
    ]
    /// How far the front of each section is drawn in to a muzzle: much at
    /// the mouth and nose, a little at the brow.
    private static let muzzle: [(Float, Float)] = [
        (-0.07, 0.62), (-0.03, 0.62), (-0.01, 0.56), (0.015, 0.44), (0.04, 0.3), (0.068, 0.17),
        (0.093, 0.09), (0.17, 0.06),
    ]

    /// A point on the skull: `t` from the crown (0) to under the jaw (1),
    /// `u` once round from the back of the head through the near side.
    static func surface(_ t: Float, _ u: Float) -> V {
        let top = sections.first!.y, bottom = sections.last!.y
        let y = mixf(top, bottom, 0.5 - 0.5 * cos(t * .pi))
        let keys = sections.reversed()
        let rear = AerialRig.profile(keys.map { ($0.y, $0.rear) }, y)
        let front = AerialRig.profile(keys.map { ($0.y, $0.front) }, y)
        let half = max(0, AerialRig.profile(keys.map { ($0.y, $0.half) }, y))
        let c = -cos(2 * .pi * u), s = sin(2 * .pi * u)
        let ahead = max(0, c)
        var z = s * half * (1 - AerialRig.profile(muzzle, y) * pow(ahead, 1.3))
        var x = mixf(rear, front, 0.5 * (c + 1))
        // Whisker pads either side of the nose, and the hollow each eye sits in.
        let pad = UV((abs(z) - 0.034) / 0.02, (y + 0.024) / 0.016)
        let socket = UV((abs(z) - 0.06) / 0.03, (y - eyeLevel.y) / 0.025)
        x += (0.006 * exp(-simd_length_squared(pad)) - 0.008 * exp(-simd_length_squared(socket))) * ahead
        // A crease of the mouth under each pad.
        let mouth = UV((abs(z) - 0.02) / 0.018, (y + 0.036) / 0.005)
        x -= 0.0025 * exp(-simd_length_squared(mouth)) * ahead
        z *= 1 + 0.03 * exp(-simd_length_squared(UV((y - 0.0) / 0.04, (x - 0.12) / 0.06)))
        return place(V(x, y, z))
    }

    // MARK: Making

    /// The skull with its coat: the profile study wrapped round the sides,
    /// the front study on what faces forward, and hairs grown out of both.
    static func skull(_ mesh: inout Skin, page: Int, side: Int) {
        guard page + 2 < mesh.textile.swatches.count else { return }
        mesh.remove([.head])
        let start = mesh.vertices.count, first = mesh.indices.count
        let coat = Paint(page, 0.5, 0.36).finished(.photograph)
        AerialRig.surface(&mesh, .head, coat, rows: 64, sides: 76) { t, u in surface(t, u) }
        // No hairs across the eyes or over the leather of the nose.
        let clear: (V) -> Bool = { root in
            for side: Float in [1, -1] {
                let out = eyeAxes(side).columns.2, d = root - eye(side), along = simd_dot(d, out)
                if along > -0.03 * grow, simd_length(d - out * along) < eyeRadii.x * 1.3 { return false }
            }
            return simd_length(root - nose) > 0.022 * grow
        }
        AnimalCoat.grow(&mesh, actor: .tabby, bones: [.head], from: first, photographicOnly: false,
                        density: 15500, lengthScale: 1, accept: clear)
        fur(&mesh, page: page, side: side < mesh.textile.swatches.count ? side : page + 1, from: start)
    }

    /// A photograph of the head graded to the coat of the body: the head
    /// was photographed in softer, cooler light than the flank, and worn
    /// as it was it reads as a paler mask set on the cat. Colour is drawn
    /// out of the grey by its distance from it, so the white of the muzzle
    /// and chin warms only a little and the ginger a good deal more.
    static func warmed(_ image: CGImage) -> CGImage? {
        let w = image.width, h = image.height
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let data = c.data
        else { return nil }
        c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        for i in stride(from: 0, to: w * h * 4, by: 4) {
            let r = Float(bytes[i]), g = Float(bytes[i + 1]), b = Float(bytes[i + 2])
            let grey = 0.3 * r + 0.59 * g + 0.11 * b
            // How ginger the pixel already is, 0 for white or grey fur.
            let ginger = ease((r - b - 18) / 50)
            let k = 1 + 0.4 * ginger
            bytes[i] = UInt8(max(0, min(255, grey + (r - grey) * k + 3 * ginger)))
            bytes[i + 1] = UInt8(max(0, min(255, grey + (g - grey) * k)))
            bytes[i + 2] = UInt8(max(0, min(255, grey + (b - grey) * k - 4 * ginger)))
        }
        return c.makeImage()
    }

    /// The front photograph graded for the hollow of the ear: the skin
    /// under the hairs pinker, the hairs warmer and a little lighter, as
    /// a young cat's ear is with the light on it rather than behind it.
    static func hollowPage() -> CGImage? {
        let portraits = FelinePortrait.pages(.tabby)
        guard let image = portraits.first else { return nil }
        let w = image.width, h = image.height
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let data = c.data
        else { return nil }
        c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        for i in stride(from: 0, to: w * h * 4, by: 4) {
            let r = Float(bytes[i]), g = Float(bytes[i + 1]), b = Float(bytes[i + 2])
            // The pale parts most: they are the skin and the hairs.
            let pale = ease(((r + g + b) / 3 - 110) / 70)
            let out = V(r * 1.06 + 10, g * 0.86 + 4, b * 0.84 + 4)
            bytes[i] = UInt8(min(255, mixf(r, out.x, pale)))
            bytes[i + 1] = UInt8(min(255, mixf(g, out.y, pale)))
            bytes[i + 2] = UInt8(min(255, mixf(b, out.z, pale)))
        }
        return c.makeImage()
    }

    /// The profile photograph, retouched, with the ear taken off the skull.
    /// The skull under the ear would wear the pale inside of the ear; here
    /// it is painted with the striped ginger of the nape behind the ear and
    /// of the brow in front of it, so the crown is read at the
    /// photograph's own scale, with nothing smeared or folded.
    static func sidePage() -> CGImage? {
        let portraits = FelinePortrait.pages(.tabby)
        guard portraits.count > 1, let image = warmed(portraits[1]) else { return nil }
        let w = image.width, h = image.height
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let data = c.data
        else { return nil }
        c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        let original = Array(UnsafeBufferPointer(start: bytes, count: w * h * 4))
        func sample(_ at: UV, _ channel: Int) -> Float {
            let x = max(0, min(w - 1, Int(at.x * Float(w)))), y = max(0, min(h - 1, Int(at.y * Float(h))))
            return Float(original[(y * w + x) * 4 + channel])
        }
        for y in 0..<h { for x in 0..<w {
            let uv = UV((Float(x) + 0.5) / Float(w), (Float(y) + 0.5) / Float(h))
            let reach = simd_length((uv - UV(0.47, 0.27)) / UV(0.14, 0.15))
            guard reach < 1 else { continue }
            let weight = ease((1 - reach) / 0.35)
            let nape = uv + UV(-0.12, 0.06), brow = uv + UV(0.03, 0.1)
            let ahead = ease((uv.x - 0.48) / 0.07)
            for channel in 0..<4 {
                let value = mixf(sample(nape, channel), sample(brow, channel), ahead)
                let q = (y * w + x) * 4 + channel
                bytes[q] = UInt8(max(0, min(255, mixf(Float(original[q]), value, weight))))
            }
        } }
        return c.makeImage()
    }

    /// Where a point of the head is on each photograph.
    static func projections(_ q: V, normal n: V) -> (side: UV, front: UV) {
        let p = measured(q)
        var profile = UV(profileEye.x + (p.x - eyeLevel.x) / scale, profileEye.y - (p.y - eyeLevel.y) / scale)
        // The photographed cat holds its chin up, and the white of its lips
        // and throat reaches far up the side of the jaw. On a head seen
        // level that reads as a pale mask over the lower face: carry the
        // ginger of the cheek down to the mouth and keep the white for the
        // chin itself.
        if profile.y > 0.58 { profile.y = 0.58 + (profile.y - 0.58) * 0.35 }
        // Keep inside the photographed face: its brow, nose and lips meet
        // the background a little behind the outline of the head.
        let edge = AerialRig.profile(outline, profile.y) - 0.06
        if profile.x > edge { profile.x = edge + 0.035 * tanh((profile.x - edge) / 0.035) }
        // Across the face the front study keeps its scale out to beyond the
        // eyes. Over the cheeks it is drawn in, so that the edge of the
        // photographed face meets the edge of the head and no outline of a
        // mask is left where the two studies meet.
        // The two photographs disagree below the eyes: the front one has the
        // nose 0.18 of a cell under them, the profile 0.16. Below the eyes
        // the front one is read at its own scale, so its nose is where the
        // profile's is, under the leather made for it, and there is one nose.
        let below = (eyeLevel.y + 0.0115) / (0.670 - frontMiddle.y)
        let v = frontMiddle.y - (p.y - eyeLevel.y) / (p.y < eyeLevel.y ? below : scale)
        let half = max(0.001, AerialRig.profile(sections.reversed().map { ($0.y, $0.half) }, p.y))
        let reach = AerialRig.profile(faceWidths, v) * 0.93
        let linear = min(0.062, half * 0.6), a = abs(p.z)
        var across = a / scale
        if a > linear { across = linear / scale + (a - linear) / max(0.001, half - linear) * (reach - linear / scale) }
        let front = UV(frontMiddle.x - (p.z < 0 ? -across : across), v)
        // Behind the ears the profile would smear one column of the nape
        // round the back of the head. Wrap a patch of the neck's fur there.
        let behind = ease((-n.x - 0.15) / 0.55)
        // Round the back of the skull the coat goes on from where the side
        // view leaves it, into the neck fur behind the head, so the two
        // meet without a seam or a whorl.
        let girth = max(0.001, AerialRig.profile(sections.reversed().map { ($0.y, $0.half) }, p.y))
        // Under the jaw the profile has background below its outline; keep
        // inside the chin, and give what faces the floor the cream fur of
        // the throat, spread across rather than drawn into streaks.
        profile.y = min(profile.y, AerialRig.profile(chin, profile.x) - 0.012)
        let under = ease((-n.y - 0.7) / 0.3)
        let throat = UV(0.40 + (p.x - 0.12) / scale * 0.6, 0.76 + abs(p.z) / scale * 0.3)
        var nape = UV(profile.x - (girth - min(girth, abs(p.z))) * 0.7, profile.y)
        // Not as far back as the photograph's outline of the neck.
        if nape.x < 0.26 { nape.x = 0.26 - 0.05 * tanh((0.26 - nape.x) / 0.05) }
        var side = mix2(profile, nape, behind)
        side = mix2(simd_clamp(side, UV(0.17, 0.12), UV(0.98, 0.96)), throat, under)
        return (side, simd_clamp(front, UV(0.10, 0.10), UV(0.93, 0.96)))
    }

    static func fur(_ mesh: inout Skin, page: Int, side: Int, from first: Int) {
        let front = mesh[page], profile = mesh[side]
        for i in first..<mesh.vertices.count where Int(mesh.vertices[i].point.w) == Bone.head.rawValue {
            let v = mesh.vertices[i]
            let at = projections(V(v.point.x, v.point.y, v.point.z), normal: V(v.normal.x, v.normal.y, v.normal.z))
            let a = profile.tex(at.side), b = front.tex(at.front)
            mesh.vertices[i].uv = V4(a.x, a.y, b.x, b.y)
        }
    }

    // MARK: Eyes

    private final class Sockets: @unchecked Sendable {
        private let lock = NSLock()
        private var seats: [Float: V] = [:]
        func get(_ side: Float) -> V? { lock.lock(); defer { lock.unlock() }; return seats[side] }
        func put(_ side: Float, _ p: V) { lock.lock(); seats[side] = p; lock.unlock() }
    }
    private static let sockets = Sockets()
    /// Where the eye on that side was seated when the head was made.
    static func seat(_ side: Float) -> V { sockets.get(side > 0 ? 1 : -1) ?? eye(side) }

    /// A cornea over the photographed iris, seated on the skull along its
    /// line of sight, with its pupil and a lid to close over it.
    static func eye(_ mesh: inout Skin, page: Int, pupil: Paint, glint: Paint, side: Float) {
        guard page + 2 < mesh.textile.swatches.count else { return }
        let axes = eyeAxes(side), out = axes.columns.2, radii = eyeRadii
        let centre = side > 0 ? frontEyes.left : frontEyes.right
        // Triangles of the skull near the eye, to seat it on.
        var near = [(V, V, V)]()
        let around = seatCentre(side)
        for i in stride(from: 0, to: mesh.indices.count, by: 3) {
            let a = mesh.vertices[Int(mesh.indices[i])].point, b = mesh.vertices[Int(mesh.indices[i + 1])].point
            let c = mesh.vertices[Int(mesh.indices[i + 2])].point
            guard Int(a.w) == Bone.head.rawValue, Int(b.w) == Bone.head.rawValue, Int(c.w) == Bone.head.rawValue
            else { continue }
            let pa = V(a.x, a.y, a.z), pb = V(b.x, b.y, b.z), pc = V(c.x, c.y, c.z)
            if simd_length(pa - around) > 0.09 * grow { continue }
            near.append((pa, pb, pc))
        }
        func seated(_ target: V) -> V? {
            let start = target - out * (0.12 * grow)
            var best: Float = -1
            for (a, b, c) in near {
                let e = b - a, f = c - a, cross = simd_cross(out, f), det = simd_dot(e, cross)
                if abs(det) < 1e-9 { continue }
                let inv = 1 / det, offset = start - a
                let u = simd_dot(offset, cross) * inv
                if u < 0 || u > 1 { continue }
                let q = simd_cross(offset, e), v = simd_dot(out, q) * inv
                if v < 0 || u + v > 1 { continue }
                let t = simd_dot(f, q) * inv
                if t > 0, t < 0.24 * grow { best = max(best, t) }
            }
            return best > 0 ? start + out * best : nil
        }
        let middle = seated(eye(side)) ?? eye(side)
        sockets.put(side > 0 ? 1 : -1, middle)
        /// A point on the cornea, at (x, y) of its half width and height,
        /// lifted by `above` off its surface.
        func cornea(_ x: Float, _ y: Float, above: Float = 0) -> V {
            // A clear dome over the iris, proud of the lids by a little.
            let bulge = 0.0022 * grow * eyeGrowth * max(0, 1 - x * x - y * y)
            let flat = middle + axes * V(x * radii.x, y * radii.y, 0)
            return (seated(flat) ?? flat) + out * (0.0008 * grow + bulge + above)
        }
        let rows = 12, columns = 26, first = UInt32(mesh.vertices.count)
        var points = [(p: V, n: V, uv: UV?)]()
        for j in 0...rows { for i in 0...columns {
            let u = Float(i) / Float(columns), v = Float(j) / Float(rows)
            let x = 2 * u - 1, arc = pow(max(0, sin(u * .pi)), 0.62), y = (2 * v - 1) * arc
            points.append((cornea(x, y), axes * simd_normalize(V(x * 0.42, y * 0.5, 1)),
                           centre + UV(-side * x * 0.060, -y * 0.050)))
        } }
        mesh.add(.head, Paint(page + 2, centre.x, centre.y, gloss: 0.5), points: points, triangles: [])
        // The rim of the lids and the upper lid's shadow.
        for j in 0...rows { for i in 0...columns {
            let y = Float(j) / Float(rows)
            // A cat's lids are rimmed in black, close round the iris.
            let edge = min(Float(min(i, columns - i)) / 3.2, min(y, 1 - y) * 5.5)
            let shade = mixf(0.1, 1, ease((edge - 0.3) / 0.45)) * (1 - 0.3 * y * y)
            mesh.vertices[Int(first) + j * (columns + 1) + i].normal.w = shade
        } }
        for j in 0..<rows { for i in 0..<columns {
            let a = first + UInt32(j * (columns + 1) + i), b = a + 1, c = a + UInt32(columns + 1)
            mesh.indices += [a, b, c, b, c + 1, c]
        } }
        // The pupil lies on the iris under the clear dome, so it is laid
        // on the cornea's own curve rather than set in front of it as a disc.
        var glass = pupil.finished(.plain)
        glass.gloss = 0.4
        disc(&mesh, glass, rings: 6, sides: 24) { r, a in
            let x = r * cos(a) * pupilRadii.x / radii.x, y = r * sin(a) * pupilRadii.y / radii.y
            return (cornea(x, y, above: 0.0003 * grow), axes * simd_normalize(V(x * 0.42, y * 0.5, 1)))
        }
        // A window caught on the cornea, up and towards the light.
        disc(&mesh, glint, rings: 3, sides: 14) { r, a in
            let x = -0.34 * side + 0.15 * r * cos(a), y = 0.4 + 0.13 * r * sin(a)
            return (cornea(x, y, above: 0.0005 * grow), axes * V(0, 0, 1))
        }
    }

    /// A round patch of `rings` by `sides`, centre first.
    private static func disc(_ mesh: inout Skin, _ paint: Paint, rings: Int, sides: Int,
                             _ at: (Float, Float) -> (V, V)) {
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        let centre = at(0, 0)
        points.append((centre.0, centre.1, nil))
        for j in 1...rings { for i in 0..<sides {
            let p = at(Float(j) / Float(rings), Float(i) / Float(sides) * 2 * .pi)
            points.append((p.0, p.1, nil))
        } }
        func k(_ j: Int, _ i: Int) -> UInt32 { UInt32(1 + (j - 1) * sides + (i + sides) % sides) }
        for i in 0..<sides { triangles += [0, k(1, i), k(1, i + 1)] }
        for j in 1..<rings { for i in 0..<sides {
            triangles += [k(j, i), k(j + 1, i), k(j, i + 1), k(j, i + 1), k(j + 1, i), k(j + 1, i + 1)]
        } }
        mesh.add(.head, paint, points: points, triangles: triangles)
    }

    /// Roughly where the eye lands, to gather the skull around it.
    private static func seatCentre(_ side: Float) -> V {
        let e = measuredEye(side)
        let y = e.y, z = e.z
        // The front of the section at that height, moved in to the eye.
        return place(V(surfaceFront(y) - 0.02, y, z))
    }
    private static func surfaceFront(_ y: Float) -> Float {
        AerialRig.profile(sections.reversed().map { ($0.y, $0.front) }, y)
    }

    /// The upper lid, coat-coloured, sized to the open eye.
    static func lid(_ mesh: inout Skin, page: Int, bone: Bone, side: Float) {
        guard page < mesh.textile.swatches.count else { return }
        let eye = side > 0 ? frontEyes.left : frontEyes.right
        let radii = eyeRadii
        let rows = 8, columns = 20
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        for j in 0...rows { for i in 0...columns {
            let u = Float(i) / Float(columns), v = Float(j) / Float(rows), x = 2 * u - 1
            points.append((V(x * radii.x * 1.1, -2 * radii.y * v, (0.0052 - x * x * 0.012) * grow * eyeGrowth),
                           front3, eye + UV(-side * x * 0.064, -0.068 + 0.036 * v)))
            if j < rows, i < columns {
                let a = UInt32(j * (columns + 1) + i), b = a + 1, c = a + UInt32(columns + 1)
                triangles += [a, b, c, b, c + 1, c]
            }
        } }
        mesh.add(bone, Paint(page, eye.x, eye.y - 0.07), points: points, triangles: triangles)
    }
}
