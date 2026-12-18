import Foundation
import CoreGraphics

/// A launch attached to the top of the visible stage. The fixed length
/// and angular velocity give a pendulum its natural acceleration. At the
/// far end the character carries tangent velocity into a normal landing.
struct RopeSwing: Sendable {
    let anchor: CGPoint
    let length: CGFloat
    let side: CGFloat
    var angle: CGFloat
    var rate: CGFloat
    var age: CGFloat = 0

    init?(from foot: CGPoint, in world: Playfield, toward side: CGFloat) {
        let h = world.scale
        let rise = min(h * 2.7, world.top - foot.y - 0.93 * h)
        let room = side > 0 ? world.ground.high - foot.x : foot.x - world.ground.low
        guard rise > 0.44 * h, room > h * 0.88 else { return nil }
        let reach = min(1.54 * h, rise * 0.94, room * 0.46)
        self.side = side
        anchor = CGPoint(x: foot.x + reach * side, y: foot.y + rise + 0.93 * h)
        // Take in some slack before clearing a nearby hurdle. Higher
        // platforms remain in the background, like other one-way perches.
        var clearance = 0.15 * rise
        for rail in world.rails where !rail.isFloor && rail.y > foot.y {
            let near = ((side > 0 ? rail.low : rail.high) - foot.x) * side
            let high = rail.y - foot.y + h * 0.12
            if near > 0.48 * h && near < 1.75 * reach && high < 0.58 * rise {
                clearance = max(clearance, high)
            }
        }
        length = rise - clearance
        angle = -side * min(1.05, atan2(reach, length))
        rate = side * min(1.1, 0.62 * h / length)
    }

    mutating func step(_ dt: CGFloat, from foot: CGPoint, gravity: CGFloat, height: CGFloat) -> CGPoint {
        age += dt
        // Spring up into the harness, then let gravity do the work.
        let waiting = max(0, min(1, (0.32 - age) / 0.32))
        if waiting <= 0 {
            rate -= dt * (gravity / length * sin(angle) + 0.045 * rate)
            angle += rate * dt
        }
        let target = CGPoint(x: anchor.x + sin(angle) * length, y: anchor.y - cos(angle) * length - 0.93 * height)
        return foot.interpolate(to: target, amount: min(1, dt * 2 / max(dt, 0.32 - age)))
    }
}
