import CoreGraphics
import Foundation

/// Session-only objects. A throw is simulated in desktop coordinates so
/// the ball can leave the figure, hit a divider and come back into reach.
package enum PlayToy: String, CaseIterable, Sendable {
    case football, soccer, tennis, yarn, acorn, bell, feather, snow, gear, star, seed, berry, bead

    var radius: CGFloat {
        switch self {
        case .soccer: 0.071
        case .football: AimedThrow.ballRadius
        case .tennis, .seed, .berry: 0.054
        case .feather, .star: 0.084
        default: 0.068
        }
    }
    var rebound: CGFloat {
        switch self {
        case .football: 0.5
        case .soccer, .tennis: 0.66
        case .snow, .feather: 0.14
        default: 0.38
        }
    }
}

package extension DesktopActor {
    var toy: PlayToy {
        switch self {
        case .football: .football
        case .soccer: .soccer
        case .tabby, .siamese: .yarn
        case .corgi: .tennis
        case .raccoon, .rabbit: .acorn
        case .tuxedo, .owl: .feather
        case .parrot, .knight: .bell
        case .penguin, .puffin: .snow
        case .robot, .jet: .gear
        case .ninja, .astronaut: .star
        case .mallard, .chick, .panda: .seed
        case .fox: .berry
        case .original, .silk, .firefighter, .gamst: .bead
        }
    }

    var throwTitle: String {
        switch self {
        case .football: "멀리 던져 주워 오기"
        case .soccer: "슛하고 공 따라가기"
        case .tabby, .siamese: "실뭉치 쫓기"
        case .corgi: "테니스공 물어 오기"
        case .raccoon: "도토리 주워 모으기"
        case .rabbit: "도토리 따라 뛰기"
        case .tuxedo: "깃털 사냥"
        case .owl: "깃털 낚아채기"
        case .parrot: "방울 쫓아가기"
        case .knight: "황금 방울 되찾기"
        case .penguin, .puffin: "눈덩이 굴리기"
        case .robot, .jet: "톱니바퀴 회수하기"
        case .ninja: "표창 던져 거두기"
        case .astronaut: "별 조각 줍기"
        case .mallard, .chick: "모이 쪼기"
        case .panda: "대나무 씨앗 찾기"
        case .fox: "열매 쫓기"
        case .original: "공 굴리기"
        case .silk: "곡예공 받기"
        case .firefighter: "구조 공 회수하기"
        case .gamst: "구슬 쫓기"  // not offered: his hands stay on the grips
        }
    }

    var bankTitle: String? {
        switch self {
        case .football: "벽에 던져 받기"
        case .soccer: "벽 패스"
        case .corgi: "벽에 튄 공 물어 오기"
        case .tabby, .siamese: "벽에 튄 실뭉치 잡기"
        case .raccoon, .rabbit: "벽에 튄 도토리 잡기"
        case .original, .silk, .firefighter: "벽에 공 튀기기"
        default: nil
        }
    }

    /// Leave the poles to bodies that can support themselves with hands
    /// or front paws. The birds and ground animals have their own games,
    /// and a rider keeps his hands on the scooter's grips.
    func canRide(stage: Stage) -> Bool {
        guard !onWheels else { return false }
        return wearsGear || isCat || self == .raccoon || self == .panda
            || (self == .original && stage != .baby && stage != .toddler)
    }
}

package enum PlayRequest: Equatable, Sendable {
    case toss, bank, pole, swing, boost, turn(String)
}

