import CoreGraphics
import Foundation

// 사용자 요청(2026-12-19): "미식축구랑 축구 화면에 2명 추가해서 서로 캐치볼, 패스하고 놀 수
// 있게 만들어. 실제 사용자가 끌어서 캐치볼, 패스 할 수 있게 하고."
// 사용자 요청(2026-12-19, 이어서): "캐치볼 기본은 한명 추가하는거로 하고 계속 + 로 더할 수 있게
// 해. 그리고 지금 캐치볼, 패스가 제일 바닥에서 밖에 안되는데 어디서든 서로 연결할 수 있도록 해.
// 사용자가 끌어서 위치 조종해도 캐치볼 가능하게."
// 동료는 한 명으로 시작해 `setTeammates`로 늘고 준다. 저마다 바닥이든 창 윗면이든 선 자리에서
// 주고받고, 손에 들려 있는 선수도 날아온 공을 받는다(미식축구), 머리로 돌려준다(축구).
// 들린 채 받는 것은 요청을 그렇게 읽은 것이다(해석이다).

/// Catch (football) or passing (soccer) for the player's own character and
/// its teammates, wherever each of them is: on the floor of the display, on
/// the top of a window, or up in the pointer's hand. Everything here is
/// desktop points, positive y up, and it runs on a fixed step of its own,
/// like PlaySimulation, so that the same seed plays the same game.
///
/// Index 0 is the player's own character. It can be away (in a course, in a
/// scene) while the others go on with each other; held up by the pointer or
/// coming down from it, it stays in the game where it is (`holdMain`); and
/// it plays on from wherever it was put down (`rejoin`).
///
/// Each player stands on an edge (`Foothold`): the floor, or the top of a
/// window from the terrain the desktop hands in (`update(maps:)`). It walks
/// along that edge only. A window that moves takes its players along; one
/// that goes lets them drop to whatever is below. The ball meets the floor
/// and the edges someone stands on (and the one it lies on), so it never
/// comes to rest where nobody can get to it for long.
///
/// The ball is in one of four hands: a player's rig (`held`), the air or
/// an edge (`loose`), on its way into a player's hands or boots
/// (`gathering`, which is how the rig has it as well), or the pointer's.
/// The bodies are posed through LiveMotion exactly as PlaySimulation poses
/// them for its own throws and catches, so the cast files need nothing new.
package struct PassingGame: Sendable {
    /// One player as it should be drawn now.
    package struct View: Sendable, Equatable {
        package let index: Int
        package var foot: CGPoint
        package var motion: LiveMotion
        package var airborne: Bool
        /// In the game, or on its way in or out. False while the player's
        /// own character is away, and for a teammate that has gone.
        package var shown: Bool
        package var hasBall: Bool
        /// Where its shadow falls: the edge it stands on, or the one under it.
        package var ground: CGFloat
        /// Held up by the pointer (or, for the own character, by the desktop).
        package var held: Bool
    }

    enum Role: Sendable, Equatable { case arriving, playing, leaving, gone, away }

    struct Player: Sendable {
        var foot: CGPoint
        var velocity = CGPoint.zero
        var motor: MotorControl
        var role: Role
        /// Where it is going along its edge, and at what part of its running speed.
        var goal: CGFloat?
        var pace: CGFloat = 0.7
        /// What it stands on: the floor or the top of a window. Nil while it
        /// is in the air or in a hand.
        var rail: Foothold?
        var airborne = false
        /// Carried by the game's own pointer handling (a teammate): the
        /// foot's offset from the pointer.
        var carried: CGPoint?
        /// The own character in the desktop's hand, or coming down from it:
        /// the desktop moves it, the game only poses it and lets it catch.
        var held = false
        /// Walking off the end of its edge on purpose: to fetch the ball
        /// below, or on the way home.
        var hopping = false
        var nextSpacing: Double = 0
        var landed = -100.0
        /// Seconds of a set stance (knees bent, weight down) asked of the motor.
        var set: CGFloat = 0
        var passRate: CGFloat = 0
        /// When it last had the ball, so that it goes round all of them.
        var lastTouch: Double = 0
        /// A hand up for the ball until then, and the earliest next time.
        var callUntil: Double = 0
        var nextCall: Double = 2
        /// The next small step or shift of the feet, off the ball.
        var nextLife: Double = 0
        /// The goal is such a step: it keeps its eyes and chest on the ball.
        var shuffle = false
        /// Its own rhythm for the weight going from foot to foot.
        var sway: CGFloat = 0
        /// The last header, so that one ball is not headed twice.
        var headed = -10.0
    }

    enum Ball: Sendable {
        case held(Int)
        case loose(LooseBall)
        case gathering(Int, LooseBall, Pass)
        case pointer(LooseBall)
    }

    enum Kind: Sendable, Equatable { case throwBall, ground, lofted }

    /// A pass while the passer still has the ball.
    struct Delivery: Sendable {
        var by: Int
        var to: Int?
        /// Where the player dragged to, for a pass of theirs.
        var target: CGPoint?
        var kind: Kind
        var decided: Double
        /// When the arm (or the kicking leg) started forward.
        var started: Double?
        /// A route run before the throw: wait until the receiver is this far along it.
        var routeFrom: CGFloat?
        var byUser = false
        /// Thrown deliberately off the mark: the receiver will have to chase it.
        var astray: CGFloat = 0
        /// A pump fake first: the arm comes forward and back, and then the throw.
        var fake = false
        /// Played first time: no settling on the ball before the leg comes through.
        var quick = false
    }

    /// The arm or leg finishing its work after the ball has gone.
    struct Follow: Sendable {
        var by: Int
        var began: Double
        var draw: CGFloat
        var loft: CGFloat
        /// Through the laces (a long ball) rather than the inside of the boot.
        var strike: CGFloat = 0
    }

    /// Who goes for a loose ball, and how.
    struct Plan: Sendable {
        var player: Int
        /// Where to stand, when it can be met in the air or on the roll;
        /// nil: run it down wherever it ends up.
        var stand: CGFloat?
        var arrival: Double
        var facing: CGFloat
        var made: Double
        var preferred: Bool
        /// When to step in to meet it, not before: it waits set until then.
        var moveAt: Double = 0
    }

    /// The pointer pressing on the player with the ball: the pass being aimed.
    struct Aim: Sendable {
        var by: Int
        var pointer: CGPoint?
        var since: Double
    }

    package static let step = PlaySimulation.step
    /// The most teammates there can be, besides the player's own character.
    package static let mostTeammates = 6
    /// The hardest a ball is thrown or kicked, in body lengths a second.
    /// Enough to reach the top of a window near the top of the screen.
    static let throwSpeed: CGFloat = 13.5
    static let kickSpeed: CGFloat = 15
    package let actor: DesktopActor
    package private(set) var numbers: [Int]
    package private(set) var time: Double = 0
    /// Every edge anyone can stand on: the floor and the windows' tops.
    private(set) var world: Playfield
    /// What the ball meets: the floor, the edges someone stands on, and the
    /// one it lies on.
    private var ballWorld: Playfield
    private var ballEdges: [Foothold] = []
    /// The edge the loose ball lies on, other than the floor, and since when nobody is on it.
    private var lying: Foothold?
    private var lyingAlone: Double?
    private var maps: [Landmarks]
    private var field: CGRect
    private(set) var h: CGFloat
    private let ability: Ability
    private(set) var players: [Player]
    private(set) var ball: Ball
    private var delivery: Delivery?
    private var follow: Follow?
    private var plan: Plan?
    private var aim: Aim?
    private var dice: Dice
    private var remainder: Double = 0
    private var previous: (views: [View], ball: LooseBall?)?
    private var lastPasser: Int?
    private var lastReceiver: Int?
    private var decideAt: Double = 0
    private var holdStarted: Double = 0
    private var dribbled = false
    private var firstTime = false
    /// What the one with the ball does with it this time, and to whom.
    private enum Style { case firstTime, touch, dribble, quick, route, carry, fake }
    private var style: Style = .touch
    private var intended: Int?
    private var pointerTrail: [(Double, CGPoint)] = []
    private var leaving: Double?
    private var fade: CGFloat = 1
    /// The free ball has touched something since it was struck or let go.
    private var landed = true
    /// How many teammates are wanted; the rest are on their way off.
    private var wanted: Int
    package private(set) var passes = 0
    package private(set) var catches = 0
    package private(set) var pickups = 0
    package private(set) var finished = false
    /// Decisions of their own. A check can turn this off to drive every pass.
    package var autoplay = true

    private var floor: CGFloat { world.ground.y }
    private var frame: CGRect { world.frame }
    private var run: CGFloat { ability.run * h }
    private var gravity: CGFloat { ability.gravity * h }
    private var football: Bool { actor == .football }
    private var low: CGFloat { frame.minX + 0.45 * h }
    private var high: CGFloat { frame.maxX - 0.45 * h }

    /// `field`: the display's visible frame. `main`: where the player's own
    /// character stands, nil when it is away; `seat` (or, for a check, the
    /// span `ledge`) what it stands on when that is not the floor. `maps`:
    /// the windows, as the desktop's terrain has them. `numbers`: the shirt
    /// numbers, the player's own first, for what the status line says.
    package init(
        actor: DesktopActor, field: CGRect, height: CGFloat, main: CGPoint?, ledge: ClosedRange<CGFloat>? = nil,
        seat: Perch? = nil, maps: [Landmarks] = [], pose: LiveMotion? = nil, numbers: [Int] = [11, 7, 10],
        teammates: Int = 1, seed: UInt64
    ) {
        self.actor = actor
        self.numbers = numbers
        self.field = field
        self.maps = maps
        let yard = Playground(visible: field, height: height, view: .wall)
        let built = Playfield(Terrain(yard: yard, maps: maps))
        world = built
        ballWorld = Playfield(built, edges: [])
        let h = yard.height
        self.h = h
        ability = Ability(actor, stage: .adult)
        dice = Dice(seed)
        let count = min(Self.mostTeammates, max(0, teammates))
        wanted = count
        let floorY = built.ground.y
        var crew: [Player] = []
        let start = main ?? CGPoint(x: field.midX, y: floorY)
        var mainPlayer = Player(foot: start, motor: MotorControl(right: start.x < field.midX), role: main == nil ? .away : .playing)
        if let pose { mainPlayer.motor.pose = pose.withoutPlayObjects }
        if let main {
            mainPlayer.foot = CGPoint(x: min(field.maxX - 0.3 * h, max(field.minX + 0.3 * h, main.x)), y: max(floorY, main.y))
            mainPlayer.rail = Self.support(at: mainPlayer.foot, seat: seat, ledge: ledge, in: built, h: h)
            if let rail = mainPlayer.rail { mainPlayer.foot.y = rail.y } else { mainPlayer.airborne = true }
        } else {
            mainPlayer.rail = built.ground
            mainPlayer.foot.y = floorY
        }
        crew.append(mainPlayer)
        for (i, spot) in Self.spots(around: mainPlayer.foot.x, count: count, in: field, h: h).enumerated() {
            crew.append(Self.newcomer(to: spot, index: i, in: field, ground: built.ground, h: h))
        }
        for i in crew.indices {
            crew[i].sway = CGFloat(i) * 2.1
            crew[i].nextLife = 2.2 + 0.8 * Double(i)
            crew[i].nextCall = 3 + 1.3 * Double(i)
        }
        players = crew
        style = actor == .football ? .quick : .touch
        ball = .held(main == nil ? min(1, crew.count - 1) : 0)
        decideAt = 1.2
        if main == nil, crew.count > 1 { ball = .held(1) }
        refreshBallWorld()
    }

    /// A teammate jogging in from the nearer edge, just out of sight, to `spot` on the floor.
    private static func newcomer(to spot: CGFloat, index i: Int, in field: CGRect, ground: Foothold, h: CGFloat) -> Player {
        let fromLeft = spot - field.minX < field.maxX - spot
        let x = fromLeft ? field.minX - 0.8 * h - CGFloat(i % 3) * 0.5 * h : field.maxX + 0.8 * h + CGFloat(i % 3) * 0.5 * h
        var p = Player(foot: CGPoint(x: x, y: ground.y), motor: MotorControl(right: fromLeft), role: .arriving)
        p.rail = ground
        p.goal = spot
        p.pace = 0.62 + 0.08 * CGFloat(i % 3)
        return p
    }

    /// What a body at `foot` stands on: the floor, the edge of `seat`, or
    /// (for checks) a span at that height. Nil: nothing, it is in the air.
    private static func support(
        at foot: CGPoint, seat: Perch?, ledge: ClosedRange<CGFloat>?, in world: Playfield, h: CGFloat
    ) -> Foothold? {
        if foot.y <= world.ground.y + 0.5 { return world.ground }
        if let seat {
            if let rail = world.rail(for: seat) { return rail }
            return edge(seat, h: h)
        }
        if let ledge, ledge.lowerBound <= ledge.upperBound {
            let top = CGRect(x: ledge.lowerBound, y: foot.y - 40, width: max(1, ledge.upperBound - ledge.lowerBound), height: 40)
            return edge(Perch(frame: top, map: Landmarks(window: top), x: foot.x), h: h)
        }
        return nil
    }

    /// An edge made from a seat the terrain did not offer as one.
    private static func edge(_ seat: Perch, h: CGFloat) -> Foothold {
        Foothold(
            id: Foothold.ID(seat), low: seat.range.lowerBound, high: seat.range.upperBound, y: seat.foot.y,
            headroom: h, perch: seat, climbLeft: nil, climbRight: nil)
    }

    /// Spread out along the floor around `x`, a comfortable throw apart.
    static func spots(around x: CGFloat, count: Int, in field: CGRect, h: CGFloat) -> [CGFloat] {
        let lo = field.minX + 0.9 * h, hi = field.maxX - 0.9 * h
        guard count > 0, hi > lo else { return Array(repeating: field.midX, count: max(0, count)) }
        let gap = min(4.6 * h, max(1.8 * h, (hi - lo) / CGFloat(count) * 0.9))
        var out: [CGFloat] = []
        var left = x, right = x
        for i in 0..<count {
            let roomRight = hi - (right + gap), roomLeft = (left - gap) - lo
            if (i % 2 == 0 && roomRight >= 0) || roomLeft < 0 && roomRight >= roomLeft {
                right = min(hi, right + gap); out.append(right)
            } else {
                left = max(lo, left - gap); out.append(left)
            }
        }
        return out
    }

    // MARK: - What is drawn

    package var views: [View] {
        let now = currentViews
        guard let before = previous?.views, before.count == now.count else { return now }
        let f = CGFloat(min(1, remainder / Self.step))
        return zip(before, now).map { a, b in
            var v = b
            if a.shown == b.shown, a.foot.distance(to: b.foot) < 0.5 * h {
                v.foot = a.foot.interpolate(to: b.foot, amount: f)
                v.motion = a.motion.blended(toward: b.motion, by: f)
                v.ground = a.ground + (b.ground - a.ground) * f
            }
            return v
        }
    }

    /// The ball when it is not in anyone's rig: flying, rolling, in the
    /// pointer's hold, or on its way into hands or boots and not yet touched.
    package var looseBall: LooseBall? {
        let now = drawnBall
        guard let now, let before = previous?.ball, before.center.distance(to: now.center) < 2 * h else { return now }
        return before.interpolating(to: now, by: CGFloat(min(1, remainder / Self.step)))
    }

    private var drawnBall: LooseBall? {
        switch ball {
        case .loose(var b), .pointer(var b):
            b.opacity *= fade
            return b
        case .gathering(_, var b, let pass):
            let phase = pass.pickupPhase(at: time) ?? 0
            if pass.caught || phase >= 0.41 { return nil }
            b.opacity *= fade
            return b
        case .held: return nil
        }
    }

    private var currentViews: [View] {
        players.indices.map { i in
            let p = players[i]
            return View(
                index: i, foot: p.foot, motion: p.motor.pose, airborne: p.airborne || p.carried != nil || p.held,
                shown: p.role != .gone && p.role != .away, hasBall: holder == i,
                ground: p.rail?.y ?? groundBelow(p.foot), held: p.carried != nil || p.held)
        }
    }

    /// The highest edge straight under `p` that a body could land on.
    private func groundBelow(_ p: CGPoint) -> CGFloat {
        var best = floor
        for edge in world.rails where !edge.isFloor && edge.y <= p.y + 0.5 && edge.y > best && edge.contains(p.x) {
            best = edge.y
        }
        return best
    }

    /// Who has the ball in the rig, when anyone does.
    package var holder: Int? {
        if case .held(let i) = ball { return i }
        return nil
    }
    package var isLeaving: Bool { leaving != nil }
    package var mainPlaying: Bool { players.first.map { $0.role == .playing } ?? false }
    package var mainAway: Bool { players.first?.role == .away }
    /// The own character is in the desktop's hand, or coming down from it.
    package var mainHeld: Bool { players.first.map { $0.held && $0.role == .playing } ?? false }
    package var height: CGFloat { h }
    package var aiming: Int? { aim?.by }
    /// Teammates in the game or on their way in (not those on their way off).
    package var teammates: Int { wanted }
    /// What the own character stands on, when that is a window rather than the floor.
    package var mainSeat: Perch? {
        guard let p = players.first, p.role == .playing, !p.held, let rail = p.rail, !rail.isFloor else { return nil }
        return rail.seat(at: p.foot.x)
    }

    /// The dotted line of the pass being aimed, with its dots `gap` apart.
    package func aimLine(gap: CGFloat, phase: CGFloat) -> AimedThrow.Trajectory? {
        guard let aim, let point = aim.pointer, players.indices.contains(aim.by) else { return nil }
        let p = players[aim.by]
        guard point.distance(to: CGPoint(x: p.foot.x, y: p.foot.y + 0.6 * h)) > 0.66 * h else { return nil }
        let side: CGFloat = point.x >= p.foot.x ? 1 : -1
        let kind = userKind(to: point, from: p.foot)
        let (start, v) = launch(from: p.foot, side: side, toward: point, kind: kind)
        return AimedThrow.trajectory(of: made(at: start, velocity: v, side: side), in: ballWorld, gap: gap, phase: phase, seconds: 3.2)
    }

    /// Positions, goals and the ball, for checks and films.
    package var debugLine: String {
        let who = players.indices.map { i -> String in
            let p = players[i]
            let g = p.goal.map { String(format: "→%.0f", $0) } ?? ""
            let marks = (p.callUntil > time ? "!" : "") + (p.shuffle ? "~" : "") + (p.held || p.carried != nil ? "^" : "")
                + (p.rail.map { $0.isFloor ? "" : String(format: "@%.0f", $0.y) } ?? "")
            return String(format: "%d:%.0f%@%@%@", i, p.foot.x, g, marks, p.role == .playing ? "" : "(\(p.role))")
        }.joined(separator: " ")
        let b: String
        switch ball {
        case .held(let i): b = "held \(i)"
        case .loose(let l): b = String(format: "loose %.0f,%.0f", l.center.x, l.center.y)
        case .gathering(let i, _, _): b = "gather \(i)"
        case .pointer: b = "pointer"
        }
        let pl = plan.map { String(format: " plan %d %@", $0.player, $0.stand.map { String(format: "%.0f", $0) } ?? "chase") } ?? ""
        let d = delivery.map { " deliver \($0.by)→\($0.to.map(String.init) ?? "pt") \($0.kind)\($0.fake ? " fake" : "")" } ?? ""
        return who + " | " + b + pl + d + " · \(style)"
    }

    /// What the status line says.
    package var status: String {
        let game = football ? "캐치볼" : "패스 놀이"
        func name(_ i: Int) -> String { i == 0 ? "내 선수" : "\(numbers.indices.contains(i) ? numbers[i] : i)번" }
        // 받침이 있는 '번' 뒤에는 '이', '내 선수' 뒤에는 '가'.
        func subject(_ i: Int) -> String { i == 0 ? "내 선수가" : name(i) + "이" }
        let mates = players.count > 2 ? "동료들이" : "동료가"
        if leaving != nil { return "\(game) · \(mates) 돌아가는 중" }
        if players.dropFirst().contains(where: { $0.role == .arriving }) {
            return "\(game) · " + (players.dropFirst().filter { $0.role == .arriving }.count > 1 ? "동료들이" : "동료가") + " 들어오는 중"
        }
        if aim != nil { return "\(game) · 끌어서 패스할 곳 정하는 중" }
        if case .pointer = ball { return "\(game) · 공을 들고 있음" }
        if let d = delivery, let to = d.to { return "\(game) · \(subject(d.by)) \(name(to))에게 " + (football ? "던지는 중" : "패스하는 중") }
        if let plan, case .loose = ball {
            return plan.stand == nil ? "\(game) · \(subject(plan.player)) 공을 쫓는 중" : "\(game) · \(subject(plan.player)) 받는 중"
        }
        if let i = holder { return "\(game) · \(subject(i)) 공을 가짐" }
        return game
    }

    // MARK: - Time

    package mutating func advance(by seconds: Double) {
        guard seconds.isFinite, seconds > 0 else { return }
        remainder += min(0.25, seconds)
        while remainder >= Self.step {
            previous = (currentViews, drawnBall)
            tick(CGFloat(Self.step))
            remainder -= Self.step
        }
    }

    private mutating func tick(_ dt: CGFloat) {
        time += Double(dt)
        moveBall(dt)
        deliver()
        receive(dt)
        if autoplay { think() }
        if leaving != nil { wrapUp() }
        for i in players.indices { move(i, dt) }
        settleSquad()
        refreshBallWorld()
    }

    // MARK: - Where they stand

    /// Standing on an edge, free to walk along it.
    private func standing(_ i: Int) -> Bool {
        let p = players[i]
        return p.rail != nil && !p.airborne && p.carried == nil && !p.held
    }

    /// Held up by a hand, and still in the game.
    private func inHand(_ i: Int) -> Bool {
        let p = players[i]
        return p.role == .playing && (p.carried != nil || p.held)
    }

    /// Where along its edge a player can stand.
    private func span(_ rail: Foothold) -> ClosedRange<CGFloat> {
        if rail.isFloor { return low...max(low, high) }
        let a = rail.low + 0.02 * h, b = rail.high - 0.02 * h
        return a <= b ? a...b : (rail.low + rail.high) / 2...(rail.low + rail.high) / 2
    }

    private func reach(_ i: Int) -> ClosedRange<CGFloat> {
        guard let rail = players[i].rail else { return players[i].foot.x...players[i].foot.x }
        return span(rail)
    }

    private func sameEdge(_ a: Foothold?, _ b: Foothold?) -> Bool {
        guard let a, let b else { return false }
        if a.isFloor || b.isFloor { return a.isFloor && b.isFloor }
        return a.id == b.id && abs(a.y - b.y) < 1 && a.low < b.high && b.low < a.high
    }

    /// Where a player is for a pass: its goal along its edge, else where it is.
    private func spot(_ i: Int) -> CGPoint {
        let p = players[i]
        return CGPoint(x: standing(i) ? p.goal ?? p.foot.x : p.foot.x, y: p.foot.y)
    }

    /// The highest edge under `p` in `field`: what a ball there lies on, or comes down on.
    private func surface(under p: CGPoint, in field: Playfield) -> Foothold {
        var best = field.ground
        for edge in field.rails where !edge.isFloor && edge.contains(p.x) && edge.y <= p.y + 0.5 && edge.y > best.y {
            best = edge
        }
        return best
    }

    /// The ball meets the floor, the edges someone stands on, and the edge it lies on.
    private mutating func refreshBallWorld() {
        var edges: [Foothold] = []
        for p in players where p.role != .gone && p.role != .away {
            if let r = p.rail, !r.isFloor, !edges.contains(r) { edges.append(r) }
        }
        if let lying, !edges.contains(lying) { edges.append(lying) }
        guard edges != ballEdges else { return }
        ballEdges = edges
        ballWorld = Playfield(world, edges: edges)
    }

    /// The windows changed: moved, opened, closed or went behind another.
    /// Whoever stands on one goes with it, or drops when it has gone.
    package mutating func update(maps: [Landmarks]) {
        guard maps != self.maps else { return }
        self.maps = maps
        rebuild()
    }

    private mutating func rebuild() {
        let yard = Playground(visible: field, height: h, view: .wall)
        world = Playfield(Terrain(yard: yard, maps: maps))
        // The ball lying on a window goes with the window.
        if case .loose(var b) = ball, let edge = lying, !edge.isFloor {
            if let found = successor(of: edge, x: b.center.x) {
                b.center.x = found.1
                b.center.y += found.0.y - edge.y
                lying = found.0
            } else {
                lying = nil
            }
            ball = .loose(b)
        }
        for i in players.indices {
            guard let rail = players[i].rail else { continue }
            if let found = successor(of: rail, x: players[i].foot.x) {
                let dx = found.1 - players[i].foot.x
                players[i].rail = found.0
                players[i].foot = CGPoint(x: found.1, y: found.0.y)
                if let g = players[i].goal { players[i].goal = g + dx }
            } else {
                // What it stood on has gone: it drops to whatever is below.
                players[i].rail = nil
                players[i].airborne = true
                players[i].velocity = .zero
                if players[i].role == .playing { players[i].goal = nil }
            }
        }
        ballEdges = []
        refreshBallWorld()
        if case .loose = ball { replan(preferred: plan?.player) }
    }

    /// What `old` has become in the rebuilt world: the same surface, moved
    /// with its window, or nil when it has gone.
    private func successor(of old: Foothold, x: CGFloat) -> (Foothold, CGFloat)? {
        // Along the floor anyone may be off the screen, on the way in or out.
        if old.isFloor { return (world.ground, x) }
        if let found = world.match(old, x: x) { return found }
        guard let seat = old.seat(at: x) else { return nil }
        // Off the part the terrain keeps clear (near a corner, under a window
        // in front): the nearest part of the same surface that is left.
        let same = world.rails.filter { !$0.isFloor && $0.id == old.id }
        func across(_ e: Foothold) -> CGFloat { e.perch.map { $0.frame.minX + $0.frame.width * seat.fraction } ?? x }
        if let best = same.min(by: { abs($0.nearest(across($0)) - across($0)) < abs($1.nearest(across($1)) - across($1)) }) {
            return (best, best.nearest(across(best)))
        }
        // A ledge made up for a check, on no window the desktop knows: it stays.
        if seat.number == nil, seat.source == 0, !maps.contains(where: { $0.window == seat.window }) {
            return (old, old.nearest(x))
        }
        return nil
    }

    // MARK: - The ball

    private mutating func moveBall(_ dt: CGFloat) {
        switch ball {
        case .loose(var b):
            let falling = b.speed.y < 0
            b.move(dt, in: ballWorld)
            if touchedDown(b, falling: falling) { landed = true }
            // What it lies on, if that is a window: it stays there for as long as it lies there.
            let under = surface(under: CGPoint(x: b.center.x, y: b.lowest), in: ballWorld)
            if !under.isFloor, b.lowest - under.y < 0.02 * h, abs(b.speed.y) < 0.5 * h {
                lying = under
            } else if let edge = lying, b.lowest - edge.y > 0.05 * h || !edge.contains(b.center.x) {
                lying = nil
            }
            if let edge = lying, !players.indices.contains(where: { standing($0) && sameEdge(players[$0].rail, edge) }) {
                // Nobody stands where it lies: after a moment it rolls off the nearer end.
                if lyingAlone == nil { lyingAlone = time }
                if time - (lyingAlone ?? time) > 1.4, abs(b.speed.x) < 0.6 * h {
                    let way: CGFloat = b.center.x - edge.low < edge.high - b.center.x ? -1 : 1
                    b.speed.x = way * 1.4 * h
                    b.spin = -b.speed.x / b.radius
                    lyingAlone = time
                }
            } else {
                lyingAlone = nil
            }
            if leaving != nil, !mainPlaying {
                fade = max(0, fade - dt / 0.6)
            }
            ball = .loose(b)
        case .gathering(let i, var b, let pass):
            let phase = pass.pickupPhase(at: time) ?? 1
            let p = players[i]
            pass.collect(&b, phase: phase, foot: p.foot, height: h, facing: p.motor.face, heading: p.motor.pose.heading, dt: dt)
            lying = nil
            if phase >= 1 {
                ball = .held(i)
                gained(i)
            } else {
                ball = .gathering(i, b, pass)
            }
        case .held, .pointer:
            lying = nil
        }
    }

    /// The ball is in `i`'s rig now.
    private mutating func gained(_ i: Int) {
        plan = nil
        lastReceiver = i
        holdStarted = time
        dribbled = false
        intended = nil
        players[i].velocity.x *= 0.3
        players[i].lastTouch = time
        players[i].callUntil = 0
        players[i].shuffle = false
        let other = players.indices.filter { $0 != i && players[$0].role == .playing }
        let r = dice.next(), wait = Double(dice.next())
        if football {
            // A quick throw, a short route, a few steps with it, or a pump fake first.
            style = r < 0.38 ? .quick : r < 0.66 ? .route : r < 0.84 ? .carry : .fake
            decideAt = time + (style == .quick ? 0.3 + 0.35 * wait : 0.55 + 0.6 * wait)
            // In a hand: a moment to look, then the throw.
            if inHand(i) { style = .quick; decideAt = time + 0.7 + 0.4 * wait }
        } else {
            // Played first time, a touch out of the feet and a pass, or a run with it.
            style = r < 0.2 && !other.isEmpty ? .firstTime : r < 0.62 ? .touch : .dribble
            decideAt = time + (style == .firstTime ? 0.02 : style == .touch ? 0.12 + 0.2 * wait : 0.2 + 0.4 * wait)
        }
        firstTime = style == .firstTime
        for j in players.indices where j != i { players[j].nextSpacing = min(players[j].nextSpacing, time + 0.35 + 0.5 * dice.next()) }
    }

    /// Who gets it: whoever has gone longest without it, more likely, and
    /// whoever is asking for it, or is held up for it; seldom straight
    /// back, seldom a man close by.
    private mutating func choose(from others: [Int], by i: Int) -> Int {
        if style == .firstTime, let back = lastPasser, others.contains(back), dice.next() < 0.5 { return back }
        let weights = others.map { j -> CGFloat in
            // Waiting long makes it ever more likely: nobody is left out for long.
            let waited = CGFloat(time - players[j].lastTouch) / 3
            var w = 0.3 + min(8, waited * waited)
            if players[j].callUntil > time { w += 1.6 }
            if inHand(j) { w += 3 }
            if j == lastPasser { w *= 0.65 }
            if players[j].foot.distance(to: players[i].foot) < 1.6 * h { w *= 0.3 }
            return w
        }
        var pick = dice.next() * weights.reduce(0, +)
        for (k, w) in weights.enumerated() {
            pick -= w
            if pick <= 0 { return others[k] }
        }
        return others[others.count - 1]
    }

    /// Whether `i` can get the ball to `j` from where they are: close
    /// enough to reach, not right on top of each other, and not through an
    /// edge someone stands on.
    private func passable(_ i: Int, to j: Int) -> Bool {
        let a = players[i], b = players[j]
        let from = spot(i), to = spot(j)
        guard hypot(to.x - from.x, to.y - from.y) > 1.2 * h else { return false }
        guard !(inHand(i) && !football) else { return false }
        let side: CGFloat = to.x >= from.x ? 1 : -1
        let kind: Kind = football ? .throwBall : sameEdge(a.rail, b.rail) && !blocked(from: i, to: j) ? .ground : .lofted
        if kind == .ground { return true }
        let target = CGPoint(x: to.x - side * 0.3 * h, y: to.y + (football ? 0.66 : inHand(j) ? 0.86 : 0.3) * h)
        let (start, v) = launch(from: from, side: side, toward: target, kind: kind, clearing: true)
        let limit = (football ? Self.throwSpeed : Self.kickSpeed) * h
        guard hypot(v.x, v.y) <= limit * 1.001 else { return false }
        _ = (a, b)
        return clear(from: start, velocity: v, to: target)
    }

    /// The flight from `start` gets to `target` without first coming down on
    /// an edge someone stands on, the passer's own among them: thrown down
    /// from the top of a window, it has to go out past the end of it.
    private func clear(from start: CGPoint, velocity v: CGPoint, to target: CGPoint) -> Bool {
        let g = AimedThrow.gravity * h
        let total = abs(target.x - start.x) / max(0.001, abs(v.x))
        guard total.isFinite, total > 0, !ballEdges.isEmpty else { return true }
        var last = start
        let margin = 0.09 * h
        for k in 1...24 {
            let t = total * CGFloat(k) / 24
            let p = CGPoint(x: start.x + v.x * t, y: start.y + v.y * t - 0.5 * g * t * t)
            for edge in ballEdges where last.y >= edge.y && p.y < edge.y + margin && edge.contains((last.x + p.x) / 2) {
                return false
            }
            last = p
        }
        return true
    }

    /// Where a pass leaves the passer, and with what velocity, to go to
    /// `point`. `clearing`: over any edge someone stands on, not on to it
    /// (a pass of their own; one the player aims goes where it is aimed).
    private func launch(
        from foot: CGPoint, side: CGFloat, toward point: CGPoint, kind: Kind, arriving: CGFloat? = nil, clearing: Bool = false
    ) -> (CGPoint, CGPoint) {
        if football {
            var v = AimedThrow.ready(side: side, scale: h)
            var start = throwStart(foot, side: side, velocity: v)
            for pass in 0..<2 {
                let from = start
                let check = clearing && pass == 1 && !ballEdges.isEmpty
                v = Self.ballistic(from: from, to: point, h: h, quick: 0.3, per: 0.085, longest: 1.3, fastest: Self.throwSpeed,
                                   clear: check ? { clear(from: from, velocity: $0, to: point) } : nil)
                start = throwStart(foot, side: side, velocity: v)
            }
            return (start, v)
        }
        let start = kickStart(foot, side: side, ground: kind == .ground)
        switch kind {
        case .ground:
            return (start, rolling(from: start, side: side, to: point.x, arriving: arriving ?? 0))
        case .lofted, .throwBall:
            let dx = point.x - start.x
            let check = clearing && !ballEdges.isEmpty
            let v = Self.ballistic(from: start, to: point, h: h, quick: 0.5, per: 0, longest: 1.25, fastest: Self.kickSpeed,
                                   preferred: max(0.5, min(1.25, abs(dx) / (5.2 * h))),
                                   clear: check ? { clear(from: start, velocity: $0, to: point) } : nil)
            return (start, v)
        }
    }

    /// What a ball has to leave `s` with to pass through `t`, under the
    /// ball's own gravity: a quick flat one when it is near and level, a
    /// longer and higher one when it is far, and over the top and down on to
    /// a catcher who stands higher up. Out of reach: the hardest one toward
    /// it, along the slowest arc, and it comes down short.
    static func ballistic(
        from s: CGPoint, to t: CGPoint, h: CGFloat, quick: CGFloat, per: CGFloat, longest: CGFloat, fastest: CGFloat,
        preferred: CGFloat? = nil, clear: ((CGPoint) -> Bool)? = nil
    ) -> CGPoint {
        let g = AimedThrow.gravity * h
        let dx = t.x - s.x, dy = t.y - s.y
        func velocity(_ time: CGFloat) -> CGPoint { CGPoint(x: dx / time, y: dy / time + 0.5 * g * time) }
        func speed(_ time: CGFloat) -> CGFloat { hypot(dx / time, dy / time + 0.5 * g * time) }
        var want = preferred ?? min(longest, max(quick, quick + per * hypot(dx, dy) / h))
        // Up to someone higher: over the top, and down on to the hands.
        if dy > 0 { want = max(want, 1.15 * sqrt(2 * dy / g)) }
        if speed(want) <= fastest * h, clear?(velocity(want)) ?? true { return velocity(want) }
        var best: (time: CGFloat, cost: CGFloat)?
        var slowest: (time: CGFloat, speed: CGFloat) = (want, speed(want))
        for k in 0...150 {
            let time = 0.2 + CGFloat(k) * 0.02
            let s = speed(time)
            if s < slowest.speed { slowest = (time, s) }
            guard s <= fastest * h else { continue }
            let descending = dy <= 0 || dy / time - 0.5 * g * time < 0
            var cost = abs(time - want) + (descending ? 0 : 2)
            if let best, cost >= best.cost { continue }
            // Over whatever is in the way (an edge someone stands on, the passer's own), if it can be.
            if let clear, !clear(velocity(time)) { cost += 10 }
            if best == nil || cost < best!.cost { best = (time, cost) }
        }
        if let best { return velocity(best.time) }
        let v = velocity(slowest.time)
        return CGPoint(x: v.x * fastest * h / slowest.speed, y: v.y * fastest * h / slowest.speed)
    }

    private func throwStart(_ foot: CGPoint, side: CGFloat, velocity: CGPoint) -> CGPoint {
        let radius = h * AimedThrow.ballRadius
        let from = PassPose.release(loft: AimedThrow.loft(of: velocity))
        return CGPoint(
            x: min(frame.maxX - radius, max(frame.minX + radius, foot.x + side * from.x * h)),
            y: max(foot.y + radius, min(world.top - radius, foot.y + from.y * h)))
    }

    /// Where the soccer ball leaves the boot. A pass along an edge is
    /// struck where it lies, at the kicking boot (the rig's spot, 0.32
    /// ahead), and goes with no lift at all; a ball in the air leaves from
    /// the release point the rig carries it to.
    private func kickStart(_ foot: CGPoint, side: CGFloat, ground: Bool = false) -> CGPoint {
        let radius = h * PlayToy.soccer.radius
        return CGPoint(
            x: min(frame.maxX - radius, max(frame.minX + radius, foot.x + side * (ground ? 0.32 : 0.36) * h)),
            y: foot.y + (ground ? radius : 0.155 * h))
    }

    /// The ball as it leaves the hand or the boot.
    private func made(at start: CGPoint, velocity v: CGPoint, side: CGFloat) -> LooseBall {
        if football {
            let power = AimedThrow.draw(for: v, scale: h)
            var b = LooseBall(
                toy: .football, radius: h * AimedThrow.ballRadius, center: start, speed: v, spin: 0,
                twist: -side * (26 + 14 * power))
            b.angle = atan2(v.y, v.x)
            b.oval = true
            return b
        }
        // Struck through the back: topspin for a pass along the floor,
        // a little backspin under a lofted one.
        let spin = v.y > 1.5 * h ? side * 6 : -v.x / (h * PlayToy.soccer.radius) * 0.6
        return LooseBall(toy: .soccer, radius: h * PlayToy.soccer.radius, center: start, speed: v, spin: spin)
    }

    /// The time a pump fake takes, forward and back.
    static let pump = 0.42

    /// Someone stands between the two on their edge, where a ball along it would go.
    private func blocked(from a: Int, to b: Int) -> Bool {
        let from = players[a].foot.x, stand = players[b].goal ?? players[b].foot.x
        let lo = min(from, stand) + 0.5 * h, hi = max(from, stand) - 0.5 * h
        guard lo < hi else { return false }
        return players.indices.contains { j in
            j != a && j != b && players[j].role == .playing && standing(j) && sameEdge(players[j].rail, players[a].rail)
                && (lo...hi).contains(players[j].foot.x)
        }
    }

    /// It met something under it in the step just taken: bounced up off it,
    /// or is on it. Rising up through an edge from below is not meeting it.
    private func touchedDown(_ b: LooseBall, falling: Bool) -> Bool {
        let under = surface(under: CGPoint(x: b.center.x, y: b.lowest), in: ballWorld)
        return b.lowest - under.y < 0.01 * h && b.speed.y < 0.3 * h || falling && b.speed.y >= 0
    }

    /// The speed a ball rolled from `start` needs to reach `x` still moving
    /// at `arriving` (body lengths a second); zero: to stop there. Worked out
    /// by rolling it, the same steps as the real one, so the bounce off the
    /// boot and the slowing on the floor are both in it.
    private func rolling(from start: CGPoint, side: CGFloat, to x: CGFloat, arriving: CGFloat) -> CGPoint {
        let distance = abs(x - start.x)
        let field = ballWorld
        func reach(_ speed: CGFloat) -> CGFloat {
            var b = LooseBall(toy: .soccer, radius: h * PlayToy.soccer.radius, center: start,
                              speed: CGPoint(x: side * speed, y: 0), spin: 0)
            let dt = CGFloat(Self.step)
            for _ in 0..<720 {
                b.move(dt, in: field)
                if abs(b.center.x - start.x) >= distance { return abs(b.speed.x) / h }
                if b.resting || b.hits > 0 { break }
            }
            // Short: how far short, as a negative speed.
            return (abs(b.center.x - start.x) - distance) / h
        }
        var lo: CGFloat = 0.3 * h, hi: CGFloat = 10 * h
        for _ in 0..<26 {
            let mid = 0.5 * (lo + hi)
            if reach(mid) < arriving { lo = mid } else { hi = mid }
        }
        return CGPoint(x: side * hi, y: 0)
    }

    // MARK: - Passing

    /// May `i` play the ball on from where it is?
    private func canPass(_ i: Int) -> Bool {
        let p = players[i]
        guard p.role == .playing || (p.role == .leaving && delivery?.to == 0), !p.airborne else { return false }
        return standing(i) || (football && inHand(i))
    }

    private mutating func deliver() {
        guard var d = delivery, players.indices.contains(d.by) else { delivery = nil; return }
        let p = players[d.by]
        guard canPass(d.by), holder == d.by, d.to.map({ players.indices.contains($0) && players[$0].role != .gone }) ?? true else {
            delivery = nil
            return
        }
        // Turned to the receiver, or to where the player pointed.
        let aimX = d.target?.x ?? d.to.map { spot($0).x } ?? (p.foot.x + p.motor.face)
        let side: CGFloat = aimX >= p.foot.x ? 1 : -1
        players[d.by].motor.face = side
        players[d.by].goal = nil
        guard let started = d.started else {
            let heading = p.motor.pose.heading, wanted: CGFloat = side > 0 ? 0 : .pi
            let turned = abs(heading - wanted) < 0.16
            let still = abs(p.velocity.x) < (d.quick ? 0.8 : 0.3) * h || inHand(d.by)
            var ready = turned && time - d.decided >= (football ? 0.42 : d.quick ? 0 : 0.18) && still
            if let to = d.to, standing(to), let goal = players[to].goal {
                let r = players[to]
                let left = abs(goal - r.foot.x)
                if d.routeFrom != nil {
                    // Thrown as the receiver comes out of the break, to meet him at the end of it.
                    let distance = hypot(goal - p.foot.x, r.foot.y - p.foot.y + 0.3 * h) / h
                    let flight = Double(min(1.3, max(0.3, 0.3 + 0.085 * distance))) + Double(PassPose.releaseAt)
                    let arrival = Double(left / max(0.3 * h, max(abs(r.velocity.x), 0.6 * r.pace * run)))
                    ready = ready && arrival <= flight + 0.05
                } else {
                    // Not to a man still on his way somewhere.
                    ready = ready && left < 0.5 * h
                }
            }
            if ready || d.byUser && turned {
                d.started = time
                // Over a man standing in the way, not through his boots: settled before the leg comes back.
                if !football, d.kind == .ground, let to = d.to, blocked(from: d.by, to: to) { d.kind = .lofted }
            }
            delivery = d
            return
        }
        if d.fake {
            // The pump: forward and back with the ball kept; then the throw itself,
            // now and then to the other man after all.
            if time - started >= Self.pump {
                d.fake = false
                d.started = nil
                d.decided = time - 0.2
                if let to = d.to, dice.next() < 0.4,
                   let other = players.indices.first(where: { $0 != d.by && $0 != to && players[$0].role == .playing && passable(d.by, to: $0) }) {
                    d.to = other
                    d.routeFrom = nil
                }
            }
            delivery = d
            return
        }
        let windup: Double = football ? Double(PassPose.releaseAt) : 0.42
        guard time - started >= windup else { delivery = d; return }
        // Let go: where it goes is settled now, from where the receiver will be.
        let point: CGPoint
        let kind = d.kind
        var arriving: CGFloat = 0
        var base = p.foot.y
        if let target = d.target {
            point = target
        } else if let to = d.to {
            let r = spot(to)
            base = r.y
            let facing: CGFloat = p.foot.x >= r.x ? 1 : -1
            if football {
                point = CGPoint(x: r.x + facing * 0.30 * h + d.astray, y: base + 0.66 * h)
            } else if inHand(to) {
                // Up to one held in the air: on to the head.
                point = CGPoint(x: r.x + facing * 0.05 * h, y: base + 0.86 * h)
            } else {
                point = CGPoint(x: r.x + facing * 0.26 * h + d.astray, y: base + PlayToy.soccer.radius * h)
                arriving = kind == .ground ? 2.3 + 1.0 * dice.next() : 0
            }
        } else {
            point = CGPoint(x: p.foot.x + side * 4 * h, y: p.foot.y + 0.6 * h)
        }
        var aimed = point
        if kind == .lofted, d.target == nil, let to = d.to, !inHand(to) {
            // Dropped on to him at knee height, to be cushioned as it comes down.
            aimed = CGPoint(x: point.x, y: base + 0.3 * h)
        }
        let (start, v) = launch(from: p.foot, side: side, toward: aimed, kind: kind, arriving: arriving, clearing: d.target == nil)
        let flying = made(at: start, velocity: v, side: side)
        ball = .loose(flying)
        landed = false
        fade = 1
        passes += 1
        lastPasser = d.by
        players[d.by].nextSpacing = time + 0.9 + 0.8 * Double(dice.next())
        if football {
            follow = Follow(by: d.by, began: started, draw: AimedThrow.draw(for: v, scale: h), loft: AimedThrow.loft(of: v))
        } else {
            follow = Follow(by: d.by, began: started, draw: 0, loft: 0, strike: kind == .lofted ? 1 : 0)
        }
        delivery = nil
        replan(preferred: d.to, passer: d.by)
    }

    /// Who may go for a loose ball: those standing, and those held up (who can only wait for it).
    private var takers: [Int] {
        players.indices.filter { i in
            let p = players[i]
            guard p.role == .playing || (p.role == .leaving && i == 0) else { return false }
            return (standing(i) || inHand(i)) && (leaving == nil || i == 0)
        }
    }

    /// Choose who goes for the loose ball and where they meet it, by
    /// playing its flight forward. The preferred player is kept whenever he
    /// can get there at all.
    private mutating func replan(preferred: Int? = nil, passer: Int? = nil) {
        guard case .loose(let flying) = ball else { plan = nil; return }
        let dt = CGFloat(Self.step)
        var b = flying
        var path: [(t: Double, ball: LooseBall)] = []
        for k in 1...480 {
            b.move(dt, in: ballWorld)
            path.append((time + Double(k) * Double(dt), b))
            if b.resting { break }
        }
        let candidates = takers
        guard !candidates.isEmpty else { plan = nil; return }
        let offset: CGFloat = football ? 0.30 : 0.26
        func receivable(_ ball: LooseBall, base: CGFloat, touchedFloor: Bool) -> Bool {
            if football {
                let up = ball.center.y - base
                return !touchedFloor && ball.speed.y < 0.5 * h && up > 0.42 * h && up < 0.98 * h
            }
            let bottom = ball.center.y - ball.radius - base
            if !touchedFloor, ball.speed.y < 0, bottom > 0.12 * h, bottom < 0.42 * h, abs(ball.speed.x) < 6 * h {
                return true  // coming down out of the air: cushioned with the instep
            }
            return bottom < 0.07 * h && bottom > -0.02 * h && abs(ball.speed.y) < 0.55 * h && abs(ball.speed.x) < 6.5 * h
        }
        struct Option { var player: Int; var stand: CGFloat; var t: Double; var facing: CGFloat; var cost: Double }
        var best: Option?
        for i in candidates {
            let p = players[i]
            let movable = standing(i)
            let along = reach(i)
            let base = p.foot.y
            // The one it is meant for steps in to meet it, a stride or so toward where it comes from.
            let toward: CGFloat = flying.center.x >= p.foot.x ? 1 : -1
            let coming = flying.speed.x * toward < 0
            let meet = p.foot.x + (coming && movable ? toward * (football ? 0.45 : 0.55) * h : 0)
            var mine: Option?
            var floored = !football && landed
            var falling = flying.speed.y < 0
            for step in path {
                if step.ball.floored != nil || !football && touchedDown(step.ball, falling: falling) { floored = true }
                falling = step.ball.speed.y < 0
                // Held up in a hand, it only waits: the pointer moves it, and catches happen in `receive`.
                if !movable { continue }
                guard receivable(step.ball, base: base, touchedFloor: floored) else { continue }
                let vx = step.ball.speed.x
                let facing: CGFloat = abs(vx) > 0.15 * h ? (vx > 0 ? -1 : 1) : (step.ball.center.x >= p.foot.x ? 1 : -1)
                let ideal = step.ball.center.x - facing * offset * h
                let stand = min(along.upperBound, max(along.lowerBound, ideal))
                // Where it is out of reach of the edge, it cannot be met there.
                if abs(stand - ideal) > 0.05 * h { continue }
                let need = Double(abs(stand - p.foot.x) / (0.92 * run)) + 0.16
                    + (p.motor.face == facing || abs(stand - p.foot.x) > 0.6 * h ? 0 : 0.12)
                let wait = step.t - time
                guard need <= wait else { continue }
                if i == passer && wait < 0.7 { continue }
                let cost: Double
                if i == preferred {
                    // As near the step in as it can be met, with time to take the step.
                    let short = need + 0.2 > wait && abs(stand - p.foot.x) > 0.1 * h ? 0.5 : 0
                    cost = Double(abs(stand - meet) / h) * 0.5 + wait * 0.01 + short - 100
                } else {
                    cost = wait + (i == passer ? 0.8 : 0)
                }
                if mine == nil || cost < mine!.cost { mine = Option(player: i, stand: stand, t: step.t, facing: facing, cost: cost) }
                if i != preferred { break }
            }
            if let mine, best == nil || mine.cost < best!.cost { best = mine }
        }
        if let best {
            plan = Plan(player: best.player, stand: best.stand, arrival: best.t, facing: best.facing, made: time,
                        preferred: best.player == preferred)
            let distance = abs(best.stand - players[best.player].foot.x)
            if distance < 1.1 * h {
                // A step or two: taken late, so it comes on to the ball as it arrives.
                let walk = Double(distance / (0.45 * run))
                plan?.moveAt = max(time, best.t - walk - 0.3)
                players[best.player].pace = 0.45
                players[best.player].goal = plan!.moveAt <= time ? best.stand : nil
            } else {
                players[best.player].goal = best.stand
                let available = max(0.2, best.t - time - 0.15)
                players[best.player].pace = min(1, max(0.35, distance / (CGFloat(available) * run) * 1.25))
            }
            players[best.player].shuffle = false
            players[best.player].hopping = false
            players[best.player].callUntil = 0
            return
        }
        // A held receiver it is meant for, still to come by its hands: it waits for it there.
        if let preferred, candidates.contains(preferred), inHand(preferred) {
            let chest = CGPoint(x: players[preferred].foot.x, y: players[preferred].foot.y + 0.62 * h)
            if let near = path.min(by: { $0.ball.center.distance(to: chest) < $1.ball.center.distance(to: chest) }),
               near.ball.center.distance(to: chest) < 0.9 * h {
                plan = Plan(player: preferred, stand: players[preferred].foot.x, arrival: near.t,
                            facing: flying.center.x >= players[preferred].foot.x ? 1 : -1, made: time, preferred: true)
                return
            }
        }
        // Nobody meets it: whoever stands where it stops goes and gets it.
        // Only when nobody does, someone walks off its own edge for it: each
        // stays where it was put for as long as it can.
        let rest = path.last?.ball ?? flying
        let edge = surface(under: CGPoint(x: rest.center.x, y: rest.lowest), in: ballWorld)
        let walkers = candidates.filter { standing($0) }
        func cost(_ i: Int) -> CGFloat {
            let p = players[i]
            var c = hypot(p.foot.x - rest.center.x, p.foot.y - rest.center.y) + (i == passer ? 1.2 * h : 0)
            if !sameEdge(p.rail, edge) { c += (p.foot.y >= edge.y - 1 && i != 0 ? 40 : 80) * h }
            return c
        }
        guard let chaser = walkers.min(by: { cost($0) < cost($1) }) else { plan = nil; return }
        plan = Plan(player: chaser, stand: nil, arrival: path.last?.t ?? time, facing: rest.center.x >= players[chaser].foot.x ? 1 : -1,
                    made: time, preferred: chaser == preferred)
        players[chaser].pace = 0.9
    }

    /// The receiver meets the ball, or the chaser reaches it; and whoever
    /// is held up takes (or heads on) what comes to it.
    private mutating func receive(_ dt: CGFloat) {
        guard case .loose(var b) = ball else { return }
        for i in players.indices where inHand(i) {
            if catchesInHand(i, &b) { return }
        }
        if plan == nil || (time - (plan?.made ?? 0) > 0.6 && plan?.stand != nil && time > (plan?.arrival ?? 0) + 0.3) {
            replan(preferred: plan?.player)
        }
        guard let plan, players.indices.contains(plan.player) else { return }
        let i = plan.player
        let p = players[i]
        guard p.role == .playing || (p.role == .leaving && i == 0), standing(i) else {
            if !inHand(i) { self.plan = nil }
            return
        }
        let d = b.center.x - p.foot.x
        let face = p.motor.face
        if football {
            // In the air: the hands meet it in front of the chest.
            let rel = CGPoint(x: d * face / h, y: (b.center.y - p.foot.y) / h)
            if b.floored == nil, !b.grounded, (0.04...0.56).contains(rel.x), (0.36...1.02).contains(rel.y),
               abs(b.speed.x) < 13 * h, cos(p.motor.pose.heading) * face > 0.9 {
                take(i, b, caught: true)
                return
            }
            // On its edge: picked up once it has slowed.
            let near = b.lowest - p.foot.y < 0.17 * h && b.lowest - p.foot.y > -0.05 * h
            if abs(d) <= 0.42 * h, near, abs(b.speed.x) < 2.25 * h, abs(b.speed.y) < 1.85 * h {
                if abs(d) > 0.02 * h { players[i].motor.face = d > 0 ? 1 : -1 }
                take(i, b, caught: false)
                return
            }
        } else {
            let bottom = b.center.y - b.radius - p.foot.y
            let along = d * face / h
            let coming = b.speed.x * face < 0.2 * h
            // Out of the air, before it first lands: killed on the instep as it drops.
            if !landed, b.speed.y < 0, (0.12 * h...0.42 * h).contains(bottom), (0.12...0.42).contains(along), coming,
               abs(b.speed.x) < 6 * h, cos(p.motor.pose.heading) * face > 0.9, plan.stand != nil {
                take(i, b, caught: true)
                return
            }
            if bottom < 0.075 * h, bottom > -0.03 * h, (0.14...0.40).contains(along), coming, abs(b.speed.y) < 0.9 * h,
               cos(p.motor.pose.heading) * face > 0.9, plan.stand != nil || abs(b.speed.x) < 1.65 * h {
                if plan.preferred, !firstTime, delivery == nil, autoplay, dice.next() < 0.09, abs(b.speed.x) > 1.2 * h {
                    // A heavy first touch: it comes off the boot and has to be run down.
                    b.speed = CGPoint(x: face * (1.6 + 0.9 * dice.next()) * h, y: 0.5 * h)
                    b.spin = -b.speed.x / b.radius
                    ball = .loose(b)
                    self.plan = Plan(player: i, stand: nil, arrival: time + 1, facing: face, made: time, preferred: false)
                    return
                }
                take(i, b, caught: plan.stand != nil && abs(b.speed.x) > 0.25 * h)
                return
            }
        }
        if plan.stand == nil {
            let edge = surface(under: CGPoint(x: b.center.x, y: b.lowest), in: ballWorld)
            if !sameEdge(p.rail, edge), let rail = p.rail, edge.y < rail.y - 1 {
                // It is down below: off the nearer end of this edge toward it.
                let way: CGFloat = rail.isFloor ? (b.center.x >= p.foot.x ? 1 : -1)
                    : (b.center.x < rail.low ? -1 : b.center.x > rail.high ? 1 : (p.foot.x - rail.low < rail.high - p.foot.x ? -1 : 1))
                if !rail.isFloor {
                    players[i].hopping = true
                    players[i].goal = way < 0 ? rail.low - 0.3 * h : rail.high + 0.3 * h
                    players[i].pace = 0.6
                }
                return
            }
            // Run it down: aim a little ahead of it and stop behind it.
            let lead = max(-h, min(h, b.speed.x * 0.21))
            let side: CGFloat = abs(d) < 0.05 * h ? face : (d > 0 ? 1 : -1)
            let offset: CGFloat = football ? 0.2 : 0.245
            let along = reach(i)
            let stand = min(along.upperBound, max(along.lowerBound, b.center.x + lead - side * offset * h))
            players[i].goal = stand
            players[i].pace = abs(stand - p.foot.x) > 1.5 * h ? 0.95 : 0.55
            if abs(stand - p.foot.x) < 0.1 * h { players[i].motor.face = side }
        } else if let stand = plan.stand {
            if time >= plan.moveAt { players[i].goal = stand }
            // Turn to the ball once there, before it comes.
            if abs(stand - p.foot.x) < 0.35 * h || plan.arrival - time < 0.45 {
                players[i].motor.face = plan.facing
            }
            // It got past: run it down instead.
            if b.floored != nil && football || time > plan.arrival + 0.35 {
                self.plan?.stand = nil
            }
        }
    }

    /// Held up by a hand: a football that comes to the hands is caught; a
    /// soccer ball that comes to the head is headed on to someone.
    private mutating func catchesInHand(_ i: Int, _ b: inout LooseBall) -> Bool {
        let p = players[i]
        let d = b.center.x - p.foot.x
        let rel = CGPoint(x: d / h, y: (b.center.y - p.foot.y) / h)
        // Only what comes at it, and not what it has just let go of itself.
        let chest = CGPoint(x: p.foot.x, y: p.foot.y + 0.62 * h)
        let coming = (chest.x - b.center.x) * b.speed.x + (chest.y - b.center.y) * b.speed.y > 0
        guard coming, hypot(b.speed.x, b.speed.y) > 1.2 * h, lastPasser != i || time - (follow?.began ?? -10) > 0.6 else {
            return false
        }
        if football {
            guard b.floored == nil, (-0.5...0.62).contains(rel.x), (0.18...1.08).contains(rel.y), abs(b.speed.x) < 14 * h
            else { return false }
            players[i].motor.face = d >= 0 ? 1 : -1
            take(i, b, caught: true)
            return true
        }
        guard time - p.headed > 0.6, (-0.34...0.34).contains(rel.x), (0.62...1.12).contains(rel.y) else { return false }
        // A header: on to whoever is best placed, a lofted ball to the feet.
        players[i].headed = time
        let others = players.indices.filter { $0 != i && players[$0].role == .playing && standing($0) }
        let head = CGPoint(x: p.foot.x, y: p.foot.y + 0.9 * h)
        if let to = others.min(by: { spot($0).distance(to: head) < spot($1).distance(to: head) }) {
            let r = spot(to)
            let target = CGPoint(x: r.x + (head.x >= r.x ? 1 : -1) * 0.26 * h, y: r.y + 0.3 * h)
            b.speed = Self.ballistic(from: b.center, to: target, h: h, quick: 0.5, per: 0, longest: 1.2, fastest: Self.kickSpeed,
                                     preferred: max(0.5, min(1.2, abs(target.x - b.center.x) / (5 * h))))
            b.spin = (b.speed.x > 0 ? -1 : 1) * 4
            ball = .loose(b)
            landed = false
            passes += 1
            lastPasser = i
            players[i].lastTouch = time
            replan(preferred: to, passer: i)
        } else {
            b.speed = CGPoint(x: -b.speed.x * 0.4, y: abs(b.speed.y) * 0.5 + 1.5 * h)
            ball = .loose(b)
            replan()
        }
        catches += 1
        return true
    }

    private mutating func take(_ i: Int, _ b: LooseBall, caught: Bool) {
        var pass = Pass(side: players[i].motor.face, windup: 0, start: time, ball: b, home: players[i].foot, catchTime: nil)
        pass.pickup = time
        pass.pickedAt = b.center
        pass.caught = caught
        ball = .gathering(i, b, pass)
        players[i].goal = nil
        players[i].hopping = false
        if caught { catches += 1 } else { pickups += 1 }
        plan = nil
    }

    // MARK: - Their own decisions

    private mutating func think() {
        guard leaving == nil else { return }
        let playing = players.indices.filter { players[$0].role == .playing && standing($0) }
        // Not whoever has it, is getting it, has just played it or is about to.
        // (The passer only while the arm or leg is still finishing.)
        let finishing = follow.flatMap { time - $0.began < 0.8 ? $0.by : nil }
        let busy = Set([holder, plan?.player, delivery?.to, delivery?.by, finishing, aim?.by].compactMap { $0 }
            + (gatherer.map { [$0] } ?? []))
        // Off the ball nobody stands stock-still: a hand up for it now and
        // then, and small steps this way and that with the eyes on the ball.
        var calling = players.contains { $0.callUntil > time }
        for i in playing where !busy.contains(i) {
            var p = players[i]
            if let with = holder, with != i, !calling, time >= p.nextCall {
                p.nextCall = time + 3.5 + 4 * Double(dice.next())
                if time - p.lastTouch > 6 || dice.next() < 0.15 {
                    p.callUntil = time + 0.8 + 0.5 * Double(dice.next())
                    calling = true
                }
            }
            if p.goal == nil, time >= p.nextLife {
                p.nextLife = time + 0.7 + 1.2 * Double(dice.next())
                if dice.next() < 0.8 {
                    let toBall: CGFloat = ballPoint.x >= p.foot.x ? 1 : -1
                    let toward = dice.next() < 0.6
                    let x = p.foot.x + (toward ? toBall : -toBall) * (toward ? 0.14 + 0.2 * dice.next() : 0.1 + 0.12 * dice.next()) * h
                    let along = reach(i)
                    let clear = players.indices.allSatisfy { j in
                        j == i || players[j].role != .playing || !sameEdge(players[j].rail, p.rail) || abs(players[j].foot.x - x) > 1.5 * h
                    }
                    let room: CGFloat = p.rail?.isFloor == false ? 0.02 * h : 0.2 * h
                    if clear, x > along.lowerBound + room, x < along.upperBound - room {
                        p.goal = x
                        p.pace = 0.3
                        p.shuffle = true
                    }
                }
            }
            players[i] = p
        }
        guard aim == nil, delivery == nil else { return }
        // Keep a comfortable distance from each other.
        for i in playing where !busy.contains(i) && (players[i].goal == nil || players[i].shuffle) && time >= players[i].nextSpacing {
            players[i].nextSpacing = time + 2.2 + 2.6 * Double(dice.next())
            if let spot = space(for: i) {
                players[i].goal = spot
                players[i].pace = 0.42 + 0.2 * dice.next()
                players[i].shuffle = false
            }
        }
        guard let i = holder, players[i].role == .playing, standing(i) || (football && inHand(i)), time >= decideAt else { return }
        let others = players.indices.filter { $0 != i && players[$0].role == .playing && (standing($0) || inHand($0)) && passable(i, to: $0) }
        guard !others.isEmpty else {
            // Nobody it can get it to from here (under its window, say): they
            // look for somewhere it can.
            for j in players.indices where j != i && standing(j) { players[j].nextSpacing = min(players[j].nextSpacing, time + 0.2) }
            decideAt = time + 0.8
            return
        }
        let to = intended.flatMap { others.contains($0) ? $0 : nil } ?? choose(from: others, by: i)
        intended = to
        // With the ball first: a touch out of the feet, a run with it, a few steps.
        if !dribbled, players[i].goal == nil, standing(i) {
            dribbled = true
            let toward: CGFloat = spot(to).x >= players[i].foot.x ? 1 : -1
            var target: CGFloat?
            var pace: CGFloat = 0.3
            switch style {
            case .touch:
                target = players[i].foot.x + toward * (0.35 + 0.4 * dice.next()) * h
            case .dribble, .carry:
                target = space(for: i, moving: true)
                pace = football ? 0.42 : 0.45 + 0.15 * dice.next()
            default: break
            }
            let along = reach(i)
            if let x = target, abs(x - players[i].foot.x) > 0.25 * h, x > along.lowerBound + 0.3 * h, x < along.upperBound - 0.3 * h,
               others.allSatisfy({ !sameEdge(players[$0].rail, players[i].rail) || abs(x - players[$0].foot.x) > 2.6 * h }) {
                players[i].goal = x
                players[i].pace = pace
                players[i].shuffle = false
                decideAt = time + 0.1
                return
            }
        }
        guard players[i].goal == nil else { return }
        let together = sameEdge(players[to].rail, players[i].rail) && standing(to)
        var d = Delivery(by: i, to: to, kind: football ? .throwBall : together && !blocked(from: i, to: to) ? .ground : .lofted, decided: time)
        let gap = hypot(spot(to).x - players[i].foot.x, spot(to).y - players[i].foot.y)
        // Now and then a long ball in the air, through the laces.
        if !football, d.kind == .ground, gap > 6.5 * h || (gap > 4.2 * h && dice.next() < 0.3) { d.kind = .lofted }
        if football, style == .route, standing(to), players[to].goal == nil {
            // A short route: out and back to a spot along his edge, the ball thrown to meet him.
            let away: CGFloat = players[to].foot.x >= players[i].foot.x ? 1 : -1
            let dir = dice.next() < 0.6 ? away : -away
            let along = reach(to)
            var target = players[to].foot.x + dir * (1.8 + 1.4 * dice.next()) * h
            if abs(target - players[i].foot.x) < 2.6 * h { target = players[to].foot.x + away * 2 * h }
            target = min(along.upperBound, max(along.lowerBound, target))
            if abs(target - players[to].foot.x) > 1 * h {
                d.routeFrom = players[to].foot.x
                players[to].goal = target
                players[to].pace = 0.85
                players[to].shuffle = false
            }
        }
        if football, style == .fake, standing(i) { d.fake = true }
        if style == .firstTime { d.quick = true }
        if football, standing(to), dice.next() < 0.06 { d.astray = (dice.next() < 0.5 ? -1 : 1) * (1.1 + 0.8 * dice.next()) * h }
        delivery = d
        firstTime = false
        intended = nil
        decideAt = .infinity
    }

    /// A spot along its own edge: four to eight body lengths from the
    /// nearest of the others, a fair pass from the ball, and not far from
    /// the player's own character. `moving`: a few strides with the ball at
    /// the feet. Nil: where it is will do.
    private mutating func space(for i: Int, moving: Bool = false) -> CGFloat? {
        let x = players[i].foot.x, y = players[i].foot.y
        let along = reach(i)
        // Measured from whoever has the ball, or is about to.
        let focus = holder ?? gatherer ?? plan?.player
        let anchor = focus.map { spot($0) } ?? ballPoint
        let others = players.indices.filter { $0 != i && players[$0].role == .playing }.map { spot($0) }
        // The own character is the middle of it all, while it plays.
        let home: CGPoint? = i != 0 && players.first?.role == .playing ? spot(0) : nil
        let floorEdge = players[i].rail?.isFloor ?? true
        let margin: CGFloat = floorEdge ? 0.4 * h : 0.05 * h
        func score(_ c: CGFloat) -> CGFloat {
            guard c >= along.lowerBound + margin, c <= along.upperBound - margin else { return -.infinity }
            var s = -abs(c - x) / h * (moving ? 0.2 : 0.35)
            // Asked to carry it a few steps: standing still is not that.
            if moving, abs(c - x) > 0.5 * h { s += 1 }
            let nearest = (others.map { hypot($0.x - c, $0.y - y) }.min() ?? 6 * h) / h
            if nearest < 4 { s -= 2.6 * (4 - nearest) }
            if nearest > 8 { s -= 0.8 * (nearest - 8) }
            if let home, hypot(c - home.x, y - home.y) / h > 6.5 { s -= 2 * (hypot(c - home.x, y - home.y) / h - 6.5) }
            // Not right under someone standing higher up: a pass from up there could not come down to it.
            if sheltered(c, below: y) { s -= 5 }
            if !moving, focus != i {
                let from = hypot(c - anchor.x, y - anchor.y) / h
                if from < 3.5 { s -= 2 * (3.5 - from) }
                if from > 8 { s -= from - 8 }
            }
            return s + 0.5 * dice.next()
        }
        if !moving, score(x) > -0.3 {
            // Fine where it is. Now and then a stride or two, to stay loose.
            guard dice.next() < 0.4 else { return nil }
            let to = x + (dice.next() < 0.5 ? -1 : 1) * (0.6 + 0.7 * dice.next()) * h
            return score(to) > score(x) - 0.8 ? to : nil
        }
        var options: [CGFloat] = [x]
        if moving {
            for d: CGFloat in [-2.6, -1.8, -1.2, 1.2, 1.8, 2.6] { options.append(x + d * h) }
        } else {
            for d: CGFloat in [4.2, 5.2, 6.4] { options.append(anchor.x + d * h); options.append(anchor.x - d * h) }
            for d: CGFloat in [-2, -1, 1, 2] { options.append(x + d * h) }
        }
        let best = options.max { score($0) < score($1) } ?? x
        return abs(best - x) < 0.6 * h || !score(best).isFinite ? nil : best
    }

    // MARK: - Bodies

    private mutating func move(_ i: Int, _ dt: CGFloat) {
        var p = players[i]
        let before = p.foot
        if p.role == .gone || p.role == .away {
            players[i] = p
            return
        }
        if p.carried != nil || p.held {
            // In a hand: the pointer (or the desktop) sets where it is; only the pose moves here.
        } else if p.airborne {
            p.velocity.y -= gravity * dt
            var next = CGPoint(x: p.foot.x + p.velocity.x * dt, y: p.foot.y + p.velocity.y * dt)
            if next.x < frame.minX + 0.3 * h || next.x > frame.maxX - 0.3 * h {
                next.x = min(frame.maxX - 0.3 * h, max(frame.minX + 0.3 * h, next.x))
                p.velocity.x *= -0.35
            }
            if p.velocity.y <= 0, let hit = world.impact(from: p.foot, to: next) {
                // Down on whatever was under it: the floor or the top of a window.
                let edge = hit.0
                p.foot = CGPoint(x: hit.1, y: edge.y)
                p.rail = edge
                p.motor.impact(min(6, -p.velocity.y / h * 0.9))
                p.velocity = CGPoint(x: p.velocity.x * 0.25, y: 0)
                p.airborne = false
                p.hopping = false
                p.landed = time
                if let g = p.goal, !span(edge).contains(g), p.role == .playing { p.goal = nil }
            } else {
                p.foot = next
                if p.foot.y < floor { p.foot.y = floor }
            }
        } else if let rail = p.rail {
            let landing = time - p.landed < 0.32
            let free = p.role == .arriving || p.role == .leaving || p.hopping
            if let goal = p.goal, !landing {
                let target = free ? goal : min(span(rail).upperBound, max(span(rail).lowerBound, goal))
                let dx = target - p.foot.x
                if abs(dx) < 0.015 * h && abs(p.velocity.x) < 0.25 * h {
                    p.velocity.x = 0
                    p.goal = nil
                    p.shuffle = false
                } else {
                    var cap = max(0.3, p.pace) * run
                    if abs(dx) < 1.4 * h && p.pace < 0.9 { cap = min(cap, 0.45 * run) }
                    let wanted = (dx > 0 ? 1 : -1) * min(cap, sqrt(2 * 7 * h * abs(dx)))
                    p.velocity.x = approach(p.velocity.x, wanted, by: 10 * h * dt)
                }
            } else {
                p.velocity.x = approach(p.velocity.x, 0, by: 12 * h * dt)
            }
            p.foot.x += p.velocity.x * dt
            if !rail.isFloor, !rail.contains(p.foot.x) {
                if free || p.role != .playing {
                    // Off the end of its window: a hop down to whatever is below.
                    p.rail = nil
                    p.airborne = true
                    p.velocity.y = 0.9 * h
                    p.velocity.x = (p.velocity.x >= 0 ? 1 : -1) * max(abs(p.velocity.x), 0.8 * h)
                } else {
                    p.foot.x = min(rail.high, max(rail.low, p.foot.x))
                    p.velocity.x = 0
                }
            } else if p.role == .playing, !p.hopping {
                let along = span(rail)
                if p.foot.x < along.lowerBound { p.foot.x = along.lowerBound; p.velocity.x = max(0, p.velocity.x) }
                if p.foot.x > along.upperBound { p.foot.x = along.upperBound; p.velocity.x = min(0, p.velocity.x) }
            }
            if p.role == .arriving, p.goal == nil || (p.foot.x > low && p.foot.x < high && abs((p.goal ?? p.foot.x) - p.foot.x) < 0.2 * h) {
                p.role = .playing
            }
            if p.role == .leaving, rail.isFloor || p.rail == nil, p.foot.x < frame.minX - 0.9 * h || p.foot.x > frame.maxX + 0.9 * h {
                p.role = .gone
            }
        } else {
            // Nothing under it and not falling yet: it starts to.
            p.airborne = true
        }
        // A leaver that has come down from a window jogs on off the screen;
        // one that came down on another window walks off the end of that too.
        if p.role == .leaving, let rail = p.rail, !p.airborne {
            if rail.isFloor, p.goal == nil || (p.goal.map { $0 > frame.minX && $0 < frame.maxX } ?? false) {
                p.goal = p.foot.x < frame.midX ? frame.minX - 1.2 * h : frame.maxX + 1.2 * h
            } else if !rail.isFloor, p.goal.map({ rail.contains($0) }) ?? true {
                p.hopping = true
                p.goal = p.foot.x - rail.low < rail.high - p.foot.x ? rail.low - 0.3 * h : rail.high + 0.3 * h
            }
        }
        // Facing: where it runs; otherwise the ball, unless it is busy with it.
        let ballX = ballPoint.x
        let busy = delivery?.by == i || aim?.by == i || (plan?.player == i && plan?.stand != nil && abs((p.goal ?? p.foot.x) - p.foot.x) < 0.35 * h)
            || gathering(i)
        if !p.airborne || p.held || p.carried != nil {
            if abs(p.velocity.x) > 0.3 * h && !busy && !p.shuffle && !p.held && p.carried == nil {
                p.motor.face = p.velocity.x > 0 ? 1 : -1
            } else if !busy, holder != i, abs(ballX - p.foot.x) > 0.25 * h {
                p.motor.face = ballX > p.foot.x ? 1 : -1
            }
        }
        let target = ballPoint
        p.motor.aim = atan2(target.y - p.foot.y - 0.68 * h, max(0.24 * h, abs(target.x - p.foot.x)))
        let gap = p.airborne || p.carried != nil || p.held ? max(0, (p.foot.y - groundBelow(p.foot)) / h) : 0
        let traveled = p.airborne || p.carried != nil || p.held ? 0 : abs(p.foot.x - before.x) / h
        let speed = CGPoint(x: (p.foot.x - before.x) / (dt * h), y: p.airborne ? p.velocity.y / h : 0)
        let setTarget = max(aim?.by == i ? 0.35 : (delivery?.by == i && !football ? 0.3 : 0), readiness(i))
        // A hand up, asking for it.
        p.motor.reach = p.callUntil > time && holder != i && p.carried == nil && !p.held && !p.airborne ? 1 : 0
        p.motor.reachAt = CGPoint(x: p.motor.face * 0.2, y: 1.12)
        p.set += (setTarget - p.set) * (1 - exp(-10 * dt))
        let up = p.airborne || p.carried != nil || p.held
        p.motor.step(
            dt, body: ability, velocity: up && !p.airborne ? .zero : speed, traveled: traveled, gap: gap, windup: p.set,
            climbing: false, hold: nil, second: nil, air: up, flight: false, energy: 1, attention: 0.85, footing: 1)
        players[i] = p
        pose(i, dt)
    }

    /// Knees a little bent, the weight forward, as much as the moment asks:
    /// set for a ball on its way to it, ready while the others have it.
    private func readiness(_ i: Int) -> CGFloat {
        let p = players[i]
        guard p.role == .playing, standing(i) else { return 0 }
        if holder == i { return 0.05 }
        if let plan, plan.player == i, plan.stand != nil { return 0.26 }
        if aim != nil || delivery != nil { return 0.2 }
        // On the balls of the feet, the weight going from one to the other.
        return 0.1 + 0.07 * (0.5 + 0.5 * sin(CGFloat(time) * 1.9 + p.sway))
    }

    /// Who has the ball on its way into hands or boots.
    private var gatherer: Int? {
        if case .gathering(let j, _, _) = ball { return j }
        return nil
    }

    private func gathering(_ i: Int) -> Bool {
        if case .gathering(let j, _, _) = ball { return j == i }
        return false
    }

    /// Where the ball is, for eyes and faces.
    private var ballPoint: CGPoint {
        switch ball {
        case .held(let i): return CGPoint(x: players[i].foot.x, y: players[i].foot.y + (football ? 0.66 : 0.1) * h)
        case .loose(let b), .pointer(let b), .gathering(_, let b, _): return b.center
        }
    }

    /// What the rig is told about the ball: PlaySimulation.poseTrick's
    /// meanings, so the cast files pose these bodies as they pose their own.
    private mutating func pose(_ i: Int, _ dt: CGFloat) {
        var m = players[i].motor.pose
        let p = players[i]
        m.hasLooseBall = holder != i
        m.ballGesture = 0
        m.strike = 0
        m.catching = 0
        m.gather = nil
        if case .gathering(let j, let b, let pass) = ball, j == i, let phase = pass.pickupPhase(at: time) {
            let center = CGPoint(x: (b.center.x - p.foot.x) / h, y: (b.center.y - p.foot.y) / h)
            let face = p.motor.face
            let axis = (face < 0 ? CGFloat.pi : 0) + face * 0.23
            let angle = football ? axis + (b.angle - axis).remainder(dividingBy: .pi) : b.angle
            let roll = cos(angle - b.angle) < 0 ? -b.roll : b.roll
            m.gather = BallGather(center: center, phase: phase, caught: pass.caught, angle: angle, roll: roll)
            if pass.caught, let pick = pass.pickup {
                if football {
                    m.catching = max(0, 1 - CGFloat(time - pick) / 0.32)
                } else {
                    let u = min(1, max(0, CGFloat(time - pick - 0.19) / 0.27))
                    m.catching = 1 - u * u * (3 - 2 * u)
                    m.ballGesture = -m.catching
                }
            } else {
                m.ballGesture = -sin(.pi * phase)
            }
        } else if let plan, plan.player == i, plan.stand != nil, case .loose = ball {
            // Hands (or the sole) ready for it as it arrives: a receiver's
            // hands come up well before the ball does.
            let prepare: CGFloat = football ? 0.40 : 0.26
            let early = CGFloat(time - plan.arrival) + (football ? 0.55 : 0.33)
            let late = CGFloat(plan.arrival - time) + 0.18
            m.catching = max(0, min(1, early / prepare, late * 6))
            if !football, standing(i) { m.ballGesture = -m.catching * m.catching * (3 - 2 * m.catching) }
        } else if inHand(i), football, case .loose(let b) = ball {
            // Held up with the ball on its way: the hands go up for it.
            let near = b.center.distance(to: CGPoint(x: p.foot.x, y: p.foot.y + 0.6 * h)) / h
            m.catching = max(0, min(1, (3.5 - near) / 2))
        }
        if !football {
            // The kick: the leg comes back and through, and on after the ball has gone.
            if let d = delivery, d.by == i, let started = d.started {
                let f = CGFloat(time - started) / 0.42
                let reach = max(0, (f - 0.26) / 0.74)
                m.ballGesture = reach * reach * (3 - 2 * reach)
                // Along the floor the rig keeps the ball where it lies until it is struck
                // (above 0.95 it lifts it to the release point of a ball in the air).
                if d.kind == .ground { m.ballGesture = min(0.94, m.ballGesture) }
                m.strike = d.kind == .lofted ? 1 : 0
                m.load = max(m.load, 0.51 * sin(.pi * min(1, f)))
            } else if let f = follow, f.by == i {
                let u = CGFloat(time - f.began) / 0.42
                let reach = u < 1 ? max(0, (u - 0.26) / 0.74) : max(0, 1 - (u - 1) * 1.71)
                if reach > 0 || u < 1 {
                    m.ballGesture = m.ballGesture < 0 ? m.ballGesture : reach * reach * (3 - 2 * reach)
                    if m.ballGesture > 0 { m.strike = f.strike }
                } else if u > 1.6 {
                    follow = nil
                }
            }
        }
        if football {
            // The throw: the ball up by the ear, the arm forward, and on through.
            var wanted: (draw: CGFloat, loft: CGFloat, clock: CGFloat)?
            if let a = aim, a.by == i {
                let point = a.pointer ?? CGPoint(x: p.foot.x + p.motor.face * 4 * h, y: p.foot.y + 1.5 * h)
                let (_, v) = launch(from: p.foot, side: point.x >= p.foot.x ? 1 : -1, toward: point, kind: .throwBall)
                wanted = (AimedThrow.draw(for: v, scale: h), AimedThrow.loft(of: v), 0)
            } else if let d = delivery, d.by == i {
                let goal = d.target ?? d.to.map { CGPoint(x: spot($0).x, y: spot($0).y + 0.66 * h) }
                    ?? CGPoint(x: p.foot.x + p.motor.face * 4 * h, y: p.foot.y + h)
                let (_, v) = launch(from: p.foot, side: goal.x >= p.foot.x ? 1 : -1, toward: goal, kind: .throwBall,
                                    clearing: d.target == nil)
                // A pump fake: the arm comes forward a little and goes back, the ball kept.
                let clock = d.started.map { CGFloat(time - $0) }.map { d.fake ? 0.15 * sin(.pi * min(1, $0 / CGFloat(Self.pump))) : $0 }
                wanted = (AimedThrow.draw(for: v, scale: h), AimedThrow.loft(of: v), clock ?? 0)
            } else if let f = follow, f.by == i, time - f.began < Double(PassPose.recover) {
                wanted = (f.draw, f.loft, CGFloat(time - f.began))
            } else if let f = follow, f.by == i, time - f.began > 2 {
                follow = nil
            }
            if var pass = m.pass ?? wanted.map({ PassPose(draw: $0.draw, loft: $0.loft, presence: 0) }) {
                if let wanted {
                    pass.draw = wanted.draw
                    pass.loft = wanted.loft
                    pass.clock = wanted.clock
                    pass.release = PassPose.release(loft: wanted.loft)
                } else if pass.clock > 0 {
                    pass.clock += dt
                }
                let k: CGFloat = wanted == nil ? 9 : 14
                var rate = players[i].passRate
                rate += (k * k * ((wanted == nil ? 0 : 1) - pass.presence) - 2 * k * rate) * dt
                pass.presence = min(1, max(0, pass.presence + rate * dt))
                players[i].passRate = rate
                m.pass = wanted == nil && pass.presence < 0.003 ? nil : pass
            }
        }
        players[i].motor.pose = m
    }

    // MARK: - Coming and going

    /// Everyone goes home: the ball to the player's own character first,
    /// when it is here to have it.
    package mutating func leave() {
        guard leaving == nil else { return }
        leaving = time
        aim = nil
        if delivery?.to != 0 { delivery = nil }
    }

    private mutating func wrapUp() {
        guard let since = leaving else { return }
        let mainHas = holder == 0 || gathering(0)
        let handing = mainPlaying && !mainHas && time - since < 6
        if handing {
            if let i = holder, i != 0, delivery == nil, canPass(i) || players[i].role == .leaving {
                if passable(i, to: 0) || football {
                    delivery = Delivery(by: i, to: 0, kind: football ? .throwBall : sameEdge(players[i].rail, players[0].rail) ? .ground : .lofted, decided: time)
                }
            }
            if case .loose = ball, plan?.player != 0 { replan(preferred: 0) }
            return
        }
        for i in players.indices.dropFirst() where players[i].role == .playing || players[i].role == .arriving {
            if delivery?.by == i { continue }
            send(i)
        }
        let away = players.dropFirst().allSatisfy { $0.role == .gone }
        if away { finished = true }
    }

    /// Off home: off the end of its window, then along the floor off the screen.
    private mutating func send(_ i: Int) {
        var p = players[i]
        p.role = .leaving
        p.carried = nil
        p.shuffle = false
        p.callUntil = 0
        let toLeft = p.foot.x < frame.midX
        if let rail = p.rail, !rail.isFloor {
            p.hopping = true
            p.goal = toLeft ? rail.low - 0.3 * h : rail.high + 0.3 * h
        } else {
            p.goal = toLeft ? frame.minX - 1.2 * h : frame.maxX + 1.2 * h
        }
        if p.rail == nil && !p.airborne { p.airborne = true }
        p.pace = 0.6 + 0.1 * dice.next()
        players[i] = p
        if holder == i { drop(from: i) }
        if case .gathering(i, let b, _) = ball { ball = .loose(b); replan() }
        if plan?.player == i { plan = nil; if case .loose = ball { replan() } }
        if delivery?.to == i { delivery = nil; decideAt = time + 0.3 }
    }

    /// The number of teammates asked for: newcomers jog in from the
    /// nearer edge, and those no longer wanted (the last to come first) go home.
    /// `numbers`: the shirt numbers, the player's own first, when the
    /// desktop has dressed the newcomers.
    package mutating func setTeammates(_ count: Int, numbers: [Int]? = nil) {
        if let numbers, !numbers.isEmpty { self.numbers = numbers }
        let n = min(Self.mostTeammates, max(0, count))
        guard leaving == nil, n != wanted else { wanted = n; return }
        wanted = n
        var active = players.indices.dropFirst().filter { players[$0].role != .gone && players[$0].role != .leaving }
        // Fewer: the last ones go.
        while active.count > n, let last = active.popLast() { send(last) }
        guard active.count < n else { return }
        // More: one on its way off turns round first, then those who had
        // gone come back, then newcomers.
        for i in players.indices.dropFirst() where active.count < n && players[i].role == .leaving {
            let onFloor = players[i].rail?.isFloor ?? false
            let spot = onFloor ? freeSpot() : nil
            players[i].role = players[i].rail == nil ? .playing : .arriving
            players[i].hopping = false
            players[i].goal = spot
            active.append(i)
        }
        var free = players.indices.dropFirst().filter { players[$0].role == .gone }
        while active.count < n {
            let k = free.isEmpty ? players.count : free.removeFirst()
            var p = Self.newcomer(to: freeSpot(), index: k, in: frame, ground: world.ground, h: h)
            p.sway = CGFloat(k) * 2.1
            p.nextLife = time + 2.2 + 0.4 * Double(k % 4)
            p.nextCall = time + 3 + 0.7 * Double(k % 4)
            p.lastTouch = time
            if k < players.count {
                players[k] = p
            } else {
                players.append(p)
            }
            while self.numbers.count <= k {
                self.numbers.append(Self.spareNumbers[self.numbers.count % Self.spareNumbers.count])
            }
            active.append(k)
        }
        previous = nil
    }

    /// Numbers for teammates beyond the first few the desktop named.
    static let spareNumbers = [7, 10, 9, 23, 4, 17, 8, 19, 5, 14]

    /// Under an edge someone stands on, higher than `y`: a pass from up
    /// there cannot come down to it without landing on that edge first.
    private func sheltered(_ x: CGFloat, below y: CGFloat) -> Bool {
        ballEdges.contains { $0.y > y + 0.5 * h && x > $0.low - 0.6 * h && x < $0.high + 0.6 * h }
    }

    /// A free place on the floor for one more: away from the others, near the own character.
    private mutating func freeSpot() -> CGFloat {
        let taken = players.indices.filter { players[$0].role == .playing || players[$0].role == .arriving }
            .map { players[$0].goal ?? players[$0].foot.x }
        let centre = players.first.map { $0.foot.x } ?? frame.midX
        var best = centre, bestScore = -CGFloat.infinity
        var x = low
        while x <= high {
            let nearest = taken.map { abs($0 - x) }.min() ?? 10 * h
            let score = min(nearest, 4.5 * h) - 0.15 * abs(x - centre) + 0.2 * h * dice.next()
                - (sheltered(x, below: floor) ? 10 * h : 0)
            if score > bestScore { bestScore = score; best = x }
            x += 0.25 * h
        }
        return best
    }

    /// Those who have gone home and are last in line are let go, so that
    /// the list does not grow for ever as teammates come and go.
    private mutating func settleSquad() {
        guard leaving == nil else { return }
        var trimmed = false
        while players.count > 1, players.count - 1 > wanted, players[players.count - 1].role == .gone {
            let i = players.count - 1
            if holder == i || gatherer == i || plan?.player == i || delivery?.by == i || delivery?.to == i { break }
            players.removeLast()
            trimmed = true
        }
        if trimmed {
            previous = nil
            if let l = lastPasser, l >= players.count { lastPasser = nil }
            if let l = lastReceiver, l >= players.count { lastReceiver = nil }
            if let l = intended, l >= players.count { intended = nil }
        }
    }

    /// The player's own character goes off with the pointer (or anywhere
    /// else): what it had goes loose where it was.
    package mutating func removeMain() {
        guard !players.isEmpty, players[0].role != .away else { return }
        players[0].role = .away
        players[0].goal = nil
        players[0].carried = nil
        players[0].held = false
        players[0].rail = nil
        if aim?.by == 0 { aim = nil }
        if delivery?.by == 0 { delivery = nil }
        switch ball {
        case .held(0):
            drop(from: 0)
        case .gathering(0, let b, _):
            ball = .loose(b)
            replan()
        case .loose:
            if plan?.player == 0 { replan() }
        default: break
        }
    }

    /// The desktop has the player's own character in hand, or it is coming
    /// down from the hand: still in the game where it is. A football stays
    /// in its hands; a soccer ball at its feet drops.
    package mutating func holdMain(at foot: CGPoint) {
        guard !players.isEmpty, foot.x.isFinite, foot.y.isFinite else { return }
        var p = players[0]
        if p.role == .away {
            guard leaving == nil else { return }
            p.role = .playing
            p.lastTouch = time
        }
        guard p.role == .playing else { return }
        p.held = true
        p.carried = nil
        p.rail = nil
        p.airborne = false
        p.goal = nil
        p.hopping = false
        p.velocity = .zero
        p.foot = foot
        players[0] = p
        if aim?.by == 0 { aim = nil }
        if delivery?.by == 0, !football { delivery = nil }
        if !football {
            if holder == 0 { drop(from: 0) }
            if case .gathering(0, let b, _) = ball { ball = .loose(b); replan() }
        }
        if plan?.player == 0, plan?.stand != nil { plan = nil }
    }

    private mutating func drop(from i: Int) {
        let p = players[i]
        let center: CGPoint
        var b: LooseBall
        if football {
            center = CGPoint(x: p.foot.x + p.motor.face * 0.13 * h, y: p.foot.y + 0.67 * h)
            b = LooseBall(toy: .football, radius: h * AimedThrow.ballRadius, center: center,
                          speed: CGPoint(x: p.motor.face * 0.3 * h, y: 0), spin: 2)
            b.oval = true
        } else {
            center = CGPoint(x: p.foot.x + p.motor.face * 0.24 * h, y: p.foot.y + PlayToy.soccer.radius * h)
            b = LooseBall(toy: .soccer, radius: h * PlayToy.soccer.radius, center: center,
                          speed: CGPoint(x: p.motor.face * 0.4 * h, y: 0), spin: 0)
        }
        ball = .loose(b)
        landed = false
        replan()
    }

    /// Back from wherever it was, or put down by the desktop: on the floor,
    /// on the top of a window (`seat`; for checks, the span `ledge`), or still
    /// coming down. It plays on from there.
    package mutating func rejoin(
        at foot: CGPoint, ledge: ClosedRange<CGFloat>? = nil, seat: Perch? = nil, pose: LiveMotion? = nil
    ) {
        guard !players.isEmpty, leaving == nil || players[0].held else { return }
        var p = players[0]
        p.role = .playing
        p.foot = CGPoint(x: min(frame.maxX - 0.3 * h, max(frame.minX + 0.3 * h, foot.x)), y: max(floor, foot.y))
        p.velocity = .zero
        p.carried = nil
        p.held = false
        p.hopping = false
        p.goal = nil
        p.airborne = false
        if let pose { p.motor.pose = pose.withoutPlayObjects.keepingBall(of: p.motor.pose); p.motor.face = pose.facesRight ? 1 : -1 }
        p.rail = Self.support(at: p.foot, seat: seat, ledge: ledge, in: world, h: h)
        if let rail = p.rail {
            p.foot.y = rail.y
            p.foot.x = rail.isFloor ? p.foot.x : min(rail.high, max(rail.low, p.foot.x))
        } else {
            p.airborne = true
        }
        p.landed = time
        p.nextSpacing = time + 1.2
        players[0] = p
        refreshBallWorld()
        if case .loose = ball { replan() }
    }

    /// The display or the size changed.
    package mutating func resize(field: CGRect, height: CGFloat) {
        let yard = Playground(visible: field, height: height, view: .wall)
        let old = world
        self.field = field
        h = yard.height
        world = Playfield(Terrain(yard: yard, maps: maps))
        guard old.frame != world.frame || old.ground.y != world.ground.y else {
            rebuild()
            return
        }
        for i in players.indices {
            let fx = (players[i].foot.x - old.frame.minX) / max(1, old.frame.width)
            players[i].foot.x = world.frame.minX + fx * world.frame.width
            if players[i].rail?.isFloor == true || players[i].rail == nil && !players[i].airborne && !players[i].held
                && players[i].carried == nil {
                players[i].rail = world.ground
                players[i].foot.y = floor
            } else if players[i].rail != nil {
                // Another display: its window is not there; down to the floor of this one.
                players[i].rail = world.ground
                players[i].foot.y = floor
            }
            if let g = players[i].goal {
                players[i].goal = world.frame.minX + (g - old.frame.minX) / max(1, old.frame.width) * world.frame.width
            }
        }
        lying = nil
        switch ball {
        case .loose(var b):
            b.center = CGPoint(x: min(frame.maxX - b.radius, max(frame.minX + b.radius, b.center.x)), y: max(floor + b.radius, b.center.y))
            ball = .loose(b)
            ballEdges = []
            refreshBallWorld()
            replan(preferred: plan?.player)
        default:
            ballEdges = []
            refreshBallWorld()
        }
    }

    // MARK: - The player's hand

    /// Whether `i` could be given a pass to aim just now.
    package func canAim(_ i: Int) -> Bool {
        guard leaving == nil, players.indices.contains(i), holder == i else { return false }
        let p = players[i]
        return p.role == .playing && standing(i) && (delivery?.started == nil || delivery?.by != i)
    }

    /// The button went down on the player with the ball.
    @discardableResult package mutating func beginAim(by i: Int) -> Bool {
        guard canAim(i) else { return false }
        delivery = nil
        players[i].goal = nil
        aim = Aim(by: i, pointer: nil, since: time)
        return true
    }

    package mutating func aim(at point: CGPoint?) {
        guard aim != nil else { return }
        aim?.pointer = point.flatMap { $0.x.isFinite && $0.y.isFinite ? $0 : nil }
        if let point, let by = aim?.by, abs(point.x - players[by].foot.x) > 0.14 * h {
            players[by].motor.face = point.x > players[by].foot.x ? 1 : -1
        }
    }

    /// Let go: a pass to where it points, or, with no drag, to a teammate
    /// of the passer's own choosing. False when there was nothing to let go.
    @discardableResult package mutating func releaseAim(at point: CGPoint?) -> Bool {
        guard let a = aim, canAim(a.by) else { aim = nil; return false }
        aim = nil
        let p = players[a.by]
        let chest = CGPoint(x: p.foot.x, y: p.foot.y + 0.6 * h)
        if let point, point.distance(to: chest) > 0.66 * h {
            var d = Delivery(by: a.by, to: nil, target: point, kind: userKind(to: point, from: p.foot), decided: time)
            d.byUser = true
            d.started = football ? time : nil
            delivery = d
        } else {
            let others = players.indices.filter { $0 != a.by && players[$0].role == .playing && (standing($0) || inHand($0)) }
            let reachable = others.filter { passable(a.by, to: $0) }
            let pool = reachable.isEmpty ? others : reachable
            guard let to = pool.min(by: { spot($0).distance(to: p.foot) < spot($1).distance(to: p.foot) }) else {
                return true
            }
            let together = sameEdge(players[to].rail, p.rail) && standing(to)
            var d = Delivery(by: a.by, to: to, kind: football ? .throwBall : together && !blocked(from: a.by, to: to) ? .ground : .lofted,
                             decided: time)
            d.byUser = true
            delivery = d
        }
        decideAt = .infinity
        return true
    }

    package mutating func cancelAim() {
        aim = nil
        decideAt = time + 0.6
    }

    private func userKind(to point: CGPoint, from foot: CGPoint) -> Kind {
        if football { return .throwBall }
        return point.y < foot.y + 0.5 * h ? .ground : .lofted
    }

    /// Whether `p` is on the loose ball, give or take `margin` points.
    package func touchesBall(_ p: CGPoint, margin: CGFloat) -> Bool {
        guard leaving == nil, let b = drawnBall else { return false }
        if case .gathering = ball { return false }
        let reach = b.radius * (b.oval ? LooseBall.slender : 1) + margin
        return p.distance(to: b.center) <= reach
    }

    /// The pointer takes the loose ball.
    @discardableResult package mutating func grabBall(at p: CGPoint) -> Bool {
        guard touchesBall(p, margin: 10), case .loose(var b) = ball else { return false }
        b.speed = .zero
        b.spin = 0
        b.twist = 0
        b.floored = nil
        b.resting = false
        ball = .pointer(b)
        plan = nil
        lying = nil
        pointerTrail = [(now, p)]
        return true
    }

    private var now: Double { time + remainder }

    package mutating func moveBall(to p: CGPoint) {
        guard case .pointer(var b) = ball else { return }
        let r = b.radius
        let old = b.center
        b.center = CGPoint(x: min(frame.maxX - r, max(frame.minX + r, p.x)), y: min(world.top - r, max(floor + r, p.y)))
        if !football { b.angle -= (b.center.x - old.x) / r }
        ball = .pointer(b)
        pointerTrail.append((now, p))
        let cutoff = now - 0.2
        pointerTrail.removeAll { $0.0 < cutoff }
    }

    /// Let go of the ball: it leaves with the pointer's last movement.
    package mutating func releaseBall(at p: CGPoint) {
        guard case .pointer(var b) = ball else { return }
        moveBall(to: p)
        if case .pointer(let moved) = ball { b = moved }
        let v = Self.releaseVelocity(pointerTrail, at: now)
        let limit = 14 * h
        let s = hypot(v.x, v.y)
        b.speed = s > limit ? CGPoint(x: v.x * limit / s, y: v.y * limit / s) : v
        b.age = 0
        b.hits = 0
        b.opacity = 1
        if football {
            b.oval = true
            b.spin = -b.speed.x / (b.radius * 2.4)
            b.twist = 0
        } else {
            b.spin = -b.speed.x / b.radius * 0.5
        }
        ball = .loose(b)
        landed = false
        pointerTrail = []
        lastPasser = nil
        replan()
    }

    /// The slope of the pointer's last tenth of a second or so, fitted by
    /// least squares, as the character's own toss works it out.
    static func releaseVelocity(_ trail: [(Double, CGPoint)], at now: Double) -> CGPoint {
        let recent = trail.filter { now - $0.0 <= 0.11 }
        guard recent.count >= 2 else { return .zero }
        let mt = recent.map(\.0).reduce(0, +) / Double(recent.count)
        let mx = recent.map(\.1.x).reduce(0, +) / CGFloat(recent.count)
        let my = recent.map(\.1.y).reduce(0, +) / CGFloat(recent.count)
        var stt = 0.0, sx: CGFloat = 0, sy: CGFloat = 0
        for (t, p) in recent {
            let dt = t - mt
            stt += dt * dt
            sx += CGFloat(dt) * (p.x - mx)
            sy += CGFloat(dt) * (p.y - my)
        }
        guard stt > 1e-9 else { return .zero }
        return CGPoint(x: sx / CGFloat(stt), y: sy / CGFloat(stt))
    }

    /// The pointer picks up a teammate (not the player's own character, whose
    /// carrying the desktop does). A football stays in its hands; a soccer
    /// ball at its feet drops.
    @discardableResult package mutating func grabPlayer(_ i: Int, at p: CGPoint) -> Bool {
        guard leaving == nil, i > 0, players.indices.contains(i), players[i].role == .playing, players[i].carried == nil else { return false }
        if !football {
            if holder == i { drop(from: i) }
            if case .gathering(i, let b, _) = ball { ball = .loose(b); replan() }
        }
        if delivery?.by == i { delivery = nil; decideAt = time + 0.5 }
        if aim?.by == i { aim = nil }
        players[i].carried = CGPoint(x: players[i].foot.x - p.x, y: players[i].foot.y - p.y)
        players[i].goal = nil
        players[i].hopping = false
        players[i].velocity = .zero
        players[i].rail = nil
        players[i].airborne = false
        if plan?.player == i { plan = nil; if case .loose = ball { replan(preferred: i) } }
        pointerTrail = [(now, p)]
        if case .loose = ball, plan == nil { replan() }
        return true
    }

    package mutating func movePlayer(to p: CGPoint) {
        guard let i = players.indices.first(where: { players[$0].carried != nil }), let offset = players[i].carried else { return }
        players[i].foot = CGPoint(
            x: min(frame.maxX - 0.3 * h, max(frame.minX + 0.3 * h, p.x + offset.x)),
            y: min(world.top - h, max(floor, p.y + offset.y)))
        pointerTrail.append((now, p))
        let cutoff = now - 0.2
        pointerTrail.removeAll { $0.0 < cutoff }
    }

    /// Let go of a teammate: it comes down on whatever is under it, the
    /// floor or the top of a window, and plays on from there.
    package mutating func releasePlayer(at p: CGPoint) {
        guard let i = players.indices.first(where: { players[$0].carried != nil }) else { return }
        movePlayer(to: p)
        let v = Self.releaseVelocity(pointerTrail, at: now)
        let limit = 9 * h
        let s = hypot(v.x, v.y)
        players[i].velocity = s > limit ? CGPoint(x: v.x * limit / s, y: v.y * limit / s) : v
        players[i].carried = nil
        if players[i].foot.y <= floor + 0.5, players[i].velocity.y <= 0 {
            players[i].foot.y = floor
            players[i].rail = world.ground
            players[i].airborne = false
        } else {
            players[i].airborne = true
        }
        players[i].nextSpacing = time + 1.5
        pointerTrail = []
        if case .loose = ball { replan() }
        if holder == i { decideAt = min(decideAt, time + 0.8) }
    }

    /// The index of a teammate being carried, if one is.
    package var carriedPlayer: Int? { players.indices.first { players[$0].carried != nil } }
    package var ballInHand: Bool { if case .pointer = ball { return true }; return false }
}

