import CoreGraphics

package extension DesktopActor {
    /// Top ground speed, standing jump and gravity in body lengths and
    /// seconds, for a tool that drives a body by hand through `MotionGuide`.
    func limits(at stage: Stage = .adult) -> (run: CGFloat, jump: CGFloat, gravity: CGFloat, stride: CGFloat) {
        let body = Ability(self, stage: stage)
        return (body.run, body.jump, body.gravity, body.stride)
    }
}