package struct LooseBall: Sendable, Equatable {
    package let toy: PlayToy
    package let radius: CGFloat
    package var center: CGPoint
    package var angle: CGFloat = 0
    package var opacity: CGFloat = 1
    /// How far it has turned about its own length, in radians. A spiral.
    package var roll: CGFloat = 0
    var speed: CGPoint
    var spin: CGFloat
    /// How fast it turns about its own length. While this is not zero the
    /// nose follows the flight; anything else tumbles by `spin`.
    var twist: CGFloat = 0
    /// Still turning about its length as it was thrown: nothing has met it.
    package var spirals: Bool { twist != 0 }
    /// A free pass meets things as the pointed oval it
    /// is, and tumbles for it. See OvalBall.swift.
    var oval = false
    /// What is left of a spiral's turning once it has met something.
    var drift: CGFloat = 0
    /// The height of the floor it touched in the last step, if it did.
    package internal(set) var floored: CGFloat?
    package var grounded: Bool { floored != nil }
    var age: CGFloat = 0
    static let wallRestitution: CGFloat = 0.81
    /// Contact with either a visible divider or the edge of the playfield.
    var hits = 0
    var resting = false

    func interpolating(to end: Self, by amount: CGFloat) -> Self {
        var out = end
        out.center = center.interpolate(to: end.center, amount: amount)
        out.angle = angle + amount * (end.angle - angle)
        out.opacity = opacity + amount * (end.opacity - opacity)
        out.roll = roll + amount * (end.roll - roll)
        return out
    }

    /// Feather drag is linear in the initial velocity. Integrate the
    /// scale and the lateral flutter separately so even a long bank can
    /// be aimed at the divider, using the same steps as the actual flight.
    private static let featherDrag: CGFloat = 1.54
    private static func flutter(at age: CGFloat, scale: CGFloat) -> CGFloat {
        2 * scale * sin(age * 9)
    }

    static func featherVelocity(to delta: CGPoint, in seconds: Double, height: CGFloat) -> CGPoint {
        let dt = PlaySimulation.step
        let steps = max(1, Int(ceil(seconds / dt)))
        let drag = exp(-featherDrag * dt)
        var scale: CGFloat = 1, drift: CGFloat = 0
        var response: CGFloat = 0, offset: CGFloat = 0
        for i in 1...steps {
            scale *= drag
            drift = drift * drag + flutter(at: CGFloat(i) * dt, scale: height) * dt
            response += scale * dt
            offset += drift * dt
        }
        let time = CGFloat(steps) * dt
        return CGPoint(x: (delta.x - offset) / response, y: delta.y / time + 1.7 * height * (time + dt))
    }

    /// Advance to the earliest surface crossed by the radius, including
    /// hairlines narrower than a step of travel. Use the unspent time after
    /// a bounce. Horizontal supports are one-way, like the runner's soles.
    mutating func move(_ dt: CGFloat, in world: Playfield) {
        if oval { return tumble(dt, in: world) }
        age += dt
        let h = world.scale
        let slow = toy == .feather
        let acceleration: CGFloat = h * (slow ? 3.4 : 9.8)
        let floor = world.ground.y + radius
        let ceiling = max(floor, world.top - radius)
        let left = world.frame.minX + radius, right = world.frame.maxX - radius
        center.x = max(left, min(right, center.x))
        center.y = max(floor, min(ceiling, center.y))
        if slow {
            speed.x *= exp(-dt * Self.featherDrag)
            speed.x += Self.flutter(at: age, scale: h) * dt
        }
        var remaining = dt
        speed.y -= acceleration * dt
        resting = false
        for _ in 0..<3 where remaining > 1e-7 {
            let dx = speed.x * remaining, dy = speed.y * remaining
            var hit: CGFloat = 1
            enum Face { case wall, floor, ceiling }
            var face: Face?
            if dx > 0 && center.x + dx >= right { hit = (right - center.x) / dx; face = .wall }
            if dx < 0 && center.x + dx <= left { hit = (left - center.x) / dx; face = .wall }
            if abs(dx) > 0.000001 {
                for pole in world.poles {
                    let plane = dx > 0 ? pole.rect.minX - radius : pole.rect.maxX + radius
                    let t = (plane - center.x) / dx
                    guard t >= 0 && t <= hit else { continue }
                    let y = center.y + dy * t
                    if y >= pole.rect.minY - 0.4 * radius && y <= pole.rect.maxY + 0.4 * radius {
                        hit = t
                        face = .wall
                    }
                }
            }
            if dy > 0 && center.y + dy >= ceiling {
                let t = (ceiling - center.y) / dy
                if t <= hit { hit = t; face = .ceiling }
            } else if dy < 0 {
                let bottom = center.y - radius
                for rail in world.rails where rail.y <= bottom + 0.0001 && rail.y >= bottom + dy {
                    let t = max(0, (rail.y - bottom) / dy)
                    if t <= hit && (rail.isFloor || rail.contains(center.x + dx * t)) {
                        hit = t
                        face = .floor
                    }
                }
            }
            center.x += dx * hit
            center.y += dy * hit
            remaining *= 1 - hit
            switch face {
            case .wall:
                hits += 1
                speed.x *= -Self.wallRestitution
                spin = -spin * 0.72
            case .ceiling: speed.y *= -0.62
            case .floor:
                if abs(speed.y) > 0.48 * h {
                    speed.y *= -toy.rebound
                    speed.x *= toy == .football ? 0.66 : 0.77
                    if toy == .football { speed.x += 0.22 * h * sin(angle * 2) }
                    spin = -speed.x / radius * 0.41
                } else {
                    speed.y = 0
                    let drag = dt * h * (toy == .soccer ? 1.55 : 2.6)
                    speed.x -= min(drag, max(-drag, speed.x))
                    spin = -speed.x / radius
                    resting = abs(speed.x) < 0.02 * h
                }
            case nil: break
            }
            if face != nil, twist != 0 {
                // Whatever a spiral touches knocks it into a tumble.
                if face != .floor { spin = (speed.x < 0 ? 1 : -1) * 0.16 * abs(twist) }
                twist = 0
            }
        }
        if twist != 0 {
            // A spiral: round its own length, the nose along the line of
            // flight, nodding a little about it as a thrown ball does.
            roll += twist * dt
            let nose = atan2(speed.y, speed.x) + 0.055 * sin(0.6 * abs(twist) * age)
            angle += (nose - angle).remainder(dividingBy: 2 * .pi)
        } else {
            angle += spin * dt
        }
    }
}

