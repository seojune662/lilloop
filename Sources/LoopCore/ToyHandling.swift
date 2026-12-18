import Foundation

/// A small toy is thrown, batted or pecked from a different place on
/// each body. The desktop, preview and anticipation poses all need the
/// same contact point, expressed from the soles in body lengths.
struct ToyHandling: Sendable {
    let actor: DesktopActor
    let stage: Stage

    init?(_ actor: DesktopActor, _ stage: Stage) {
        // The players have dedicated throw, kick and catch poses, and
        // the corgi can run back with a tennis ball between its jaws.
        guard !actor.playsBall, actor != .corgi else { return nil }
        self.actor = actor
        self.stage = stage
    }

    private var standing: Bool { actor.wearsGear || (actor == .original && stage != .baby) }
    private var radius: CGFloat { actor.toy.radius }
    var pickupCaption: String {
        switch actor {
        case .tabby, .siamese: "앞발로 실뭉치를 붙잡는 중"
        case .tuxedo: "앞발로 깃털을 누르는 중"
        case .owl: "부리로 깃털을 집는 중"
        case .mallard, .chick: "모이를 쪼는 중"
        case .penguin, .puffin: "부리로 눈덩이를 건드리는 중"
        case .parrot: "부리로 방울을 울리는 중"
        case .panda: "대나무 씨앗을 모으는 중"
        case .rabbit, .raccoon: "도토리를 앞발로 끌어오는 중"
        case .fox: "열매를 앞발로 모으는 중"
        case .robot, .jet: "톱니바퀴를 집는 중"
        case .ninja: "표창을 거두는 중"
        case .astronaut: "별 조각을 줍는 중"
        case .knight: "금빛 방울을 줍는 중"
        default: "공을 집는 중"
        }
    }

    private var beak: CGFloat {
        switch actor {
        case .chick: 0.385
        case .mallard: 0.545
        case .penguin: 0.530
        case .owl: 0.380
        case .parrot: 0.400
        case .puffin: 0.425
        default: 0
        }
    }

    var reach: ClosedRange<CGFloat> {
        if actor.isBird { return (beak - 0.025)...(beak + 0.025) }
        if actor == .original {
            switch stage {
            case .baby: return 0.24...0.42
            case .toddler, .child: return 0.2...0.36
            default: break
            }
        }
        return standing ? 0.22...0.41 : 0.29...0.47
    }

    var launch: CGPoint {
        if actor.isBird { return CGPoint(x: beak, y: radius + 0.012) }
        if standing { return CGPoint(x: 0.292, y: 0.61) }
        if actor == .original { return CGPoint(x: 0.38, y: 0.176) }
        return CGPoint(x: 0.45, y: 0.154)
    }

    var duration: CGFloat { standing ? 0.82 : 0.68 }

    private func ease(_ t: CGFloat, _ a: CGFloat, _ b: CGFloat) -> CGFloat {
        let u = max(0, min(1, (t - a) / (b - a)))
        return u * u * (3 - 2 * u)
    }

    /// Set the toy down before the swat. A standing performer instead
    /// draws it up from the hip, extending the elbow into the throw.
    func windup(_ pass: Pass, at phase: CGFloat) -> LooseBall {
        var toy = pass.ball
        let h = toy.radius / radius
        let start = standing ? CGPoint(x: 0.14, y: 0.46) : CGPoint(x: launch.x - 0.04, y: radius)
        let extend = ease(phase, standing ? 0.48 : 0.75, 1)
        let p = CGPoint(x: pass.home.x + pass.side * start.x * h, y: pass.home.y + start.y * h)
        toy.center = p.interpolate(to: toy.center, amount: extend)
        toy.opacity = ease(phase, standing ? 0.22 : 0, standing ? 0.46 : 0.22)
        toy.angle = pass.side * (1 - extend) * 0.58
        toy.speed = .zero
        return toy
    }

    /// Keep a resting object in place until contact. When the last step
    /// stops just short, let it finish rolling into paw or beak range.
    func pickup(
        _ toy: inout LooseBall, from start: CGPoint, foot: CGPoint, height: CGFloat,
        side: CGFloat, phase: CGFloat
    ) {
        let x = (start.x - foot.x) * side / height
        let land = CGPoint(
            x: foot.x + side * min(reach.upperBound, max(reach.lowerBound, x)) * height,
            y: foot.y + toy.radius)
        toy.center = start.interpolate(to: land, amount: ease(phase, 0, 0.41))
        let lift = ease(phase, 0.5, 0.78)
        if standing {
            toy.center.y += 0.126 * height * lift
        } else if actor.isBird {
            toy.center.y += 0.022 * height * lift
        } else {
            // A paw draws the prize back under the chest.
            toy.center.x -= 0.071 * height * side * lift
        }
        toy.opacity = 1 - ease(phase, 0.58, 0.76)
        toy.speed = .zero
    }

    func pose(
        _ motion: inout LiveMotion, toward toy: LooseBall, from foot: CGPoint,
        height: CGFloat, phase: CGFloat, pickingUp: Bool
    ) {
        let offset: CGFloat
        if actor.isBird {
            // A feather or a seed lies flatter than a ball or a bell.
            let flat = actor.toy == .feather || actor.toy == .seed
            offset = flat && pickingUp ? 0.28 : (actor == .owl ? 0.55 : 0.65)
        } else {
            offset = standing ? (pickingUp ? 0.75 : 0.16) : 0.36
        }
        motion.touchAt = CGPoint(
            x: (toy.center.x - foot.x) / height,
            y: (toy.center.y - foot.y + offset * toy.radius) / height)
        if pickingUp {
            motion.touch = ease(phase, 0.07, 0.45) * (1 - ease(phase, 0.66, 1))
        } else {
            let strike = standing ? ease(phase, 0.03, 0.51) : ease(phase, 0.22, 0.79)
            motion.touch = strike * (1 - ease(phase, 1, 1.47))
        }
    }
}
