import AppKit
import LoopCore
import LoopArt

extension DesktopActor {
    var needsLandingRoom: Bool { self == .fox || self == .parrot }

    /// Travel per full stride, measured in multiples of the pose height.
    func stride(stage: Stage, view: SurfaceView) -> CGFloat {
        switch self {
        case .original: stage == .baby ? 0.44 : (view == .floor ? 1.04 : 0.99)
        case .tabby, .tuxedo, .siamese, .corgi, .fox, .rabbit, .panda, .raccoon: 0.5
        case .penguin, .chick, .mallard, .owl, .parrot, .puffin: 0.52
        default: 1.02
        }
    }
}

/// A single clock drives the approach, the ballistic arc and the pull-up.
/// During the last phase the *rim* is the rig's origin. Its moving pelvis,
/// knees and feet are relative to that stationary pair of hands.
struct ParkourMove {
    let route: ObstacleRoute
    let origin: CGPoint
    let support: Perch?
    let start: Double
    let height: CGFloat
    let goalHeight: CGFloat
    let approach: Double
    let flight: Double
    let pull: Double
    var duration: Double { approach + flight + pull }

    init(_ route: ObstacleRoute, from origin: CGPoint, on support: Perch?, in yard: Playground, at start: Double) {
        self.route = route
        self.origin = origin
        self.support = support
        self.start = start
        height = support?.height(in: yard) ?? yard.height
        goalHeight = route.landing?.height(in: yard) ?? yard.height
        approach = origin.distance(to: route.takeoff) / (height * 1.68)
        // y = ... + 4 * lift * t * (1 - t). Choose the interval that
        // produces a constant downward acceleration in body lengths/s².
        flight = max(0.34, sqrt(8 * route.lift / (13 * height)))
        pull = route.vault ? 0 : 0.92
    }

    /// Manual jumps and practice courses use analytical positions, but the
    /// same continuously solved limbs and hand constraints as free play.
    func frame(at time: Double, stage: Stage, actor: DesktopActor) -> CompanionPanel.Frame {
        let elapsed = time - start
        let left = route.direction < 0
        let picture = ArtFrame.portrait(stage.id)
        let step = actor.kineticStride(stage)
        let run = origin.distance(to: route.takeoff) / (height * step)
        let t = min(1, max(0, (elapsed - approach) / flight))
        var body = LiveMotion()
        body.seconds = time.truncatingRemainder(dividingBy: 1024)
        body.heading = left ? .pi : 0
        body.alert = 0.82
        var state: CompanionPanel.Frame
        if elapsed < approach {
            let u = max(0, elapsed / approach)
            let a = u * (0.55 + 0.45 * u)
            let p = origin.interpolate(to: route.takeoff, amount: a)
            state = .init(picture: picture, foot: p, height: height, flip: left)
            body.stride = run * a
            body.speed = elapsed < 0 ? 0 : 1.68 * (0.55 + 0.90 * u)
            body.pace = curve(elapsed / 0.14)
            body.load = curve(1 - (approach - elapsed) / 0.135) * 0.76
            body.gaze = 0.41 * curve((elapsed + 0.18) / 0.22)
            body.lean = 0.47 * body.pace
            state.figure = PortraitPose(stage, .wall, .travel, tick: Int(body.stride * 24))
        } else if t < 1 {
            let point = route.point(t, for: actor)
            let h = height + (goalHeight - height) * t
            state = .init(picture: picture, foot: point, height: h, flip: left)
            let dt = CGFloat(0.001)
            let next = route.point(t + dt, for: actor), prior = route.point(t - dt, for: actor)
            let separation = h * flight * (min(1, t + dt) - max(0, t - dt))
            body.vertical = (next.y - prior.y) / separation
            body.speed = abs(next.x - prior.x) / separation
            body.stride = run + 0.31 * t
            body.load = 0.76 * (1 - curve(t * 5.5))
            body.air = curve(t * 6) * (route.vault ? curve((1 - t) * 5) : 1)
            body.pace = 1 - curve(t * 6)
            body.lean = 0.47 - 0.33 * t
            body.gaze = 0.41 - (route.vault ? 0.94 : 0.10) * t
            body.flutter = 3.1 * t
            if actor.isBird { body.lift = body.air }
            if !route.vault && !actor.isBird {
                body.grip = curve((t - 0.59) / 0.38)
                body.hand = CGPoint(x: (route.corner.x - point.x) / h, y: (route.corner.y - point.y) / h)
            }
            state.figure = PortraitPose(stage, .wall, .lift, tick: Int(23 * t))
            state.airborne = true; state.jump = true; state.shadowFloor = route.takeoff.y
        } else if pull > 0 && elapsed < duration {
            let p = (elapsed - approach - flight) / pull
            let from = route.point(1, for: actor)
            let point = CGPoint(
                x: from.x + (route.end.x - from.x) * curve((p - 0.19) / 0.72),
                y: from.y + (route.end.y - from.y) * curve(p / 0.94))
            state = .init(picture: picture, foot: route.corner, height: goalHeight, flip: left)
            state.liveOffset = CGPoint(x: point.x - route.corner.x, y: point.y - route.corner.y)
            body.stride = run + 0.31 + 1.38 * p
            body.lean = 0.14 + sin(p * .pi) * 0.215
            body.vertical = sin(p * .pi) * 1.22
            body.gaze = 0.31 - 0.64 * p
            body.hand = CGPoint(x: (route.corner.x - point.x) / goalHeight, y: (route.corner.y - point.y) / goalHeight)
            if actor.isBird {
                body.flutter = 3.1 + 3.5 * p
                body.lift = 1 - curve(p / 0.73)
                body.air = 1 - curve(p / 0.51)
            } else {
                body.grip = 1 - curve((p - 0.54) / 0.342)
                body.air = 1 - curve(p / 0.57)
            }
            body.load = 0.44 * pow(sin(curve((p - 0.40) / 0.6) * .pi), 2)
            state.figure = PortraitPose(stage, .wall, .climb, tick: Int(p * 23))
            state.airborne = true
            state.rim = route.obstacle.frame
            state.rimX = route.corner.x
            state.rimFade = p
        } else {
            state = .init(picture: picture, foot: route.end, height: goalHeight, flip: left)
            let landing = max(0, elapsed - duration)
            body.stride = run + (route.vault ? 0.31 : 1.69)
            body.gaze = (route.vault ? -0.53 : -0.33) + 0.66 * curve(landing / 0.35)
            body.lean = 0.14 * (1 - curve(landing / 0.27))
            body.load = (route.vault ? 0.84 : 0.21) * sin(min(1, landing / 0.235) * .pi)
            state.figure = PortraitPose(stage, .wall, .balance)
        }
        state.live = body
        return state
    }
    private func curve(_ u: CGFloat) -> CGFloat {
        let t = min(1, max(0, u))
        return t * t * (3 - 2 * t)
    }
}