struct Pass: Sendable {
    let side: CGFloat
    let windup: Double
    let start: Double
    let ball: LooseBall
    var handling: ToyHandling?
    var banked = false
    var pickup: Double?
    var pickedAt: CGPoint?
    let home: CGPoint
    /// Flight time to meet a banked throw at chest height, if geometry permits.
    let catchTime: Double?
    var caught = false
    var delivering: Double?
    /// Set when the player aimed it with the pointer resting on the
    /// passer and let go. See AimedThrow.swift.
    var byHand: HandThrow?

    /// A single clock drives both the recovery pose and the object.
    func pickupPhase(at time: Double) -> CGFloat? {
        guard let pickup else { return nil }
        let duration: Double
        if let handling {
            duration = handling.duration
        } else if !caught {
            duration = 0.52
        } else {
            duration = ball.toy == .football ? 0.32 : 0.46
        }
        return min(1, max(0, (time - pickup) / duration))
    }

    /// The object stays in world space until it meets the hand, instep,
    /// beak or muzzle. Keep moving it even when the mesh has taken over,
    /// so the pose and framing both see the same point.
    func collect(
        _ object: inout LooseBall, phase: CGFloat, foot: CGPoint, height: CGFloat,
        facing: CGFloat, heading: CGFloat, dt: CGFloat
    ) {
        guard let origin = pickedAt else { return }
        if let handling {
            handling.pickup(&object, from: origin, foot: foot, height: height, side: facing, phase: phase)
            return
        }
        switch object.toy {
        case .football:
            let tucked = CGPoint(x: foot.x + facing * 0.132 * height, y: foot.y + 0.669 * height)
            let lift = caught ? 1 - pow(1 - phase, 2) : BallGather.lift(at: phase)
            var start = origin
            if !caught {
                // Stop the roll between the cleats and fingertips.
                let reach = (origin.x - foot.x) * facing / height
                let roll = max(0, min(1, (phase - 0.18) / 0.28))
                let dx = (min(0.27, max(0.145, reach)) - reach) * height
                start.x += facing * dx * roll * roll * (3 - 2 * roll)
            }
            object.center = start.interpolate(to: tucked, amount: lift)
            object.angle += (facing * 0.23 - object.angle).remainder(dividingBy: .pi) * (1 - exp(-24 * dt * lift))
            if lift > 0 { object.floored = nil }
        case .soccer:
            let target = CGPoint(
                x: foot.x + (caught ? side : facing) * 0.24 * height,
                y: foot.y + PlayToy.soccer.radius * height)
            let settle = min(1, phase * 3.5)
            let trap = max(0, (phase - 0.36) / 0.64)
            let t = caught ? 1 - pow(1 - settle, 2) : trap * trap * (3 - 2 * trap)
            object.center = origin.interpolate(to: target, amount: t)
        case .tennis:
            let nose = CGPoint(x: foot.x + cos(heading) * 0.47 * height, y: foot.y + 0.054 * height)
            let roll = min(1, phase * 2.2)
            object.center = origin.interpolate(to: nose, amount: roll * roll * (3 - 2 * roll))
            object.opacity = min(1, max(0, (0.63 - phase) * 4))
        default: break
        }
    }

