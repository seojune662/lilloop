#if DEBUG
import AppKit
import LoopArt
import LoopCore

@available(macOS 15.2, *)
@MainActor extension GravityCheck {
    /// The real director, panel and display clock on the real display. Two
    /// windows of this process are the only terrain, and a scripted point
    /// stands in for the pointer: the user's own pointer is neither read
    /// nor moved, and nothing from another app is looked at.
    static func pursuit() async throws {
        guard let screen = NSScreen.screens.first else { throw Failed(description: "Missing display") }
        let area = screen.visibleFrame
        func pane(_ rect: CGRect, _ white: CGFloat) -> NSPanel {
            let panel = NSPanel(
                contentRect: rect, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
            panel.isReleasedWhenClosed = false
            panel.hidesOnDeactivate = false
            panel.animationBehavior = .none
            panel.backgroundColor = NSColor(white: white, alpha: 1)
            panel.orderFrontRegardless()
            return panel
        }
        let size: CGFloat = 120
        // One top within a jump, and one side far too tall to be gripped.
        let low = CGRect(x: area.minX + 420, y: area.minY, width: 300, height: 150)
        let tall = CGRect(x: area.minX + 860, y: area.minY, width: 260, height: 560)
        let first = pane(low, 0.93), second = pane(tall, 0.86)
        defer { first.orderOut(nil); second.orderOut(nil) }
        var game = Game(now: Date())
        game.companion.identity = CharacterIdentity(look: .first, features: .preset(.first))
        game.preferences.desktop = DesktopOptions(view: .wall)
        game.preferences.desktop.character = .tabby
        game.preferences.roaming = .wander
        game.preferences.size = size
        let model = Model(game: game)
        let d = Director(model: model)
        model.onPreferencesChanged = { [weak d] in d?.update() }
        d.playSeed = 937
        d.windows.enabled = true
        d.windows.onlyOwners = [getpid()]
        var lure = CGPoint(x: low.midX, y: low.maxY + 230)
        d.interest.pointer = { lure }
        d.update()
        defer { d.suspend(true) }
        try await Task.sleep(for: .milliseconds(200))
        guard let field = d.field else { throw Failed(description: "No play field") }
        let floor = field.limits.minY
        d.foot = field.ground(at: area.minX + 150)
        var fastest: CGFloat = 0, last: (CGPoint, Double)?
        var highest = floor, hungOnTall = false, frames = 0
        let trace = CommandLine.arguments.contains("--trace"), began = CACurrentMediaTime()
        let original = d.panel.life.drive
        d.panel.life.drive = { [weak d] stamp in
            let busy = original?(stamp) ?? false
            guard let d, d.free != nil else { return busy }
            let now = CACurrentMediaTime()
            // The clock the simulation itself was advanced by, so a late frame is not read as speed.
            if let (p, t) = last, stamp - t > 0.003 {
                fastest = max(fastest, hypot(d.foot.x - p.x, d.foot.y - p.y) / CGFloat(min(0.083, stamp - t)))
            }
            last = (d.foot, stamp)
            frames += 1
            if trace, frames % 12 == 0, let body = d.free?.body {
                print(String(format: "  %6.2f", now - began), "foot", Int(d.foot.x), Int(d.foot.y), body.intent.rawValue,
                      body.support.map { $0.isFloor ? "floor" : "top" } ?? (body.isClimbing ? "hang" : "air"),
                      body.isPursuing ? "pursuing" : "near", "catches", body.catches,
                      "to", body.target.map { "\(Int($0.x)),\(Int($0.y))" } ?? "-")
            }
            highest = max(highest, d.foot.y)
            if d.free?.body.isClimbing == true, d.foot.x > low.maxX + 30 { hungOnTall = true }
            return busy
        }
        model.onFreePlay?(.tabby)
        try check(d.free != nil && model.playsFreely, "free play starts")
        /// Until the feet have stayed in place for a moment, or time runs out.
        func settle(_ limit: Double, _ there: () -> Bool) async throws -> Double? {
            let began = CACurrentMediaTime()
            var since: Double?
            while CACurrentMediaTime() - began < limit {
                try await Task.sleep(for: .milliseconds(16))
                if there() { since = since ?? CACurrentMediaTime() } else { since = nil }
                if let since, CACurrentMediaTime() - since > 0.4 { return since - began }
            }
            return nil
        }
        // 1. The point hangs above the low window: up onto its top edge, right below it.
        let onTop = try await settle(12) {
            d.landing?.isWindow == true && abs(d.foot.y - low.maxY) < 2 && abs(d.foot.x - low.midX) < 18
        }
        print("pursuit: reached the low window's top in", onTop ?? -1, "s at", d.foot, "lure", d.free?.body.lure ?? .zero)
        try check(d.free?.body.lure == lure, "the director hands the point to the simulation")
        try check(onTop != nil, "goes up onto a foothold that is below the pointer")
        // 2. The point rests on the face of the tall window, far above any grip. The floor in
        //    front of that window is the nearest place: go there, and do not go up its side.
        let catches = d.free?.body.catches ?? 0
        lure = CGPoint(x: tall.midX, y: floor + 300)
        hungOnTall = false
        let below = try await settle(12) {
            d.landing == nil && d.free?.body.support?.isFloor == true && abs(d.foot.x - tall.midX) < 18
        }
        print("pursuit: in front of the tall window after", below ?? -1, "s at", d.foot,
              "catches", (d.free?.body.catches ?? 0) - catches, "hung", hungOnTall)
        try check(below != nil, "as near as the floor allows when nothing leads up")
        try check((d.free?.body.catches ?? 0) == catches && !hungOnTall, "the tall side is not climbed")
        // 2b. Far above the tall window there is nothing at all to stand on. The nearest place
        //     that can be stood on is then the low window's end, and that is where it waits.
        lure = CGPoint(x: tall.midX, y: tall.maxY + 90)
        let nearest = try await settle(12) {
            d.landing?.isWindow == true && abs(d.foot.y - low.maxY) < 2 && d.foot.x > low.maxX - size * 0.5
        }
        print("pursuit: nearest foothold after", nearest ?? -1, "s at", d.foot, "hung", hungOnTall)
        try check(nearest != nil, "with nothing to stand on it waits at the nearest foothold")
        try check(!hungOnTall && highest < tall.maxY - size, "nothing carries it up to a top it cannot reach")
        // 3. The point returns to the far left of the floor: over the low window and on.
        lure = CGPoint(x: area.minX + 170, y: floor + 45)
        let home = try await settle(16) {
            d.free?.body.support?.isFloor == true && abs(d.foot.x - lure.x) < size * 0.8 && abs(d.foot.x - lure.x) > size * 0.25
        }
        print("pursuit: back beside the point after", home ?? -1, "s at", d.foot, "frames", frames, "fastest", fastest / size, "bodies/s")
        try check(home != nil, "follows the pointer back and stops beside it, not over it")
        // The fastest thing this body does here is come down from the top of its jump off the
        // low window, about ten body heights a second. Anything quicker is a jump in position.
        try check(frames > 300 && fastest < size * 12, "every frame is a step from the one before")
    }
}
#endif