extension DesktopActor {
    func kineticStride(_ stage: Stage) -> CGFloat {
        switch self {
        case .original: return stage == .baby ? 0.72 : 1
        case .football: return 1.1
        case .tabby, .tuxedo, .siamese, .fox, .corgi: return 1.17
        default: return isBird ? 0.59 : 0.93
        }
    }
}

extension Director {
    /// A double-click continues forward so that a newly cleared hurdle
    /// doesn't lure the walker back. With no route, try a vertical hop.
    /// A rider on a scooter does not vault or pull himself up.
    @discardableResult
    func startParkour(in yard: Playground, at now: Double, direction: CGFloat? = nil, range: CGFloat) -> Bool {
        guard !options.character.onWheels,
            options.usesPlatforms, !options.pin, !personal, !reduced, model.game.timer?.running != true,
            grip == nil, pendingDrop == nil, settling == nil, flight == nil, panel.life.toss == nil,
            parkour == nil
        else { return false }
        let world = terrain(in: yard)
        let preferred: CGFloat = headingRight ? 1 : -1
        let extra = options.character.needsLandingRoom
        let directions = direction.map { [$0] } ?? [preferred, -preferred]
        guard
            let route = directions.lazy.compactMap({ [foot, landing] in
                world.obstacle(from: foot, support: landing, direction: $0, range: range, extraLandingRoom: extra)
            }).first
        else {
            return false
        }
        let move = ParkourMove(route, from: foot, on: landing, in: yard, at: now)
        resetPlay()
        guided = nil
        parkour = move
        headingRight = route.direction > 0
        journey = nil; resting = nil; strideOnEdge = nil
        nextAction = now + move.duration + 3
        landingSound = options.sounds
        return true
    }

    func displayParkour(at time: Double, in yard: Playground) -> Double? {
        guard let move = parkour else { return nil }
        let route = move.route
        // Never complete a climb onto a hidden or vanished window. If the
        // user moves the obstacle, release the grip into normal gravity.
        let world = terrain(in: yard)
        guard options.usesPlatforms, !options.pin, !personal, !reduced, model.game.timer?.running != true,
            world.obstacle(
                from: move.origin, support: move.support, direction: route.direction,
                range: abs(route.corner.x - move.origin.x), extraLandingRoom: options.character.needsLandingRoom)
                == route
        else {
            parkour = nil
            fall(from: foot, at: time, in: yard, persistPosition: false)
            return nil
        }
        if time >= move.start + move.duration {
            parkour = nil
            finishDrop(
                at: route.end, seat: route.landing, from: route.end, now: time, field: yard, landedNow: true,
                persistPosition: false)
            nextAction = time + 3.5
            return nil
        }
        let state = move.frame(at: time, stage: model.stage, actor: options.character)
        foot = state.visualFoot
        panel.present(state, in: yard, scale: scale)
        return 1 / 60
    }
}