    /// A shelf only collides with a descending ball. Solve that crossing
    /// for each relevant shelf and reject an arc that bounces a second
    /// time before reaching the receiver. Try the nearest faster and slower
    /// arcs first, retaining the ordinary bank if the lane is obstructed.
    private static func openBank(
        near initial: CGFloat, earliest: CGFloat, latest: CGFloat, ratio: CGFloat,
        start: CGPoint, displacement: CGFloat, meet: CGFloat, radius: CGFloat, world: Playfield
    ) -> CGFloat {
        let halfG = 4.9 * world.scale
        let wall = start.x + displacement
        let step = PlaySimulation.step
        func clear(_ outward: CGFloat) -> Bool {
            let total = outward * ratio
            let up = (meet - start.y) / total + halfG * total
            let along = displacement / outward
            for rail in world.rails {
                let y = rail.y + radius
                if y < meet { continue }
                let discriminant = up * up - 4 * halfG * (y - start.y)
                if discriminant < 0 { continue }
                let t = (up + sqrt(discriminant)) / (2 * halfG)
                if t < 0 || t > total { continue }
                let x = t < outward ? start.x + t * along : wall - (t - outward) * along * LooseBall.wallRestitution
                if rail.contains(x, pad: 0.005 * world.scale) { return false }
            }
            return true
        }
        if clear(initial) { return initial }
        for i in 1...max(1, Int(ceil((latest - earliest) / step))) {
            let earlier = initial - CGFloat(i) * step
            if earlier >= earliest, clear(earlier) { return earlier }
            let later = initial + CGFloat(i) * step
            if later <= latest, clear(later) { return later }
        }
        return initial
    }

