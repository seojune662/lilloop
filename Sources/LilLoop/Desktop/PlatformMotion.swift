import AppKit
import LoopCore
import LoopArt

extension Director {
    struct EdgeStride {
        var last: Double
        var distance: CGFloat = 0
        let direction: CGFloat
        let length: CGFloat
    }

    func clearPhysics() {
        resetPlay()
        guided=nil
        parkour = nil
        flight = nil
        panel.life.toss = nil
        strideOnEdge = nil
        landingSound = false
        windows.clear()
        forgetBoxes?()
    }

    /// Geometry from AppKit, the window server, a permitted AX app, and
    /// optionally one local image all use the same desktop-point space.
    func terrain(in yard: Playground, pointer: CGPoint? = nil, force: Bool = false) -> Terrain {
        guard options.usesPlatforms else { return Terrain(yard: yard, maps: []) }
        let own = model.ownMap?()
        if !windows.enabled || model.privacy.paused {
            return Terrain(yard: yard, maps: [own].compactMap { $0 })
        }
        let list = windows.read(in: yard.visible, policy: model.privacy, ignoring: panel.windowNumber, force: force)
        var target: WindowStack.Box?
        if let pointer {
            target = WindowStack.under(pointer, in: list)
        } else if let seat = parkour?.route.obstacle ?? landing ?? free?.body.targetSeat, !seat.isWindow,
            let index = list.firstIndex(where: { $0.number == seat.number && $0.owner == seat.source && $0.usable })
        {
            let box = list[index]
            let contact = CGPoint(
                x: seat.foot.x + box.frame.minX - seat.window.minX,
                y: seat.foot.y + box.frame.maxY - seat.window.maxY - 1)
            // Never ask for a fresh image through a covering window.
            if !list[..<index].contains(where: { $0.frame.contains(contact) }) { target = box }
        }
        let image = imagePlatforms?(list, target, pointer != nil) ?? [:]
        return Terrain(yard: yard, maps: WindowStack.combine(list, own: own, access: accessByWindow, visual: image))
    }

    /// The lift photograph hangs slightly below its pose origin. Sweep
    /// from its lowest point, not the center of the user's mouse.
    func dropPoint(in yard: Playground) -> CGPoint {
        CGPoint(x: foot.x, y: max(yard.limits.minY, foot.y - yard.height * liftOffset))
    }

    func finishPending(at time: Double, in yard: Playground) -> Double? {
        guard let (pointer, start, when) = pendingDrop else { return nil }
        let world = terrain(in: yard, pointer: pointer)
        if grabDivider(pointer, in: world, now: time) { return nil }
        let direct = world.direct(pointer: pointer, grip: start)
        let budget = waitingForBoxes?() == true ? 0.34 : 0.14
        if direct == nil && time - when < budget
            && (waitingForBoxes?() == true || world.below(dropPoint(in: yard)) == nil)
        {
            return 1 / 60.0
        }
        pendingDrop = nil
        drop(in: yard, onto: direct, now: time)
        return nil
    }

    func drop(in yard: Playground, onto seat: Perch?, now: Double) {
        let point = dropPoint(in: yard)
        if let seat, seat.foot.y >= point.y - 4 {
            // A direct placement from the middle of a card uses the
            // character's existing hand-over-edge pose to pull onto it.
            finishDrop(at: seat.foot, seat: seat, from: foot, now: now, field: yard)
            return
        }
        let start = CGPoint(x: seat?.foot.x ?? point.x, y: point.y)
        fall(from: start, at: now, in: yard)
    }

    func fall(
        from point: CGPoint, at time: Double, in yard: Playground, hop: CGFloat = 0,
        seated: (height: CGFloat, belowHip: CGFloat)? = nil, persistPosition: Bool = true
    ) {
        resetPlay()
        parkour = nil
        landing = nil
        settling = nil
        strideOnEdge = nil
        journey = nil
        resting = nil
        pendingDrop = nil
        let p = CGPoint(x: yard.clamp(point).x, y: max(point.y, yard.limits.minY))
        foot = p
        flight = Gravity(from: p, start: time, height: yard.height, hop: hop)
        saveAfterFall = persistPosition
        fallingSeat = seated
        nextAction = time + 3
        if reduced || personal {
            _ = displayFlight(at: time + 5, in: yard, instant: time)
        }
    }

