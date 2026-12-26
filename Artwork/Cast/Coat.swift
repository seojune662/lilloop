import CoreGraphics
import Foundation
import LoopCore
import simd

/// Guard hairs inherit the underlying photographic colour and the same joint.
/// They are baked once: neither the coat pattern nor its roots swim during a turn.
enum AnimalCoat {
    static func grow(
        _ mesh: inout Skin, actor: DesktopActor, bones: Set<Bone>,
        from first: Int = 0, photographicOnly: Bool = true, density: Float = 7200, lengthScale: Float = 1,
        sole: Float? = nil, accept: ((V) -> Bool)? = nil, bridgeJoints: Bool = false
    ) {
        let end = mesh.indices.count
        var seed: UInt64 = 0x94D049BB133111EB
        func random() -> Float {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Float((seed >> 40) & 0xFFFFFF) / Float(0x1000000)
        }
        let baseLength: Float
        switch actor {
        case .fox: baseLength = 0.014
        case .raccoon: baseLength = 0.012
        case .panda: baseLength = 0.010
        case .rabbit: baseLength = 0.009
        case .corgi: baseLength = 0.008
        case .siamese: baseLength = 0.0045
        // A young cat's coat is soft and stands off it: what softens its
        // outline and makes it round.
        case .tabby: baseLength = 0.0115
        default: baseLength = 0.006
        }
        let fluffy = actor == .tabby
        for i in stride(from: first, to: end - 2, by: 3) {
            let a = mesh.vertices[Int(mesh.indices[i])]
            let b = mesh.vertices[Int(mesh.indices[i + 1])]
            let c = mesh.vertices[Int(mesh.indices[i + 2])]
            guard let bone = Bone(rawValue: Int(a.point.w)), bones.contains(bone),
                let secondBone = Bone(rawValue: Int(b.point.w)), bones.contains(secondBone),
                let thirdBone = Bone(rawValue: Int(c.point.w)), bones.contains(thirdBone),
                !photographicOnly || (a.uv.w < 0 && b.uv.w < 0 && c.uv.w < 0)
            else { continue }
            let same = bone == secondBone && secondBone == thirdBone
            guard same || (bridgeJoints && [bone, secondBone, thirdBone].allSatisfy({ Bone.cloth.contains($0) })) else { continue }
            let p = V(a.point.x, a.point.y, a.point.z)
            let q = V(b.point.x, b.point.y, b.point.z)
            let r = V(c.point.x, c.point.y, c.point.z)
            let area = 0.5 * simd_length(simd_cross(q - p, r - p))
            let wanted = min(80, area * density)
            let count = Int(wanted) + (random() < wanted - floor(wanted) ? 1 : 0)
            for _ in 0..<count {
                let u = sqrt(random()), v = random()
                let weights = V(1 - u, u * (1 - v), u * v)
                let root = p * weights.x + q * weights.y + r * weights.z
                let carrier = same ? bone : weights.x >= max(weights.y, weights.z) ? bone
                    : weights.y >= weights.z ? secondBone : thirdBone
                if let accept, !accept(root) { continue }
                let blended = a.normal * weights.x + b.normal * weights.y + c.normal * weights.z
                var n = V(blended.x, blended.y, blended.z)
                guard simd_length_squared(n) > 1e-10 else { continue }
                n = simd_normalize(n)
                if let sole, root.y < sole + 0.006 || n.y < -0.5 { continue }
                let body = Bone.cloth.contains(bone) || bone == .trunk
                let head = bone == .head || bone == .earL || bone == .earR
                var flow = body || head ? V(-1, -0.18, 0.12 * (random() - 0.5)) : V(0.08, -1, 0)
                if bone == .neck { flow = V(0, 1, 0) }
                flow -= n * simd_dot(flow, n)
                if simd_length_squared(flow) < 1e-8 { flow = simd_cross(n, V(0.21, 0.37, 0.83)) }
                flow = simd_normalize(flow)
                let side = simd_normalize(simd_cross(n, flow))
                let plume: Float = Bone.tail.contains(bone) || bone == .neck ? 1.35 : (head ? (fluffy ? 0.9 : 0.58) : 1)
                let rootJoint = [.armL, .armR, .thighL, .thighR].contains(bone)
                    ? 1 - ease((-root.y - 0.01) / 0.055) : 0
                // Longer under the belly and chest: the fringe that hides
                // where the legs leave the body.
                let fringe: Float = fluffy && body ? 1 + 0.8 * ease((-n.y - 0.15) / 0.6) : 1
                let length = baseLength * plume * (0.55 + random() * 0.8) * lengthScale * (1 + 0.6 * rootJoint) * fringe
                let width = (0.00045 + 0.00040 * random()) * (actor == .panda ? 1.15 : 1)
                let lean = side * ((random() - 0.5) * length * 0.23)
                let at = root + n * 0.00018
                let stand: Float = fluffy ? 1.6 : 1
                let middle = at + flow * (length * 0.49) + n * (length * 0.34 * stand) + lean * 0.4
                let tip = at + flow * length + n * (length * 0.21 * stand) + lean
                let uv = a.uv * weights.x + b.uv * weights.y + c.uv * weights.z
                let gain = blended.w * (0.96 + 0.08 * random())
                let base = UInt32(mesh.vertices.count)
                let points = [
                    at - side * width, at + side * width,
                    middle - side * width * 0.55, middle + side * width * 0.55, tip,
                ]
                for point in points {
                    mesh.vertices.append(MeshPoint(point: V4(point, Float(carrier.rawValue)), normal: V4(n, gain), uv: uv))
                    mesh.regions[carrier.rawValue].add(point)
                }
                mesh.indices += [base, base + 1, base + 2, base + 1, base + 3, base + 2, base + 2, base + 3, base + 4]
            }
        }
    }
}

