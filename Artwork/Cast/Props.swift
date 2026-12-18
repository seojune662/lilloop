import CoreGraphics
import Foundation
import simd

/// How a surface made in code looks: a spot on a page for its colour, and
/// how it takes the light.
struct Paint {
    // Negative texture coordinates are free on a single painted surface.
    // Keep the values in sync with the finish branches in Kinetic.metal.
    enum Material: Float {
        case plain = -1, metal = -2, woven = -3, enamel = -4, glass = -5, rubber = -6, photograph = -7, mineral = -8
        case skin = -9, hair = -10, goldVisor = -11
    }
    var material: Material = .plain
    var page: Int
    /// On the page, from 0 to 1 from its top left corner.
    var at: UV
    /// From matte (0) to polished (1): a helmet, a visor, a wet nose.
    var gloss: Float
    /// How much it shines by itself (0…1): a lamp, a screen, an eye in the dark.
    var glow: Float
    /// Gain on its colour.
    var light: Float
    init(_ page: Int, _ x: Float, _ y: Float, gloss: Float = 0, glow: Float = 0, light: Float = 1) {
        self.page = page; at = UV(x, y); self.gloss = gloss; self.glow = glow; self.light = light
    }
    func finished(_ kind: Material) -> Self {
        var result = self
        result.material = kind
        return result
    }
    /// What the shader reads in the fourth texture coordinate.
    var finish: Float {
        if material == .photograph { return -1 }
        return glow > 0 ? 2 + min(1, glow) : min(1, max(0, gloss))
    }
}

/// A page of flat colours, eight to a row, for parts that need no picture.
struct Swatches {
    static let cell = 32
    let colors: [Int]
    init(_ colors: [Int]) { self.colors = colors }
    private var rows: Int { max(1, (colors.count + 7) / 8) }
    func page() -> CGImage? {
        let cell = CGFloat(Self.cell)
        return paintPage(width: 8 * Self.cell, height: rows * Self.cell) { c in
            for (i, color) in colors.enumerated() {
                c.setFillColor(
                    CGColor(
                        srgbRed: CGFloat(color >> 16 & 255) / 255, green: CGFloat(color >> 8 & 255) / 255,
                        blue: CGFloat(color & 255) / 255, alpha: 1))
                c.fill(CGRect(x: CGFloat(i % 8) * cell, y: CGFloat(i / 8) * cell, width: cell, height: cell))
            }
        }
    }
    /// The colour at `index`, when this is page `page` of the texture.
    func paint(_ index: Int, on page: Int, gloss: Float = 0, glow: Float = 0, light: Float = 1) -> Paint {
        Paint(
            page, (Float(index % 8) + 0.5) / 8, (Float(index / 8) + 0.5) / Float(rows), gloss: gloss, glow: glow,
            light: light)
    }
}

/// Paint a page in code. The context has its origin at the top left, in
/// pixels, so a point (x, y) here is the page coordinate (x/width, y/height).
/// What is left unpainted is transparent and is cut out when drawn.
func paintPage(width: Int = 256, height: Int = 256, _ draw: (CGContext) -> Void) -> CGImage? {
    guard
        let c = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    c.clear(CGRect(x: 0, y: 0, width: width, height: height))
    c.translateBy(x: 0, y: CGFloat(height))
    c.scaleBy(x: 1, y: -1)
    draw(c)
    return c.makeImage()
}

extension Skin {
    /// Triangles on one bone. Points and normals are in the bone's own
    /// axes. `uv`, when given, is a place on the paint's page instead of
    /// its one spot, for a part that carries a picture.
    mutating func add(_ bone: Bone, _ paint: Paint, points: [(p: V, n: V, uv: UV?)], triangles: [UInt32]) {
        let page = self[paint.page]
        let base = UInt32(vertices.count)
        var bounds = regions[bone.rawValue]
        for point in points {
            bounds.add(point.p)
            let uv = page.tex(point.uv ?? paint.at)
            let n = simd_length_squared(point.n) > 1e-12 ? simd_normalize(point.n) : front3
            vertices.append(
                MeshPoint(
                    point: V4(point.p, Float(bone.rawValue)), normal: V4(n, paint.light),
                    uv: V4(uv.x, uv.y, paint.material.rawValue, paint.finish)))
        }
        regions[bone.rawValue] = bounds
        indices.append(contentsOf: triangles.map { base + $0 })
    }

