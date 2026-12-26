import AppKit
import QuartzCore
import LoopArt
import LoopCore

/// One small non-activating panel is shared by the two camera projections.
/// Positions are AppKit desktop points, relative to a foot or a floor pivot.
@MainActor
final class Director {
    typealias Frame = CompanionPanel.Frame
    let model: Model
    let panel = CompanionPanel()
    let voice = Chirp()
    /// 감스트's recorded lines (GamstVoice).
    let lines = GamstVoice.app()
    let windows = WindowStack()
    /// The pointer, or the caret while typing. Free play goes towards it.
    let interest = Interest()
    var flight: Gravity? {
        didSet { if flight == nil { fallingSeat = nil } }
    }
    /// A vanishing window does not lift a seated person by the arms.
    var fallingSeat: (height: CGFloat, belowHip: CGFloat)?
    var saveAfterFall = true
    var strideOnEdge: EdgeStride?
    var parkour: ParkourMove?
    var course: DesktopCourse?
    var free: FreePlay?
    /// 동료와 캐치볼·패스 놀이 (사용자 요청 2026-12-19). See PitchPlay.swift.
    var pitch: PitchSession?
    /// The pointer's part in a pass aimed by hand. See ThrowAim.swift.
    let throwAim = ThrowAim()
    var guided: MotionGuide?
    var playSeed: UInt64?
    private var frameDue = 0.0
    private var busy = false
    var landingSound = false
    var imagePlatforms: (([WindowStack.Box], WindowStack.Box?, Bool) -> [CGWindowID: Landmarks])?
    var pollPlatforms: (() -> Void)?
    var waitingForBoxes: (() -> Bool)?
    var forgetBoxes: (() -> Void)?
    var stopPlatforms: (() -> Void)?
    var windowVisit: WindowVisit?
    private var studyStorage: AnyObject?
    @available(macOS 15.2, *)
    var study: WindowStudy {
        if let observer = studyStorage as? WindowStudy { return observer }
        let observer = WindowStudy(director: self)
        studyStorage = observer
        return observer
    }
    func stopStudy() {
        windowVisit = nil
        if #available(macOS 15.2, *) { (studyStorage as? WindowStudy)?.stop() }
    }
    private var task: Task<Void, Never>?
    var field: Playground?
    var scale: CGFloat = 2
    var foot = CGPoint.zero
    var journey: Journey?
    /// As last read inside permitted windows, frontmost first. Each map
    /// keeps the frame it was read at; the terrain moves it with its window.
    var accessMaps: [Landmarks] = []
    var resting: Destination?
    var nextAction: TimeInterval = 0
    var restBegan: TimeInterval = 0
    var reactBegan: TimeInterval = 0
    var previewStart: TimeInterval?
    var previewStage: Stage?
    var tipCache = [String: CGPoint]()
    private var frozen = false
    var lastDisplay: UInt32?
    var reduced = false
    var headingRight = false
    var direction: CGFloat = 0
    var beforeTurn: CGFloat = 0
    var facing: CGFloat = 0
    var glance = 0
    var grip: Grip?
    var landing: Perch?
    var settling: Settle?
    var landed: Double = -100
    var placed: Double = -100
    var pendingDrop: (CGPoint, CGPoint, Double)?
    var lastMapCheck: Double = -100
    /// The size a pinch has reached so far. See SizeControl.
    var pinch: Double?
    private var lastSide = false
    private var lastRoaming = Roaming.wander
    private var lastFullFloor = false
    /// Only the baby is scaled by its age. Anyone else is the size they were given.
    var height: CGFloat { model.prefs.size * model.game.stature(at: model.now) }
    var top: Bool { model.space.view == .floor }
    var options: DesktopOptions { model.space }
    var activeMap: Landmarks? {
        guard model.setup == nil, model.sheet == nil else { return nil }
        return model.ownMap?() ?? accessMap
    }
    private var sharesAccess: Bool { !model.privacy.paused && model.privacy.wantsGeometry && model.trusted }
    /// The front window of the app in front, when its positions are permitted.
    var accessMap: Landmarks? {
        guard sharesAccess, let front = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
        return accessMaps.first { $0.source == front }
    }
    /// Every permitted window that was read, by window number.
    var accessByWindow: [CGWindowID: Landmarks] {
        guard sharesAccess else { return [:] }
        var result = [CGWindowID: Landmarks]()
        for map in accessMaps { if let number = map.number { result[number] = map } }
        return result
    }
    /// The same front-to-back list the terrain uses, for choosing which
    /// permitted windows are worth reading.
    func visibleWindows() -> [WindowStack.Box] {
        guard let yard = field, options.usesPlatforms else { return [] }
        return windows.read(in: yard.visible, policy: model.privacy, ignoring: panel.windowNumber)
    }
    var personal: Bool { options.character == .original && !top && model.photos.desktop(model.stage) != nil }
    var liftOffset: CGFloat {
        if personal || options.character != .original || usesGuide { return 0 }
        return model.stage == .baby ? 1.19 * 0.123 : 1.03 * 0.03
    }
    var roaming: Bool { model.prefs.roams && !reduced && model.game.timer?.running != true }