/// Anatomical heads for the animals that previously projected a whole frontal
/// photograph onto a capped loft. Their spare face joints never occupy prop slots.
enum NaturalAnimalHead {
    struct Ring {
        var x, top, bottom, width: Float
        init(_ x: Float, _ top: Float, _ bottom: Float, _ width: Float) {
            self.x = x; self.top = top; self.bottom = bottom; self.width = width
        }
        var shape: V { V(top, bottom, width) }
    }
    static func rings(_ actor: DesktopActor) -> [Ring] {
        switch actor {
        case .corgi:
            return [
                Ring(-0.090, 0.022, -0.023, 0.006), Ring(-0.055, 0.092, -0.063, 0.072),
                Ring(0.005, 0.145, -0.075, 0.104), Ring(0.065, 0.146, -0.068, 0.108),
                Ring(0.118, 0.136, -0.044, 0.095), Ring(0.164, 0.101, -0.039, 0.070),
                Ring(0.213, 0.065, -0.018, 0.044), Ring(0.253, 0.055, 0.026, 0.025),
                Ring(0.268, 0.044, 0.036, 0.002),
            ]
        case .panda:
            return [
                Ring(-0.115, 0.020, -0.020, 0.004), Ring(-0.082, 0.108, -0.091, 0.083),
                Ring(-0.015, 0.151, -0.121, 0.128), Ring(0.060, 0.153, -0.124, 0.136),
                Ring(0.125, 0.131, -0.114, 0.127), Ring(0.165, 0.091, -0.100, 0.106),
                Ring(0.202, 0.035, -0.079, 0.080), Ring(0.238, -0.008, -0.051, 0.038),
                Ring(0.257, -0.025, -0.034, 0.002),
            ]
        case .raccoon:
            return [
                Ring(-0.090, 0.018, -0.021, 0.005), Ring(-0.057, 0.091, -0.059, 0.072),
                Ring(0.004, 0.132, -0.081, 0.105), Ring(0.066, 0.133, -0.082, 0.112),
                Ring(0.120, 0.098, -0.067, 0.094), Ring(0.161, 0.052, -0.052, 0.064),
                Ring(0.211, 0.007, -0.037, 0.031), Ring(0.242, -0.015, -0.025, 0.002),
            ]
        default:
            return [
                Ring(-0.080, 0.020, -0.020, 0.003), Ring(-0.050, 0.091, -0.047, 0.058),
                Ring(0.005, 0.126, -0.068, 0.091), Ring(0.060, 0.117, -0.066, 0.093),
                Ring(0.100, 0.090, -0.038, 0.070), Ring(0.132, 0.060, -0.012, 0.049),
                Ring(0.157, 0.035, 0.005, 0.023), Ring(0.166, 0.022, 0.015, 0.002),
            ]
        }
    }
    private static func section(_ actor: DesktopActor, _ x: Float) -> V {
        section(rings(actor), x)
    }
    private static func section(_ list: [Ring], _ x: Float) -> V {
        let i = min(list.count - 2, max(0, (0..<(list.count - 1)).first { x <= list[$0 + 1].x } ?? list.count - 2))
        let a = list[i], b = list[i + 1], before = list[max(0, i - 1)], after = list[min(list.count - 1, i + 2)]
        let span = b.x - a.x, t = sat((x - a.x) / span)
        let m = (b.shape - before.shape) / max(0.001, b.x - before.x) * span
        let n = (after.shape - a.shape) / max(0.001, after.x - a.x) * span
        let value =
            (2 * t * t * t - 3 * t * t + 1) * a.shape + (t * t * t - 2 * t * t + t) * m
            + (-2 * t * t * t + 3 * t * t) * b.shape + (t * t * t - t * t) * n
        return V(value.x, value.y, max(0.001, value.z))
    }
    private static func surface(_ actor: DesktopActor, _ x: Float, _ angle: Float) -> V {
        let shape = section(actor, x)
        var p = V(x, (shape.x + shape.y) * 0.5 + (shape.x - shape.y) * 0.5 * cos(angle), shape.z * sin(angle))
        if actor != .rabbit {
            let eye = WildPortrait.study(actor).eye
            let at = section(actor, eye.x)
            let c = (eye.y - (at.x + at.y) * 0.5) / ((at.x - at.y) * 0.5)
            let full = at.z * sqrt(max(0.01, 1 - c * c))
            let inset = max(0, min(0.45, 1 - eye.z / full))
            let pocket = exp(-pow((x - eye.x) / 0.036, 2) - pow((p.y - eye.y) / 0.032, 2))
            p.z *= 1 - inset * pocket
        }
        return p
    }
    static func page(_ actor: DesktopActor) -> CGImage? { WildPortrait.page(actor) }