private func approach(_ value: CGFloat, _ target: CGFloat, by step: CGFloat) -> CGFloat {
    value < target ? min(target, value + step) : max(target, value - step)
}

private extension LiveMotion {
    /// A pose handed in from elsewhere, with what the game says about the ball kept.
    func keepingBall(of game: LiveMotion) -> LiveMotion {
        var m = self
        m.hasLooseBall = game.hasLooseBall
        return m
    }
}

/// A small seeded generator: the same seed, the same game.
struct Dice: Sendable {
    private var state: UInt64
    init(_ seed: UInt64) { state = seed ^ 0x5DEE_CE66_D1CE_5EED }
    mutating func next() -> CGFloat {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z ^= z >> 31
        return CGFloat(z >> 11) / CGFloat(UInt64(1) << 53)
    }
}

extension PassingGame {
    /// The teammates' strips: the player's own team and colours, other
    /// numbers, and other faces and hair, so that none of them looks like
    /// a copy of another.
    package static func teammateKits(main: SportsKit, count: Int) -> [SportsKit] {
        let numbers = spareNumbers.filter { $0 != main.number }
        let tones: [PlayerTone] = [.deep, .porcelain, .brown, .fair, .warm, .tan].filter { $0 != main.tone }
        let hair: [PlayerHair] = [.curls, .tied, .shaved, .cropped].filter { $0 != main.hair }
        return (0..<max(0, count)).map { i in
            var kit = main
            kit.number = numbers[i % numbers.count]
            kit.tone = tones[i % tones.count]
            kit.hair = hair[(i + i / tones.count) % hair.count]
            kit.roots = []
            return kit
        }
    }
}
