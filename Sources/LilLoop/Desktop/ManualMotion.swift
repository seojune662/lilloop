import AppKit
import LoopCore
import LoopArt

extension Director {
    var usesGuide: Bool {
        !personal && !reduced && !options.usesWholeFloor && (canExplore || options.character != .original)
    }

    func guide(
        at time: Double, velocity: CGPoint = .zero, air: Bool = false, gap: CGFloat = 1,
        gaze: CGFloat = 0, pressure: CGFloat = 0, hold: CGPoint? = nil, held: Bool = false, impact: CGFloat = 0
    ) -> LiveMotion {
        var motor =
            guided
            ?? MotionGuide(
                actor: options.character, stage: model.stage, facingRight: headingRight,
                at: time, from: panel.poseInFlight)
        let pose = motor.follow(
            at: time, facingRight: headingRight, velocity: velocity, airborne: air, gap: gap,
            gaze: gaze, pressure: pressure, hold: hold, held: held, reaction: impact)
        guided = motor
        // With the teammates out, the ball is the game's (PitchPlay.swift): in
        // the lifted hands only when the game has it there (a football caught
        // or kept up in the air), otherwise none.
        if let pitch { return pitch.ball(in: pose) }
        return pose
    }

    /// Cursor and toss velocity are supplied in desktop points per second.
    func flightFrame(
        _ p: CGPoint, velocity: CGPoint, time: Double, in yard: Playground, world: Terrain,
        sliding: Bool = false, impact: CGFloat = 0
    ) -> Frame {
        let h = yard.height
        let shadow = world.below(p)?.foot.y ?? world.floor
        let v = CGPoint(x: velocity.x / h, y: velocity.y / h)
        let gap = max(0, p.y - shadow) / h
        let m = guide(
            at: time, velocity: v, air: !sliding, gap: gap, gaze: min(0.7, max(-0.87, 0.17 * v.y)),
            pressure: sliding ? 0.45 : 0, impact: impact / h)
        var f = Frame(picture: .portrait(model.stage.id), foot: p, height: h, flip: !m.facesRight)
        f.figure = PortraitPose(model.stage, .wall, sliding ? .balance : .lift)
        f.airborne = !sliding
        f.live = m
        f.shadowFloor = shadow
        return f
    }

    func recoveryHeight(in yard: Playground) -> CGFloat {
        guard let on = landing else { return yard.height }
        if !canExplore { return on.height(in: yard) }
        return min(yard.height, (yard.visible.maxY - 5 - on.foot.y) / 1.08)
    }

    /// Follow a placed character's support through the hand-over. Preserve
    /// the current body position when a window closes during the pull-up.
    func placement(_ movement: Settle, at time: Double, in yard: Playground) {
        func smooth(_ a: CGFloat) -> CGFloat { let u = max(0, min(1, a)); return u * u * (3 - 2 * u) }
        let t = movement.fraction(time)
        let h = recoveryHeight(in: yard)
        let shift = (landing?.foot ?? movement.foot)
        let sign: CGFloat = headingRight ? 1 : -1
        let delta = max(0, shift.y - movement.from.y)
        let reach = min(delta, h * (options.character.isCat ? 0.81 : 0.9))
        let left = delta - reach
        let approach = smooth(t / 0.29)
        let heave = smooth((t - 0.195) / 0.727)
        let across = smooth((t - 0.41) / 0.476)
        let signX = shift.x - sign * h * 0.32
        let edge = landing.map { min($0.frame.maxX, max($0.frame.minX, signX)) } ?? shift.x
        let outside = edge - sign * 0.26 * h
        let start = mixPosition(movement.from.x, outside, approach)
        let soles = CGPoint(
            x: mixPosition(start, shift.x, across), y: movement.from.y + left * approach + reach * heave)
        if let on = landing, time - lastMapCheck > 0.037 {
            lastMapCheck = time
            if let next = terrain(in: yard).follow(on), next.foot.distance(to: on.foot) < 0.75 * h {
                landing = next; foot = next.foot
            } else {
                fall(from: soles, at: time, in: yard, persistPosition: false)
                return
            }
        }
        let target = CGPoint(x: (edge - soles.x) / h, y: (shift.y - soles.y) / h)
        let hold = target.y < 1.02 && target.y > 0.042 && t < 0.89 && !options.character.isBird ? target : nil
        let v = CGPoint(x: 0, y: max(0, 1.73 * sin(CGFloat.pi * heave)))
        let m = guide(
            at: time, velocity: v, air: t < 0.8, gap: max(0, target.y), gaze: 0.52 - 0.73 * heave,
            pressure: 0.36 * pow(sin(.pi * smooth((t - 0.714) / 0.28)), 2), hold: hold)
        var frame = Frame(picture: .portrait(model.stage.id), foot: soles, height: h, flip: !headingRight)
        frame.live = m
        frame.figure = PortraitPose(model.stage, .wall, .climb)
        frame.airborne = t < 0.89
        frame.rim = landing?.frame; frame.rimX = edge
        frame.rimFade = t
        if t >= 0.865 { frame.shadowFloor = shift.y }
        panel.present(frame, in: yard, scale: scale)
    }

    private func mixPosition(_ x: CGFloat, _ y: CGFloat, _ t: CGFloat) -> CGFloat { x + (y - x) * t }

    func displayRecovery(at time: Double, in yard: Playground) -> Double {
        let h = recoveryHeight(in: yard)
        let m = guide(at: time, gaze: glance == 0 ? CGFloat(0.31) * sin(time * 1.74) : 0.42)
        var frame = Frame(picture: .portrait(model.stage.id), foot: foot, height: h, flip: !m.facesRight)
        frame.live = m
        frame.figure = PortraitPose(model.stage, .wall, .balance)
        frame.shadowFloor = foot.y
        panel.present(frame, in: yard, scale: scale)
        return 1 / 60
    }
}
