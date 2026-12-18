import AppKit
import LoopCore
import simd

/// The round play balls, with the same surfaces as the carried props. Only
/// the material turns: the softbox stays above the viewer's left shoulder.
@MainActor final class RoundShot {
    private struct Key: Hashable {
        let tennis: Bool
        let turn, roll, pixels: Int
    }
    private struct Frame {
        let image: CGImage
        var used: UInt64
        var bytes: Int { image.bytesPerRow * image.height }
    }
    private var frames = [Key: Frame]()
    private var clock: UInt64 = 0
    private var bytes = 0
    private static let capacity = 64, byteLimit = 8 * 1_024 * 1_024
    /// Transparent clearance, not an enlargement of the physical ball.
    private static let extent: CGFloat = 1.055

    /// No layer is retained, and no trails survive a handoff to another toy.
    /// Keep the bounded cache so picking up and throwing again is inexpensive.
    func rest() {}

    func show(_ ball: LooseBall, on layer: CALayer, in camera: CGRect, scale: CGFloat, pixels: CGFloat) -> Bool {
        guard ball.toy == .soccer || ball.toy == .tennis,
              ball.radius.isFinite, ball.radius > 0,
              scale.isFinite, scale > 0, pixels.isFinite, pixels > 0,
              ball.center.x.isFinite, ball.center.y.isFinite,
              camera.origin.x.isFinite, camera.origin.y.isFinite,
              ball.angle.isFinite, ball.roll.isFinite, ball.opacity.isFinite
        else { return false }
        let side = 2 * ball.radius * scale * Self.extent
        let position = CGPoint(x: (ball.center.x - camera.origin.x) * scale,
                               y: (ball.center.y - camera.origin.y) * scale)
        guard side.isFinite, side > 0, position.x.isFinite, position.y.isFinite else { return false }
        // Eight-pixel steps avoid a new image for every subpoint of zoom.
        // Clamp before conversion, including extremely large valid scales.
        let requested = min(320, max(24, side * pixels))
        let size = Int((requested / 8).rounded(.up)) * 8
        let turns = Self.turns(size), rolls = Self.rolls(size)
        let key = Key(tennis: ball.toy == .tennis,
                      turn: Self.phase(ball.angle, count: turns),
                      roll: Self.phase(ball.roll, count: rolls), pixels: size)
        clock &+= 1
        let image: CGImage
        if var frame = frames[key] {
            frame.used = clock
            frames[key] = frame
            image = frame.image
        } else {
            guard let painted = Self.paint(key) else { return false }
            let frame = Frame(image: painted, used: clock)
            while frames.count >= Self.capacity || bytes + frame.bytes > Self.byteLimit {
                guard let oldest = frames.min(by: { $0.value.used < $1.value.used }) else { break }
                bytes -= oldest.value.bytes
                frames.removeValue(forKey: oldest.key)
            }
            frames[key] = frame
            bytes += frame.bytes
            image = painted
        }
        // Always restore the image and geometry, including on cache hits:
        // this CALayer may have displayed a football or a fallback meanwhile.
        layer.contents = image
        layer.contentsRect = CGRect(x: 0, y: 0, width: 1, height: 1)
        layer.contentsGravity = .resize
        layer.contentsScale = pixels
        layer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        layer.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        layer.position = position
        layer.opacity = Float(min(1, max(0, ball.opacity)))
        layer.setAffineTransform(.identity)
        return true
    }

    private static func turns(_ size: Int) -> Int { max(128, size * 4) }
    private static func rolls(_ size: Int) -> Int { max(64, size * 2) }
    private static func phase(_ angle: CGFloat, count: Int) -> Int {
        let turn = angle.truncatingRemainder(dividingBy: 2 * .pi) / (2 * .pi)
        let n = Int((turn * CGFloat(count)).rounded())
        return (n % count + count) % count
    }

    private typealias V = SIMD3<Float>
    private struct Surface {
        var color: V
        var normal: V
        var gloss: Float
        var shade: Float = 1
    }
    private struct Triangle {
        let center: V
        let edges: [V]
    }
    private struct Panel {
        let center: V
        let edges: [V]
        let triangles: [Triangle]
    }

