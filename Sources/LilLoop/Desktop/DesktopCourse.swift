import AppKit
import LoopCore

/// Temporary, click-through preview. Reuse the same panel for both props
/// and character. The previous support, placement and preferences stay put.
struct DesktopCourse {
    let actor: DesktopActor
    let props: CGImage
    let bounds: CGRect
    let run: Course.Run
    let start: Double

    init?(_ course: Course, actor: DesktopActor, yard: Playground, start: Double) {
        guard let run = course.run(), let props = course.backdrop(propsOnly: true) else { return nil }
        self.actor = actor
        self.props = props
        self.run = run
        self.start = start
        let v = Course.viewport
        let k = min(yard.height / 100, yard.visible.width / v.width, yard.visible.height / v.height)
        bounds = CGRect(
            x: yard.visible.midX - v.width * k / 2, y: yard.visible.minY,
            width: v.width * k, height: v.height * k)
    }

    func frame(at now: Double, stage: Stage) -> CompanionPanel.Frame? {
        let age = max(0, now - start)
        let remaining = run.end + 1.2 - age
        guard remaining > 0 else { return nil }
        let state = run.frame(age, actor: actor, stage: stage)
        let v = Course.viewport
        let k = bounds.width / v.width
        let p = CGPoint(x: bounds.minX + k * state.foot.x, y: bounds.minY + k * (state.foot.y - v.minY))
        var result = CompanionPanel.Frame(picture: state.picture, foot: p, height: state.height * k)
        result.figure = state.figure
        result.live = state.live
        result.liveOffset = CGPoint(x: state.liveOffset.x * k, y: state.liveOffset.y * k)
        result.airborne = state.airborne
        result.jump = state.jump
        result.shadowFloor = state.shadowFloor.map { bounds.minY + k * ($0 - v.minY) }
        if let rim = state.rim {
            result.rim = CGRect(
                x: bounds.minX + k * rim.minX, y: bounds.minY + k * (rim.minY - v.minY),
                width: rim.width * k, height: rim.height * k)
            result.rimFade = state.rimFade
        }
        result.preview = true
        result.visibility = Float(min(1, age * 6, remaining * 4))
        result.course = self
        return result
    }
}

extension Director {
    func runCourse(_ scene: Course, as actor: DesktopActor) {
        guard let yard = field, !reduced, !options.pin, model.game.timer?.running != true,
            grip == nil, flight == nil, panel.life.toss == nil, pendingDrop == nil,
            let preview = DesktopCourse(scene, actor: actor, yard: yard, start: CACurrentMediaTime())
        else {
            model.notify("캐릭터를 표시하고 고정, 동작 줄이기, 집중 타이머를 끈 뒤 다시 시도하세요.")
            return
        }
        stopStudy()
        previewStart = nil
        if let move = parkour { foot = move.origin; landing = move.support }
        journey = nil; strideOnEdge = nil; parkour = nil; settling = nil
        nextAction = preview.start + preview.run.end + 4
        course = preview
        animate()
    }
}
