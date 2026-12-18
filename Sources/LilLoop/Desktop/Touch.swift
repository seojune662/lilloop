import AppKit
import LoopCore
import LoopArt

extension Director {
    /// The portrait in the main window and the desktop share one actor.
    /// The source view retains the drag until release, even outside the window.
    func dragFromHome(to point: CGPoint, finished: Bool) {
        guard model.setup == nil, options.draggable, field != nil, !panel.tracking else { return }
        if finished {
            if grip != nil { release(point) }
        } else {
            if grip == nil {
                endPreview()
                press(point)
            }
            carry(point, force: true)
        }
    }

    struct Grip {
        var down: CGPoint
        var pointer: CGPoint
        var since: Double
        var moved: Double
        var angle: CGFloat = 0
        var pull = CGPoint.zero
        var lifted = false
        var candidate: Perch?
        var lastProbe: Double = 0
    }

    func press(_ p: CGPoint) {
        guard field != nil, model.setup == nil, options.draggable, previewStart == nil else { return }
        course = nil
        stopStudy()
        let now = CACurrentMediaTime()
        grip = Grip(down: p, pointer: p, since: now, moved: now)
        journey = nil; settling = nil; pendingDrop = nil; strideOnEdge = nil
        nextAction = now + 7
        animate()
    }

    func carry(_ pointer: CGPoint, force: Bool = false) {
        guard var hand = grip, field != nil else { return }
        let now = CACurrentMediaTime()
        guard hand.lifted || force || pointer.distance(to: hand.down) >= 3.5 else { return }
        guard let yard = dragField(at: pointer) else { return }
        if !hand.lifted {
            resetPlay()
            guided=nil
            hand.lifted = true
            hand.since = now
            model.hold()
            parkour = nil
            landing = nil; resting = nil; flight = nil; landingSound = false
            if options.sounds { voice.up() }
        }
        let dt = max(0.008,now-hand.moved)
        let vx = (pointer.x-hand.pointer.x)/dt
        let vy = (pointer.y-hand.pointer.y)/dt
        hand.pull=hand.pull.interpolate(to:CGPoint(x:vx/yard.height,y:vy/yard.height),amount:0.36)
        hand.angle = hand.angle * 0.65 - min(0.46, max(-0.46, vx / 2300)) * 0.35
        hand.moved = now; hand.pointer = pointer
        foot = yard.grip(pointer)
        if options.usesPlatforms {
            if now - hand.lastProbe > 0.14 {
                hand.lastProbe = now
                model.probeAt?(pointer)
            }
        } else {
            hand.candidate = nil
        }
        grip = hand
        displayGrip(hand, at: now, in: yard)
    }