    private static func eye(_ actor: DesktopActor, side: Float) -> (at: V, axes: Rotation, radius: Float) {
        let s = WildPortrait.study(actor)
        let forward: V =
            actor == .panda
            ? V(0.95, 0.04, side * 0.31)
            : actor == .raccoon ? V(0.91, 0.07, side * 0.41) : V(0.88, 0.07, side * 0.47)
        let out = simd_normalize(forward), across = simd_normalize(simd_cross(up3, out))
        let r: Float = actor == .corgi ? 0.0135 : actor == .panda ? 0.0125 : 0.0125
        return (
            s.eye * V(1, 1, side) - out * (r * 0.12),
            Rotation(columns: (across, simd_cross(out, across), out)), r
        )
    }
    private static func skull(_ mesh: inout Skin, actor: DesktopActor, page: Int) {
        if actor == .corgi { corgiSkin(&mesh, page: page); return }
        loft(&mesh, actor: actor, page: page, bone: .head, list: rings(actor), origin: .zero, orbit: true)
    }

    /// One closed skin split exactly at the lip. At rest the two boundaries
    /// coincide; fetching opens that boundary without adding another chin.
    private static func corgiSkin(_ mesh: inout Skin, page: Int) {
        let list = rings(.corgi), rows = 64, sides = 48, hinge = V(0.11, -0.031, 0)
        func cut(_ x: Float) -> Float {
            let shape = section(.corgi, x)
            let line = 0.003 + 0.019 * sat((x - 0.15) / 0.09)
            let c = (line - (shape.x + shape.y) * 0.5) / ((shape.x - shape.y) * 0.5)
            let active = ease((x - 0.11) / 0.035) * (1 - ease((x - 0.238) / 0.022))
            return mixf(.pi, acos(max(-1, min(1, c))), active)
        }
        for lower in [false, true] {
            let startX: Float = lower ? 0.11 : list.first!.x
            let endX: Float = lower ? 0.260 : list.last!.x
            let bone: Bone = lower ? .gear : .head, origin: V = lower ? hinge : .zero
            func point(_ x: Float, _ u: Float) -> V {
                let c = cut(x)
                let angle = lower ? c + (2 * .pi - 2 * c) * u : -c + 2 * c * u
                return surface(.corgi, x, angle)
            }
            var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
            for j in 0...rows {
                let x = mixf(startX, endX, Float(j) / Float(rows))
                for i in 0...sides {
                    let u = Float(i) / Float(sides), p = point(x, u)
                    let t = point(min(endX, x + 0.0005), u) - point(max(startX, x - 0.0005), u)
                    let arc = point(x, min(1, u + 0.0005)) - point(x, max(0, u - 0.0005))
                    var n = simd_cross(arc, t)
                    if simd_length_squared(n) < 1e-21 { n = lower ? V(0, -1, 0) : V(0, 1, 0) }
                    points.append((p - origin, simd_normalize(n), nil))
                    if j < rows, i < sides {
                        let a = UInt32(j * (sides + 1) + i), b = a + 1, c = a + UInt32(sides + 1)
                        triangles += [a, b, c, b, c + 1, c]
                    }
                }
            }
            let start = mesh.vertices.count
            mesh.add(bone, Paint(page, 0, 0), points: points, triangles: triangles)
            WildPortrait.project(&mesh, actor: .corgi, page: page, from: start, origin: origin)
        }
    }