    init(model: Model) {
        self.model = model
        model.onReaction = { [weak self] in self?.react($0) }
        model.onRecall = { [weak self] in self?.recall() }
        model.onCourse = { [weak self] course, actor in self?.runCourse(course, as: actor) }
        model.onTrick = { [weak self] action in self?.performTrick(action) }
        model.onFreePlay = { [weak self] in self?.startFreePlay($0) }
        model.onRoam = { [weak self] in self?.enterPlay() }
        model.onStagePreview = { [weak self] in self?.preview(as: $0) }
        model.attachment = { [weak self] in self?.landing }
        model.onPin = { [weak self] in self?.togglePin() }
        model.moveFromHome = { [weak self] point, finished in
            self?.dragFromHome(to: point, finished: finished)
        }
        panel.canAim = { [weak self] in
            guard let self, self.canExplore, self.model.roams, self.grip == nil else { return false }
            return self.free?.body.canAim == true
        }
        panel.throwPath = { [weak self] in self?.free?.body.previewToss(to: $0) ?? [] }
        panel.onToss = { [weak self] in self?.performTrick(.toss, at: $0) }
        panel.onGrab = { [weak self] in self?.press($0) }
        panel.onCarry = { [weak self] in self?.carry($0) }
        panel.onRelease = { [weak self] in self?.release($0, clicks: $1) }
        panel.onMenu = { [weak self] in self?.context(event: $0, view: $1) }
        panel.onMagnify = { [weak self] in self?.magnify(by: $0, phase: $1) }
        panel.onNear = { [weak self] side in
            self?.glance=side
            self?.free?.body.acknowledge(side)
        }
        panel.onHover = { [weak self] in self?.hover($0) }
        panel.life.drive = { [weak self] in self?.refresh(at:$0) ?? false }
        enliven()
    }

    func setLandmarks(_ value: [Landmarks]) {
        guard value != accessMaps else { return }
        let before = accessMap
        accessMaps = value
        let after = accessMap
        let changed = before?.window != after?.window || before?.source != after?.source
        if changed && grip == nil && landing == nil {
            if journey?.end.pose != .idle { journey = nil }
            if resting?.pose != .idle { resting = nil }
        }
        if let free { free.observed = -.infinity }
        else if landing != nil { follow(force: true) }
    }

    func suspend(_ pause: Bool) {
        if pause { stopStudy(); stopPlatforms?() }
        frozen = pause
        update()
    }

