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
    init(
        _ terrain: Terrain, from foot: CGPoint, on seat: Perch?, actor: DesktopActor,
        stage: Stage, right: Bool, at time: Double, seed: UInt64, continuing: LiveMotion?
    ) {
        body = PlaySimulation(
            in: terrain, from: foot, on: seat, actor: actor, stage: stage, right: right, seed: seed,
            continuing: continuing)
        body.isCurious = true
        last = time; observed = time
    }

    /// `page`: the footholds are marks on a window, as on the desktop, and
    /// not the ground of a course.
    static func frame(_ sample: LiveSample, stage: Stage, page: Bool = false) -> CompanionPanel.Frame {
        var f = CompanionPanel.Frame(picture: .portrait(stage.id), foot: sample.foot, height: sample.height)
        let m = sample.motion
        f.live = m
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
        if let now = body.engagement {
            switch now.act {
            case .sit: return "가장자리에 걸터앉아 쉬는 중"
            case .bat: return "\(destination) 쪽으로 앞발을 뻗는 중"
            case .touch: return "\(destination) 살짝 건드리는 중"
            case .watch: return "\(destination) 바라보는 중"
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
}

extension Director {
    var canExplore: Bool {
        roaming && model.prefs.roaming == .wander && options.usesPlatforms && !personal
    }
    func startFreePlay(_ actor: DesktopActor) {
        guard model.playAvailable else {
            model.notify("집중 타이머와 동작 줄이기를 확인해 주세요.")
            return
        }
        guard actor != .original || model.photos.desktop(model.stage) == nil else {
            model.notify("내 사진을 유지하고 있어요. 놀이터에서 다른 캐릭터를 골라 주세요.")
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
        guard let yard = field, canExplore else { return }
        if parkour != nil || settling != nil || flight != nil {
            landing = nil
        }
        journey = nil; resting = nil; strideOnEdge = nil; parkour = nil
        settling = nil; flight = nil; pendingDrop = nil; panel.life.toss = nil
        free = nil
        Kinetic.shared.prepare(actor, stage: model.stage, look: model.look)
        let now = CACurrentMediaTime()
        nextAction = now
        displayPlay(in: yard, at: now)
        animate()
    }
    func resetPlay() {
        if free != nil { interest.forget() }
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
        // 사용자 결정(2026-12-18): 포인터(타이핑 중에는 글자 커서) 쪽으로 발판을 이어 가며 다가간다.
        if options.followsCursor {
            free.body.lure = attention(on: side.visible, at: time)
        } else if free.body.lure != nil {
            interest.forget()
            free.body.lure = nil
        }
        if time > free.last {
            free.body.advance(by: min(0.083, time - free.last))
            free.last = time
        }
        let sample = free.body.sample
        let state = FreePlay.frame(sample, stage: model.stage, page: true)
        foot = free.body.foot
        landing = free.body.seat
        headingRight = sample.motion.facesRight
        if time - free.reported > 0.25 {
            let n = max(0, free.body.world.rails.count - 1)
            let doing = free.body.isPursuing ? "포인터 쪽으로 · \(free.activity)" : free.activity
            let summary = n > 0 ? "발판 \(n)곳 · \(doing)" : "바닥 · \(doing)"
            if model.playStatus != summary { model.playStatus = summary }
            free.reported = time
        }
        panel.present(state, in: yard, scale: scale)
    }
}