    private static func loft(
        _ mesh: inout Skin, actor: DesktopActor, page: Int, bone: Bone, list: [Ring], origin: V, orbit: Bool
    ) {
        let rows = 56, sides = 48
        func point(_ x: Float, _ a: Float) -> V {
            if orbit { return surface(actor, x, a) }
            let s = section(list, x)
            return V(x, (s.x + s.y) * 0.5 + (s.x - s.y) * 0.5 * cos(a), s.z * sin(a))
        }
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        for j in 0...rows {
            let x = mixf(list.first!.x, list.last!.x, Float(j) / Float(rows))
            for i in 0...sides {
                let a = Float(i) / Float(sides) * 2 * .pi, p = point(x, a)
                let t = point(min(list.last!.x, x + 0.0005), a) - point(max(list.first!.x, x - 0.0005), a)
                let arc = point(x, a + 0.001) - point(x, a - 0.001)
                var n = simd_cross(arc, t)
                if simd_length_squared(n) < 1e-21 { n = V(0, cos(a), sin(a)) }
                points.append((p - origin, simd_normalize(n), nil))
                if j < rows, i < sides {
                    let a = UInt32(j * (sides + 1) + i), b = a + 1, c = a + UInt32(sides + 1)
                    triangles += [a, b, c, b, c + 1, c]
                }
            }
        }
        let start = mesh.vertices.count
        mesh.add(bone, Paint(page, 0, 0), points: points, triangles: triangles)
        WildPortrait.project(&mesh, actor: actor, page: page, from: start, origin: origin)
    }

    static func rabbitSkull(_ mesh: inout Skin, page: Int) {
        mesh.remove([.head])
        skull(&mesh, actor: .rabbit, page: page)
    }

