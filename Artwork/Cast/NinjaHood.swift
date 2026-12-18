import CoreGraphics
import Foundation
import LoopCore
import simd

/// The cloth, orbital openings and head use the same cross sections.
/// Coordinates are measured in the lower pair in WorkshopPortraits.
enum NinjaHood {
    static let knot = V(-0.069, 0.054, 0)
    private static let scale: Float = 0.000302
    private static let top: Float = 633, bottom: Float = 1151
    private static let rear: [(Float, Float)] = [
        (633, 931), (644, 868), (673, 805), (726, 761), (789, 733),
        (841, 725), (905, 740), (985, 752), (1056, 779), (1116, 835), (1151, 923),
    ]
    private static let fore: [(Float, Float)] = [
        (633, 939), (644, 1002), (673, 1055), (726, 1114), (783, 1143),
        (802, 1149), (813, 1140), (853, 1153), (881, 1144), (936, 1168),
        (944, 1179), (974, 1183), (1025, 1165), (1090, 1143), (1134, 1110), (1151, 961),
    ]
    private static let width: [(Float, Float)] = [
        (633, 3), (643, 59), (668, 108), (718, 150), (798, 179), (839, 181),
        (890, 171), (934, 167), (966, 170), (1055, 151), (1106, 130), (1139, 73), (1151, 6),
    ]
    private struct Section {
        let y, radius, centre, half: Float
        init(_ y: Float) {
            self.y = y
            let x1 = AerialRig.profile(rear, y), x2 = AerialRig.profile(fore, y)
            radius = (x2 - x1) * 0.5
            centre = (x2 + x1) * 0.5
            half = AerialRig.profile(width, y)
        }
        func point(_ a: Float) -> V {
            let c = cos(a), s = sin(a)
            let socket = AerialMaterials.bump(abs(a) - 0.42, 0.24) * AerialMaterials.bump(y - 889, 18)
            let ridge = AerialMaterials.bump(a, 0.21) * AerialMaterials.bump(y - 938, 44)
            let folds = 3.0 * sin(y * 0.15 + 3 * s) * ease((y - 947) / 95)
            let px = centre + radius * c + folds * c - 9 * socket + 12 * ridge
            return V(px - 941, 1123 - y, (half + folds) * s) * scale
        }
    }

    /// One cylindrical albedo page, with a feathered seam on each temple.
    /// Sampling the profile at the silhouette avoids stretching the eyes
    /// across the sides of the head when the performer bows or turns.
    static let page: CGImage? = {
        guard let photo = Art.workshopPortraits(), photo.width == 1254, photo.height == 1254 else { return nil }
        func context(_ w: Int, _ h: Int) -> CGContext? {
            CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        }
        let w = 960, h = 520
        guard let read = context(1254, 1254), let write = context(w, h),
            let src = read.data?.assumingMemoryBound(to: UInt8.self),
            let dst = write.data?.assumingMemoryBound(to: UInt8.self)
        else { return nil }
        read.draw(photo, in: CGRect(x: 0, y: 0, width: 1254, height: 1254))
        let angles = (0..<w).map { i -> (Float, Float, Float) in
            let a = (Float(i) / Float(w - 1) - 0.5) * 2 * .pi
            return (sin(a), cos(a), ease((abs(a) - 0.81) / 0.38))
        }
        for j in 0..<h {
            let y = mixf(top + 9, bottom - 12, Float(j) / Float(h - 1))
            let section = Section(y)
            let row = 4 * 1254 * Int(y)
            for i in 0..<w {
                let (s, c, weight) = angles[i]
                let frontX = 322 - s * section.half * 0.98
                let sideX = section.centre + c * section.radius * 0.88
                let front = row + 4 * Int(frontX)
                let side = row + 4 * Int(sideX)
                let pixel = (j * w + i) * 4
                for component in 0..<3 {
                    let value = mixf(Float(src[front + component]), Float(src[side + component]), weight)
                    dst[pixel + component] = UInt8(clamping: Int(value.rounded()))
                }
                dst[pixel + 3] = 255
            }
        }
        return write.makeImage()
    }()

    static func build(_ mesh: inout Skin, _ page: Int) {
        guard Self.page != nil else { return }
        mesh.remove([.head, .neck])
        let hood = Paint(page, 0.50, 0.77).finished(.photograph)
        let backing = Paint(page, 0.19, 0.70, gloss: 0.04).finished(.woven)
        let rows = 90
        let sections = (0...rows).map { Section(mixf(top, bottom, Float($0) / Float(rows))) }
        AerialRig.surface(&mesh, .head, hood, rows: rows, sides: 100) { v, u in
            let section = sections[Int((v * Float(rows)).rounded())]
            return section.point((u - 0.5) * 2 * .pi)
        }
        mesh.ball(.head, backing, at: knot, radii: V(0.014, 0.017, 0.024), patch: UV(0.06, 0.067), rings: 16, sides: 26)
        AerialRig.surface(&mesh, .neck, backing, rows: 30, sides: 50, textured: false) { v, u in
            let angle = u * 2 * Float.pi
            let r = 0.041 + 0.017 * v * v + 0.002 * sin(22 * v + 2 * cos(angle))
            return V(r * cos(angle), -0.1 * v, r * sin(angle))
        }
        // Each lid is curved to its orbit, with a cloth-shaded lash line.
        for side: Float in [-1, 1] {
            let bone: Bone = side > 0 ? .earL : .earR
            func lid(_ u: Float, _ v: Float) -> V {
                let a = side * mixf(0.185, 0.685, u)
                let y = 886 + ((v - 0.5) * 48 * pow(max(0, sin(u * .pi)), 0.62))
                return Section(y).point(a) + V(0.0012, -lidY, 0)
            }
            let skin = Paint(page, 0.50, 0.37, light: 0.87)
            AerialRig.surface(&mesh, bone, skin, rows: 8, sides: 24, closed: false, textured: false) { v, u in lid(u, v)
            }
            mesh.aerialTube(
                bone, backing, (0...18).map { lid(Float($0) / 18, 0.78) + V(0.00025, 0, 0) },
                radius: 0.00051, sides: 6)
        }
    }

    private static let lidY = (1123 - Float(886)) * scale
    static func fit(_ sk: inout Skeleton, _ motion: LiveMotion) {
        guard Self.page != nil else { return }
        PortraitMaterial.connectNeck(&sk, collar: V(0.005, 0.267, 0))
        let closed = max(AerialRig.blink(Float(motion.seconds), salt: 1.6), Float(motion.tired) * 0.4)
        for bone in [Bone.earL, .earR] {
            if closed > 0.005 {
                sk.attach(bone, to: .head, at: V(0, lidY, 0), scale: V(1, closed, 1))
            } else {
                sk.hide(bone, at: sk.origin(.head))
            }
        }
    }
}