    /// A hand can drag the same panel across displays, including negative X
    /// and different backing scales. Save the display only on mouse-up.
    private func dragField(at p: CGPoint) -> Playground? {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(p) }) else { return field }
        if lastDisplay != screen.loopDisplayID || field?.visible != screen.visibleFrame {
            scale = screen.backingScaleFactor
            lastDisplay = screen.loopDisplayID
            field = Playground(visible: screen.visibleFrame, height: height, view: options.view)
        }
        return field
    }

    func displayGrip(_ hand: Grip, at now: Double, in yard: Playground) {
        let dt = max(0, now - hand.since)
        var state = Frame(picture: .portrait(model.stage.id), foot: foot, height: yard.height)
        let tick = reduced ? 0 : Int(dt * 21.4) % 24
        state.figure = PortraitPose(model.stage, .wall, .lift, tick: tick)
        state.rotation = reduced ? 0 : hand.angle * exp(-5.8 * max(0, now - hand.moved)) + sin(dt * 8.1) * 0.056
        if usesGuide {
            let k=exp(-8.6 * max(0,now-hand.moved))
            let v=CGPoint(x:k*hand.pull.x,y:k*hand.pull.y)
            state.live=guide(at:now,velocity:v,air:true,gaze:0.25+0.24*sin(2.79*dt),held:true)
            state.rotation *= 0.62
        }
        // The instant the miniature is picked up it turns toward the player.
        // A real supplied photo stays still, even when carried.
        if top { panel.photo = nil }
        if options.usesPlatforms {
            let world = terrain(in: yard, pointer: hand.pointer)
            let candidate = world.direct(pointer: hand.pointer, grip: foot) ?? world.below(dropPoint(in: yard))
            state.rim = candidate?.frame
            state.rimX = candidate?.foot.x
            grip?.candidate = candidate
        }
        state.airborne = true
        panel.present(state, in: yard, scale: scale)
    }

    func release(_ p: CGPoint, clicks: Int = 1) {
        guard let initial = grip else { return }
        if p.distance(to: initial.down) >= 3.5 { carry(p) }
        guard let hand = grip, let yard = field else { grip = nil; return }
        grip = nil
        if !hand.lifted {
            model.react(clicks > 1 ? .play : .cuddle)
            if clicks > 1 { hop(in: yard) }
            return
        }
        let now = CACurrentMediaTime()
        if top { direction = 0 }
        landingSound = options.sounds
        if options.usesWholeFloor {
            finishDrop(at: yard.clamp(p), seat: nil, from: yard.clamp(p), now: now, field: yard)
        } else {
            let world = terrain(in: yard, pointer: p, force: true)
            let direct = world.direct(pointer: p, grip: foot)
            if direct == nil
                && (waitingForBoxes?() == true
                    || (options.usesPlatforms && model.privacy.wantsGeometry && model.trusted
                        && world.below(foot) == nil))
            {
                pendingDrop = (p, foot, now)
                model.probeAt?(p)
            } else {
                drop(in: yard, onto: direct, now: now)
            }
        }
        model.update { $0.interact(model.today) }
        animate()
    }

    func finishDrop(
        at target: CGPoint, seat: Perch?, from: CGPoint, now: Double, field yard: Playground, landedNow: Bool = false,
        persistPosition: Bool = true
    ) {
        foot = target; landing = seat; flight = nil; strideOnEdge = nil
        if landingSound && options.sounds { voice.down() }
        landingSound = false
        let drop = Settle(
            from: from, to: target, start: now, height: yard.height, reduce: landedNow || reduced || personal,
            minimumDuration: seat != nil && (usesGuide || options.character != .original) ? 0.78 : 0)
        if usesGuide {
            if let seat,drop.duration>0 {headingRight=seat.foot.x<=seat.frame.midX}
            _ = guide(at:now,air:drop.duration>0,gaze:0.28,impact:landedNow ? 3.6:0)
        }
        settling = drop
        landed = now + drop.duration
        placed = now; restBegan = landed
        nextAction = landed + (canExplore ? 1.55 : (seat == nil ? 11 : 2.8))
        guard persistPosition else { return }
        if seat == nil {
            windows.clear(); forgetBoxes?()
            saveGroundPosition()
        } else {
            // Do not persist coordinates inferred from another application.
            model.remember(nil, display: lastDisplay)
        }
    }
    func saveGroundPosition() {
        guard let field, landing == nil else { return }
        let point = field.unsupportedDrop(foot, options: options)
        model.remember(field.saved(point, display: lastDisplay), display: lastDisplay)
    }
    func displayLanding(_ settle: Settle, at now: Double, in yard: Playground) {
        if usesGuide,landing != nil {
            placement(settle,at:now,in:yard)
            return
        }
        let k = settle.fraction(now)
        let h = landing?.height(in: yard) ?? yard.height
        if let seat = landing, options.character != .original, !reduced {
            // A direct placement catches the front rim at the selected X.
            // Start part-way up for a low ledge so feet never sink below the floor.
            let left = seat.foot.x > seat.frame.midX
            let sign: CGFloat = left ? -1 : 1
            let ideal = seat.foot.x - sign * h * 0.32
            let x = min(seat.frame.maxX, max(seat.frame.minX, ideal))
            var hand = CGPoint(x: x, y: seat.foot.y)
            let available = max(0, min(hand.y - yard.limits.minY, hand.y - settle.from.y))
            let begin = 0.55 * max(0, 1 - available / (h * 0.72))
            let phase = begin + max(0, (k - 0.25) / 0.75) * (1 - begin)
            // Ease from the cursor into the grip, then plant the feet at the
            // requested position once the hands have let go of a narrow rim.
            let approach = min(1, k * 4)
            let start = CGPoint(x: settle.from.x + sign * h * 0.30, y: settle.from.y + available)
            hand = start.interpolate(to: hand, amount: approach * (2 - approach))
            hand.x += (ideal - x) * max(0, (phase - 0.75) * 4)
            var frame = Frame(picture: .portrait(model.stage.id), foot: hand, height: h, flip: left)
            frame.figure = PortraitPose(model.stage, .wall, .climb, tick: Int((23 * phase).rounded()))
            frame.airborne = true
            frame.rim = seat.frame
            frame.rimFade = phase
            panel.present(frame, in: yard, scale: scale)
            return
        }
        var frame = Frame(picture: .portrait(model.stage.id), foot: settle.point(now), height: h)
        let pose: Motion =
            landing == nil
            ? (top ? .lookUp : .balance) : (k < 0.65 ? .climb : (landing?.isWindow == true ? .sit : .balance))
        frame.figure = PortraitPose(model.stage, landing == nil ? yard.view : .wall, pose, tick: Int(16 * k))
        frame.airborne = pose == .climb
        frame.rim = landing?.frame
        panel.present(frame, in: yard, scale: scale)
    }
    func togglePin() {
        if !options.pin { saveGroundPosition() }
        model.space(\.pin, !options.pin)
        if !options.pin { nextAction = CACurrentMediaTime() + 1.25 }
    }
    func context(event: NSEvent, view: NSView) {
        let menu = NSMenu()
        @discardableResult func item(_ title: String, _ handler: @escaping (Director) -> Void) -> NSMenuItem {
            let command = Command(title: title, action: #selector(Command.invoke), keyEquivalent: "")
            command.target = command
            command.handler = { [weak self] in if let self { handler(self) } }
            menu.addItem(command)
            return command
        }
        func header(_ title: String) {
            let label = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            label.isEnabled = false
            menu.addItem(label)
        }
        header("\(model.name) · \(model.person.clock.label(model.now))")
        item("놀이터 · 캐릭터 바꾸기…") {
            $0.model.showWindow?()
            $0.model.page = .playground
        }
        item("화면에서 장애물 달리기") { $0.runCourse(.track, as: $0.options.character) }
            .isEnabled = !options.pin && !reduced && model.game.timer?.running != true
        if model.playsFreely {
            item("자유 놀이 멈추기") { $0.model.pausePlay() }
        } else {
            item("화면 전체에서 자유 놀이") { $0.startFreePlay($0.options.character) }.isEnabled = model.playAvailable
        }
        if model.playAvailable {
            item(options.followsCursor ? "스스로 탐색으로 전환" : "커서 따라가기로 전환") { director in
                director.model.space(\.followsCursor, !director.options.followsCursor)
            }
        }
        if model.onBoxes != nil {
            item(model.boxAction) { $0.model.onBoxes?() }.isEnabled =
                model.hasBoxes || (!model.privacy.paused && model.windowStudyStatus == nil)
            if let status = model.detectionStatus {
                if !model.privacy.paused { item(model.boxDetails) { $0.model.onBoxDetails?() } }
                header(status)
            }
        }
        if model.onStudy != nil {
            item(model.windowStudyStatus == nil ? "창에서 자리 찾기…" : "창 분석 중지") {
                $0.model.onStudy?()
            }.isEnabled = !model.privacy.paused || model.windowStudyStatus != nil
            menu.addItem(.separator())
        }
        item("쓰다듬기") { $0.model.react(.cuddle) }
        item("놀기") { $0.model.react(.play) }
        item("장난치기") { $0.model.react(.tease) }
        // Today's goals can be checked off here, without the window.
        let goals = model.goals
        if !goals.isEmpty {
            menu.addItem(.separator())
            header("오늘의 목표")
            for goal in goals.prefix(8) {
                let done = goal.isDone(model.today)
                item(String(goal.title.prefix(28))) { director in
                    guard let current = director.model.goals.first(where: { $0.id == goal.id }),
                        current.isDone(director.model.today) == done
                    else { return }
                    director.model.toggle(current)
                }.state = done ? .on : .off
            }
        }
        if let timer = model.game.timer {
            item("\(timer.running ? "타이머 일시 정지":"타이머 계속") · \(Format.countdown(timer.remaining(Date())))") {
                $0.model.update { $0.timer?.toggle(at: Date()) }
            }
        }
        menu.addItem(.separator())
        item(top ? "벽면 시점으로 전환" : "바닥 시점으로 전환") { $0.model.space(\.view, $0.top ? .wall : .floor) }
        if top {
            item("바닥 전체를 이동") { director in
                director.model.space(\.floorEdgeOnly, director.options.usesWholeFloor)
            }.state = options.usesWholeFloor ? .on : .off
        }
        item("현재 자리에 고정") { $0.togglePin() }.state = options.pin ? .on : .off
        let size = NSMenuItem()
        size.view = SizeRow(value: model.prefs.size) { [weak self] value in
            self?.model.resize(to: value)
            return self?.model.prefs.size ?? value
        }
        menu.addItem(size)
        item("클릭 통과") { $0.model.space(\.draggable, false) }
        item("데스크톱에서 가리기") { $0.model.set(\.showCompanion, false) }
        menu.addItem(.separator())
        item("LIL LOOP 열기") { $0.model.showWindow?() }
        item("설정…") { $0.model.openSettings?(.general) }
        NSMenu.popUpContextMenu(menu, with: event, for: view)
    }
}