    static func build(_ mesh: inout Skin, actor: DesktopActor, page: Int) {
        mesh.remove([.head, .earL, .earR])
        let first = mesh.indices.count
        skull(&mesh, actor: actor, page: page)
        if actor == .panda {
            for side: Float in [-1, 1] {
                let start = mesh.vertices.count
                mesh.ball(
                    .head, Paint(page, 0.087, 0.131), at: V(-0.021, 0.126, side * 0.111),
                    radii: V(0.044, 0.050, 0.026), rot: rx(side * 0.32),
                    patch: UV(0.075, 0.09), rings: 14, sides: 24)
                for i in start..<mesh.vertices.count { mesh.vertices[i].uv.w = -1 }
            }
        } else {
            for (bone, side) in [(Bone.earL, Float(1)), (.earR, Float(-1))] {
                ear(&mesh, bone, actor: actor, page: page, side: side)
            }
        }
        AnimalCoat.grow(
            &mesh, actor: actor, bones: [.head, .earL, .earR],
            from: first, photographicOnly: false, density: 10500)
        let tip = WildPortrait.study(actor).nose
        let size: V =
            actor == .panda
            ? V(0.014, 0.014, 0.023)
            : actor == .corgi ? V(0.013, 0.013, 0.021) : V(0.011, 0.010, 0.017)
        mesh.ball(
            .head, WildPortrait.nose(page), at: tip, radii: size,
            patch: UV(48 / 768, 48 / 640), rings: 12, sides: 20)
        for side: Float in [-1, 1] {
            let e = eye(actor, side: side), irisBone: Bone = side > 0 ? .tipL : .tipR
            let lidBone: Bone = side > 0 ? .wingL : .wingR
            mesh.ball(
                irisBone, WildPortrait.iris(page),
                radii: V(e.radius, e.radius * 0.88, e.radius * 0.68),
                patch: WildPortrait.irisPatch, rings: 12, sides: 24)
            let start = mesh.vertices.count
            lid(&mesh, lidBone, Paint(page, 0, 0), radius: e.radius)
            WildPortrait.project(
                &mesh, actor: actor, page: page, from: start, origin: e.at, axes: e.axes, frontalOnly: true)
            for k in 0..<4 {
                let f = Float(k),
                    root = V(tip.x - 0.046 - 0.004 * f, tip.y - 0.013 - 0.003 * f, side * (size.z + 0.012))
                let mid = root + V(-0.013, 0.008 - f * 0.006, side * (0.029 + f * 0.004))
                let end = mid + V(-0.018, -0.004 - f * 0.003, side * (0.026 + f * 0.004))
                mesh.rod(
                    .head, WildPortrait.pale(page), from: root, to: mid,
                    radius: 0.00035, end: 0.00021, rounded: false, sides: 4)
                mesh.rod(
                    .head, WildPortrait.pale(page), from: mid, to: end,
                    radius: 0.00021, end: 0.00008, rounded: false, sides: 4)
            }
        }
        if actor == .corgi { return }
        let jaw: [Ring]
        if actor == .panda {
            jaw = [
                Ring(0.128, -0.065, -0.093, 0.012), Ring(0.167, -0.047, -0.093, 0.064),
                Ring(0.210, -0.040, -0.072, 0.055), Ring(0.243, -0.026, -0.043, 0.023),
                Ring(0.251, -0.028, -0.033, 0.002),
            ]
        } else {
            jaw = [
                Ring(0.113, -0.032, -0.060, 0.010), Ring(0.163, -0.027, -0.059, 0.047),
                Ring(0.207, -0.025, -0.044, 0.030), Ring(0.236, -0.020, -0.029, 0.002),
            ]
        }
        loft(
            &mesh, actor: actor, page: page, bone: .gear, list: jaw,
            origin: V(0.11, -0.031, 0), orbit: false)
    }