    /// Truncating an icosahedron at one third is exactly the construction
    /// in SoccerCast.ball: twelve pentagons and twenty curved hexagons.
    private static let panels: [Panel] = {
        let phi = (1 + sqrt(Float(5))) / 2
        var vertices = [V]()
        for a: Float in [-1, 1] { for b: Float in [-1, 1] {
            vertices += [V(0, a, b * phi), V(a, b * phi, 0), V(b * phi, 0, a)]
        } }
        vertices = vertices.map(simd_normalize)
        let edge = simd_length(vertices[0] - vertices[2])
        func adjacent(_ a: Int, _ b: Int) -> Bool {
            abs(simd_length(vertices[a] - vertices[b]) - edge) < 0.01
        }
        func edges(_ corners: [V], toward center: V) -> [V] {
            zip(corners, corners.dropFirst() + [corners[0]]).map { a, b in
                let n = simd_normalize(simd_cross(a, b))
                return simd_dot(n, center) < 0 ? -n : n
            }
        }
        var triangles = [(indices: [Int], face: Triangle)]()
        for a in vertices.indices { for b in vertices.indices where b > a && adjacent(a, b) {
            for c in vertices.indices where c > b && adjacent(a, c) && adjacent(b, c) {
                let points = [vertices[a], vertices[b], vertices[c]]
                let center = simd_normalize(points.reduce(V.zero, +))
                triangles.append(([a, b, c], Triangle(center: center, edges: edges(points, toward: center))))
            }
        } }
        return vertices.indices.map { a in
            let center = vertices[a]
            var corners = vertices.indices.filter { adjacent(a, $0) }.map {
                simd_normalize(vertices[a] * (2.0 / 3) + vertices[$0] * (1.0 / 3))
            }
            let u = simd_normalize(corners[0] - simd_dot(corners[0], center) * center)
            let v = simd_cross(center, u)
            corners.sort { atan2(simd_dot($0, v), simd_dot($0, u)) < atan2(simd_dot($1, v), simd_dot($1, u)) }
            return Panel(center: center, edges: edges(corners, toward: center),
                         triangles: triangles.filter { $0.indices.contains(a) }.map(\.face))
        }
    }()

    private static func soccer(_ p: V, fine: Float, blur: Float) -> Surface {
        var nearest = 0, alignment: Float = -2
        for i in panels.indices {
            let dot = simd_dot(p, panels[i].center)
            if dot > alignment { nearest = i; alignment = dot }
        }
        let panel = panels[nearest]
        var distance: Float = 2, gradient = V.zero
        for edge in panel.edges {
            let d = simd_dot(p, edge)
            if d < distance { distance = d; gradient = edge }
        }
        let signedPentagon = distance
        let black = distance >= 0
        if !black {
            distance = -distance
            gradient = -gradient
            // The middle third of each original icosahedron edge separates
            // two white hexagons. Inside a pentagon that edge is invisible.
            var best = panel.triangles[0], alignment: Float = -2
            for triangle in panel.triangles {
                let dot = simd_dot(p, triangle.center)
                if dot > alignment { alignment = dot; best = triangle }
            }
            for edge in best.edges {
                let d = max(0, simd_dot(p, edge))
                if d < distance { distance = d; gradient = edge }
            }
        }
        let groove = blur > 0 ? band(distance, half: 0.008, blur: blur) : 1 - smooth(0.003, 0.012, distance)
        let pebble = fine > 0 ? noise(p, frequency: 96) : 0
        let grain = 1 + 0.022 * fine * pebble + 0.008 * noise(p, frequency: 19)
        let dark = blur > 0 ? smooth(-blur, blur, signedPentagon) : (black ? Float(1) : 0)
        let leather = mix(rgb(0xECEDE6), rgb(0x15191B), dark) * grain
        let color = mix(leather, rgb(0x63707B) * 0.68, groove)
        let d = distance / 0.014
        let slope = -0.42 * d * exp(-d * d)
        let tangent = gradient - p * simd_dot(p, gradient)
        return Surface(color: color, normal: simd_normalize(p + tangent * slope),
                       gloss: 0.19 * (1 - groove * 0.7), shade: 1 - 0.12 * groove)
    }

