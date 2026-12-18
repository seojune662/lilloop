import CoreGraphics

/// Raster coverage of parallel threads in a kit texture. A thread that falls
/// between two texels contributes to each in proportion to its width. A
/// single stroke path with hundreds of hairlines could darken large parts
/// of a garment differently on successive builds of the same kit.
enum KitWeave {
    static func coverage(_ size: Int, pitch: Float, width: Float, phase: Float = 0) -> [Float] {
        precondition(pitch > 0 && width > 0 && width <= pitch)
        var values = [Float](repeating: 0, count: size)
        let half = width / 2
        let last = Int((Float(size) + half - phase) / pitch)
        guard last >= 0 else { return values }
        for i in 0...last {
            let center = phase + Float(i) * pitch
            let lo = max(0, center - half)
            let hi = min(Float(size), center + half)
            guard lo < hi else { continue }
            for j in Int(lo)..<Int(hi.rounded(.up)) {
                values[j] += min(hi, Float(j + 1)) - max(lo, Float(j))
            }
        }
        return values
    }
}
