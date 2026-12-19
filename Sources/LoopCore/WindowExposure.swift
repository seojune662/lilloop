import Foundation
import CoreGraphics

/// The visible part of one window. Subtract the union of all higher
/// windows, including ones whose content the player excluded. Coordinates
/// are relative to the window so translating a free window is cheap.
package struct WindowExposure: Sendable, Equatable {
    package let regions: [CGRect]
    package init?(frame: CGRect, display: CGRect, covers: [CGRect]) {
        let visible = frame.intersection(display)
        guard !visible.isEmpty, !visible.isNull else { return nil }
        var parts = [visible]
        for cover in covers where visible.intersects(cover) {
            var result = [CGRect]()
            for part in parts {
                let shared = part.intersection(cover)
                if shared.isEmpty || shared.isNull {
                    result.append(part)
                    continue
                }
                if part.minX < shared.minX {
                    result.append(
                        CGRect(x: part.minX, y: part.minY, width: shared.minX - part.minX, height: part.height))
                }
                if shared.maxX < part.maxX {
                    result.append(
                        CGRect(x: shared.maxX, y: part.minY, width: part.maxX - shared.maxX, height: part.height))
                }
                if part.minY < shared.minY {
                    result.append(
                        CGRect(x: shared.minX, y: part.minY, width: shared.width, height: shared.minY - part.minY))
                }
                if shared.maxY < part.maxY {
                    result.append(
                        CGRect(x: shared.minX, y: shared.maxY, width: shared.width, height: part.maxY - shared.maxY))
                }
            }
            guard !result.isEmpty else { return nil }
            parts = result
            // Excessive fragmentation must never reveal a hidden region.
            if parts.count > 64 {
                parts = Array(parts.sorted { $0.width * $0.height > $1.width * $1.height }.prefix(64))
            }
        }
        guard parts.contains(where: { $0.width >= 20 && $0.height >= 10 }) else { return nil }
        regions = parts.map { $0.offsetBy(dx: -frame.minX, dy: -frame.minY) }
    }
}

/// Keep screen reads independent of animation frames. A changed window has
/// priority over an idle refresh, while dragging takes precedence over both.
package struct ScreenSample: Sendable {
    package let map: Landmarks
    package let exposure: WindowExposure
    package let time: Double
    package init(map: Landmarks, exposure: WindowExposure, time: Double) {
        self.map = map; self.exposure = exposure; self.time = time
    }

    package func valid(for pane: Pane) -> Bool {
        map.number == pane.number && map.source == pane.source
            && abs(map.window.width - pane.frame.width) <= 1.5 && abs(map.window.height - pane.frame.height) <= 1.5
    }

    package func due(
        at now: Double, exposure view: WindowExposure, held: Bool, seated: Bool,
        touched: Bool, front: Bool
    ) -> Bool {
        let age = now - time
        // 사용자 요청(2026-12-20, 배터리): Typing in the front window used to
        // re-capture it three times a second at full resolution, all day.
        // A window the character stands in still follows within 0.6 s.
        if view != exposure { return held || age >= 0.6 }
        if held { return age >= 0.48 }
        if touched { return age >= (seated ? 0.6 : 2) }
        if seated { return age >= 2.5 }
        return age >= (front ? 8 : 20)
    }
}
