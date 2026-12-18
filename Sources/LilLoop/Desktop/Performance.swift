import AppKit
import LoopArt
import LoopCore

extension Director {
    func atRest(in yard: Playground, at now: Double) -> Double {
        let stage = model.stage, mood = model.growth.disposition, reaction = model.reaction
        let elapsed = max(0, now - restBegan)
        let beat = elapsed.truncatingRemainder(dividingBy: 8.4)
        let active = reaction != nil || now - landed < 1.34
        let gaze = reduced ? 0 : glance
        facing = (top && !reduced) ? FloorTurn.angle(from: direction, to: 0, elapsed: elapsed) : 0
        let looking = top && abs(facing) < 0.72 && (active || gaze != 0 || (!reduced && beat > 5.45 && beat < 7.48))
        var anim: Motion = mood.isTired ? .sleepy : .still
        if landing != nil { anim = .sit }
        if looking || (top && options.character != .original && !mood.isTired && abs(facing) < 0.72 && beat < 3.5) {
            anim = .lookUp
        }
        var tick = reduced ? 0 : Self.idleTick(beat)
        let base = Images.pose(stage: stage, mood: mood, reaction: reaction)
        var state = Frame(picture: base, foot: foot, height: yard.height)
        var delay = lostMotionDelay
        if let reaction {
            let dt = max(0, now - reactBegan)
            if let visitor = reaction.visitor {
                let h = yard.height * visitor.proportion
                let side: CGFloat = foot.x > yard.visible.midX ? -1 : 1
                let portion = reduced ? 1 : min(1, dt / 1.55)
                let distance = yard.height * 0.56 * portion
                let far = min(yard.height * 1.13, yard.visible.width * 0.45 - h * 0.33)
                let x = side * (far - min(distance, far * 0.46))
                let step = walking(
                    stage: visitor.stage, foot: foot, height: h, right: side < 0, distance: distance, view: yard.view)
                state.guest = .init(
                    picture: portion < 1 ? step.picture : .portrait(visitor.stage.id), x: x,
                    height: h, flip: portion < 1 && step.flip, lift: 0,
                    visibility: reduced ? 1 : Float(max(0, min(1, dt * 3, (7 - dt) * 2))),
                    pose: portion < 1 ? step.figure : PortraitPose(visitor.stage, yard.view, top ? .lookUp : .smile),
                    turn: top && portion < 1 ? -side * .pi / 2 : 0)
            }
            if !reduced {
                tick = Int(dt * 16) % 24
                delay = 1 / 24.0
            }
            if !top {
                anim =
                    reaction.mature && stage.isAdult
                    ? .tease : ([Conversation.play, .goal, .pep].contains(reaction.action) ? .delighted : .smile)
                if landing != nil && !reaction.mature { anim = .sit }
            }
        } else if now - landed < 1.36 {
            if !reduced {
                if !top && landing == nil { anim = .balance }
                state.phase = min(1, max(0, (now - landed) / 1.36))
                tick = Int(max(0, now - landed) * 21) % 24
                delay = 1 / 24.0
            }
        } else if !reduced && resting?.pose == .reach && elapsed < 2.8 && activeMap != nil {
            anim = .reach
            state = Frame(
                picture: stage == .baby ? .feeling(3) : .point(stage.id), foot: foot, height: yard.height,
                flip: resting?.faceRight == false)
            state.target = resting?.target
            state.phase = (elapsed / 0.8).truncatingRemainder(dividingBy: 1)
            delay = 1 / 24.0
        } else if !reduced {
            if model.game.timer?.running == true {
                anim = .sleepy
                delay = 0.65
            } else {
                if (3.35...3.90).contains(beat) { delay = 1 / 20 }
                if gaze != 0 && !top && landing == nil && !mood.isTired {
                    anim = .smile
                }
            }
        }
        state.figure = PortraitPose(stage, yard.view, anim, tick: tick, glance: gaze)
        if top {
            state.rotation = facing
            if abs(facing) > 0.001 { delay = 1 / 30.0 } else { direction = 0 }
        }
        panel.present(state, in: yard, scale: scale)
        return delay
    }
    private var lostMotionDelay: Double {
        if landing != nil { return 0.07 }
        return reduced ? 0.6 : 0.22
    }
    private static func idleTick(_ t: Double) -> Int {
        if t > 3.53 && t < 3.71 { return 18 }
        return [0, 2, 4, 6, 8, 9, 11, 13, 15, 17, 20, 22][Int(t * 12 / 8.4) % 12]
    }
    func preview(as stage: Stage? = nil) {
        guard field != nil, NSApp.isActive, model.sheet == nil, grip == nil, parkour == nil, previewFrame(elapsed: 0, as: stage) != nil
        else {
            model.notify("윈도우를 화면 안으로 옮긴 뒤 다시 시도하십시오.")
            return
        }
        stopStudy()
        previewStage = stage
        previewStart = CACurrentMediaTime()
        journey = nil; resting = nil; settling = nil
        restBegan = CACurrentMediaTime() + 6
        nextAction = restBegan + 8
        animate()
    }
    func endPreview() {
        if previewStart != nil { previewStart = nil; restBegan = CACurrentMediaTime() }
    }
    /// The hand sits at a slightly different height on each photograph.
    /// Only inspect the alpha of bundled images, once per pointing pose.
    private func fingertip(_ stage: Stage) -> CGPoint? {
        let pose = PortraitPose(stage, .wall, .reach)
        guard model.photos.desktop(stage) == nil,
            let photo = Art.photo(pose, look: model.look)
        else { return nil }
        if let value = tipCache[photo.key] { return value == .zero ? nil : value }
        let value = photo.pointingTip(for: pose)
        tipCache[photo.key] = value ?? .zero
        return value
    }
    /// A real, first-party button is the only target for this demonstration.
    func previewFrame(elapsed: Double, as selection: Stage? = nil, view: SurfaceView? = nil) -> (
        frame: Frame, field: Playground, scale: CGFloat
    )? {
        guard elapsed < 6, let rect = model.previewAnchor?(),
            let screen = NSScreen.screens.first(where: { $0.visibleFrame.contains(rect) })
        else { return nil }
        let camera = view ?? options.view, floor = camera == .floor
        let stage = selection ?? model.stage
        let size =
            selection == nil
            ? height : model.prefs.size * LifeClock.stature(age: max(LifeClock.firstAge, Double(stage.firstYear)))
        let yard = Playground(visible: screen.visibleFrame, height: min(183, size), view: camera)
        let end: Destination
        if floor {
            let pivot = yard.clamp(CGPoint(x: rect.midX - 0.51 * yard.height, y: rect.midY - 0.28 * yard.height))
            end = Destination(pivot, pose: .reach, target: CGPoint(x: rect.minX, y: rect.midY))
        } else if let result = yard.reach(rect, stage: stage, tip: fingertip(stage)) {
            end = result
        } else {
            return nil
        }
        let start = yard.clamp(
            CGPoint(
                x: end.foot.x + (end.faceRight ? -1 : 1) * min(310, yard.height * 2.3),
                y: end.foot.y - (floor ? min(245, yard.height * 1.77) : 0)))
        var state: Frame
        if elapsed < 3.25 && !reduced {
            if !floor && model.photos.desktop(stage) != nil {
                let position = elapsed < 1.62 ? start : end.foot
                state = .init(picture: .portrait(stage.id), foot: position, height: yard.height)
                state.visibility = Float(min(1, elapsed * 6, abs(elapsed - 1.62) * 4))
                state.preview = true
                return (state, yard, screen.backingScaleFactor)
            }
            let path = Journey(from: start, to: end, start: 0, speed: start.distance(to: end.foot) / 3.25)
            state = walking(
                stage: stage, foot: path.point(elapsed), height: yard.height, right: end.faceRight,
                distance: path.fraction(elapsed) * path.length, view: camera)
        } else {
            state = .init(
                picture: stage == .baby ? .feeling(3) : .point(stage.id), foot: end.foot, height: yard.height,
                flip: !end.faceRight)
            state.figure = PortraitPose(stage, camera, floor ? .lookUp : .reach, tick: reduced ? 0 : Int(elapsed * 7))
            state.target = end.target
            state.phase = reduced ? 0.35 : (elapsed / 0.8).truncatingRemainder(dividingBy: 1)
        }
        if floor {
            let heading = start.heading(to: end.foot)
            state.rotation = reduced ? 0 : FloorTurn.angle(from: heading, to: 0, elapsed: elapsed - 3.25)
            if elapsed >= 3.25 && abs(state.rotation) > 0.72 {
                state.figure = PortraitPose(stage, camera, .still)
            }
        }
        if !reduced { state.visibility = Float(min(1, elapsed * 6, (6 - elapsed) * 5)) }
        state.preview = true
        return (state, yard, screen.backingScaleFactor)
    }
}
