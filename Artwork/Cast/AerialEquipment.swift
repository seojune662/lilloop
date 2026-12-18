import CoreGraphics
import Foundation
import simd

/// Reuses the studio's original leather photograph, with quiet dye and
/// restrained wear. These small immutable pages are made once per costume.
enum AerialEquipment {
    private static let boots: [CGImage?] = [0xA17F45, 0x263B4B].map { dye in
        guard let original = FieldCloth.leather.page else { return nil }
        let w = 256
        guard let c = CGContext(data: nil, width: w, height: w, bitsPerComponent: 8,
            bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.draw(original, in: CGRect(x: 0, y: 0, width: w, height: w))
        guard let data = c.data else { return nil }
        let bytes = data.bindMemory(to: UInt8.self, capacity: w * w * 4)
        let rgb = V(Float(dye >> 16 & 255), Float(dye >> 8 & 255), Float(dye & 255))
        for y in 0..<w { for x in 0..<w {
            let q = (y * w + x) * 4
            let value = (Float(bytes[q]) * 0.25 + Float(bytes[q + 1]) * 0.55 + Float(bytes[q + 2]) * 0.20) / 255
            let grain = 0.76 + 0.43 * value
            let scar = max(0, sin(Float(x) * 0.12 + sin(Float(y) * 0.041)))
                * AerialMaterials.bump(Float(y) - 172 - 8 * sin(Float(x) * 0.03), 1.2)
            let color = rgb * grain + V(repeating: scar * 7)
            bytes[q] = UInt8(max(0, min(255, color.x)))
            bytes[q + 1] = UInt8(max(0, min(255, color.y)))
            bytes[q + 2] = UInt8(max(0, min(255, color.z)))
            bytes[q + 3] = 255
        } }
        return c.makeImage()
    }

    static func bootPage(jet: Bool) -> CGImage? { boots[jet ? 1 : 0] }

    /// A curved, low-profile flying goggle. The two eye cups, nose bridge
    /// and temple brackets wrap to the face; no oversized circular lenses.
    static func goggles(_ mesh: inout Skin, bone: Bone, rim: Paint, gasket: Paint,
                        lens: Paint, glint: Paint, webbing: Paint, thread: Paint) {
        for side: Float in [-1, 1] {
            let z = side * 0.0226
            func point(_ a: Float, _ scale: Float = 1, _ depth: Float = 0) -> V {
                let s = sin(a), c = cos(a)
                let outer = max(0, side * s)
                return V(-0.002 - 0.008 * outer * outer * scale * scale + depth,
                         (0.0145 * c - 0.001 * s * side) * scale,
                         z + 0.0208 * s * scale)
            }
            mesh.aerialTube(bone, gasket, (0...56).map { point(Float($0) * 2 * .pi / 56, 1.035, -0.002) },
                             radius: 0.0021, sides: 9)
            mesh.aerialTube(bone, rim, (0...56).map { point(Float($0) * 2 * .pi / 56) },
                             radius: 0.00115, sides: 9)
            AerialRig.surface(&mesh, bone, lens, rows: 14, sides: 56, textured: false) { v, u in
                let a = u * 2 * Float.pi
                return point(a, v * 0.95, 0.0014 + 0.0018 * (1 - v * v))
            }
            // A small broad reflection, rather than a white rod across the eye.
            mesh.aerialTube(bone, glint,
                [point(0.38 * side, 0.74, 0.0021), point(0.64 * side, 0.73, 0.0023),
                 point(0.87 * side, 0.72, 0.0023)], radius: 0.00028, sides: 6)
            let bracket = V(-0.010, -0.001, side * 0.044)
            mesh.block(bone, rim, at: bracket, radii: V(0.0024, 0.0043, 0.004), square: 1.8, rings: 8, sides: 12)
            mesh.aerialStrap(bone, webbing,
                [bracket, V(-0.031, 0.002, side * 0.049), V(-0.065, 0.004, side * 0.045),
                 V(-0.091, 0.004, side * 0.024)], width: 0.0072,
                normal: V(0.1, 0, side), edge: thread)
            mesh.aerialTube(bone, thread,
                [V(-0.033, 0.0045, side * 0.050), V(-0.062, 0.0065, side * 0.046)],
                radius: 0.00025, sides: 5)
            for y: Float in [-0.005, 0.005] {
                mesh.ball(bone, rim, at: V(-0.011, y, side * 0.044),
                          radii: V(0.00065, 0.0011, 0.0011), rings: 5, sides: 8)
            }
        }
        mesh.aerialTube(bone, gasket, [V(-0.006, 0, -0.005), V(-0.003, 0.003, 0), V(-0.006, 0, 0.005)],
                         radius: 0.0022, sides: 10)
        mesh.aerialTube(bone, rim, [V(-0.002, 0.001, -0.006), V(0, 0.004, 0), V(-0.002, 0.001, 0.006)],
                         radius: 0.0009, sides: 8)
    }
}