    private static func tennis(_ p: V, fine: Float, blur: Float) -> Surface {
        // Same continuous raised cord as CorgiCast.buildHabitKit, not two
        // painted arcs. Its width is 0.0016 / 0.054 of the ball's radius.
        let rho2 = max(0.0001, p.x * p.x + p.z * p.z)
        let longitude = atan2(p.z, p.x)
        let latitude = asin(min(1, max(-1, p.y)))
        let delta = latitude - 0.58 * sin(2 * longitude)
        let gradient = (V(0, 1, 0) - p * p.y) / sqrt(rho2)
            - 1.16 * cos(2 * longitude) * V(-p.z, 0, p.x) / rho2
        let length = max(0.001, simd_length(gradient))
        // Near the poles the longitude is ill-conditioned, but the cord
        // cannot reach them. Do not invent a seam there by dividing by it.
        let distance = abs(p.y) > 0.88 ? Float(1) : abs(delta) / length
        let cord = blur > 0 ? band(distance, half: 0.030, blur: blur) : 1 - smooth(0.022, 0.038, distance)
        let nap = fine > 0 ? noise(p, frequency: 109) : 0
        let grain = 1 + fine * 0.070 * nap + 0.012 * noise(p, frequency: 23)
        let color = mix(rgb(0xCBDC48) * grain, rgb(0xFFFBEA), cord)
        let d = distance / 0.030
        let slope = (delta < 0 ? Float(-1) : 1) * 0.32 * d * exp(-d * d)
        return Surface(color: color, normal: simd_normalize(p + gradient / length * slope), gloss: 0)
    }

    /// Shadow-free counterpart of Kinetic's directional softbox. No light
    /// is baked into the material coordinates, so backspin never drags the
    /// highlight around the edge of the ball.
    private static func light(_ surface: Surface, normal n: V, tennis: Bool) -> V {
        let key = V(-0.432, 0.760, 0.485)
        let sky = n.y * 0.5 + 0.5
        let top = sat(simd_dot(n, key) * 0.88 + 0.12)
        let ambient = mix(V(0.435, 0.403, 0.386), V(0.68, 0.728, 0.808), sky)
        let direct = V(0.865, 0.816, 0.743) * top
        // SoccerCast's stronger key and restrained saturation; the corgi
        // uses the default Grade. Ground and actor occlusion stay external.
        let illumination = mix(V(repeating: 0.98), ambient + direct, tennis ? 0.9207 : 1.1904)
            * (1 - (tennis ? Float(0.085) : 0.18275) * smooth(0.12, 0.96, -n.y))
        var radiance = surface.color * surface.color * illumination * surface.shade
        let gloss = surface.gloss
        let half = simd_normalize(key + V(0, 0, 1))
        let ndh = max(0, simd_dot(n, half))
        let rough = 0.79 + (0.195 - 0.79) * gloss
        let a2 = rough * rough, den = ndh * ndh * (a2 - 1) + 1
        let specular = (0.003 + 0.047 * gloss) * a2 / max(0.001, den * den) * top
        let reflected = 2 * n.z * n - V(0, 0, 1)
        let strip = smooth(0.76, 0.98, simd_dot(reflected, V(0.870, 0.33, 0.369)))
        let edge = max(0, 1 - n.z), edge2 = edge * edge
        let reflection = gloss * (strip * (0.055 + 0.12 * gloss) + edge2 * edge2 * (0.03 + 0.12 * sky))
        radiance += specular * V(1, 0.968, 0.925) + reflection * V(0.77, 0.88, 1)
        var color = V(sqrt(max(0, radiance.x)), sqrt(max(0, radiance.y)), sqrt(max(0, radiance.z)))
        let rim = edge2 * edge * sat(n.y * 0.75 - n.x * 0.46)
        color += rim * (tennis ? V(0.031, 0.041, 0.052) * 0.74 : V(0.023, 0.031, 0.041) * 0.481)
        if !tennis {
            let grey = simd_dot(color, V(0.299, 0.587, 0.114))
            color = (mix(V(repeating: grey), color, 0.92) - V(repeating: 0.5)) * 1.02 + V(repeating: 0.5)
            color = color * 0.97 + V(0.03, 0.004, -0.03) * 0.015
        }
        for i in 0..<3 {
            let high = max(0, color[i] - 0.88)
            color[i] = sat(min(color[i], 0.88) + high * 0.14 / (high + 0.14))
        }
        return color
    }