    private static func lid(_ mesh: inout Skin, _ bone: Bone, _ paint: Paint, radius: Float) {
        var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
        let rows = 8, sides = 22
        for j in 0...rows {
            for i in 0..<sides {
                let a = Float(j) / Float(rows) * 1.10, b = Float(i) / Float(sides) * 2 * .pi
                let n = V(sin(a) * cos(b), sin(a) * sin(b), cos(a))
                points.append((n * V(radius * 1.06, radius * 0.90, radius * 0.75), n, nil))
                if j < rows {
                    let k = UInt32(j * sides + i), l = UInt32(j * sides + (i + 1) % sides), n = UInt32(sides)
                    triangles += [k, l, k + n, l, l + n, k + n]
                }
            }
        }
        mesh.add(bone, paint, points: points, triangles: triangles)
    }
    private static func ear(_ mesh: inout Skin, _ bone: Bone, actor: DesktopActor, page: Int, side: Float) {
        let dog = actor == .corgi, rows = 18, columns = 18
        let height: Float = dog ? 0.165 : 0.105, half: Float = dog ? 0.052 : 0.043
        let rest = rz(0.068 * side) * rx(side * (dog ? 0.34 : 0.33)) * ry(-0.23 * side)
        let open = rest.transpose * simd_normalize(V(0.83, 0, side * 0.56)), axis = V(0, 1, 0)
        let across = simd_normalize(simd_cross(axis, open))
        for inside in [false, true] {
            var points = [(p: V, n: V, uv: UV?)](), triangles = [UInt32]()
            for j in 0...rows {
                for i in 0...columns {
                    let t = Float(j) / Float(rows), u = Float(i) / Float(columns) * 2 - 1
                    let shape =
                        dog
                        ? sqrt(max(0, 1 - pow((t - 0.17) / 0.83, 2))) * (1 - 0.45 * t)
                        : sqrt(max(0, 1 - pow((t - 0.43) / 0.57, 2)))
                    let width = half * shape * (inside ? 0.84 : 1)
                    let cup = (1 - u * u) * (1 - t * t) * 0.018
                    let p =
                        axis * (t * height - 0.012) + across * (u * width) - open * (cup + (inside ? -0.002 : 0.004))
                    let n = simd_normalize(open * (inside ? 1 : -1) + across * u * 0.25 + axis * t * 0.3)
                    let along = 0.5 + 0.5 * u
                    let photoU =
                        dog
                        ? (inside ? 0.04 + 0.37 * along : 0.07 + 0.08 * along)
                        : (inside ? 0.06 + 0.30 * along : 0.08 + 0.08 * along)
                    let photoV = (dog ? 0.035 : 0.055) + (1 - t) * (dog ? 0.35 : 0.28)
                    points.append((p, n, UV(photoU * 0.5, photoV * 0.8)))
                    if j < rows, i < columns {
                        let a = UInt32(j * (columns + 1) + i), b = a + 1, c = a + UInt32(columns + 1)
                        triangles += [a, b, c, b, c + 1, c]
                    }
                }
            }
            let start = mesh.vertices.count
            mesh.add(bone, Paint(page, 0, 0), points: points, triangles: triangles)
            for i in start..<mesh.vertices.count { mesh.vertices[i].uv.w = -1 }
        }
    }
    static func finish(_ sk: inout Skeleton, _ m: LiveMotion, actor: DesktopActor) {
        let t = Float(m.seconds), slot = floor(t / 3.8)
        let since = t - slot * 3.8 - 0.8 - 0.55 * sin(slot * 2.7)
        var shut = ease(1 - abs(since - 0.09) / 0.09)
        shut = max(shut, 0.45 * Float(m.tired))
        if let take = Take(m), ["chinRest", "leafSort", "treasurePolish"].contains(take.name) {
            shut = max(shut, 0.30 * take.during(0.25, 0.85) * take.w)
        }
        for side: Float in [-1, 1] {
            let e = eye(actor, side: side)
            let look = ry(0.035 * sin(t * 0.8) * side) * rx(0.025 * Float(m.gaze))
            sk.attach(side > 0 ? .tipL : .tipR, to: .head, at: e.at, rot: e.axes * look)
            sk.attach(side > 0 ? .wingL : .wingR, to: .head, at: e.at, rot: e.axes * rx(-1.56 * (1 - shut)))
        }
        let chew =
            Take(m).map {
                ["bamboo", "bambooFlute", "rinse"].contains($0.name) ? 0.045 * abs(sin($0.t * 6)) * $0.w : 0
            } ?? 0
        let held = sat(Float(m.fetched))
        let jaw: Float = actor == .corgi ? 0.55 * held : chew * 0.5
        sk.attach(.gear, to: .head, at: V(0.11, -0.031, 0), rot: rz(-jaw))
    }
}

// MARK: - Animal contact calipers

/// Retain the finished animal skin as support calipers, including its guard
/// hairs. These turn-specific corrections never move a planted paw or a prop.
enum AnimalContact {
    private final class Store: @unchecked Sendable {
        let lock = NSLock()
        /// By whose model it is (GuestFigure.mark).
        var points: [String: [Bone: [V]]] = [:]
    }
    private static let store = Store()

    static func record(_ mesh: Skin, actor: DesktopActor, bones: Set<Bone>) {
        var points: [Bone: [V]] = [:]
        for index in Set(mesh.indices) {
            let vertex = mesh.vertices[Int(index)]
            guard let bone = Bone(rawValue: Int(vertex.point.w)), bones.contains(bone) else { continue }
            points[bone, default: []].append(V(vertex.point.x, vertex.point.y, vertex.point.z))
        }
        // A model bound whole: each point with the bone it mostly follows.
        for bone in bones { points[bone, default: []] += mesh.boundPoints(on: bone) }
        store.lock.withLock { store.points[GuestFigure.mark(actor)] = points }
    }

    static func minimum(_ sk: Skeleton, actor: DesktopActor, bones: [Bone]) -> Float {
        let points = store.lock.withLock { store.points[GuestFigure.mark(actor)] ?? [:] }
        var low = Float.greatestFiniteMagnitude
        for bone in bones {
            let r = sk.basis(bone), at = sk.origin(bone)
            let vertical = V(r.columns.0.y, r.columns.1.y, r.columns.2.y)
            for point in points[bone] ?? [] { low = min(low, at.y + simd_dot(vertical, point)) }
        }
        return low
    }