    static func launch(
        actor: DesktopActor, stage: Stage, from foot: CGPoint, height: CGFloat, in world: Playfield, wall: Bool,
        target: CGPoint?, direction: CGFloat, power: CGFloat, arc: CGFloat, time: Double
    ) -> Pass {
        let h = world.scale, toy = actor.toy, radius = height * toy.radius
        let handling = ToyHandling(actor, stage)
        let releasePoint: CGPoint
        switch actor {
        case .football: releasePoint = CGPoint(x: 0.42, y: 0.84)
        case .soccer: releasePoint = CGPoint(x: 0.36, y: 0.155)
        default: releasePoint = handling?.launch ?? CGPoint(x: 0.39, y: 0.29)
        }
        let x = height * releasePoint.x, y = releasePoint.y
        let fromY = min(world.top - radius, foot.y + height * y)
        let divider =
            wall
            ? world.poles.filter {
                let distance = abs($0.x - foot.x)
                return distance > x + radius + $0.rect.width && distance < 7 * h && $0.rect.maxY > foot.y + radius
                    && $0.rect.minY < fromY + 1.6 * h
            }.min { abs($0.x - foot.x) < abs($1.x - foot.x) } : nil
        var side: CGFloat = direction
        if let aim = divider?.x ?? target?.x { side = aim > foot.x ? 1 : -1 }
        if (side > 0 ? world.frame.maxX - foot.x : foot.x - world.frame.minX) < x + 2 * radius {
            side = -side
        }
        let start = CGPoint(x: foot.x + side * x, y: fromY)
        let windup = actor == .soccer ? 0.42 : 0.48
        var v = CGPoint(x: side * h * (3.05 + 2.38 * power), y: h * (1.6 + 2.27 * arc))
        if toy == .feather { v.y *= 0.65 }
        var catchTime: Double?
        let release = actor == .football ? side * atan(0.2) : 0
        var spin = -side * (target == nil ? 8 + power * 8 : 12)
        if wall {
            let edge = side > 0 ? world.frame.maxX : world.frame.minX
            let line = divider?.rect ?? CGRect(x: edge, y: world.ground.y, width: 0, height: world.top - world.ground.y)
            let goal = max(line.minY + radius, min(line.maxY - radius, start.y + h * 0.29))
            let dx = max(0, abs(start.x - line.midX) - radius - line.width / 2)
            let duration = max(0.10, min(0.78, dx / (h * 4.9)))
            v.x = side * dx / duration
            v.y = (goal - start.y) / duration + 4.9 * h * duration
            if toy == .feather {
                v = LooseBall.featherVelocity(to: CGPoint(x: side * dx, y: goal - start.y), in: duration, height: h)
            }
            // Account for the slower return after the impact. Aim at the
            // football player's palms or just ahead of the soccer boot.
            if actor.playsBall && dx >= 0.6 * h && dx <= 4.15 * h {
                let inset = x - height * (actor == .soccer ? 0.29 : 0.30)
                let ratio = 1 + (1 + inset / dx) / LooseBall.wallRestitution
                let meet = foot.y + (actor == .soccer ? 0.091 : 0.65) * height
                // At the wall the arc lies above the line from release
                // to catch by g/2 times the outward and return durations.
                // Bound the flight time by the visible wall and ceiling.
                let halfG = 4.9 * h
                let direct = start.y + (meet - start.y) / ratio
                let clearance = (toy == .football ? radius * LooseBall.slender : radius) + 0.004 * h
                let ceiling = world.top - clearance
                let ceilingTime = sqrt(max(0, (ceiling - start.y) / halfG)) + sqrt(max(0, (ceiling - meet) / halfG))
                func timeToWall(at y: CGFloat) -> CGFloat {
                    sqrt(max(0, (y - direct) / (halfG * (ratio - 1))))
                }
                let earliest = max(0.145, dx / (14 * h), timeToWall(at: line.minY + clearance))
                let latest = min(0.68, ceilingTime / ratio, timeToWall(at: line.maxY - clearance))
                if earliest <= latest && ceiling >= start.y {
                    let preferred = max(0.17, min(0.43, dx / (5.45 * h)))
                    // Put the impact on a physics sample, when possible,
                    // so the ball is seen touching even a hairline divider.
                    let step = PlaySimulation.step
                    let first = ceil(earliest / step), last = floor(latest / step)
                    let initial =
                        first <= last
                        ? min(last, max(first, (preferred / step).rounded())) * step
                        : max(earliest, min(preferred, latest))
                    let out = openBank(
                        near: initial, earliest: earliest, latest: latest, ratio: ratio, start: start,
                        displacement: side * dx, meet: meet, radius: radius, world: world)
                    let total = out * ratio
                    let speed = (meet - start.y) / total + halfG * (total + PlaySimulation.step)
                    catchTime = total
                    if toy == .football {
                        // Use the broad side of the oval to bank a timed
                        // return. Its half-width is the contact radius.
                        let quarter = .pi * 0.5
                        spin += (quarter - release - spin * out).remainder(dividingBy: .pi) / out
                    }
                    v = CGPoint(x: side * dx / out, y: speed)
                }
            }
        } else if let target {
            let dx = target.x - start.x
            let t = max(0.24, min(1.1, abs(dx) / (h * 4.6)))
            v.x = max(-7 * h, min(7 * h, dx / t))
            v.y = max(-3 * h, min(6.35 * h, (target.y - start.y) / t + 4.9 * h * t))
            if toy == .feather {
                let toss = LooseBall.featherVelocity(to: CGPoint(x: dx, y: target.y - start.y), in: t, height: h)
                v.x = max(-11 * h, min(11 * h, toss.x))
                v.y = max(-3 * h, min(6.35 * h, toss.y))
            }
        }
        var ball = LooseBall(toy: toy, radius: radius, center: start, speed: v, spin: spin)
        ball.angle = release
        if toy == .football {
            ball.oval = catchTime == nil
            ball.roll = .pi / 2
        }
        return Pass(
            side: side, windup: windup, start: time, ball: ball, handling: handling, banked: wall, home: foot,
            catchTime: catchTime)
    }
}
