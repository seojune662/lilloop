import AppKit
import LoopArt
import LoopCore

extension Director {
    /// Connect the simulated body to what the director knows. Called once,
    /// after the panel's own handlers are in place.
    func enliven() {
        let life = panel.life
        life.context = { [weak self] in
            guard let self else { return .init() }
            return .init(
                held: self.grip?.lifted == true,
                calm: self.model.growth.disposition.isTired || self.model.game.timer?.running == true,
                still: self.reduced || self.personal,
                reactedAt: self.reactBegan, response: self.model.reaction?.action)
        }
        // The hand's speed is known here, before the director decides
        // where the release should land.
        let grab = panel.onGrab, carry = panel.onCarry, release = panel.onRelease
        panel.onGrab = { point in
            life.flick.clear()
            life.flick.add(point, at: CACurrentMediaTime())
            life.poke()
            grab?(point)
        }
        panel.onCarry = { point in
            life.flick.add(point, at: CACurrentMediaTime())
            carry?(point)
        }
        panel.onRelease = { [weak self] point, clicks in
            let now = CACurrentMediaTime()
            let speed = life.flick.velocity(at: now)
            life.flick.clear()
            release?(point, clicks)
            self?.launch(speed, at: now)
        }
    }

    /// A release the director treats as a plain fall becomes a throw when
    /// the hand was still moving. Anything it placed on a ledge stays put.
    func launch(_ speed: CGVector, at now: Double) {
        panel.life.toss = nil
        // A release that is still waiting for window geometry counts too:
        // the throw meets whatever platforms are known when it comes down.
        guard let yard = field, grip == nil, flight != nil || pendingDrop != nil, landing == nil, settling == nil,
            (panel.life.isLively || usesGuide || (options.character != .original && !reduced)), Toss.isThrow(speed, height: yard.height)
        else { return }
        let from = flight != nil ? foot : dropPoint(in: yard)
        flight = nil; pendingDrop = nil
        foot = from
        panel.life.toss = Toss(from: from, velocity: speed, at: now, height: yard.height)
        headingRight = speed.dx >= 0
        nextAction = now + 4
        animate()
    }

    /// Advance a throw by one frame. Nil when there is none in progress.
    func displayToss(at time: Double, in yard: Playground) -> Double? {
        let life = panel.life
        guard var toss = life.toss else { return nil }
        // Without platforms the terrain is only the floor and the walls.
        guard grip == nil, flight == nil, landing == nil else {
            life.toss = nil
            return nil
        }
        let world=terrain(in:yard)
        let sample = toss.advance(to:time,in:world)
        life.toss = toss
        let stage = model.stage
        switch sample {
        case .flying(let p), .bounced(let p, _):
            foot = p
            if case .bounced(_, let impact) = sample, impact > yard.height * 7, options.sounds { voice.down() }
            if usesGuide {
                let v=CGPoint(x:toss.velocity.dx,y:toss.velocity.dy)
                if abs(v.x)>0.21*yard.height {headingRight=v.x>0}
                var hit:CGFloat=0
                if case .bounced(_,let force)=sample {hit=force}
                let frame=flightFrame(p,velocity:v,time:time,in:yard,world:world,impact:hit)
                panel.present(frame,in:yard,scale:scale)
                return 1/60
            }
            // The lifted photograph hangs below its own origin.
            let offset = yard.height * liftOffset
            var frame = Frame(picture: .portrait(stage.id), foot: CGPoint(x: p.x, y: p.y + offset), height: yard.height)
            frame.airborne = true
            frame.figure = PortraitPose(stage, .wall, .lift, tick: Int((time - floor(time / 4) * 4) * 6) % 24)
            panel.present(frame, in: yard, scale: scale)
        case .sliding(let p):
            foot = p
            if usesGuide {
                let frame=flightFrame(p,velocity:CGPoint(x:toss.velocity.dx,y:0),time:time,in:yard,world:world,sliding:true)
                panel.present(frame,in:yard,scale:scale)
                return 1/60
            }
            var frame = Frame(picture: .portrait(stage.id), foot: p, height: yard.height, flip: toss.velocity.dx < 0)
            frame.figure = PortraitPose(stage, .wall, .balance)
            panel.present(frame, in: yard, scale: scale)
        case .landed(let seat):
            life.toss = nil
            landingSound = options.sounds
            finishDrop(at: seat.foot, seat: seat, from: seat.foot, now: time, field: yard, landedNow: true)
            return nil
        case .floor(let p):
            life.toss = nil
            landingSound = options.sounds
            finishDrop(at: p, seat: nil, from: p, now: time, field: yard, landedNow: true)
            return nil
        }
        return 1 / 60.0
    }
}