    func hop(in yard: Playground) {
        if let free, free.body.support == nil {return}
        guard options.usesPlatforms, !options.pin, !personal, !reduced, flight == nil, grip == nil, parkour == nil,
            model.game.timer?.running != true
        else { return }
        let available = yard.visible.maxY - foot.y - yard.height * 1.19 - 5
        let rise = min(available, yard.height * 1.2)
        // Keep a straight jump to an immediately overhead platform. A
        // nearby button off to the side must not divert that jump.
        let apex = CGPoint(x: foot.x, y: foot.y + rise)
        if terrain(in: yard).below(apex, through: foot.y + 2) == nil,
            startParkour(in: yard, at: CACurrentMediaTime(), range: yard.height * 2.65) { return }
        guard rise > 18 else { return }
        landingSound = options.sounds
        fall(from: foot, at: CACurrentMediaTime(), in: yard, hop: rise)
    }

    func displayFlight(at time: Double, in yard: Playground, instant: Double? = nil) -> Double? {
        guard var flight else { return nil }
        let world = terrain(in: yard)
        let result = flight.advance(to: time, in: world)
        switch result {
        case .airborne(let p):
            self.flight = flight
            foot = p
            if let seat = fallingSeat {
                // Track the original seated silhouette until the first contact.
                // The collision point can be the soles or the seat itself.
                let hip = CGPoint(x: p.x, y: p.y + seat.belowHip)
                var frame = Frame(picture: .portrait(model.stage.id), foot: hip, height: seat.height)
                frame.airborne = true
                frame.figure = PortraitPose(model.stage, .wall, .sit)
                panel.present(frame, in: yard, scale: scale)
                return 1 / 60.0
            }
            if usesGuide {
                let v=CGPoint(x:0,y:flight.launch-flight.acceleration*flight.last)
                let frame=flightFrame(p,velocity:v,time:time,in:yard,world:world)
                panel.present(frame,in:yard,scale:scale)
                return 1/60
            }
            let dt = time - flight.start
            let offset = yard.height * liftOffset
            var f = Frame(
                picture: .portrait(model.stage.id), foot: CGPoint(x: p.x, y: p.y + offset), height: yard.height)
            f.airborne = true
            f.jump = flight.launch > 0 && options.character != .original
            let tick = f.jump ? Int(23 * min(1, max(0, dt / (2 * flight.apex)))) : Int(dt * 18) % 24
            if f.jump { f.flip = !headingRight }
            f.figure = PortraitPose(model.stage, .wall, .lift, tick: tick)
            f.rotation = 0.035 * sin(dt * 7) * (headingRight ? 1 : -1)
            panel.present(f, in: yard, scale: scale)
            return 1 / 60.0
        case .landed(let seat):
            finishDrop(at: seat.foot, seat: seat, from: seat.foot, now: instant ?? time, field: yard, landedNow: true,
                       persistPosition: saveAfterFall)
        case .floor(let p):
            finishDrop(at: p, seat: nil, from: p, now: instant ?? time, field: yard, landedNow: true,
                       persistPosition: saveAfterFall)
        }
        return nil
    }

    func follow(force: Bool, time: Double = CACurrentMediaTime()) {
        guard let seat = landing, let yard = field, grip == nil, settling == nil, parkour == nil,
            force || time - lastMapCheck >= 0.037
        else { return }
        lastMapCheck = time
        let world = terrain(in: yard, force: force)
        guard let next = world.follow(seat) else {
            let pose = PortraitPose(model.stage, .wall, .sit)
            let sitting: CGRect? =
                options.character == .original
                ? Art.photo(pose, look: panel.look)?.rect
                : Studio.shared.draw(pose, actor: options.character, kit: model.prefs.uniform(for: options.character))?.rect
            if seat.isWindow, strideOnEdge == nil, panel.poseInFlight == nil, !personal, !reduced, let sitting, sitting.minY < 0 {
                // The feet already hang below the window. Preserve the hip
                // position on frame zero, and never skip a close lower lip.
                let h = seat.height(in: yard)
                let below = world.below(seat.foot)
                let gap = max(0, seat.foot.y - (below?.foot.y ?? world.floor))
                let legs = below?.isWindow == true ? 0 : min(gap, -sitting.minY * h)
                let feet = CGPoint(x: seat.foot.x, y: seat.foot.y - legs)
                fall(from: feet, at: time, in: yard, seated: (h, legs))
            } else {
                fall(from: seat.foot, at: time, in: yard)
            }
            return
        }
        if next.frame != seat.frame {
            // Brace on a moving support. Walking again can wait until the
            // user has stopped moving the window or scrolling the box.
            strideOnEdge = nil
            nextAction = max(nextAction, time + 0.75)
        }
        landing = next
        foot = next.foot
    }