    /// Roll an elbow's bending plane upward while the shoulder and wrist stay
    /// fixed. Choose the least change that clears the actual furred segments.
    static func clearJoint(
        _ sk: inout Skeleton, actor: DesktopActor, upper: Bone, lower: Bone, end: Bone
    ) {
        let bones = [upper, lower], floor: Float = 0.002
        let initial = minimum(sk, actor: actor, bones: bones)
        guard initial < floor else { return }
        let original = sk, a = sk.origin(upper), b = sk.origin(end), elbow = sk.origin(lower)
        let delta = b - a
        guard simd_length_squared(delta) > 1e-8 else { return }
        let axis = simd_normalize(delta)
        var pole = elbow - a
        pole -= axis * simd_dot(pole, axis)
        var high = up3 - axis * simd_dot(up3, axis)
        guard simd_length_squared(pole) > 1e-8, simd_length_squared(high) > 1e-8 else { return }
        pole = simd_normalize(pole); high = simd_normalize(high)
        let angle = atan2(simd_dot(axis, simd_cross(pole, high)), simd_dot(pole, high))
        let lengths = (simd_distance(a, elbow), simd_distance(elbow, b))
        func candidate(_ amount: Float) -> Skeleton {
            var trial = original
            let bend = rot(axis, angle * amount) * pole
            let reach = trial.limb(upper, lower, from: a, to: b, pole: bend, lengths: lengths)
            trial.lay(upper, from: a, to: reach.joint, stretched: true)
            trial.lay(lower, from: reach.joint, to: b, stretched: true)
            return trial
        }
        var best = original, bestLow = initial, before: Float = 0
        for step in 1...6 {
            let amount = Float(step) / 6, trial = candidate(amount)
            let low = minimum(trial, actor: actor, bones: bones)
            if low > bestLow { best = trial; bestLow = low }
            if low >= floor {
                var lo = before, hi = amount
                for _ in 0..<4 {
                    let middle = (lo + hi) * 0.5, trial = candidate(middle)
                    if minimum(trial, actor: actor, bones: bones) >= floor { hi = middle; best = trial }
                    else { lo = middle }
                }
                break
            }
            before = amount
        }
        sk.joints[upper.rawValue] = best.joints[upper.rawValue]
        sk.joints[lower.rawValue] = best.joints[lower.rawValue]
    }
}

// MARK: - Connected paws

/// One continuous metacarpal, toe fan and planar sole. Toe grooves narrow
/// toward the tips; they are folds in the skin rather than added spheres.
enum AnimalPaws {
    static func build(_ mesh: inout Skin, actor: DesktopActor, paint: Paint? = nil) {
        let feet: [Bone] = [.handL, .handR, .footL, .footR]
        mesh.remove(Set(feet))
        let first = mesh.indices.count
        let feline = [.tabby, .tuxedo, .siamese].contains(actor)
        let sole: Float = feline ? -0.034 : actor == .panda ? -0.057
            : actor == .corgi ? -0.0408 : actor == .raccoon ? -0.04386
            : actor == .fox ? -0.0357 : -0.0415
        for bone in feet {
            let front = bone == .handL || bone == .handR
            var fur = paint ?? Paint(0, front ? 0.65 : 0.30, 0.94)
            fur.at = CoatPattern(actor).leg(front: front, t: 1, side: 0)
            let lo: Float, hi: Float, width: Float, height: Float
            // A cat's paw is round and neat: little longer than it is broad.
            if actor == .tabby { lo = front ? -0.027 : -0.03; hi = front ? 0.05 : 0.054; width = 0.035; height = 0.06 }
            else if feline { lo = -0.033; hi = 0.061; width = 0.0305; height = 0.065 }
            else if actor == .fox { lo = -0.039; hi = 0.066; width = 0.031; height = 0.060 }
            else if actor == .panda { lo = -0.065; hi = 0.106; width = 0.051; height = 0.076 }
            else if actor == .raccoon { lo = -0.035; hi = 0.055; width = 0.029; height = 0.060 }
            else if actor == .corgi { lo = -0.035; hi = 0.081; width = 0.034; height = 0.063 }
            else { lo = front ? -0.030 : -0.038; hi = front ? 0.080 : 0.113; width = front ? 0.032 : 0.035; height = 0.065 }
            shell(&mesh, bone, paint: fur, lo: lo, hi: hi, width: width,
                sole: sole, height: height, toes: actor == .panda ? 5 : 4)
            if actor == .raccoon {
                // Slender mobile digits arise inside the palm; their tips
                // spread slightly instead of reading as a row of beads.
                for i in 0..<5 {
                    let z = (Float(i) - 2) * 0.011
                    let length = 0.041 - 0.004 * abs(Float(i) - 2)
                    shell(&mesh, bone, paint: fur, lo: 0.018, hi: 0.047 + length,
                        width: 0.0055, sole: sole + 0.001, height: 0.029, toes: 0,
                        z: z, fan: z * 0.12)
                }
            }
            if actor != .rabbit {
                let pad = Paint(fur.page, fur.at.x, fur.at.y, gloss: 0.04, light: 0.20)
                let toeCount = actor == .panda ? 5 : 4
                for i in 0..<toeCount {
                    let z = (Float(i) - Float(toeCount - 1) * 0.5) * width * 0.43
                    mesh.ball(bone, pad, at: V(hi * 0.65 - abs(z) * 0.12, sole + 0.0022, z),
                        radii: V(width * 0.30, 0.0022, width * 0.22), rings: 6, sides: 10)
                }
                mesh.ball(bone, pad, at: V(0, sole + 0.0023, 0),
                    radii: V(width * 0.54, 0.0023, width * 0.56), rings: 6, sides: 12)
            }
        }
        AnimalCoat.grow(&mesh, actor: actor, bones: Set(feet), from: first,
            photographicOnly: false, density: 5400, lengthScale: 0.30, sole: sole)
    }

