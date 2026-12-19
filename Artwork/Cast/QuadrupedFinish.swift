import CoreGraphics
import Foundation
import LoopCore
import simd

/// Baked quadruped albedo and anatomy. These surfaces use the existing
/// articulated joints; nothing is rebuilt or sampled on the display path.
enum QuadrupedFinish {
    static func pages(_ actor: DesktopActor) -> [CGImage] {
        [CoatPattern.photograph(actor)].compactMap { $0 }
    }

    static func paw(_ page: Int) -> Paint { Paint(page, 0.25, 0.94) }

    static func limbs(_ mesh: inout Skin, actor: DesktopActor, page: Int) {
        guard page < mesh.textile.swatches.count else { return }
        QuadrupedContour.finish(&mesh, actor: actor, page: page)
        let pattern = CoatPattern(actor)
        let rig = Quadruped(actor).pose(LiveMotion(), view: .wall)
        let front: [[Bone]] = [[.armL, .elbowL, .wristL], [.armR, .elbowR, .wristR]]
        let back: [[Bone]] = [[.thighL, .calfL, .shinL], [.thighR, .calfR, .shinR]]
        let bones = Set((front + back).flatMap { $0 })
        let surfaceBones = actor == .tuxedo ? bones : bones.union([.neck])
        mesh.remove(surfaceBones)
        let first = mesh.indices.count
        let scale: Float
        switch actor {
        case .panda: scale = 1.86
        case .corgi: scale = 1.17
        case .raccoon: scale = 1.15
        case .rabbit: scale = 1.08
        case .siamese: scale = 0.91
        default: scale = 1
        }
        for (front, chains) in [(true, front), (false, back)] {
            for chain in chains {
                let total = chain.reduce(Float(0)) { $0 + rig.rests[$1.rawValue] }
                var start: Float = 0
                for (part, bone) in chain.enumerated() {
                    let length = rig.rests[bone.rawValue]
                    let a: Float, b: Float, middle: Float
                    switch part {
                    // The tabby, a young cat, has a slim thigh that the flank
                    // takes in, not a ham standing off it; below it a kitten's
                    // legs are soft and thick with fluff down to big round paws,
                    // a quarter as broad as they are long, not bare shanks.
                    case 0 where actor == .tabby:
                        a = front ? 0.048 : 0.064; b = front ? 0.036 : 0.046; middle = front ? 0.044 : 0.05
                    case 1 where actor == .tabby:
                        a = front ? 0.037 : 0.047; b = 0.03; middle = front ? 0.034 : 0.038
                    case _ where actor == .tabby: a = 0.03; b = 0.031; middle = 0.028
                    case 0: a = front ? 0.050 : 0.078; b = front ? 0.029 : 0.042; middle = front ? 0.047 : 0.074
                    case 1: a = front ? 0.030 : 0.042; b = 0.022; middle = front ? 0.027 : 0.031
                    default: a = 0.023; b = 0.024; middle = 0.021
                    }
                    // The tabby's thigh and upper arm are broad from front to
                    // back and flat against the body, as muscle under skin is,
                    // so the flank runs onto them without a crease.
                    let flat = actor == .tabby && part == 0
                    segment(&mesh, bone, pattern: pattern, front: front, page: page, length: length, start: a * scale,
                        end: b * scale, middle: middle * scale,
                        uvStart: start / total, uvEnd: (start + length) / total, proximal: part == 0,
                        long: flat ? (front ? 1.06 : 1.0) : 1, depth: flat ? (front ? 0.78 : 0.8) : 0.86)
                    start += length
                }
            }
        }
        let collar = rig.rests[Bone.neck.rawValue]
        if actor != .tuxedo {
            // The old short, broad capsule had abrupt cap-normal changes.
            // A C1 radius profile keeps a lifted collar round in motion.
            let neckScale: Float = actor == .panda ? 1.46 : actor == .raccoon ? 1.14
                : actor == .rabbit ? 1.10 : actor == .corgi ? 1.095 : actor == .fox ? 1.025 : 1
            // The tabby's neck runs up from its withers to a head it carries
            // forward: a young cat's ruff, thick all the way and widest at
            // its big head, so the throat meets the jaw.
            let tabby = actor == .tabby
            segment(&mesh, .neck, pattern: pattern, front: true, page: page, length: collar,
                start: (tabby ? 0.104 : 0.115) * neckScale, end: (tabby ? 0.1 : 0.070) * neckScale,
                middle: (tabby ? 0.104 : 0.100) * neckScale,
                uvStart: 0, uvEnd: 1, proximal: false, rounded: true, crest: tabby ? 0.01 : 0)
        }
        AnimalCoat.grow(&mesh, actor: actor, bones: surfaceBones, from: first,
            photographicOnly: false, density: 5600, lengthScale: 0.78)
        if actor != .tuxedo {
            // Real-colour guard hairs overlap the moving skull/neck join.
            // The tabby's is a young cat's soft ruff.
            AnimalCoat.grow(&mesh, actor: actor, bones: [.neck], photographicOnly: false,
                density: 11500, lengthScale: actor == .tabby ? 1.1 : 0.66, accept: { $0.y < -0.72 * collar })

        }

    }