    /// Keep each step in the current support's coordinate space, so moving
    /// the host window does not move the actor back onto an abandoned box.
    func onLedge(at time: Double, in yard: Playground) -> Double {
        guard var seat = landing else { return 1 / 60.0 }
        let h = seat.height(in: yard)
        let pace = h * (options.character != .original ? 0.98 : (model.stage == .baby ? 0.53 : 0.75))
        let canWalk = roaming && !canExplore && !personal && glance == 0 && model.reaction == nil && !model.growth.disposition.isTired
        if !canWalk {
            strideOnEdge = nil
            if !canExplore { nextAction = max(nextAction, time + 1.2) }
        } else if strideOnEdge == nil && time >= nextAction {
            let world = terrain(in: yard)
            let direction: CGFloat = seat.foot.x > seat.frame.midX ? -1 : 1
            let goal = min(h * 1.5, seat.frame.width * 0.53)
            if startParkour(in: yard, at: time, direction: direction, range: h * 2) { return 1 / 60 }
            for sign in [direction, -direction] {
                let distance = world.walkLimit(from: seat.foot, support: seat, direction: sign, range: goal)
                if distance > 1 && world.step(from: seat, by: sign * min(distance, h * 0.35)) != nil {
                    strideOnEdge = EdgeStride(last: time, direction: sign, length: distance)
                    break
                }
            }
            nextAction = time + 6.5
        }
        if var walk = strideOnEdge {
            let dt = min(0.1, max(0, time - walk.last))
            walk.last = time
            let dist = min(walk.length - walk.distance, dt * pace)
            if dist > 0.0001, let next = terrain(in: yard).step(from: seat, by: dist * walk.direction) {
                seat = next
                landing = seat; foot = seat.foot
                walk.distance += dist
                headingRight = walk.direction > 0
                strideOnEdge = walk
            } else if dt > 0 {
                strideOnEdge = nil
                nextAction = time + 4.2
            } else {
                strideOnEdge = walk
            }
        }
        var frame = Frame(picture: .portrait(model.stage.id), foot: seat.foot, height: h)
        if let walk = strideOnEdge {
            frame = walking(
                stage: model.stage, foot: seat.foot, height: h, right: walk.direction > 0, distance: walk.distance,
                view: .wall)
        } else {
            var pose: Motion =
                seat.isWindow ? .sit : (model.reaction != nil || time - landed < 0.52 ? .balance : .still)
            var tick = 0
            if options.character != .original && !reduced {
                let reacting = model.reaction != nil && time - reactBegan < 1.2
                if reacting && h * 1.05 < yard.visible.maxY - foot.y {
                    pose = model.reaction?.action == .cuddle ? .smile : .delighted
                }
                tick = Int(max(0, time - (reacting ? reactBegan : landed)) * (reacting ? 18 : 5)) % 24
            }
            frame.figure = PortraitPose(model.stage, .wall, pose, tick: tick, glance: reduced ? 0 : glance)
            if !reduced && time - landed < 0.32 {
                frame.rim = seat.frame
                frame.rimFade = CGFloat(max(0, (time - landed) / 0.32))
            }
        }
        panel.present(frame, in: yard, scale: scale)
        if strideOnEdge != nil || time - landed < 0.32 { return 1 / 40.0 }
        return NSEvent.pressedMouseButtons != 0 ? 1 / 32.0 : 1 / 12.0
    }
}
