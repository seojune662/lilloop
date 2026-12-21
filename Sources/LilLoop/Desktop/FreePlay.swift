import AppKit
import LoopCore
import LoopArt

/// This object lives with the desktop panel. No motion history is part of
/// Preferences, Game, the activity log or the saved placement.
@MainActor final class FreePlay {
    var body: PlaySimulation
    var last: Double
    var observed: Double
    var reported = -1.0
    /// 장난 모드: the knobs within reach and the pull on the one it holds.
    let prank = Prank()
    init(
        _ terrain: Terrain, from foot: CGPoint, on seat: Perch?, actor: DesktopActor,
        stage: Stage, right: Bool, at time: Double, seed: UInt64, continuing: LiveMotion?
    ) {
        body = PlaySimulation(
            in: terrain, from: foot, on: seat, actor: actor, stage: stage, right: right, seed: seed,
            continuing: continuing)
        body.isCurious = true
        body.isPlayful = true
        last = time; observed = time
    }

    /// `page`: the footholds are marks on a window, as on the desktop, and
    /// not the ground of a course.
    static func frame(_ sample: LiveSample, stage: Stage, page: Bool = false) -> CompanionPanel.Frame {
        var f = CompanionPanel.Frame(picture: .portrait(stage.id), foot: sample.foot, height: sample.height)
        let m = sample.motion
        f.live = m
        f.ball = m.gather?.attached == true ? nil : sample.ball
        f.figure = PortraitPose(stage, .wall, m.pace > 0.1 ? .travel : .balance)
        f.flip = !m.facesRight
        f.airborne = sample.airborne
        f.shadowFloor = sample.shadow
        f.page = page
        return f
    }
    var activity: String {
        let destination: String
        switch body.engagement?.kind ?? body.targetSeat?.detail {
        case .button: destination = "버튼"
        case .icon: destination = "아이콘"
        case .slider: destination = "슬라이더"
        case .field: destination = "입력칸"
        case .separator: destination = "구분선"
        case .text: destination = "글줄"
        default: destination = body.targetSeat.map { $0.isWindow ? "창 윗변" : "카드" } ?? "바닥"
        }
        if let title = body.trickTitle { return title }
        if let antic = body.antic { return antic.title }
        if let now = body.engagement {
            switch now.act {
            case .sit: return "가장자리에 걸터앉아 쉬는 중"
            case .bat: return "\(destination) 쪽으로 앞발을 뻗는 중"
            case .touch: return "\(destination) 살짝 건드리는 중"
            case .watch: return "\(destination) 바라보는 중"
            case .pull: return "스크롤 막대를 잡아당기는 중"
            }
        }
        if body.actor.onWheels {
            // On his scooter: riding, hopping and rolling off edges.
            switch body.intent {
            case .jump: return "스쿠터로 \(destination) 위에 폴짝"
            case .trot: return body.targetSeat == nil ? "스쿠터 타고 달리는 중" : "\(destination) 쪽으로 스쿠터 타고 가는 중"
            case .descend: return "스쿠터 타고 \(destination) 쪽으로 내려가는 중"
            default: return "스쿠터에 앉아 덜덜거리는 중"
            }
        }
        switch body.intent {
        case .climb: return "모서리를 짚고 올라가는 중"
        case .vault: return "낮은 장애물을 뛰어넘는 중"
        case .jump: return "\(destination) 위로 점프"
        case .trot: return body.targetSeat == nil ? "달리는 중" : "\(destination) 쪽으로 도움닫기"
        case .descend: return "\(destination) 쪽으로 내려가는 중"
        case .recover: return "잠시 숨 고르기"
        case .balance: return "균형 잡는 중"
        case .fly: return "날개를 펴고 비행 중"
        default: return "다음 발판을 살피는 중"
        }
    }
}