    /// A rounded block: an ellipsoid with its sides flattened. `square` 1 is
    /// a ball; the larger it is the more of a box.
    mutating func block(
        _ bone: Bone, _ paint: Paint, at centre: V = .zero, radii: V, rot: Rotation = eye3, square: Float = 2,
        rings: Int = 10, sides: Int = 18
    ) {
        let e = 1 / max(1, square)
        func pw(_ v: Float, _ e: Float) -> Float { v < 0 ? -pow(-v, e) : pow(v, e) }
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        for j in 0...rings {
            let phi = (Float(j) / Float(rings) - 0.5) * Float.pi
            let cp = cos(phi), sp = sin(phi)
            for i in 0..<sides {
                let theta = Float(i) / Float(sides) * 2 * Float.pi
                let ct = cos(theta), st = sin(theta)
                let unit = V(pw(cp, e) * pw(ct, e), pw(sp, e), pw(cp, e) * pw(st, e))
                let n = V(pw(cp, 2 - e) * pw(ct, 2 - e), pw(sp, 2 - e), pw(cp, 2 - e) * pw(st, 2 - e)) / radii
                points.append((centre + rot * (unit * radii), rot * n, nil))
                if j < rings {
                    let a = UInt32(j * sides + i), b = UInt32(j * sides + (i + 1) % sides), n = UInt32(sides)
                    triangles += [a, b, a + n, b, b + n, a + n]
                }
            }
        }
        add(bone, paint, points: points, triangles: triangles)
    }

    /// An ellipsoid. With `patch`, the page is wrapped onto its front (the
    /// side at +z of `rot`): `paint.at` in the middle, `patch` the half
    /// size of the picture on the page.
    mutating func ball(
        _ bone: Bone, _ paint: Paint, at centre: V = .zero, radii: V, rot: Rotation = eye3, patch: UV? = nil,
        rings: Int = 12, sides: Int = 18
    ) {
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        for j in 0...rings {
            let phi = (Float(j) / Float(rings) - 0.5) * Float.pi
            for i in 0..<sides {
                let theta = Float(i) / Float(sides) * 2 * Float.pi
                let unit = V(cos(theta) * cos(phi), sin(phi), sin(theta) * cos(phi))
                let uv = patch.map { paint.at + UV(unit.x, -unit.y) * $0 }
                points.append((centre + rot * (unit * radii), rot * (unit / radii), uv))
                if j < rings {
                    let a = UInt32(j * sides + i), b = UInt32(j * sides + (i + 1) % sides), n = UInt32(sides)
                    triangles += [a, b, a + n, b, b + n, a + n]
                }
            }
        }
        add(bone, paint, points: points, triangles: triangles)
    }

    /// A shape turned on a lathe about the y axis of `rot`: a list of
    /// heights and radii from one end to the other. A radius of 0 closes
    /// an end. `squash` flattens it front to back. A cone, a bowl, a
    /// bottle, a hat, a stick of bamboo.
    mutating func lathe(
        _ bone: Bone, _ paint: Paint, at centre: V = .zero, rot: Rotation = eye3, profile: [(y: Float, r: Float)],
        squash: Float = 1, sides: Int = 16
    ) {
        guard profile.count >= 2 else { return }
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        for (j, ring) in profile.enumerated() {
            let before = profile[max(0, j - 1)], after = profile[min(profile.count - 1, j + 1)]
            // The outward normal of the profile, in the plane of radius and height.
            var slope = UV(after.y - before.y, before.r - after.r)
            if simd_length_squared(slope) < 1e-12 { slope = UV(1, 0) }
            slope = simd_normalize(slope)
            for i in 0..<sides {
                let theta = Float(i) / Float(sides) * 2 * Float.pi
                let c = cos(theta), s = sin(theta)
                let p = V(c * ring.r, ring.y, s * ring.r * squash)
                let n = V(c * slope.x, slope.y, s * slope.x / max(0.05, squash))
                points.append((centre + rot * p, rot * n, nil))
                if j < profile.count - 1 {
                    let a = UInt32(j * sides + i), b = UInt32(j * sides + (i + 1) % sides), n = UInt32(sides)
                    triangles += [a, b, a + n, b, b + n, a + n]
                }
            }
        }
        add(bone, paint, points: points, triangles: triangles)
    }

