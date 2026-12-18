#if DEBUG
import AppKit
import SwiftUI
import LoopCore
import LoopArt
import AVFoundation

extension Coordinator {
    /// Real game controller and NSPanel, synthetic in-memory profile, only
    /// first-party controls. No events are posted to the system.
    @MainActor func inspectInteraction(_ window: NSWindow, root: URL, model: Model, director: Director) async {
        let panel = director.panel
        // Drive only this in-memory panel's own handlers. Never post events
        // through NSApp, the Window Server, or any other process.
        guard let handle = panel.contentView as? HandleView else { fatalError("Missing drag view") }
        func pointEvent(_ type: NSEvent.EventType, _ point: CGPoint, clicks: Int = 1) -> NSEvent {
            let location = panel.convertPoint(fromScreen: point)
            let event = NSEvent.mouseEvent(
                with: type, location: location, modifierFlags: [], timestamp: CACurrentMediaTime(),
                windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1)!
            precondition(event.loopScreenPoint.distance(to: point) < 0.1, "Wrong display origin")
            return event
        }
        func save(_ name: String) {
            let v = panel.contentView!
            v.layoutSubtreeIfNeeded()
            let bitmap = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
            v.cacheDisplay(in: v.bounds, to: bitmap)
            try! bitmap.representation(using: .png, properties: [:])!.write(
                to: root.appendingPathComponent(name + ".png"))
        }
        func mask() {
            precondition(!panel.hitCharacter(.zero) && !panel.canBecomeKey && !panel.isKeyWindow)
            let point = panel.screenPoint(u: 0.5, v: 0.63)
            let local = panel.convertPoint(fromScreen: point)
            precondition(panel.hitCharacter(local), "Opaque region failed \(point) \(panel.characterBounds)")
            let transparent = panel.characterBounds.origin
            precondition(!panel.hitCharacter(transparent), "Rectangular background cannot eat clicks")
        }
        for rising in [true, false] {
            let clip = try! AVAudioPlayer(data: Chirp.wave(rising: rising))
            precondition(clip.duration > 0.12 && clip.duration < 0.8)
        }
        model.space(\.view, .floor)
        model.space(\.floorEdgeOnly, false)  // explicitly test the optional full desktop
        precondition(!model.privacy.recordTime && !model.privacy.readGeometry)
        guard let field = director.field, field.view == .floor else { fatalError("Floor unavailable") }
        mask()
        let start = panel.screenPoint()
        let center = CGPoint(x: field.visible.midX, y: field.visible.midY)
        // The same native view that handles a real pointer in the home
        // window. Exercise its drag threshold without posting events.
        let source = HomeHandle.Surface()
        source.model = model
        source.begin(start)
        source.move(CGPoint(x: start.x + 2, y: start.y))
        precondition(director.grip == nil)
        source.move(center)
        precondition(director.grip?.lifted == true && director.grip?.candidate == nil)
        mask()
        save("held")
        source.end(center)
        _ = director.draw(at: CACurrentMediaTime() + 0.81)
        precondition(director.landing == nil && director.foot == center && director.grip == nil)
        precondition(model.space.position != nil && model.space.position!.display == director.lastDisplay)
        save("floor-landed")
        let tapPoint = panel.screenPoint()
        handle.mouseDown(with: pointEvent(.leftMouseDown, tapPoint))
        precondition(panel.tracking)
        handle.mouseUp(with: pointEvent(.leftMouseUp, tapPoint))
        precondition(!panel.tracking)
        precondition(model.reaction?.action == .cuddle && (model.stage != .baby || model.reaction?.text == ""))
        let playPoint = panel.screenPoint()
        handle.mouseDown(with: pointEvent(.leftMouseDown, playPoint, clicks: 2))
        handle.mouseUp(with: pointEvent(.leftMouseUp, playPoint, clicks: 2))
        precondition(model.reaction?.action == .play)
        model.hold()
        model.onPin?()
        precondition(model.space.pin)
        _ = director.draw(at: CACurrentMediaTime() + 100)
        precondition(director.journey == nil && director.foot == center)
        model.space(\.floorEdgeOnly, true)
        precondition(director.foot == field.ground(at: center.x))
        model.space(\.floorEdgeOnly, false)
        model.onPin?()
        model.space(\.draggable, false)
        director.press(panel.screenPoint())
        precondition(panel.ignoresMouseEvents && director.grip == nil)
        model.space(\.draggable, true)
        model.space(\.view, .wall)
        model.page = .goals
        model.update {
            $0.saveGoal(Goal(title: "책 한 장 읽기", habit: .study, created: model.today))
            $0.saveGoal(Goal(title: "해 질 무렵 산책", habit: .exercise, created: model.today))
        }
        try? await Task.sleep(for: .milliseconds(510))
        guard let yard = director.field, let map = director.activeMap else { fatalError("No game window geometry") }
        print("AppKit map", map.window, "boxes", map.boxes)
        let available = map.boxes.filter { $0.width > 200 && $0.maxY < yard.limits.maxY - 40 }
        // Derive row height from the two rendered siblings. Font size and
        // macOS control styles can change the actual height.
        let rows = available.filter { rect in
            (30...88).contains(rect.height)
                && map.boxes.contains {
                    abs(rect.minX - $0.minX) < 1 && abs(rect.width - $0.width) < 1 && abs(rect.height - $0.height) < 1
                        && abs(abs(rect.maxY - $0.maxY) - rect.height) < 8
                }
        }
        guard let box = rows.min(by: { $0.maxY < $1.maxY }) else { fatalError("No visible goal rows") }
        let aim = CGPoint(x: box.midX, y: box.maxY - 4)
        handle.mouseDown(with: pointEvent(.leftMouseDown, panel.screenPoint()))
        handle.mouseDragged(with: pointEvent(.leftMouseDragged, aim))
        precondition(panel.tracking && director.grip?.lifted == true)
        precondition(director.grip?.candidate?.frame == box, "No preview")
        panel.displayIfNeeded()
        save("ledge-aim")
        handle.mouseUp(with: pointEvent(.leftMouseUp, aim))
        precondition(!panel.tracking && director.grip == nil)
        _ = director.draw(at: CACurrentMediaTime() + 0.90)
        precondition(director.landing?.frame == box && model.space.position == nil)
        precondition(abs(director.foot.y - box.maxY) < 0.01)
        mask()
        save("seated")
        let old = director.foot, origin = window.frame.origin
        window.setFrameOrigin(.init(x: origin.x + 23, y: origin.y - 16))
        director.follow(force: true)
        precondition(abs(director.foot.x - old.x - 23) < 1 && abs(director.foot.y - old.y + 16) < 1)
        window.setFrameOrigin(origin)
        director.follow(force: true)
        model.space(\.snap, false)
        precondition(director.landing == nil)
        director.press(panel.screenPoint())
        director.carry(aim)
        precondition(director.grip?.candidate == nil)
        director.release(aim)
        if !director.reduced {
            precondition(director.flight != nil && director.foot.y > yard.limits.minY)
        }
        _ = director.draw(at: CACurrentMediaTime() + 1.4)
        precondition(director.landing == nil && model.space.position?.y == 0 && director.foot.y == yard.limits.minY)
        model.space(\.snap, true)
        model.set(\Preferences.reduceMotion, true)
        director.press(panel.screenPoint())
        director.carry(aim)
        director.release(aim)
        precondition(director.settling?.duration == 0 && director.landing?.frame == box)
        _ = director.draw(at: CACurrentMediaTime() + 0.02)
        model.set(\Preferences.showCompanion, false)
        precondition(!panel.isVisible && panel.ignoresMouseEvents && director.grip == nil)
        model.set(\Preferences.showCompanion, true)
        precondition(panel.isVisible && !panel.isKeyWindow)
        print(
            "Verified tap, double-tap, drag, click-through, pin, card docking, following, grounded drop, motion and sound data"
        )
    }
}
#endif
