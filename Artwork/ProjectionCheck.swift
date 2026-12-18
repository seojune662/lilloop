import Foundation
import LoopCore

extension Art {
    /// Shared by the distribution check and the tests. A fallback side
    /// portrait would still be visible but would break the overhead camera.
    package static func checkProjections() -> Bool {
        guard PortraitMaterial.available else {
            print("Missing or invalid CastPortraits.png")
            return false
        }
        guard let workshop = workshopPortraits(), workshop.width == 1254, workshop.height == 1254,
            NinjaHood.page != nil
        else {
            print("Missing or invalid WorkshopPortraits.png")
            return false
        }
        guard let wild = wildPortraits(), wild.width == 1536, wild.height == 1024,
            let field = fieldPortraits(), field.width == 1448, field.height == 1086
        else {
            print("Missing or invalid animal portrait sheets")
            return false
        }
        var count = 0
        for look in Look.natural {
            for stage in Stage.allCases {
                let baby = stage == .baby
                var cases: [(PortraitPose, String)] = [
                    (PortraitPose(stage, .wall, .lift), baby ? (look.prefersPlaySuit ? "Indoor" : "Play") : "Swing"),
                    (PortraitPose(stage, .wall, .sit), baby ? (look.prefersPlaySuit ? "Indoor" : "Play") : "Swing"),
                    (
                        PortraitPose(stage, .floor, .lookUp),
                        baby ? (look.prefersPlaySuit ? "Glimpse" : "Sunny") : "Peek"
                    ),
                ]
                for tick in stride(from: 0, to: 24, by: 6) {
                    for camera in SurfaceView.allCases {
                        let file =
                            baby ? (look.prefersPlaySuit ? "Indoor" : "Play") : (camera == .floor ? "Above" : "Journey")
                        cases.append((PortraitPose(stage, camera, .travel, tick: tick), file))
                    }
                }
                var above = Set<String>(), side = Set<String>()
                for (pose, prefix) in cases {
                    guard let result = photo(pose, look: look),
                        result.key.hasPrefix(prefix), result.image.width >= 48, result.image.height >= 80,
                        result.rect.width > 0, result.rect.height > 0, result.rect.width.isFinite,
                        result.rect.height.isFinite
                    else {
                        print("Invalid photograph", look, pose, prefix)
                        return false
                    }
                    if pose.motion == .travel {
                        if pose.view == .floor { above.insert(result.key) } else { side.insert(result.key) }
                    }
                    count += 1
                }
                guard above.count == 4, side.count >= 3, above.isDisjoint(with: side) else {
                    print("Invalid camera sequence", look, stage)
                    return false
                }
            }
        }
        print("Verified", count, "camera and gesture poses")
        return true
    }
}