extension Model {
    var playAvailable: Bool {
        !prefs.reduceMotion && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && game.timer?.running != true
    }
    var playsFreely: Bool {
        prefs.showCompanion && playAvailable && prefs.roaming == .wander && space.usesPlatforms && !space.pin
            && !(space.character == .original && space.view == .wall && photos.desktop(stage) != nil)
    }
    func pausePlay() { set(\Preferences.roaming, .still) }

    // 사용자 결정(2026-12-18): 모드는 켜고 끄는 스위치로 보인다. 창, 메뉴 막대, 캐릭터
    // 메뉴가 같은 값을 읽고 같은 일을 한다.

    /// Moving about on its own, as one switch. It reads on whenever the
    /// character goes somewhere by itself: in one corner, across the whole
    /// floor or under clicks as much as between windows.
    var roams: Bool { roamingNote == nil && prefs.roams }
    /// The switch changes roaming and lets go of a pin. The camera,
    /// click-through and whether it is shown are other switches.
    func setRoaming(_ on: Bool) {
        guard roamingNote == nil else { return }
        if on != roams { update { $0.preferences.setRoams(on) } }
        if on { onRoam?() }
    }
    /// Why it cannot roam just now. Nil when the switch works.
    var roamingNote: String? {
        if game.timer?.running == true { return "집중 타이머가 끝나면 다시 움직입니다." }
        if !playAvailable { return "‘동작 줄이기’가 켜져 있어 움직이지 않습니다." }
        return nil
    }
    /// Running between footholds, which following the pointer needs. A
    /// photograph of the player's own is moved from place to place instead.
    var explores: Bool {
        roams && prefs.explores
            && !(space.character == .original && space.view == .wall && photos.desktop(stage) != nil)
    }
    /// 커서 따라오기, as it is in effect.
    var followsPointer: Bool { explores && space.followsCursor }
    /// What recognising the screen is doing, under its switch.
    var recognitionNote: String? {
        guard hasBoxes else { return "켜면 보이는 창의 글줄과 버튼을 밟고 세로선을 타고 오릅니다." }
        if needsRecording { return "\(boxPermission) 권한이 필요합니다." }
        return detectionStatus
    }
}