    private static func segment(
        _ mesh: inout Skin, _ bone: Bone, pattern: CoatPattern, front: Bool, page: Int, length: Float, start: Float,
        end: Float, middle: Float, uvStart: Float, uvEnd: Float, proximal: Bool, rounded: Bool = false,
        long: Float = 1, depth: Float = 0.86, crest: Float = 0
    ) {
        let rows = 32, sides = 28
        let cap: Float = proximal ? min(start * 0.75, length * 0.40) : min(0.022, 0.20 * length)
        let startCap = rounded ? start * 0.77 : cap
        let endCap = rounded ? end * 0.77 : cap
        var points = [(p: V, n: V, uv: UV?)](), indices = [UInt32]()
        func point(_ row: Float, _ angle: Float) -> V {
            let t = sat((row - 0.10) / 0.80)
            let r = mixf(start, end, ease(t)) + pow(sin(.pi * t), 2) * (middle - (start + end) * 0.5)
            let round = row < 0.10 ? sin(max(0.0001, row / 0.10) * .pi / 2)
                : row > 0.90 ? sin(max(0.0001, (1 - row) / 0.10) * .pi / 2) : 1
            let y = -length * t + (row < 0.10 ? startCap * cos(row / 0.10 * .pi / 2)
                : row > 0.90 ? -endCap * cos((1 - row) / 0.10 * .pi / 2) : 0)
            let flex = 0.006 * pow(sin(.pi * t), 2)
            let side: Float = [.armL, .thighL].contains(bone) ? 1 : -1
            let inset = proximal ? side * start * 0.35 * (1 - ease(t / 0.48)) * (depth / 0.86) : 0
            // The nape: the top of a neck thickens towards the skull and
            // meets the back of the head without a step.
            let nape = crest * pow(max(0, cos(angle)), 1.5) * exp(-pow((t - 0.72) / 0.32, 2)) * round
            return V(cos(angle) * r * round * long - flex + nape, y, sin(angle) * r * round * depth - inset)
        }
        for j in 0...rows {
            let t = Float(j) / Float(rows)
            for i in 0...sides {
                let angle = Float(i) / Float(sides) * 2 * .pi, p = point(t, angle)
                var n = simd_cross(point(t, angle + 0.001) - point(t, angle - 0.001),
                    point(min(1, t + 0.001), angle) - point(max(0, t - 0.001), angle))
                if simd_length_squared(n) < 1e-20 { n = V(cos(angle), 0, sin(angle)) }
                let along = mixf(uvStart, uvEnd, sat((t - 0.10) / 0.80))
                let uv = bone == .neck ? pattern.collar(t: along, side: -cos(angle))
                    : pattern.leg(front: front, t: along, side: cos(angle))
                points.append((p, simd_normalize(n), uv))
                if j < rows, i < sides {
                    let a = UInt32(j * (sides + 1) + i), b = a + 1, c = a + UInt32(sides + 1)
                    indices += [a, b, c, b, c + 1, c]
                }
            }
        }
        let first = mesh.vertices.count
        mesh.add(bone, Paint(page, 0.25, 0.5).finished(.photograph), points: points, triangles: indices)
        for i in first..<mesh.vertices.count { mesh.vertices[i].uv.z = -1; mesh.vertices[i].uv.w = -1 }
    }

    /// Discard vertices removed with the old photo lofts and joint caps.
    /// This runs once, before GPU upload and the existing contact calipers.
    static func settleBelly(_ mesh: inout Skin, actor: DesktopActor) {
        guard actor == .tabby else { return }
        // The posterior ventral coat should round into the seated haunch,
        // not leave a little hanging flap under the load-bearing rump.
        for i in mesh.vertices.indices {
            let p = mesh.vertices[i].point
            guard [Bone.cloth0.rawValue, Bone.cloth1.rawValue, Bone.cloth2.rawValue].contains(Int(p.w)) else { continue }
            let weight = ease((-p.x - 0.24) / 0.08) * ease((-p.y - 0.05) / 0.05)
            mesh.vertices[i].point.y += 0.014 * weight
        }
    }

    static func compact(_ mesh: inout Skin) {
        var remap = [Int](repeating: -1, count: mesh.vertices.count)
        var vertices = [MeshPoint](), indices = [UInt32]()
        vertices.reserveCapacity(mesh.vertices.count); indices.reserveCapacity(mesh.indices.count)
        var regions = [Region](repeating: Region(), count: Bone.allCases.count)
        for old in mesh.indices {
            let i = Int(old)
            if remap[i] < 0 {
                let v = mesh.vertices[i]
                remap[i] = vertices.count; vertices.append(v)
                regions[Int(v.point.w)].add(V(v.point.x, v.point.y, v.point.z))
            }
            indices.append(UInt32(remap[i]))
        }
        mesh.vertices = vertices; mesh.indices = indices; mesh.regions = regions
    }
}
