import AppKit
import LoopArt
import LoopCore

// 사용자 요청(2026-12-19): "미식축구랑 축구 화면에 2명 추가해서 서로 캐치볼, 패스하고 놀 수
// 있게 만들어. 실제 사용자가 끌어서 캐치볼, 패스 할 수 있게 하고."
//
// With the football or the soccer player out and running about, two
// teammates jog in from the nearer edges and the three play: spiral
// throws and catches, or passes along the floor with now and then one in
// the air. The game itself is PassingGame (LoopCore). The teammates, the
// free ball and the aim are drawn by PitchPanel; the player's own
// character stays in its own panel and is posed from the game's player 0
// instead of from FreePlay.
//
// The pointer:
// - press on whoever has the ball (the own character too) and drag: a
//   dotted line to the pointer; let go and the ball goes there, and whoever
//   can get there first goes for it. A click without a drag: a pass to a
//   teammate.
// - press on the free ball: it comes away in the hand; let go with a flick
//   and it flies off, and they run it down.
// - press on a teammate without the ball: picked up, and dropped.
// - ⌘ + press on the own character, or a press while it does not have the
//   ball: the usual pick-up. It leaves the game and comes back once it has
//   landed.
// The switch: 동료 둘과 캐치볼 / 동료 둘과 패스 놀이 in the character menu and
// in the window's 보기 switches. Off: the teammates hand over the ball and
// jog off.

/// One game on screen, and what draws it.
@MainActor final class PitchSession {
    enum Gesture {
        case aim(by: Int, from: CGPoint, moved: Bool)
        case ball
        case mate(Int)
    }

    let actor: DesktopActor
    var game: PassingGame
    let panel = PitchPanel()
    /// The teammates' strips, player 1 first.
    var kits: [SportsKit]
    /// Held here, not only in Kinetic's cache: three football bodies are
    /// more than its budget, and a body it drops is rebuilt in a second or
    /// two, on the main thread, at the next draw.
    var bodies: [Int: Kinetic.Prepared] = [:]
    var drawn: [Int: (motion: LiveMotion, pixels: Int, at: Double, figure: RenderedFigure)] = [:]
    var clock: Timer?
    var last: Double
    /// When the Director last posed its character from the game.
    var posed: Double
    var reported = 0.0
    var gesture: Gesture?
    var visible: CGRect

    init(actor: DesktopActor, game: PassingGame, kits: [SportsKit], visible: CGRect, at now: Double) {
        self.actor = actor
        self.game = game
        self.kits = kits
        self.visible = visible
        last = now
        posed = now
    }

    static func plays(_ actor: DesktopActor) -> Bool { actor == .football || actor == .soccer }

    static func title(for actor: DesktopActor) -> String {
        actor == .football ? "동료 둘과 캐치볼" : "동료 둘과 패스 놀이"
    }

    /// The game up to the present moment.
    func catchUp(_ now: Double) {
        let dt = min(0.1, max(0, now - last))
        last = now
        game.advance(by: dt)
    }
}

extension Director {
    /// Whether the teammates should be out just now.
    var pitchWanted: Bool {
        #if DEBUG
        // Off-screen checks run a hidden panel; they test the character alone.
        if panel.alphaValue == 0 { return false }
        #endif
        return PitchSession.plays(options.character) && options.playsWithTeammates && canExplore
            && model.prefs.showCompanion && model.setup == nil && field != nil
    }

    /// After every change of settings. See Director.update().
    func syncPitch() {
        guard let yard = field else { return endPitch() }
        guard pitchWanted else {
            guard let pitch else { return }
            // Out of the game but still the same player on screen: they say goodbye.
            if pitch.actor == options.character, model.prefs.showCompanion, !reduced, !pitch.game.isLeaving {
                pitch.game.leave()
            } else if pitch.actor != options.character || !model.prefs.showCompanion || reduced {
                endPitch()
            }
            return
        }
        if let pitch, pitch.actor != options.character { endPitch() }
        guard let pitch else { return startPitch(in: yard) }
        pitch.panel.permitsDrag = options.draggable
        fit(pitch, to: yard)
        let kits = PassingGame.teammateKits(main: model.prefs.uniform(for: pitch.actor), count: pitch.kits.count)
        if kits != pitch.kits {
            pitch.kits = kits
            pitch.bodies = [:]
            pitch.drawn = [:]
            loadTeammates(pitch)
        }
        // Put somewhere else by the Director (home, another display): it walks back in from there.
        if !pitch.game.mainAway, let me = pitch.game.views.first, me.foot.distance(to: foot) > 0.5 * yard.height {
            pitch.game.removeMain()
        }
    }