    func update() {
        course = nil
        stopStudy()
        panel.look = model.look
        panel.wardrobe = model.prefs
        let changedActor = panel.actor != options.character || panel.guest != options.guest?.id
        panel.actor = options.character
        panel.guest = options.guest?.id
        panel.photo = top ? nil : model.photos.desktop(model.stage)
        panel.permitsDrag = options.draggable
        if !options.sounds { voice.stop() }
        if !options.sounds || options.character != .gamst { lines.stop() }
        previewStart = nil
        let screens = NSScreen.screens
        let display = screens.first { $0.loopDisplayID == model.prefs.displayID } ?? screens.first
        task?.cancel(); task = nil
        guard !frozen, model.setup == nil, model.prefs.showCompanion, let display else {
            panel.orderOut(nil)
            panel.clearPortrait()
            endPitch()  // the teammates go with the character (PitchPlay.swift)
            field = nil; journey = nil; grip = nil; settling = nil; landing = nil; pendingDrop = nil
            voice.stop(); lines.stop()
            clearPhysics(); stopPlatforms?()
            return
        }
        let yard = Playground(visible: display.visibleFrame, height: height, view: options.view)
        let wasReduced = reduced
        reduced = model.prefs.reduceMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let reset = field == nil || lastDisplay != display.loopDisplayID || model.prefs.sitOnLeft != lastSide
        if changedActor || reset {
            guided=nil
            ActionPhotos.shared.prepare(options.character)
            voice.prepare(options.character)
            if canExplore { PlayToyArt.prepare(options.character.toy) }
            if canExplore { Kinetic.shared.prepare(options.character, stage: model.stage, look: model.look, kit: model.prefs.attire(for: options.character)) }
        }
        let cameraChanged = field?.view != options.view
        let switchView = cameraChanged || options.usesWholeFloor != lastFullFloor
        lastFullFloor = options.usesWholeFloor
        let newPath =
            reset || changedActor || field?.visible != yard.visible || field?.height != yard.height || switchView
            || lastRoaming != model.prefs.roaming || reduced != wasReduced || !roaming
            || (!options.usesPlatforms && (landing != nil || flight != nil))
        scale = display.backingScaleFactor
        lastDisplay = display.loopDisplayID
        if model.prefs.sitOnLeft != lastSide && field != nil {
            model.remember(nil, display: model.prefs.displayID)
        }
        lastSide = model.prefs.sitOnLeft; lastRoaming = model.prefs.roaming
        field = yard
        if newPath {
            guided=nil
            if let previous = free, previous.body.support == nil, !reset, !switchView, options.usesPlatforms {
                fall(from: foot, at: CACurrentMediaTime(), in: yard, persistPosition: false)
            }
            resetPlay()
            if parkour != nil {
                parkour = nil; landing = nil; landingSound = false
            }
            journey = nil; resting = nil; pendingDrop = nil; settling = nil
            if switchView || reset || !options.usesPlatforms {
                landing = nil
                clearPhysics()
            }
            if !options.draggable || switchView || reset { grip = nil }
            if reset {
                placeAtHome(yard)
                if let saved = options.position, saved.display == nil || saved.display == lastDisplay {
                    foot = yard.unsupportedDrop(yard.restore(saved), options: options)
                    nextAction = CACurrentMediaTime() + (canExplore ? 2.5 : 22)
                }
            } else {
                if landing == nil && grip == nil && flight == nil {
                    if cameraChanged && top { foot.y += yard.height * 0.44 }
                    foot = yard.unsupportedDrop(foot, options: options)
                }
                nextAction = CACurrentMediaTime() + (canExplore ? 1.1 : 4.5)
                restBegan = CACurrentMediaTime()
                if switchView {
                    direction = 0
                    if options.position != nil && !model.space.pin {
                        model.remember(nil, display: model.prefs.displayID)
                    } else if options.pin {
                        saveGroundPosition()
                    }
                }
            }
        }
        if !options.draggable {
            grip = nil
            glance = 0
        }
        if !options.usesPlatforms {
            landing = nil; pendingDrop = nil; accessMaps = []
            stopPlatforms?()
        }
        syncPitch()  // teammates in or out with the settings (PitchPlay.swift)
        _ = draw(at: CACurrentMediaTime())
        panel.orderFrontRegardless()
        panel.listen()
        animate()
    }

    private func placeAtHome(_ yard: Playground) {
        clearPhysics()
        foot = yard.home(left: lastSide)
        journey = nil; resting = nil; landing = nil; settling = nil; grip = nil; pendingDrop = nil
        restBegan = CACurrentMediaTime()
        nextAction = restBegan + (canExplore ? 1.35 : 4.5)
        direction = top ? (lastSide ? 0.48 : -0.48) : 0
        headingRight = lastSide
        placed = -100
        landed = -100
    }

    func recall() {
        course = nil
        stopStudy()
        previewStart = nil
        if !model.prefs.showCompanion { model.set(\Preferences.showCompanion, true) }
        guard let field else { return }
        placeAtHome(field)
        model.remember(nil, display: model.prefs.displayID)
        model.react(.hello)
    }

    private func react(_ reaction: Reaction) {
        course = nil
        stopStudy()
        previewStart = nil
        reactBegan = CACurrentMediaTime()
        if reaction.visitor == nil && !reaction.mature {
            switch reaction.action {
            case .play, .pep, .goal:
                if free?.body.jump() != true { free?.body.acknowledge(glance, touch: true) }
            case .tease: free?.body.shove(glance)
            case .cuddle, .hello: free?.body.acknowledge(glance, touch: true)
            }
        } else if free?.body.support != nil { resetPlay() }
        if top { direction = facing }
        strideOnEdge = nil
        nextAction = max(nextAction, reactBegan + 4.0)
        restBegan = reactBegan; resting = nil; journey = nil
        if field != nil { animate() }
    }