    private static func paint(_ key: Key) -> CGImage? {
        let size = key.pixels
        let angle = Float(key.turn) * 2 * .pi / Float(turns(size))
        let roll = Float(key.roll) * 2 * .pi / Float(rolls(size))
        // SoccerCast's neutral ball has this slight pitch and yaw. Use the
        // same frame for a seam that can leave either side of the character.
        let x = rotation(V(1, 0, 0), 0.20 + roll)
        let y = rotation(V(0, 1, 0), 0.15)
        let z = rotation(V(0, 0, 1), angle)
        let turn = z * y * x, inverse = turn.transpose
        let extent = Float(Self.extent)
        let fine = smooth(80, 220, Float(size))
        let texel = 2 * extent / Float(size)
        // At desktop sizes a filtered surface sample is both smoother and
        // cheaper than four point samples of subpixel seams. Larger views
        // retain four samples to resolve the leather and felt grain.
        let filtered = size <= 64
        let offsets: [Float] = filtered ? [0.5] : [0.25, 0.75]
        let samples: Float = filtered ? 1 : 4
        var bytes = [UInt8](repeating: 0, count: size * size * 4)
        // Partially covered pixels are premultiplied for CALayer.
        for row in 0..<size { for col in 0..<size {
            var color = V.zero, coverage: Float = 0
            for dy in offsets { for dx in offsets {
                let sx = ((Float(col) + dx) / Float(size) * 2 - 1) * extent
                let sy = (1 - (Float(row) + dy) / Float(size) * 2) * extent
                let radius2 = sx * sx + sy * sy
                let alpha: Float
                let normal: V
                if filtered {
                    let radius = sqrt(radius2)
                    let half = texel * 0.5 * (abs(sx) + abs(sy)) / max(0.001, radius)
                    alpha = 1 - smooth(1 - half, 1 + half, radius)
                    guard alpha > 0 else { continue }
                    normal = radius2 >= 1 ? V(sx / radius, sy / radius, 0) : V(sx, sy, sqrt(1 - radius2))
                } else {
                    guard radius2 < 1 else { continue }
                    alpha = 1
                    normal = V(sx, sy, sqrt(1 - radius2))
                }
                let local = inverse * normal
                let blur = filtered ? texel * 0.4 / max(0.35, normal.z) : 0
                let surface = key.tennis ? tennis(local, fine: fine, blur: blur) : soccer(local, fine: fine, blur: blur)
                color += light(surface, normal: turn * surface.normal, tennis: key.tennis) * alpha
                coverage += alpha
            } }
            let q = (row * size + col) * 4
            bytes[q] = UInt8(sat(color.x / samples) * 255)
            bytes[q + 1] = UInt8(sat(color.y / samples) * 255)
            bytes[q + 2] = UInt8(sat(color.z / samples) * 255)
            bytes[q + 3] = UInt8(coverage * 255 / samples)
        } }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: size * 4, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    private static func rotation(_ axis: V, _ angle: Float) -> simd_float3x3 {
        simd_float3x3(simd_quatf(angle: angle, axis: axis))
    }
    private static func rgb(_ hex: Int) -> V {
        V(Float((hex >> 16) & 255), Float((hex >> 8) & 255), Float(hex & 255)) / 255
    }
    /// Irregular fibers in ball space. Sine lattices make concentric moire
    /// bands on a curved surface; this grain has no preferred direction.
    private static func noise(_ p: V, frequency: Float) -> Float {
        let x = UInt32(truncatingIfNeeded: Int32(floor(p.x * frequency)))
        let y = UInt32(truncatingIfNeeded: Int32(floor(p.y * frequency)))
        let z = UInt32(truncatingIfNeeded: Int32(floor(p.z * frequency)))
        var hash = (x &* 73_856_093) ^ (y &* 19_349_663) ^ (z &* 83_492_791)
        hash ^= hash >> 16; hash &*= 0x7FEB352D
        hash ^= hash >> 15; hash &*= 0x846CA68B
        hash ^= hash >> 16
        return Float(hash & 65_535) / 65_535 - 0.5
    }
    private static func mix(_ a: V, _ b: V, _ t: Float) -> V { a + (b - a) * t }
    private static func sat(_ x: Float) -> Float { min(1, max(0, x)) }
    private static func band(_ distance: Float, half: Float, blur: Float) -> Float {
        sat((distance + half + blur) / (2 * blur)) - sat((distance - half + blur) / (2 * blur))
    }
    private static func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
        let t = sat((x - a) / (b - a))
        return t * t * (3 - 2 * t)
    }
}
