import Foundation
import CoreGraphics
import LoopCore
import simd

typealias UV = SIMD2<Float>
func xy(_ x: Float, _ y: Float) -> UV { UV(x, y) }
func sat(_ v: Float) -> Float { min(1, max(0, v)) }
func ease(_ v: Float) -> Float { let t = sat(v); return t * t * (3 - 2 * t) }
func mixf(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
func mix2(_ a: UV, _ b: UV, _ t: Float) -> UV { a + (b - a) * t }
func point3(_ p: UV, _ z: Float = 0) -> V { V(p.x, p.y, z) }
func angleDown(_ p: UV) -> Float { atan2(p.x, -p.y) }
func turned(_ p: UV, _ angle: Float) -> UV {
    let s = sin(angle), c = cos(angle)
    return UV(p.x * c - p.y * s, p.x * s + p.y * c)
}

enum Bone: Int, CaseIterable {
    case trunk, pelvis, neck, head, earL, earR, nose, pad, ball, gear
    case thighL, thighR, calfL, calfR, shinL, shinR, footL, footR
    case armL, armR, elbowL, elbowR, wristL, wristR, handL, handR
    case wingL, wingR, tipL, tipR
    case tail0, tail1, tail2, tail3, tail4, tail5, tail6, tail7, tail8, tail9, tail10, tail11
    case cloth0, cloth1, cloth2, cloth3, cloth4, cloth5, cloth6, cloth7, cloth8
    case cloth9, cloth10, cloth11, cloth12, cloth13, cloth14, cloth15, cloth16
    /// Spare joints for what one character has and its rig does not: a
    /// prop, fingers, an eyelid. Out of sight unless its cast member puts
    /// them somewhere. See Cast/Cast.swift.
    case prop0, prop1, prop2, prop3, prop4, prop5, prop6, prop7, prop8, prop9, prop10, prop11
    case prop12, prop13, prop14, prop15, prop16, prop17, prop18, prop19, prop20, prop21, prop22, prop23
    static let prop: [Bone] = Array(allCases[prop0.rawValue...prop23.rawValue])
    static let cloth: [Bone] = Array(allCases[cloth0.rawValue...cloth16.rawValue])
    static let tail: [Bone] = [
        .tail0, .tail1, .tail2, .tail3, .tail4, .tail5, .tail6, .tail7, .tail8, .tail9, .tail10, .tail11,
    ]
}

struct JointTransform {
    var x = V4(1, 0, 0, 0), y = V4(0, 1, 0, 0), z = V4(0, 0, 1, 0), origin = V4(0, 0, 0, 1)
    var position: V { V(origin.x, origin.y, origin.z) }
    var rotation: Rotation {
        Rotation(columns: (V(x.x, x.y, x.z), V(y.x, y.y, y.z), V(z.x, z.y, z.z)))
    }
}

struct Skeleton {
    var joints = [JointTransform](repeating: JointTransform(), count: Bone.allCases.count)
    var view: Rotation
    var frame = V.zero
    /// The made length of each limb segment, as the rig last gave it.
    var rests = [Float](repeating: 0, count: Bone.allCases.count)
    /// Where a segment's mesh is shorter than its length in `rests` (a
    /// whole model's arm drawn out to the rig's for a grip), the mesh's
    /// own length. Empty, or 0 for a bone, when the two are the same.
    var made: [Float] = []
    /// How long a segment's mesh is when not drawn out.
    func madeLength(_ bone: Bone) -> Float {
        let i = bone.rawValue
        return i < made.count && made[i] > 0.0001 ? made[i] : rests[i]
    }
    /// How far to draw a segment's mesh out to make it `length` long.
    func drawn(_ bone: Bone, _ length: Float) -> Float {
        let i = bone.rawValue
        return i < made.count && made[i] > 0.0001 ? length / made[i] : 1
    }
    init(_ motion: LiveMotion, view: SurfaceView = .wall) {
        self.view = ry(-Float(motion.heading))
        if view == .floor {
            self.view = rx(.pi / 2) * self.view
            frame = V(0, -0.51, 0)
        }
    }
    mutating func set(_ bone: Bone, _ at: V, rot: Rotation = eye3, scale: V = V(repeating: 1), gain: Float = 1) {
        let r = view * rot
        joints[bone.rawValue] = JointTransform(
            x: V4(r.columns.0 * scale.x, 0), y: V4(r.columns.1 * scale.y, 0),
            z: V4(r.columns.2 * scale.z, 0), origin: V4(view * (at + frame), gain))
    }
    mutating func set(
        _ bone: Bone, _ at: UV, _ z: Float, _ angle: Float = 0,
        turn: Float = 0, tilt: Float = 0, span: Float = 1, gain: Float = 1
    ) {
        set(bone, point3(at, z), rot: rz(angle) * ry(turn) * rx(tilt), scale: V(1, span, 1), gain: gain)
    }
    mutating func length(_ bone: Bone, _ a: UV, _ b: UV, _ z: Float, _ rest: Float, gain: Float = 1) {
        let d = b - a
        rests[bone.rawValue] = rest
        set(bone, a, z, angleDown(d), span: max(0.52, min(1.20, simd_length(d) / max(0.001, rest))), gain: gain)
    }
    /// The same for a segment whose mesh is `made` long: drawn out to
    /// `rest` and on to `b`, and as much thicker as `girth` says.
    mutating func length(_ bone: Bone, _ a: UV, _ b: UV, _ z: Float, _ rest: Float, made mesh: Float, gain: Float = 1) {
        let d = b - a
        rests[bone.rawValue] = rest
        if made.isEmpty { made = [Float](repeating: 0, count: Bone.allCases.count) }
        made[bone.rawValue] = mesh
        let span = max(0.52, min(1.7, simd_length(d) / max(0.001, mesh)))
        let thick = Self.girth(span)
        set(bone, point3(a, z), rot: rz(angleDown(d)), scale: V(thick, span, thick), gain: gain)
    }
    /// How much thicker a whole model's limb is drawn as it is drawn out
    /// longer than it was made, so that it does not read as a long, thin
    /// alien's: as the root of how much longer, and never thinner.
    static func girth(_ span: Float) -> Float { max(1, span).squareRoot() }
    /// Two-link inverse kinematics with an explicit knee or elbow pole.
    /// `give` is the last share of the reach taken up asymptotically: past
    /// where it begins (a bend of 30° at the usual 3.5%, 10° at 0.4%) the
    /// limb straightens only slowly.
    static func hinge(_ a: UV, _ b: UV, _ l1: Float, _ l2: Float, _ pole: Float, give: Float = 0.035) -> UV {
        let delta = b - a
        let length = max(0.0001, simd_length(delta))
        let axis = delta / length
        // A limb pulled to its full length locks, and the joint then
        // snaps sideways within one frame as it unlocks. Take up the last
        // part of the reach asymptotically, so a knee keeps a little bend.
        let full = l1 + l2, soft = give * full, firm = full - soft
        let reach = length > firm ? firm + soft * (1 - exp((firm - length) / soft)) : length
        let d = min(full - 0.00001, max(abs(l1 - l2) + 0.00001, reach))
        let x = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
        let y = sqrt(max(0, l1 * l1 - x * x)) * pole
        return a + axis * (x * length / d) + UV(-axis.y, axis.x) * y
    }
}

/// A texture page retains source resolution. Coordinates of each measured
/// landmark are local to its reference view (top left origin).
struct Swatch {
    let size: UV, uvOrigin: UV, uvScale: UV
    let offset, rowBytes: Int
    let data: Data
    var ratio: Float { size.x / size.y }
    func tex(_ p: UV) -> UV { uvOrigin + p * uvScale }
    func delta(_ a: UV, _ b: UV, _ height: Float) -> UV { (b - a) * UV(ratio, -1) * height }
    func alpha(_ p: UV) -> UInt8 {
        let a = p * size
        if a.x < 0 || a.y < 0 || a.x >= size.x || a.y >= size.y { return 0 }
        return data[offset + Int(a.y) * rowBytes + Int(a.x) * 4 + 3]
    }
    /// Width of one horizontal cut through the front study. Staying a
    /// fraction of a texel in from the hairline avoids filtering in the
    /// profile's cheek along the outside of the skull.
    func across(_ y: Float, around center: Float, width: Float) -> UV? {
        let pixel = 1 / size.x
        var a = max(0, center - width * 0.5), b = min(1 - pixel, center + width * 0.5)
        while a < b && alpha(UV(a, y)) < 105 { a += pixel }
        while b > a && alpha(UV(b, y)) < 105 { b -= pixel }
        guard b - a > 2 * pixel else { return nil }
        return UV(a + 0.75 * pixel, b - 0.75 * pixel)
    }
    /// Sample the inside of a garment when the patch straddles an edge.
    /// Geometry, rather than transparency in a second limb, defines the
    /// outline of long bones and joint caps.
    func fabric(_ p: UV) -> UV {
        if alpha(p) > 156 { return p }
        let step = UV(repeating: 1) / size
        for i in 1...max(8, Int(size.y * 0.21)) {
            let r = step * Float(i)
            for d in [UV(1, 0), UV(-1, 0), UV(0, -1), UV(0, 1), UV(-1, 1), UV(1, 1), UV(1, -1), UV(-1, -1)] {
                let q = p + d * r
                if alpha(q) > 156 { return q }
            }
        }
        return p
    }
}
struct Textiles {
    let width, height: Int
    let pixels: Data
    let swatches: [Swatch]
    init?(_ source: [CGImage]) {
        guard !source.isEmpty else { return nil }
        let w = (source.map(\.width).max()! + 15) / 8 * 8
        let h = source.map { $0.height + 8 }.reduce(0, +)
        guard
            let ctx = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
            let bytes = ctx.data
        else { return nil }
        ctx.clear(CGRect(x: 0, y: 0, width: w, height: h))
        var top = 4
        var starts = [Int]()
        for image in source {
            starts.append(top)
            ctx.draw(image, in: CGRect(x: 4, y: h - top - image.height, width: image.width, height: image.height))
            top += image.height + 8
        }
        let buf = Data(bytes: bytes, count: w * h * 4)
        width = w; height = h; pixels = buf
        let atlas = UV(Float(w), Float(h))
        swatches = zip(source, starts).map { image, y in
            let size = UV(Float(image.width), Float(image.height))
            return Swatch(
                size: size, uvOrigin: UV(4, Float(y)) / atlas, uvScale: size / atlas, offset: (w * y + 4) * 4,
                rowBytes: w * 4, data: buf)
        }
    }
}

struct MeshPoint {
    var point, normal, uv: V4
}
/// A translucent medium follows a bone just like a piece of solid equipment.
/// Centers and radii stay local. The Metal pass uses the same two float4s.
struct AirVolume {
    // Keep the order in sync with MediumKind in Kinetic.metal.
    enum Medium: Int {
        case water, foam, vapor, flame, ember, spray, scanner, spark, exhaust, dust, mist
    }
    var center, radii: V4
    var joint: Int { Int(center.w) }
    var point: V { V(center.x, center.y, center.z) }
}
struct Region {
    var min = V(repeating: .infinity)
    var max = V(repeating: -.infinity)
    mutating func add(_ p: V) { min = simd_min(min, p); max = simd_max(max, p) }
}
/// Cross sections use a photographic silhouette as a caliper. Each ring
/// has a real backside and an independent depth dimension. The triangles
/// and material coordinates do not change after the rig has been built.
struct Skin {
    var vertices = [MeshPoint]()
    var indices = [UInt32]()
    var volumes = [AirVolume]()
    var regions = [Region](repeating: Region(), count: Bone.allCases.count)
    /// Only for a model bound whole (see SkinBinding.swift): what each of
    /// its points follows, and how each bone sees it.
    var influences = [Influence]()
    var binds = [BindFrame](repeating: BindFrame(), count: Bone.allCases.count)
    let textile: Textiles
    init(_ textile: Textiles) { self.textile = textile }
    subscript(_ i: Int) -> Swatch { textile.swatches[i] }
    mutating func volume(_ bone: Bone, _ medium: AirVolume.Medium, at point: V, radii: V) {
        volumes.append(AirVolume(center: V4(point, Float(bone.rawValue)), radii: V4(radii, Float(medium.rawValue))))
        regions[bone.rawValue].add(point - radii)
        regions[bone.rawValue].add(point + radii)
    }
    /// The bounding ellipsoid extends inside the nozzle so the plume can
    /// begin with a circular mouth instead of a pointed tip.
    mutating func exhaust(_ bone: Bone, width: Float, length: Float) {
        volume(bone, .exhaust, at: V(0,-0.43 * length,0), radii: V(width,0.59 * length,width))
    }
    struct Face {
        var swatch: Int
        var middle: UV
        var size: UV
        var fitted: Bool
        init(_ swatch: Int, _ x: Float, _ y: Float, _ w: Float, _ h: Float, fitted: Bool = false) {
            self.swatch = swatch; middle = UV(x, y); size = UV(w, h)
            self.fitted = fitted
        }
    }
    private mutating func ringMesh(
        _ id: Bone, _ rows: Int, _ sides: Int, _ light: Float, bands: [Bone]? = nil,
        sample: (Int, Float) -> (V, V, UV, UV)
    ) {
        let base = UInt32(vertices.count)
        let stride = UInt32(sides)
        for j in 0...rows {
            let joint = bands?[j] ?? id
            var bounds = regions[joint.rawValue]
            for i in 0..<sides {
                let angle = Float(i) * 2 * Float.pi / Float(sides)
                let (p, n, uv, f) = sample(j, angle)
                bounds.add(p)
                vertices.append(
                    MeshPoint(
                        point: V4(p, Float(joint.rawValue)), normal: V4(n, light),
                        uv: V4(uv.x, uv.y, f.x, f.y)))
                if j < rows {
                    let start = base + UInt32(j) * stride
                    let a = start + UInt32(i), b = start + UInt32((i + 1) % sides)
                    indices.append(contentsOf: [a, b, a + stride, b, b + stride, a + stride])
                }
            }
            regions[joint.rawValue] = bounds
        }
    }

    /// Width limits are piecewise linear. They separate overlapping parts
    /// (for example the underside of a cat from the tops of its legs).
    typealias Slice = (Float, Float, Float)
    mutating func loft(
        _ id: Bone, _ tex: Int, _ pivot: UV, _ size: Float, _ profile: [Slice],
        across: Bool = false, depth: Float = 0.84, maxDepth: Float = 1,
        face: Face? = nil, light: Float = 1, rows: Int = 40, sides: Int = 26, snug: Bool = true,
        bands: [Bone]? = nil
    ) {
        let mat = self[tex]
        let faceMat = face.map { self[$0.swatch] }
        let start = profile.first!.0, end = profile.last!.0
        func source(_ u: Float, _ v: Float) -> UV { across ? UV(u, v) : UV(v, u) }
        let unit = 1 / (across ? mat.size.y : mat.size.x)
        let radial = size * (across ? 1 : mat.ratio)
        var sampleRows = [(Float, Float, Float, Float)]()
        var frontRows = [UV?]()
        var index = 0
        for j in 0...rows {
            let x = mixf(start, end, Float(j) / Float(rows))
            while index < profile.count - 2 && profile[index + 1].0 < x { index += 1 }
            let a = profile[index], b = profile[index + 1], t = sat((x - a.0) / max(0.00001, b.0 - a.0))
            var low = mixf(a.1, b.1, t), high = mixf(a.2, b.2, t)
            if snug {
                while low + unit < high && mat.alpha(source(x, low)) < 64 { low += unit }
                while high - unit > low && mat.alpha(source(x, high)) < 64 { high -= unit }
            }
            let mid = 0.5 * (low + high)
            let r = max(0.0005, (high - low) * 0.5)
            let cap = min(1, sqrt(Float(min(j, rows - j)) * 0.64))
            var radius = r * radial * depth
            var area: UV?
            if let face, face.fitted, let front = faceMat {
                let t = Float(j) / Float(rows)
                let v = face.middle.y + face.size.y * (t - 0.5)
                if let span = front.across(v, around: face.middle.x, width: face.size.x) {
                    // The frontal study measures depth independently of
                    // hair sticking out behind the ear in the profile.
                    let half = 0.5 * (span.y - span.x)
                    let scale = size * (end - start) / face.size.y
                    let observed = front.ratio * half * scale
                    radius = min(1.16 * radius, max(0.01, observed))
                    if t > 0.73, let previous = sampleRows.last {
                        // The jaw does not flare back out when a collar
                        // or shoulder enters the bottom of the photograph.
                        radius = min(radius, previous.3 + 0.00024)
                    }
                    area = UV((span.x + span.y) * 0.5, half)
                }
            }
            frontRows.append(area)
            let z = max(0.0002, min(maxDepth, radius) * cap)
            sampleRows.append((x, mid, r, z))
        }
        // Keep a straight optical axis down the face. Aligning each scan
        // line independently would move an eye when the hairline changes.
        let band = frontRows[(rows * 3 / 10)...(rows * 7 / 10)].compactMap { $0?.x }.sorted()
        let opticalAxis = band.isEmpty ? 0.5 : band[band.count / 2]
        if face?.fitted == true {
            let measures = sampleRows
            // A silhouette rounded to whole source pixels would turn into
            // alternating dark and bright stripes on a rotating cheek.
            for j in 1..<rows {
                var section = V.zero
                for offset in -3...3 {
                    let p = measures[min(rows, max(0, j + offset))]
                    section += V(p.1, p.2, p.3) * (Float(4 - abs(offset)) / 16)
                }
                sampleRows[j].1 = section.x
                sampleRows[j].2 = section.y
                sampleRows[j].3 = section.z
            }
            // Roll the last few rings under the jaw. Their source still
            // includes the neck, which has its own moving geometry.
            for j in 0...rows {
                let t = Float(j) / Float(rows)
                let end = ease((t - 0.895) / 0.105)
                let taper = 1 - 0.92 * end * end
                sampleRows[j].2 *= taper
                sampleRows[j].3 *= taper
            }
        }
        let center = 0.5 * (end + start)
        ringMesh(id, rows, sides, light, bands: bands) { j, theta in
            let (x, mid, r, z) = sampleRows[j]
            let c = cos(theta), s = sin(theta)
            let anchor = source(x, mid + c * r)
            let local = mat.delta(pivot, anchor, size)
            let point = point3(local, s * z)
            // Estimate surface normals from the two adjacent cross sections.
            let lo = sampleRows[max(0, j - 1)], hi = sampleRows[min(rows, j + 1)]
            let d1 = mat.delta(source(lo.0, lo.1 + c * lo.2), source(hi.0, hi.1 + c * hi.2), size)
            let tangent = point3(d1, s * (hi.3 - lo.3))
            let arc = across ? V(0, s * r * radial, c * z) : V(-s * r * radial, 0, c * z)
            var normal = simd_cross(arc, tangent)
            if simd_length_squared(normal) < 1e-16 { normal = front3 }
            let radialAxis = across ? V(0, -c, s) : V(c, 0, s)
            if simd_dot(normal, radialAxis) < 0 { normal = -normal }
            normal = simd_normalize(normal)
            let sideUV = mat.tex(source(x, mid + c * max(0, r - 0.31 * unit)))
            var second = UV(repeating: -1)
            if let face, let faceMat {
                var uv = face.middle + face.size * UV(-s * 0.48, (x - center) / (end - start))
                if let area = frontRows[j] {
                    let u = opticalAxis - s * z * face.size.y / ((end - start) * size * faceMat.ratio)
                    uv.x = min(area.x + area.y, max(area.x - area.y, u))
                }
                second = faceMat.tex(uv)
                // A fitted portrait has a calibrated front projection. The vertex
                // shader takes over from the side photograph before three-quarter view.
                if face.fitted { second.x += 2 }
            }
            return (point, normal, sideUV, second)
        }
    }

    /// A closed, tapered segment. Rounded ends overlap inside the joint so
    /// that flexion never exposes a cut along an elbow or hock.
    mutating func shaft(
        _ id: Bone, _ tex: Int, _ a: UV, _ b: UV, _ length: Float,
        _ start: Float, _ end: Float, mid: Float? = nil,
        radius: Float? = nil, depth: Float = 0.93, light: Float = 1,
        cap: Float = 0.91, sides: Int = 18
    ) {
        let mat = self[tex]
        let src = (b - a) * UV(mat.ratio, 1)
        let span = max(0.0001, simd_length(src))
        let dir = src / span
        let perpendicular = UV(dir.y / mat.ratio, -dir.x)
        let width = radius ?? min(0.18, span / length * start)
        let swell = (mid ?? (start + end) * 0.5) - (start + end) * 0.5
        let count = 18
        ringMesh(id, count, sides, light) { i, theta in
            let t = sat(Float(i - 4) / Float(count - 8))
            let angle = min(1, max(-1, i < 4 ? Float(i - 4) * 0.25 : Float(max(0, i - count + 4)) * 0.25)) * 1.5707
            let r = (mixf(start, end, t) + 4 * t * (1 - t) * swell)
            let x = cos(theta) * cos(angle), z = sin(theta) * cos(angle)
            let p = V(x * r, -length * t - r * sin(angle) * cap, z * r * depth)
            let n = simd_normalize(V(x, -sin(angle) + (end - start) / length, z / depth))
            let k = min(1.14, max(0.52, r / start)) * width
            let arc = k * sin(angle) * cap
            let pole = mix2(a, b, t) + UV(dir.x / mat.ratio, dir.y) * arc
            var source = pole + perpendicular * (x * k)
            if mat.alpha(source) < 60 {
                for f: Float in [0.82, 0.57, 0.33, 0.08, 0] {
                    source = pole + perpendicular * (x * k * f)
                    if mat.alpha(source) > 84 { break }
                }
            }
            return (p, n, mat.tex(mat.fabric(source)), UV(repeating: -1))
        }
    }
    /// A small convex volume (eye sockets, shoes, padded gloves or a ball).
    mutating func ovoid(
        _ id: Bone, _ tex: Int, _ center: UV, _ patch: UV, _ radii: V,
        offset: V = .zero, angle: Float = 0, light: Float = 1
    ) {
        let mat = self[tex]
        let basis = rz(angle)
        ringMesh(id, 18, 24, light) { i, theta in
            let phi = (Float(i) / 18.0 - 0.5) * Float.pi
            let p = V(cos(theta) * cos(phi), sin(phi), sin(theta) * cos(phi))
            let normal = simd_normalize(p / radii)
            var src = center + UV(p.x, -p.y) * patch
            if mat.alpha(src) < 65 { src = mix2(center, src, 0.68) }
            return (offset + basis * (p * radii), basis * normal, mat.tex(mat.fabric(src)), UV(repeating: -1))
        }
    }
}