    private static func shell(
        _ mesh: inout Skin, _ bone: Bone, paint: Paint, lo: Float, hi: Float,
        width: Float, sole: Float, height: Float, toes: Int, z: Float = 0, fan: Float = 0
    ) {
        let rows = 34, sides = 32
        func at(_ t: Float, _ angle: Float) -> V {
            let t = sat(t), c = cos(angle), s = sin(angle)
            let cap = pow(max(0, sin(.pi * t)), 0.28)
            let zz = s * width * cap
            // The weight rolls onto fleshy toes. Keep the wrist broad
            // and let the toe knuckles rise just above the pads.
            let instep = 0.62 + 0.48 * exp(-pow((t - 0.24) / 0.28, 2))
                + 0.10 * exp(-pow((t - 0.76) / 0.17, 2))
            let upper = 0.5 + 0.50 * c
            // Heel and toe tips roll up around the load-bearing middle.
            // Retain clearance when a planted paw pitches into a stretch.
            let rocker = height * (0.39 * (1 - ease(t / 0.134)) + 0.22 * ease((t - 0.87) / 0.13))
            var y = sole + 0.002 + rocker + (height * instep - rocker) * cap * upper
            var x = mixf(lo, hi, t)
            if toes > 0 {
                let across = zz / max(0.001, width)
                let groove = pow(0.5 + 0.5 * cos((across + 1) * Float(toes) * .pi), 4)
                let distal = ease((t - 0.56) / 0.27)
                let toe = groove * distal * cap
                y -= min(0.0065, 0.12 * height) * toe * max(0, c)
                x -= 0.005 * toe
            }
            return V(x, max(sole + 0.002, y), zz + z + fan * t)
        }
        var points = [(p: V, n: V, uv: UV?)](), indices = [UInt32]()
        for j in 0...rows {
            let t = Float(j) / Float(rows)
            for i in 0...sides {
                let a = Float(i) / Float(sides) * 2 * .pi, p = at(t, a)
                var n = simd_cross(at(t, a + 0.001) - at(t, a - 0.001),
                    at(min(1, t + 0.001), a) - at(max(0, t - 0.001), a))
                if simd_length_squared(n) < 1e-20 { n = V(0, cos(a), sin(a)) }
                let uv = paint.at + UV((p.x / max(0.01, hi - lo)) * 0.013, -0.012 * cos(a))
                points.append((p, simd_normalize(n), uv))
                if j < rows, i < sides {
                    let a = UInt32(j * (sides + 1) + i), b = a + 1, c = a + UInt32(sides + 1)
                    indices += [a, b, c, b, c + 1, c]
                }
            }
        }
        let start = mesh.vertices.count
        mesh.add(bone, paint.finished(.photograph), points: points, triangles: indices)
        for i in start..<mesh.vertices.count { mesh.vertices[i].uv.z = -1; mesh.vertices[i].uv.w = -1 }
    }
}
