#if DEBUG
import AppKit
import LoopCore
@preconcurrency import ScreenCaptureKit

/// A one-point line drawn in an actual window, read through the same
/// capture, alignment and exposure code that supplies the desktop actor.
/// The filter and the window stack are both restricted to this process.
@available(macOS 15.2, *)
@MainActor extension GravityCheck {
    private final class SplitPane: NSView {
        let split = CGRect(x: 260, y: 12, width: 1, height: 319)

        override func draw(_ dirtyRect: NSRect) {
            NSColor(white: 0.96, alpha: 1).setFill()
            bounds.fill()
            NSColor(white: 0.51, alpha: 1).setFill()
            split.fill()
        }
    }

    static func divider() async throws {
        guard let screen = NSScreen.screens.first else { throw Failed(description: "No display") }
        let bounds = CGRect(x: screen.visibleFrame.minX + 60, y: screen.visibleFrame.minY + 2, width: 520, height: 344)
        let fixture = NSPanel(
            contentRect: bounds, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        fixture.isReleasedWhenClosed = false
        fixture.hidesOnDeactivate = false
        fixture.animationBehavior = .none
        fixture.hasShadow = false
        let pane = SplitPane(frame: CGRect(origin: .zero, size: bounds.size))
        fixture.contentView = pane
        fixture.orderFrontRegardless()
        defer { fixture.orderOut(nil) }

        var game = Game(now: Date())
        game.companion.identity = CharacterIdentity(look: .first, features: .preset(.first))
        game.preferences.desktop = DesktopOptions(view: .wall)
        game.preferences.desktop.character = .firefighter
        game.preferences.desktop.followsCursor = false
        game.preferences.size = 140
        game.preferences.roaming = .wander
        let model = Model(game: game)
        let d = Director(model: model)
        model.onPreferencesChanged = { [weak d] in d?.update() }
        d.playSeed = 12
        d.windows.enabled = true
        d.windows.onlyOwners = [getpid()]
        d.update()
        defer { d.suspend(true) }
        let session = BoxSession(d)
        try await Task.sleep(for: .milliseconds(190))
        let number = CGWindowID(fixture.windowNumber)
        let available = try await SCShareableContent.currentProcess
        guard
            let own = available.windows.first(where: {
                $0.windowID == number && $0.owningApplication?.processID == getpid()
            }), let yard = d.field
        else { throw Failed(description: "Missing split pane") }

        session.attachOwnWindow(SCContentFilter(desktopIndependentWindow: own))
        let line = pane.split.offsetBy(dx: fixture.frame.minX, dy: fixture.frame.minY)
        let pointer = CGPoint(x: line.midX, y: line.minY + 0.86 * yard.height)
        d.foot = yard.ground(at: line.minX - yard.height)
        model.onFreePlay?(.firefighter)
        let saved = model.space.position
        let timeout = CACurrentMediaTime() + 5
        while d.free?.body.world.poles.isEmpty != false && CACurrentMediaTime() < timeout {
            try await Task.sleep(for: .milliseconds(25))
        }
        let terrain = d.terrain(in: yard, pointer: pointer)
        let poles = Playfield(terrain).poles
        guard session.reads > 0,
            let detected = poles.first(where: {
                abs($0.rect.midX - line.midX) <= 1 && abs($0.rect.height - line.height) <= 3
            })
        else { throw Failed(description: "Expected \(line), read \(session.reads), found \(poles.map(\.rect))") }
        try check(detected.rect.width <= 2, "one-point divider came through the desktop window reader")

        for actor in [DesktopActor.football, .soccer] {
            for side: CGFloat in [-1, 1] {
                let home = yard.ground(at: line.midX + side * min(215, yard.height * 2.65))
                var sim = PlaySimulation(in: terrain, from: home, actor: actor, seed: 3)
                try check(sim.play(.bank), "\(actor) accepted wall pass from side \(Int(side))")
                var contact = CGFloat.infinity
                var caught = false
                for _ in 0..<600 {
                    sim.advance(by: PlaySimulation.step)
                    if let ball = sim.looseBall {
                        let edge = side > 0 ? detected.rect.maxX : detected.rect.minX
                        let gap = (ball.center.x - edge) * side - ball.radius
                        contact = min(contact, abs(gap))
                    }
                    caught = caught || sim.motion.gather?.caught == true
                    if sim.returns > 0 { break }
                }
                try check(
                    contact < 0.01 && caught && sim.banks == 1 && sim.returns == 1,
                    "\(actor) reached the line and caught one rebound, nearest gap \(contact) pt")
            }
        }

        try check(d.grabDivider(pointer, in: terrain, now: CACurrentMediaTime()), "drop grabs the measured line")
        let start = d.foot
        try await Task.sleep(for: .milliseconds(260))
        try check(d.free?.body.isOnPole == true && d.foot.y > start.y + 1, "display link raises the climber")
        let x = d.foot.x
        fixture.setFrameOrigin(CGPoint(x: fixture.frame.minX + 8, y: fixture.frame.minY))
        try await Task.sleep(for: .milliseconds(215))
        try check(d.free?.body.isOnPole == true && abs(d.foot.x - x - 8) < 2, "grip translates with the pane")
        let releases = d.free?.body.releases ?? 0
        fixture.orderOut(nil)
        try await Task.sleep(for: .milliseconds(240))
        try check(
            d.free?.body.isOnPole == false && (d.free?.body.releases ?? 0) > releases,
            "closing the pane releases the grip")
        try check(
            saved == model.space.position && !model.privacy.recordTime && !model.privacy.readGeometry,
            "grip does not save a measured coordinate or enable monitoring")
    }
}
#endif