    /// Another display, or another size.
    private func fit(_ pitch: PitchSession, to yard: Playground) {
        guard pitch.visible != yard.visible || abs(pitch.game.height - yard.height) > 0.5 else { return }
        pitch.game.resize(field: yard.visible, height: yard.height)
        pitch.visible = yard.visible
        pitch.drawn = [:]
        pitch.panel.cover(yard.visible)
    }

    private func startPitch(in yard: Playground) {
        let actor = options.character
        let mine = model.prefs.uniform(for: actor)
        let kits = PassingGame.teammateKits(main: mine, count: 2)
        let now = CACurrentMediaTime()
        let calm = grip == nil && flight == nil && parkour == nil && settling == nil && pendingDrop == nil
            && course == nil && previewStart == nil
        let game = PassingGame(
            actor: actor, field: yard.visible, height: yard.height, main: calm ? foot : nil,
            ledge: calm ? landing?.range : nil, pose: panel.poseInFlight,
            numbers: [mine.number] + kits.map(\.number), teammates: kits.count,
            seed: playSeed ?? UInt64.random(in: .min ... .max))
        let session = PitchSession(actor: actor, game: game, kits: kits, visible: yard.visible, at: now)
        pitch = session
        if calm { resetPlay() }
        session.panel.permitsDrag = options.draggable
        session.panel.onDown = { [weak self] p, who in self?.pitchDown(p, on: who) ?? false }
        session.panel.onDrag = { [weak self] p in self?.pitchDrag(p) }
        session.panel.onUp = { [weak self] p, _ in self?.pitchUp(p) }
        session.panel.onMenu = { [weak self] in self?.context(event: $0, view: $1) }
        loadTeammates(session)
        session.panel.cover(yard.visible)
        let clock = Timer(timeInterval: 1 / 60.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tickPitch() }
        }
        clock.tolerance = 0.003
        RunLoop.main.add(clock, forMode: .common)
        session.clock = clock
        animate()
    }

    /// Their bodies take a second or two to build; they are off screen, jogging in, meanwhile.
    private func loadTeammates(_ session: PitchSession) {
        let actor = session.actor, look = model.look
        for (k, kit) in session.kits.enumerated() {
            let i = k + 1
            if let ready = Kinetic.shared.cached(actor, stage: .adult, look: look, kit: kit) {
                session.bodies[i] = ready
                continue
            }
            Task.detached(priority: .userInitiated) { [weak session] in
                let body = Kinetic.shared.load(actor, stage: .adult, look: look, kit: kit)
                await MainActor.run {
                    guard let session, session.kits.indices.contains(k), session.kits[k] == kit else { return }
                    session.bodies[i] = body
                }
            }
        }
    }

    /// Gone at once: the switch, the character or the display went.
    func endPitch() {
        guard let pitch else { return }
        pitch.clock?.invalidate()
        pitch.clock = nil
        pitch.panel.clear()
        pitch.panel.orderOut(nil)
        self.pitch = nil
        if model.playStatus != nil { model.playStatus = nil }
        nextAction = min(nextAction, CACurrentMediaTime())
    }

    private func tickPitch() {
        guard let pitch else { return }
        let now = CACurrentMediaTime()
        // The pointer, a fall, a course or a scene has the character: it is out of the game for now.
        let elsewhere = grip?.lifted == true || flight != nil || parkour != nil || settling != nil
            || pendingDrop != nil || course != nil || previewStart != nil || panel.life.toss != nil
        if !pitch.game.mainAway, elsewhere || now - pitch.posed > 0.3 {
            pitch.game.removeMain()
        }
        pitch.catchUp(now)
        if pitch.game.finished {
            endPitch()
            syncPitch()
            animate()
            return
        }
        if pitch.panel.alphaValue != panel.alphaValue { pitch.panel.alphaValue = panel.alphaValue }
        let h = pitch.game.height
        let pixels = min(568, max(160, Int(ceil(h * scale))))
        var mates: [PitchPanel.Mate] = []
        for v in pitch.game.views where v.index != 0 && v.shown {
            var figure = pitch.drawn[v.index]?.figure
            if let body = pitch.bodies[v.index] {
                let old = pitch.drawn[v.index]
                let m = v.motion
                // Standing about, half the rate does: each body costs a few milliseconds.
                let quiet = m.pace < 0.05 && m.ballGesture == 0 && m.catching == 0 && m.gather == nil && m.pass == nil
                let due = old == nil || old!.pixels != pixels || (old!.motion != m && (!quiet || now - old!.at >= 1 / 31.0))
                if due, let made = body.draw(m, pixels: pixels) {
                    figure = made
                    pitch.drawn[v.index] = (m, pixels, now, made)
                }
            }
            mates.append(.init(
                index: v.index, foot: v.foot, height: h, figure: figure,
                lifted: pitch.game.carriedPlayer == v.index, opacity: 1))
        }
        let run = (now * 1.15).truncatingRemainder(dividingBy: 1)
        let aim = pitch.game.aimLine(gap: max(11, h * 0.115), phase: CGFloat(run))
        pitch.panel.show(mates, ball: pitch.game.looseBall, aim: aim, height: h, scale: scale)
        pitch.panel.refreshInput()
        if now - pitch.reported > 0.25 {
            let status = pitch.game.status
            if model.playStatus != status { model.playStatus = status }
            pitch.reported = now
        }
    }

    /// The character's frame while it plays: from the game, not FreePlay.
    /// Called from draw() in place of free play. Nil: not in the game.
    func displayPitch(at time: Double, in yard: Playground) -> Double? {
        guard let pitch, flight == nil else { return nil }
        fit(pitch, to: yard)
        if pitch.game.mainAway {
            // Back from the pointer or a fall: into the game from where it is.
            // Not while they are going: free play has it then.
            guard !pitch.game.isLeaving else { return nil }
            pitch.catchUp(time)
            pitch.game.rejoin(at: foot, ledge: landing?.range, pose: panel.poseInFlight)
            if pitch.game.mainAway { return nil }
        }
        guard let me = pitch.game.views.first, me.index == 0, me.shown else { return nil }
        if free != nil {
            free?.prank.forget(self)
            free = nil
            interest.forget()
        }
        journey = nil; resting = nil; guided = nil; strideOnEdge = nil
        pitch.posed = time
        var state = Frame(picture: .portrait(model.stage.id), foot: me.foot, height: yard.height, flip: !me.motion.facesRight)
        state.live = me.motion
        state.figure = PortraitPose(model.stage, .wall, me.motion.pace > 0.1 ? .travel : .balance)
        state.airborne = me.airborne
        // Its shadow on the floor under it, or on the edge it walks along.
        state.shadowFloor = me.airborne ? yard.limits.minY : me.foot.y
        state.page = true
        foot = me.foot
        headingRight = me.motion.facesRight
        // Off the window edge it came back on: the game has it now, on the floor.
        if me.foot.y <= yard.limits.minY + 0.5 { landing = nil }
        panel.present(state, in: yard, scale: scale)
        return 1 / 60.0
    }

    // MARK: - The pointer

    /// On the own character, with the ball: an aim, not a pick-up. ⌘ picks it up.
    func pressPitch(at p: CGPoint) -> Bool {
        guard let pitch, panel.tracking, !NSEvent.modifierFlags.contains(.command) else { return false }
        pitch.catchUp(CACurrentMediaTime())
        guard pitch.game.beginAim(by: 0) else { return false }
        pitch.gesture = .aim(by: 0, from: p, moved: false)
        return true
    }

    func carryPitch(to p: CGPoint) -> Bool {
        guard case .aim(by: 0, _, _) = pitch?.gesture else { return false }
        pitchDrag(p)
        return true
    }

    func releasePitch(at p: CGPoint) -> Bool {
        guard case .aim(by: 0, _, _) = pitch?.gesture else { return false }
        pitchUp(p)
        return true
    }

    private func pitchDown(_ p: CGPoint, on who: Int?) -> Bool {
        guard let pitch, options.draggable else { return false }
        pitch.catchUp(CACurrentMediaTime())
        if pitch.panel.onBall(p), pitch.game.grabBall(at: p) {
            pitch.gesture = .ball
            return true
        }
        guard let i = who else { return false }
        if pitch.game.beginAim(by: i) {
            pitch.gesture = .aim(by: i, from: p, moved: false)
            return true
        }
        if pitch.game.grabPlayer(i, at: p) {
            pitch.gesture = .mate(i)
            return true
        }
        return false
    }

    private func pitchDrag(_ p: CGPoint) {
        guard let pitch, let gesture = pitch.gesture else { return }
        pitch.catchUp(CACurrentMediaTime())
        switch gesture {
        case .aim(let by, let from, let moved):
            let far = moved || p.distance(to: from) > 5
            pitch.gesture = .aim(by: by, from: from, moved: far)
            pitch.game.aim(at: far ? p : nil)
        case .ball: pitch.game.moveBall(to: p)
        case .mate: pitch.game.movePlayer(to: p)
        }
    }

    private func pitchUp(_ p: CGPoint) {
        guard let pitch, let gesture = pitch.gesture else { return }
        pitch.catchUp(CACurrentMediaTime())
        pitch.gesture = nil
        switch gesture {
        case .aim(_, let from, let moved):
            pitch.game.releaseAim(at: moved || p.distance(to: from) > 5 ? p : nil)
        case .ball: pitch.game.releaseBall(at: p)
        case .mate: pitch.game.releasePlayer(at: p)
        }
        model.update { $0.interact(model.today) }
    }
}