    /// A rod from one point to another, rounded at both ends unless told
    /// otherwise: a stick, a finger, a strap, a whisker. `end` tapers it.
    mutating func rod(
        _ bone: Bone, _ paint: Paint, from a: V, to b: V, radius: Float, end: Float? = nil, rounded: Bool = true,
        squash: Float = 1, sides: Int = 10
    ) {
        let d = b - a
        let length = simd_length(d)
        guard length > 0.00001 else { return }
        let r1 = end ?? radius
        var profile = [(y: Float, r: Float)]()
        let steps = rounded ? 4 : 0
        for k in 0...steps where rounded {
            let angle = (Float(k) / Float(steps) - 1) * Float.pi / 2
            profile.append((y: radius * sin(angle), r: max(0.00001, radius * cos(angle))))
        }
        if !rounded { profile += [(0, 0.00001), (0, radius)] }
        profile.append((y: length, r: r1))
        for k in 0...steps where rounded && k > 0 {
            let angle = Float(k) / Float(steps) * Float.pi / 2
            profile.append((y: length + r1 * sin(angle), r: max(0.00001, r1 * cos(angle))))
        }
        if !rounded { profile.append((length, 0.00001)) }
        lathe(bone, paint, at: a, rot: Skeleton.swing(from: up3, to: d), profile: profile, squash: squash, sides: sides)
    }

    /// A block with flat faces: `size` is its full width, height and depth.
    mutating func box(_ bone: Bone, _ paint: Paint, at centre: V = .zero, size: V, rot: Rotation = eye3) {
        let h = size * 0.5
        let faces: [(n: V, u: V, v: V)] = [
            (right3, front3, up3), (-right3, -front3, up3), (up3, right3, front3), (-up3, right3, -front3),
            (front3, -right3, up3), (-front3, right3, up3),
        ]
        var points = [(p: V, n: V, uv: UV?)]()
        var triangles = [UInt32]()
        for face in faces {
            let first = UInt32(points.count)
            for (a, b) in [(-1, -1), (1, -1), (1, 1), (-1, 1)] as [(Float, Float)] {
                let p = (face.n + face.u * a + face.v * b) * h
                points.append((centre + rot * p, rot * face.n, nil))
            }
            triangles += [first, first + 1, first + 2, first, first + 2, first + 3]
        }
        add(bone, paint, points: points, triangles: triangles)
    }

    /// A flat picture, seen from both sides and cut out where its page is
    /// transparent: a star, a note of music, a feather, the letters Zzz.
    /// `from` and `to` are the corners of the picture on the page; `size`
    /// is its width and height on the body, in the x–y plane of `rot`.
    mutating func card(
        _ bone: Bone, page: Int, from: UV = UV(0, 0), to: UV = UV(1, 1), at centre: V = .zero, size: UV,
        rot: Rotation = eye3, gloss: Float = 0, glow: Float = 0, light: Float = 1
    ) {
        let paint = Paint(page, from.x, from.y, gloss: gloss, glow: glow, light: light)
        let h = size * 0.5
        let corners: [(V, UV)] = [
            (V(-h.x, -h.y, 0), UV(from.x, to.y)), (V(h.x, -h.y, 0), UV(to.x, to.y)),
            (V(h.x, h.y, 0), UV(to.x, from.y)), (V(-h.x, h.y, 0), UV(from.x, from.y)),
        ]
        add(
            bone, paint, points: corners.map { (centre + rot * $0.0, rot * front3, $0.1) },
            triangles: [0, 1, 2, 0, 2, 3])
    }

    /// Take away everything the rig built on these bones, to make it again.
    mutating func remove(_ bones: Set<Bone>) {
        let gone = Set(bones.map { Float($0.rawValue) })
        var kept = [UInt32]()
        kept.reserveCapacity(indices.count)
        for t in stride(from: 0, to: indices.count - 2, by: 3) {
            let corner = [indices[t], indices[t + 1], indices[t + 2]]
            if corner.contains(where: { gone.contains(vertices[Int($0)].point.w) }) { continue }
            kept += corner
        }
        indices = kept
        for bone in bones { regions[bone.rawValue] = Region() }
    }
}