extension Director {
    var canExplore: Bool {
        roaming && model.prefs.roaming == .wander && options.usesPlatforms && !personal
    }
    func startFreePlay(_ actor: DesktopActor) {
        guard model.playAvailable else {
            model.notify(model.roamingNote ?? "지금은 돌아다닐 수 없습니다.")
            return
        }
        guard actor != .original || model.photos.desktop(model.stage) == nil else {
            model.notify("내 사진을 쓰는 동안에는 움직이지 않습니다. 다른 캐릭터를 고르십시오.")
            return
        }
        if grip != nil { return }
        stopStudy()
        course = nil; previewStart = nil
        model.hold()
        model.update { game in
            game.preferences.desktop.character = actor
            game.preferences.desktop.pin = false
            game.preferences.desktop.view = .wall
            game.preferences.desktop.snap = true
            game.preferences.desktop.draggable = true
            game.preferences.roaming = .wander
            game.preferences.showCompanion = true
        }
        enterPlay()
    }
    /// Set off now. Where there are footholds to run between, the simulated
    /// body takes over; elsewhere the walk it does instead starts soon. A
    /// course or a preview that is running is left to finish.
    func enterPlay() {
        guard grip == nil, course == nil, previewStart == nil, let yard = field else { return }
        guard canExplore else {
            if roaming { nextAction = min(nextAction, CACurrentMediaTime() + 0.6) }
            return
        }
        if parkour != nil || settling != nil || flight != nil {
            landing = nil
        }
        journey = nil; resting = nil; strideOnEdge = nil; parkour = nil
        settling = nil; flight = nil; pendingDrop = nil; panel.life.toss = nil
        free?.prank.forget(self)
        free = nil
        Kinetic.shared.prepare(
            options.character, stage: model.stage, look: model.look, kit: model.prefs.uniform(for: options.character))
        let now = CACurrentMediaTime()
        nextAction = now
        displayPlay(in: yard, at: now)
        animate()
    }
    func resetPlay() {
        if free != nil { interest.forget() }
        free?.prank.forget(self)
        free = nil
        if model.playStatus != nil { model.playStatus = nil }
    }
    func displayPlay(in yard: Playground, at time: Double) {
        // The overhead camera reserves room for a figure below its pivot.
        // Side-on soles, including those of airborne actors, use the real edge.
        let side = Playground(visible: yard.visible, height: yard.height, view: .wall)
        if free == nil {
            let scene = terrain(in: side, force: true)
            free = FreePlay(
                scene, from: foot, on: landing, actor: options.character,
                stage: model.stage, right: headingRight, at: time, seed: playSeed ?? UInt64.random(in: .min ... .max),
                continuing: panel.poseInFlight)
            if glance != 0 { free?.body.acknowledge(glance) }
            guided = nil
            strideOnEdge = nil; resting = nil; journey = nil
        }
        guard let free else { return }
        if time - free.observed >= 0.038 {
            free.body.observe(terrain(in: side))
            free.observed = time
        }
        free.body.tired = model.growth.disposition.isTired || model.growth.direction == .withdrawn
        free.body.isCheeky = model.prefs.cheeky
        // 사용자 결정(2026-12-18): 장난 모드에서는 옆에 있는 스크롤 막대를 잡고 실제로 끈다.
        free.body.isMischievous = options.meddles
        free.body.handles = options.meddles ? free.prank.handles(for: self, at: time) : []
        // 사용자 결정(2026-12-18): 포인터(타이핑 중에는 글자 커서) 쪽으로 발판을 이어 가며 다가간다.
        if options.followsCursor {
            free.body.lure = attention(on: side.visible, at: time)
        } else if free.body.lure != nil {
            interest.forget()
            free.body.lure = nil
        }
        if time > free.last {
            if !panel.isAiming { free.body.advance(by: min(PlaySimulation.frameLimit, time - free.last)) }
            free.last = time
        }
        #if DEBUG
        if options.character == .gamst {
            if LocalCast.Demo.shared.perchDue(free.body, at: time) {
                perchForDemo(in: yard, at: time)
                return
            }
            LocalCast.Demo.shared.step(&free.body, at: time)
        }
        #endif
        // Also when the switch has just gone off: what it holds is let go.
        free.prank.apply(options.meddles ? free.body.tug : nil, for: self)
        let sample = free.body.sample
        if options.character == .gamst {
            lines.listen(free.body, at: time, sounds: options.sounds, rude: model.prefs.cheeky || LocalCast.swears)
        }
        var state = FreePlay.frame(sample, stage: model.stage, page: true)
        state.aim = aimLine(for: free, at: time, height: sample.height)
        foot = free.body.foot
        landing = free.body.seat
        headingRight = sample.motion.facesRight
        if time - free.reported > 0.25 {
            let n = max(0, free.body.world.rails.count - 1)
            let doing = free.body.isPursuing ? "포인터 쪽으로 · \(free.activity)" : free.activity
            let lines = free.body.world.poles.count
            let surface = n > 0 ? "발판 \(n)곳" : "바닥"
            let detail = lines > 0 ? " · 세로선 \(lines)개" : ""
            let summary = "\(surface)\(detail) · \(doing)"
            if model.playStatus != summary { model.playStatus = summary }
            free.reported = time
        }
        panel.present(state, in: yard, scale: scale)
        #if DEBUG
        if options.character == .gamst {
            LocalCast.Recorder.shared.note(
                panel.miniature, motion: state.live, supported: free.body.support != nil, foot: foot,
                panel: panel.frame, at: time)
            LocalCast.Recorder.shared.watch(
                free.body, act: state.live?.act?.name, facesRight: sample.motion.facesRight, height: yard.height)
        }
        #endif
    }