    func animate() {
        task?.cancel()
        frameDue = 0
        busy = true
        panel.life.run()
        #if DEBUG
        // Off-screen inspection has no display link. Keep the test harness
        // ticking when its hidden window is deliberately transparent.
        guard panel.alphaValue == 0 else {return}
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let delay = self?.draw(at: CACurrentMediaTime()) else { return }
                do { try await Task.sleep(for: .seconds(delay), tolerance: .milliseconds(delay < 0.1 ? 2 : 20)) } catch
                { return }
            }
        }
        #endif
    }

    private func refresh(at time: Double) -> Bool {
        guard time >= frameDue-0.0003 else {return busy}
        guard let delay=draw(at:time) else { busy=false;return false }
        busy=delay<=1.0/59
        frameDue=busy ? time : time+delay
        return busy
    }

    private func choose(in yard: Playground) -> Destination {
        if options.usesWholeFloor {
            return Destination(
                yard.nextFloor(
                    from: foot, u: .random(in: 0...1), v: .random(in: 0...1),
                    corner: model.prefs.roaming == .corner, left: lastSide))
        }
        // A walk belongs on a known surface. Window and image visits now
        // start from explicit contact or a validated screen observation.
        let limits = yard.limits
        if model.prefs.roaming == .corner {
            let x: CGFloat = CGFloat.random(in: 0...min(210, limits.width * 0.24))
            return Destination(CGPoint(x: lastSide ? limits.minX + x : limits.maxX - x, y: limits.minY))
        }
        let distance = CGFloat.random(in: min(145, limits.width * 0.4)...min(440, limits.width * 0.85))
        let right = foot.x - distance < limits.minX || (foot.x + distance < limits.maxX && Bool.random())
        return Destination(yard.ground(at: foot.x + (right ? distance : -distance)))
    }

    private func beginJourney(in yard: Playground, at time: Double) {
        var target = choose(in: yard)
        let mind = model.growth
        if options.usesPlatforms && !personal {
            let sign: CGFloat = target.foot.x > foot.x ? 1 : -1
            let range = abs(target.foot.x - foot.x)
            if !mind.disposition.isTired && model.prefs.roaming == .wander,
                startParkour(in: yard, at: time, direction: sign, range: range) { return }
            let distance = terrain(in: yard).walkLimit(from: foot, support: nil, direction: sign, range: range)
            guard distance > 1 else { nextAction = time + 2; return }
            target = Destination(yard.ground(at: foot.x + sign * distance))
        }
        let pace: CGFloat =
            mind.disposition.isTired || mind.direction == .withdrawn
            ? 0.66 : (mind.direction == .learning(.exercise) ? 1.18 : 1.0)
        let speed = yard.height * (options.character != .original ? 1.08 : (model.stage == .baby ? 0.61 : 0.86)) * pace
        let entry =
            top ? foot : (personal ? target.foot : yard.approach(from: foot, to: target, window: activeMap?.window))
        headingRight = target.foot.x >= entry.x
        beforeTurn = facing
        if top { direction = entry.heading(to: target.foot) }
        journey = Journey(
            from: entry, to: target, start: time + (entry == foot ? 0 : 0.22), speed: speed, fadesIn: entry != foot)
        resting = nil; landing = nil; pendingDrop = nil
    }

    private func presentPath(_ path: Journey, in yard: Playground, at time: Double) -> Bool {
        if time < path.start {
            var state = Frame(picture: .portrait(model.stage.id), foot: foot, height: yard.height)
            state.visibility = Float(min(1, (path.start - time) / 0.22))
            panel.present(state, in: yard, scale: scale)
            return true
        }
        let t = path.fraction(time)
        foot = yard.clamp(path.point(time))
        if options.character == .gamst { lines.ride(moving: t < 1, at: time, sounds: options.sounds) }
        if t < 1 {
            var state = walking(
                stage: model.stage, foot: foot, height: yard.height, right: headingRight, distance: t * path.length,
                view: yard.view)
            if top {
                facing = FloorTurn.angle(from: beforeTurn, to: direction, elapsed: time - path.start)
                state.rotation = facing
            }
            if path.fadesIn && time - path.start < 0.18 { state.visibility = Float((time - path.start) / 0.18) }
            panel.present(state, in: yard, scale: scale)
            return true
        }
        resting = path.end; restBegan = time
        if top { direction = facing }
        if path.end.pose == .ledge, options.snap, let map = activeMap {
            let p = yard.landing(pointer: foot, grip: foot, in: map)
            if let p, abs(p.foot.y - foot.y) < 3 { landing = p }
        }
        nextAction = time + (path.end.pose == .reach ? 4.2 : Double.random(in: 4.0...9.0))
        if model.growth.disposition.isTired || model.growth.direction == .withdrawn
            || model.growth.direction == .learning(.rest)
        {
            nextAction += 7
        }
        journey = nil
        return false
    }

    func draw(at time: TimeInterval) -> Double? {
        guard var yard = field, !frozen, model.setup == nil, model.prefs.showCompanion else { return nil }
        // 감스트: a turn's line goes on only while free play shows the turn (GamstVoice.settle).
        defer { if options.character == .gamst { lines.settle(at: time) } }
        if let course {
            if model.game.timer?.running != true, let state = course.frame(at: time, stage: model.stage) {
                panel.photo = nil
                panel.present(state, in: yard, scale: scale)
                return 1 / 60
            }
            self.course = nil
        }
        if let delay = showScene(at: time) { return delay }
        if let start = previewStart {
            if let sample = previewFrame(elapsed: time - start, as: previewStage) {
                panel.photo = sample.field.view == .wall ? model.photos.desktop(previewStage ?? model.stage) : nil
                panel.present(sample.frame, in: sample.field, scale: sample.scale)
                return reduced ? 0.25 : 1 / 30.0
            }
            endPreview()
        }
        panel.photo = top ? nil : model.photos.desktop(model.stage)
        if abs(yard.height - height) > 0.5 && journey == nil && grip == nil {
            yard = Playground(visible: yard.visible, height: height, view: options.view)
            field = yard; foot = yard.clamp(foot)
        }
        if let hand = grip {
            if hand.lifted {
                displayGrip(hand, at: time, in: yard)
                return 1 / 60.0
            }
            if time - hand.since >= 0.25 { carry(hand.pointer, force: true) }
            return 0.04
        }
        if let wait = finishPending(at: time, in: yard) { return wait }
        if let delay = displayParkour(at: time, in: yard) { return delay }
        if let delay = displayToss(at: time, in: yard) { return delay }
        if let settle = settling {
            if settle.fraction(time) < 1 {
                displayLanding(settle, at: time, in: yard)
                return usesGuide || options.character != .original ? 1 / 60.0 : 1 / 30.0
            }
            foot = landing?.foot ?? settle.foot; settling = nil
        }
        // While the teammates are out, the character plays with them instead of free play (PitchPlay.swift).
        if let delay = displayPitch(at: time, in: yard) { return delay }
        let needsScene = model.reaction?.visitor != nil || model.reaction?.mature == true
        if free != nil && (!canExplore || flight != nil || (needsScene && free?.body.support != nil)) {
            resetPlay()
        }
        if canExplore, flight == nil, journey == nil,
            free != nil || (time >= nextAction && model.reaction == nil) {
            displayPlay(in:yard,at:time)
            return 1 / 120.0
        }
        if landing != nil { follow(force: false, time: time) }
        if flight != nil, let delay = displayFlight(at: time, in: yard) { return delay }
        if canExplore, model.reaction == nil, guided != nil {
            return displayRecovery(at:time,in:yard)
        }
        if landing != nil { return onLedge(at: time, in: yard) }
        if !roaming { journey = nil }
        if landing == nil && journey == nil { foot = yard.unsupportedDrop(foot, options: options) }
        if roaming && landing == nil && time >= nextAction && journey == nil && model.reaction == nil && glance == 0 {
            beginJourney(in: yard, at: time)
            if parkour != nil { return 1 / 60.0 }
        }
        if let path = journey, presentPath(path, in: yard, at: time) { return 1 / 60.0 }
        return atRest(in: yard, at: time)
    }

    func walking(stage: Stage, foot: CGPoint, height: CGFloat, right: Bool, distance: CGFloat, view: SurfaceView)
        -> Frame
    {
        let steps = distance / (height * options.character.stride(stage: stage, view: view))
        let phase = Int(steps * 24) % 24
        let picture: ArtFrame = stage == .baby ? .crawling(phase / 3) : .step(age: stage.id, frame: phase / 6)
        var state = Frame(picture: picture, foot: foot, height: height, flip: !right)
        state.figure = PortraitPose(stage, view, .travel, tick: phase)
        return state
    }
}
