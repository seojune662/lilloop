import AppKit
import LoopArt
import LoopCore

// 사용자 요청(2026-12-19): "미식축구랑 축구 화면에 2명 추가해서 서로 캐치볼, 패스하고 놀 수
// 있게 만들어. 실제 사용자가 끌어서 캐치볼, 패스 할 수 있게 하고."
// 사용자 요청(2026-12-19, 이어서): "캐치볼 기본은 한명 추가하는거로 하고 계속 + 로 더할 수 있게
// 해. 그리고 지금 캐치볼, 패스가 제일 바닥에서 밖에 안되는데 어디서든 서로 연결할 수 있도록 해.
// 사용자가 끌어서 위치 조종해도 캐치볼 가능하게."
//
// With the football or the soccer player out and running about, a
// teammate jogs in from the nearer edge (more with + in the menu) and they
// play: spiral throws and catches, or passes along the floor and in the
// air, wherever each of them stands: on the floor or on top of a window.
// The game itself is PassingGame (LoopCore), told where the windows are a
// few times a second. The teammates, the free ball and the aim are drawn
// by PitchPanel; the player's own character stays in its own panel and is
// posed from the game's player 0 instead of from FreePlay.
//
// The pointer:
// - press on whoever has the ball (the own character too) and drag: a
//   dotted line to the pointer; let go and the ball goes there, and whoever
//   can get there first goes for it. A click without a drag: a pass to a
//   teammate.
// - press on the free ball: it comes away in the hand; let go with a flick
//   and it flies off, and they run it down.
// - press on a teammate without the ball (or, with a football, with it):
//   picked up, and put down wherever it is let go, on a window too, where
//   it plays on. Held up, it still catches (a soccer player heads it on).
// - ⌘ + press on the own character, or a press while it does not have the
//   ball: the usual pick-up. It stays in the game in the hand, catching a
//   throw that comes to it, and plays on from wherever it lands.
// The switch: 동료와 캐치볼 / 동료와 패스 놀이 in the character menu and in the
// window's switches, with the number of teammates beside it. Off: the
// teammates hand over the ball and jog off.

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
    /// When the windows were last read for the game.
    var mapped = -100.0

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
        actor == .football ? "동료와 캐치볼" : "동료와 패스 놀이"
    }

    /// The own character's rig while the desktop has it in hand: the ball as
    /// the game has it (a football can stay in its hands, be caught and be
    /// thrown up there), and none at all otherwise.
    func ball(in pose: LiveMotion) -> LiveMotion {
        var m = pose
        guard game.mainHeld, let me = game.views.first, me.index == 0 else {
            m.hasLooseBall = true
            return m
        }
        m.hasLooseBall = me.motion.hasLooseBall
        m.gather = me.motion.gather
        m.catching = me.motion.catching
        m.pass = me.motion.pass
        m.ballGesture = me.motion.ballGesture
        return m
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
        // As many as asked for (＋ and － in the menu): newcomers jog in, the last ones go home.
        let mine = model.prefs.uniform(for: pitch.actor)
        let count = options.teammateCount
        let kits = PassingGame.teammateKits(main: mine, count: max(count, pitch.game.views.count - 1))
        if kits != pitch.kits {
            // New colours: everyone again. Only more or fewer: only the newcomers.
            if !kits.starts(with: pitch.kits) && !pitch.kits.starts(with: kits) {
                pitch.bodies = [:]
                pitch.drawn = [:]
            }
            pitch.kits = kits
            loadTeammates(pitch)
        }
        if pitch.game.teammates != count {
            pitch.catchUp(CACurrentMediaTime())
            pitch.game.setTeammates(count, numbers: [mine.number] + kits.map(\.number))
        }
        // Put somewhere else by the Director (home, another display): it walks back in from there.
        if !pitch.game.mainAway, !pitch.game.mainHeld, let me = pitch.game.views.first,
            me.foot.distance(to: foot) > 0.5 * yard.height
        {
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
        let kits = PassingGame.teammateKits(main: mine, count: options.teammateCount)
        let now = CACurrentMediaTime()
        let calm = grip == nil && flight == nil && parkour == nil && settling == nil && pendingDrop == nil
            && course == nil && previewStart == nil
        let game = PassingGame(
            actor: actor, field: yard.visible, height: yard.height, main: calm ? foot : nil,
            seat: calm ? landing : nil, maps: terrain(in: yard).maps, pose: panel.poseInFlight,
            numbers: [mine.number] + kits.map(\.number), teammates: kits.count,
            seed: playSeed ?? UInt64.random(in: .min ... .max))
        let session = PitchSession(actor: actor, game: game, kits: kits, visible: yard.visible, at: now)
        session.mapped = now
        pitch = session
        if calm { resetPlay() }
        session.panel.permitsDrag = options.draggable
        session.panel.onDown = { [weak self] p, who in self?.pitchDown(p, on: who) ?? false }
        session.panel.onDrag = { [weak self] p in self?.pitchDrag(p) }
        session.panel.onUp = { [weak self] p, _ in self?.pitchUp(p) }
        session.panel.onMenu = { [weak self] in self?.context(event: $0, view: $1) }
        loadTeammates(session)
        session.panel.cover(yard.visible)
        // Its panel covers the display: not a window to stand on or behind.
        windows.overlays = [CGWindowID(max(0, session.panel.windowNumber))]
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
            if session.bodies[i] != nil { continue }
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
        windows.overlays = []
        self.pitch = nil
        if model.playStatus != nil { model.playStatus = nil }
        nextAction = min(nextAction, CACurrentMediaTime())
    }

    private func tickPitch() {
        guard let pitch else { return }
        let now = CACurrentMediaTime()
        // Where the windows are now: whoever stands on one goes with it, or drops when it goes.
        if now - pitch.mapped > 0.1, let yard = field {
            pitch.mapped = now
            pitch.catchUp(now)
            pitch.game.update(maps: terrain(in: yard).maps)
        }
        // In the pointer's hand, or coming down from it: still in the game,
        // up there (it catches what comes to it). A course, a scene or a
        // trick has it: out of the game for now.
        let inHand = grip?.lifted == true || flight != nil || settling != nil || pendingDrop != nil
            || panel.life.toss != nil
        let elsewhere = parkour != nil || course != nil || previewStart != nil
        if elsewhere {
            if !pitch.game.mainAway { pitch.game.removeMain() }
        } else if inHand {
            pitch.catchUp(now)
            pitch.game.holdMain(at: foot)
            pitch.posed = now
        } else if !pitch.game.mainAway, !pitch.game.mainHeld, grip == nil, now - pitch.posed > 0.3 {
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
        let views = pitch.game.views.filter { $0.index != 0 && $0.shown }
        // Each body costs a few milliseconds to draw. With many teammates the
        // ones drawn longest ago go first, as many as fit in about half a frame;
        // the rest keep their last picture until the next tick.
        let budget = CACurrentMediaTime() + 0.008
        for v in views.sorted(by: { (pitch.drawn[$0.index]?.at ?? 0) < (pitch.drawn[$1.index]?.at ?? 0) }) {
            guard let body = pitch.bodies[v.index] else { continue }
            let old = pitch.drawn[v.index]
            let m = v.motion
            // Standing about, half the rate does.
            let quiet = m.pace < 0.05 && m.ballGesture == 0 && m.catching == 0 && m.gather == nil && m.pass == nil
            let due = old == nil || old!.pixels != pixels || (old!.motion != m && (!quiet || now - old!.at >= 1 / 31.0))
            guard due, old == nil || CACurrentMediaTime() < budget else { continue }
            if let made = body.draw(m, pixels: pixels) { pitch.drawn[v.index] = (m, pixels, now, made) }
        }
        let mates = views.map { v in
            PitchPanel.Mate(
                index: v.index, foot: v.foot, ground: v.ground, height: h, figure: pitch.drawn[v.index]?.figure,
                lifted: v.held, opacity: 1)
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
        if pitch.game.mainAway || pitch.game.mainHeld {
            // Put down by the pointer, or back from a course or a scene: into
            // the game from where it is, the floor or a window. Not while they
            // are going: free play has it then.
            guard !pitch.game.isLeaving || pitch.game.mainHeld else { return nil }
            pitch.catchUp(time)
            pitch.mapped = time
            pitch.game.update(maps: terrain(in: yard).maps)
            pitch.game.rejoin(at: foot, seat: landing, pose: panel.poseInFlight)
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
        // Its shadow on the edge it walks along, or on whatever is under it.
        state.shadowFloor = me.ground
        state.page = true
        foot = me.foot
        headingRight = me.motion.facesRight
        // The window it stands on, as the game has it (moved with its window), or none: the floor.
        landing = pitch.game.mainSeat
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

/// 동료 수 in the character menu: − and + a teammate at a time, the menu
/// left open between presses. `change` is given the number asked for and
/// answers with the number in use.
@MainActor final class TeammateRow: NSView {
    private let stepper = NSSegmentedControl(labels: ["－", "＋"], trackingMode: .momentary, target: nil, action: nil)
    private let readout = NSTextField(labelWithString: "")
    private let change: (Int) -> Int
    private var count: Int

    init(count: Int, change: @escaping (Int) -> Int) {
        self.change = change
        self.count = count
        super.init(frame: NSRect(x: 0, y: 0, width: 250, height: 30))
        let label = NSTextField(labelWithString: "동료")
        label.font = .menuFont(ofSize: 0)
        readout.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        readout.textColor = .secondaryLabelColor
        stepper.controlSize = .small
        stepper.segmentStyle = .rounded
        stepper.target = self
        stepper.action = #selector(stepped)
        stepper.setAccessibilityLabel("동료 수")
        stepper.setToolTip("한 명 빼기", forSegment: 0)
        stepper.setToolTip("한 명 더", forSegment: 1)
        for view in [label, readout, stepper] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            // Beside the titles of the other rows, past the checkmark column.
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 22),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            readout.leadingAnchor.constraint(equalTo: label.trailingAnchor, constant: 8),
            readout.centerYAnchor.constraint(equalTo: centerYAnchor),
            stepper.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            stepper.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        show()
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    private func show() {
        readout.stringValue = "\(count)명"
        stepper.setEnabled(count > 1, forSegment: 0)
        stepper.setEnabled(count < PassingGame.mostTeammates, forSegment: 1)
    }

    @objc private func stepped() {
        count = change(count + (stepper.selectedSegment == 0 ? -1 : 1))
        show()
    }
}