    #if DEBUG
    /// LILLOOP_GAMST_DEMO's "perch": he is put on top of the highest window
    /// wide enough to ride on that has a drop at an end, at its middle, as a
    /// drop there would leave him, and free play does the rest (as
    /// GamstEdgeTests does headless).
    func perchForDemo(in yard: Playground, at time: Double) {
        let side = Playground(visible: yard.visible, height: yard.height, view: .wall)
        let world = terrain(in: side, force: true)
        var best: Perch?, onLedge = false
        let ledge = LocalCast.Ledge.frame
        for map in world.maps where map.window.width > yard.height * 4 {
            let room = yard.height
            guard map.window.minX > side.visible.minX + room || map.window.maxX < side.visible.maxX - room else { continue }
            let above = CGPoint(x: map.window.midX, y: map.window.maxY + 2)
            guard let seat = world.below(above), abs(seat.foot.y - map.window.maxY) < 4 else { continue }
            // LILLOOP_GAMST_LEDGE's window before any other.
            if let ledge, abs(ledge.minX - map.window.minX) < 3, abs(ledge.maxY - map.window.maxY) < 3 {
                best = seat; onLedge = true
                break
            }
            if seat.foot.y > (best?.foot.y ?? -.infinity) { best = seat }
        }
        guard let seat = best else {
            LocalCast.Recorder.shared.mark("perch: no window to put him on")
            return
        }
        resetPlay()
        journey = nil; flight = nil; settling = nil; pendingDrop = nil; parkour = nil; resting = nil
        foot = seat.foot
        landing = seat
        nextAction = time
        LocalCast.Recorder.shared.mark(String(format: "perch on a window top at %.0f %.0f (floor %.0f, height %.0f)%@",
            seat.foot.x, seat.foot.y, side.limits.minY, yard.height, onLedge ? " — the test ledge" : ""))
    }
    #endif
}

extension Director {
    func performTrick(_ request: PlayRequest, at target: CGPoint? = nil) {
        guard canExplore, model.roams, let yard = field, grip == nil else {
            model.notify(model.roamingNote ?? "돌아다니기를 켜면 함께 놀 수 있습니다.")
            return
        }
        // The teammates' game has the character (PitchPlay.swift); tricks wait until it is over.
        if let pitch {
            model.notify("\(PitchSession.title(for: pitch.actor))\(pitch.actor == .football ? "을" : "를") 끄면 개인기를 할 수 있습니다.")
            return
        }
        let now = CACurrentMediaTime()
        if free == nil {
            guard flight == nil, settling == nil, parkour == nil, course == nil else {
                model.notify("착지한 뒤에 다시 시도해 주세요.")
                return
            }
            journey = nil
            displayPlay(in: yard, at: now)
        }
        if free?.body.play(request, at: target) != true {
            model.notify(request == .pole ? "잡을 수 있는 세로선이 없습니다. 스토어의 폴에서도 연습할 수 있습니다." : "지금은 이 동작을 할 수 없습니다.")
        }
        animate()
    }

    /// Dropping on a visible vertical divider is deliberate. Rebuild on
    /// the current display; no location from the divider is saved.
    func grabDivider(_ pointer: CGPoint, in world: Terrain, now: Double) -> Bool {
        guard canExplore, options.character.canRide(stage: model.stage),
            world.maps.contains(where: { $0.uprights.contains { $0.insetBy(dx: -12, dy: -2).contains(pointer) } })
        else { return false }
        let start = CGPoint(x: pointer.x, y: max(world.floor, pointer.y - 0.79 * world.field.height))
        let player = FreePlay(world, from: start, on: nil, actor: options.character, stage: model.stage,
            right: headingRight, at: now, seed: playSeed ?? UInt64.random(in: .min ... .max), continuing: panel.poseInFlight)
        guard player.body.grabPole(at: pointer) else { return false }
        free = player
        foot = player.body.foot
        landing = nil; flight = nil; settling = nil; pendingDrop = nil
        guided = nil; strideOnEdge = nil; landingSound = false
        return true
    }
}
