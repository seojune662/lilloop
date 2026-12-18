import AppKit
import LoopCore
import LoopArt

/// The normal desktop panel is used for a visit. Both camera modes borrow
/// the side view, then return to their own position. No user photo is moved.
@MainActor struct WindowVisit {
    let choice: ScreenLayout.Visit
    let started: Double
    let stage: Stage
    let screen: CGRect
    let scale: CGFloat
    let owner: pid_t
    let number: CGWindowID
    let window: CGRect
    static let duration = 5.6
    private(set) var cue = ContactCue()

    mutating func frame(at now: Double, pointer: CGPoint, reduced: Bool) -> CompanionPanel.Frame {
        let age = now - started
        if !reduced {
            cue.sample(inside: choice.focus.rect.insetBy(dx: -5, dy: -5).contains(pointer), age: age)
        }
        return Self.pose(for: choice, stage: stage, age: age, reduced: reduced, cue: cue)
    }

    static func pose(
        for choice: ScreenLayout.Visit, stage: Stage, age: Double, reduced: Bool, cue: ContactCue = ContactCue()
    ) -> CompanionPanel.Frame {
        let contactAge = age - cue.began
        let pointing = choice.contact != nil && (choice.waiting == nil || reduced || contactAge < 1.6 || cue.held)
        var frame = CompanionPanel.Frame(
            picture: pointing ? (stage == .baby ? .feeling(3) : .point(stage.id)) : .portrait(stage.id),
            foot: choice.pivot, height: choice.height, flip: choice.flip)
        frame.figure = PortraitPose(stage, .wall, pointing ? .reach : (choice.contact == nil ? .sit : .still))
        frame.blendPose = !reduced && age > 0.2
        frame.preview = true
        // A brief, thin native accent identifies the physical support and
        // the exact contact point. Never display text, badges or reactions.
        if contactAge < 0.84 {
            frame.rim = choice.support.rect
            frame.target = choice.contact
            frame.phase = reduced ? 0.2 : min(1, contactAge / 0.84)
        }
        if !reduced {
            frame.visibility = Float(max(0, min(1, age / 0.16, (duration - age) / 0.2)))
        }
        return frame
    }

    static func currentBounds(number: CGWindowID, pid: pid_t) -> CGRect? {
        // Fetch only the chosen window number. Ignore names, owners of
        // other windows, document identifiers and application contents.
        guard let info = (CGWindowListCopyWindowInfo(.optionIncludingWindow, number) as? [[String: Any]])?.first,
            info[kCGWindowOwnerPID as String] as? Int32 == pid,
            info[kCGWindowIsOnscreen as String] as? Bool == true,
            let raw = info[kCGWindowBounds as String] as? [String: Any],
            let box = CGRect(dictionaryRepresentation: raw as CFDictionary),
            let top = NSScreen.screens.first?.frame.maxY, box.width >= 100, box.height >= 90
        else { return nil }
        return CGRect(x: box.minX, y: top - box.maxY, width: box.width, height: box.height)
    }

    /// The window server can add or remove a one-point outline as a panel
    /// becomes active. Its center stays put. A translation is a real move.
    static func matches(_ now: CGRect?, _ sampled: CGRect) -> Bool {
        guard let now else { return false }
        return abs(now.midX - sampled.midX) < 0.51 && abs(now.midY - sampled.midY) < 0.51
            && abs(now.width - sampled.width) <= 2 && abs(now.height - sampled.height) <= 2
    }

    static func canShow(over owner: pid_t) -> Bool {
        #if DEBUG
        // The isolated, non-activating test window keeps keyboard focus
        // with the user. All points must still belong to its window ID.
        if owner == getpid() { return true }
        #endif
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        return front == owner || front == getpid()
    }

    func exposed() -> Bool {
        let r = choice.envelope
        var points = [
            choice.pivot, CGPoint(x: choice.pivot.x, y: choice.pivot.y - 3),
            CGPoint(x: r.midX, y: r.midY), CGPoint(x: r.minX + 6, y: r.maxY - 6),
            CGPoint(x: r.maxX - 6, y: r.maxY - 6), CGPoint(x: r.minX + 6, y: r.minY + 5),
            CGPoint(x: r.maxX - 6, y: r.minY + 5),
            choice.contact ?? choice.pivot,
        ]
        if let image = choice.subject?.rect { points.append(CGPoint(x: image.midX, y: image.midY)) }
        return points.allSatisfy { NSWindow.windowNumber(at: $0, belowWindowWithWindowNumber: 0) == Int(number) }
    }
    func valid(at now: Double, pointer: CGPoint) -> Bool {
        let age = now - started
        guard age >= 0, age < Self.duration, Self.canShow(over: owner),
            !choice.envelope.insetBy(dx: -5, dy: -5).contains(pointer),
            Self.matches(Self.currentBounds(number: number, pid: owner), window), exposed()
        else { return false }
        return !Self.inputDuring(age)
    }

    static func inputDuring(_ age: Double) -> Bool {
        // Stop as soon as work resumes. These are elapsed idle times, not a
        // keyboard or mouse event monitor. No key, value or destination.
        for type in [
            CGEventType.scrollWheel, .leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown, .leftMouseDragged,
            .rightMouseDragged,
        ] {
            if CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: type) < age { return true }
        }
        return false
    }
}

@MainActor extension Director {
    func showVisit(_ visit: WindowVisit) {
        guard field != nil, grip == nil, model.setup == nil, !model.privacy.paused, model.prefs.showCompanion else {
            return
        }
        journey = nil
        resting = nil
        settling = nil
        pendingDrop = nil
        landing = nil
        clearPhysics()
        previewStart = nil
        windowVisit = visit
        nextAction = visit.started + WindowVisit.duration + 6
        animate()
    }

    func showScene(at now: Double) -> Double? {
        guard var visit = windowVisit else { return nil }
        let pointer = NSEvent.mouseLocation
        guard model.stage == visit.stage, !model.privacy.paused, grip == nil, visit.valid(at: now, pointer: pointer)
        else {
            windowVisit = nil
            return nil
        }
        panel.photo = nil
        let yard = Playground(visible: visit.screen, height: visit.choice.height, view: .wall)
        let age = now - visit.started
        let frame = visit.frame(at: now, pointer: pointer, reduced: reduced)
        windowVisit = visit
        panel.present(frame, in: yard, scale: visit.scale)
        return age - visit.cue.began < 0.85 || age > WindowVisit.duration - 0.25 ? 1 / 30.0 : 1 / 16.0
    }
}
