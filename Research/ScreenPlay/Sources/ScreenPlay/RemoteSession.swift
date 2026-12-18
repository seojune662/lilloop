#if DEBUG
import AppKit
import ApplicationServices
import LoopCore
import PlayKit

/// A short trial against a child process created by this test. Reading content,
/// sending input, and keeping a history are intentionally outside this API.
@MainActor final class RemoteSession {
    private var pid: pid_t?
    private var reader: GeometryReader?
    private var tickets = Tickets()
    private var query: Task<Void, Never>?
    private var deadline = ContinuousClock.now + .seconds(60)
    private var nextCheck = 0.0
    private var checked = 0.0
    private var mark: Mark?
    private var visit: Visit?
    private var invitation = Invitation()
    private var down: (point: CGPoint, when: Double, token: Int?)?
    private var lastDrag = 0.0
    private var lastScroll = 0.0
    private var lastOffer = -100.0
    private var pointer: @MainActor () -> CGPoint = { NSEvent.mouseLocation }
    private var buttonsDown: @MainActor () -> Bool = { NSEvent.pressedMouseButtons != 0 }

    // Replay samples directly into this controller, never into the OS.
    // The only possible target is the temporary child of the same binary.
    init?(fixture child: Process, pointer: @MainActor @escaping () -> CGPoint) {
        guard child.isRunning, child.executableURL == Bundle.main.executableURL,
            child.arguments == ["--fixture"]
        else { return nil }
        pid = child.processIdentifier
        reader = GeometryReader(pid: child.processIdentifier)
        self.pointer = pointer
        buttonsDown = { false }
    }

    func settle() async { await query?.value }

    var expired: Bool { ContinuousClock.now >= deadline }
    var live: Bool { pid != nil }
    var permitted: Bool {
        guard let pid, !expired, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
            AXIsProcessTrusted()
        else { return false }
        return true
    }

    func invalidate() {
        invitation = Invitation()
        _ = tickets.advance()
        query?.cancel()
        query = nil
        mark = nil
        visit = nil
        down = nil
        if let reader { Task { await reader.clear() } }
    }
    func stop() {
        invalidate()
        reader = nil
        deadline = .now
        pid = nil
    }

    func receive(_ type: NSEvent.EventType, at p: CGPoint) {
        guard permitted else { return }
        let now = CACurrentMediaTime()
        guard NSScreen.screens.contains(where: { $0.visibleFrame.contains(p) }) else {
            if type == .leftMouseUp || type == .leftMouseDown { down = nil }
            return
        }
        invitation = Invitation()
        switch type {
        case .leftMouseDown:
            let armed = mark.flatMap { m in
                m.kind.points && m.visible.contains(p) && now - checked < 0.12 ? m.token : nil
            }
            down = (p, now, armed)
            if armed == nil {
                ask(.hit(p, .click), now: now) { [weak self] m in
                    guard let self, self.down?.when == now else { return }
                    self.down?.token = m.token
                }
            }
        case .leftMouseUp:
            defer { down = nil }
            // Require two hits on the same object. A view that appeared as
            // a consequence of the click cannot be its intended target.
            guard let down, let token = down.token, p.distance(to: down.point) < 6, now - down.when < 0.8 else {
                return
            }
            ask(.hit(p, .click), now: now) { [weak self] m in
                guard token == m.token, m.visible.contains(down.point) else { self?.visit = nil; return }
                self?.offer(m.kind == .thumb || m.kind == .slider ? .slide : .click, m, point: p)
            }
        case .leftMouseDragged:
            guard let down, now - lastDrag > 0.031, query == nil, p.distance(to: down.point) >= 4 else { return }
            lastDrag = now
            if let mark, [.thumb, .slider, .window].contains(mark.kind), mark.token == down.token {
                ask(.follow(mark.token), now: now) { [weak self] m in
                    self?.offer(m.kind == .window ? .move : .slide, m, point: p)
                }
            } else if down.token == nil {
                ask(.hit(p, .move), now: now) { [weak self] m in
                    guard self?.down?.when == down.when else { return }
                    self?.down?.token = m.token
                    self?.offer(.move, m, point: p)
                }
            }
        case .scrollWheel:
            guard now - lastScroll > 0.045, query == nil else { return }
            lastScroll = now
            if let m = mark, visit?.action == .scroll, m.kind == .row, m.clip.contains(p), m.visible.maxY == m.rect.maxY
            {
                ask(.follow(m.token), now: now) { [weak self] next in self?.offer(.scroll, next, point: p) }
            } else {
                ask(.hit(p, .scroll), now: now) { [weak self] m in self?.offer(.scroll, m, point: p) }
            }
        default: break
        }
    }

    private func ask(_ request: GeometryReader.Request, now: Double, then: @escaping (Mark) -> Void) {
        guard permitted, let reader, let y = NSScreen.screens.first?.frame.maxY else { return }
        query?.cancel()
        let ticket = tickets.advance()
        query = Task { [weak self] in
            let result = await reader.measure(request, space: DesktopSpace(primaryTop: y))
            guard !Task.isCancelled, let self else { return }
            self.query = nil
            let received = CACurrentMediaTime()
            guard self.permitted, self.tickets.valid(ticket, started: now, now: received),
                let result, y == NSScreen.screens.first?.frame.maxY
            else {
                self.mark = nil
                self.visit = nil
                return
            }
            self.checked = received
            self.nextCheck = received + 0.09
            self.mark = result
            then(result)
        }
    }

    private func offer(_ action: Action, _ target: Mark, point: CGPoint) {
        let now = CACurrentMediaTime()
        if let visit, visit.action == action, visit.active(target, at: now),
            [.slide, .scroll, .move].contains(action), target.kind != .slider
        {
            self.visit?.extend(to: now)
        } else {
            let input = target.kind == .thumb ? target.rect.middle : point
            visit = Visit(action, mark: target, at: input, time: now)
        }
        lastOffer = now
    }

    func frame(at now: Double, stage: Stage, reduced: Bool) -> (Scene, CGRect)? {
        guard permitted else { return nil }
        if let down, now - down.when > 4, !buttonsDown() { self.down = nil }
        let p = pointer()
        let busy = down != nil || buttonsDown() || now - lastScroll < 0.36
        if let gesture = invitation.sample(p, time: now, busy: busy), query == nil,
            gesture == .wave || now - lastOffer > 4.5
        {
            let action: Action = gesture == .wave ? .wave : .hover
            ask(.hit(p, action), now: now) { [weak self] m in
                guard let self, self.pointer().distance(to: p) < (action == .wave ? 90 : 10) else { return }
                self.offer(action, m, point: p)
            }
        }
        guard let v = visit, let item = mark, v.active(item, at: now) else {
            visit = nil
            if mark != nil && down == nil && query == nil {
                mark = nil
                if let reader { Task { await reader.clear() } }
            }
            return nil
        }
        if v.action == .hover && !busy && !item.visible.insetBy(dx: -8, dy: -8).contains(p) {
            visit = nil
            return nil
        }
        if query == nil && now >= nextCheck && !busy {
            ask(.follow(v.token), now: now) { _ in }
        } else if query == nil && busy && now - checked > 0.13 {
            ask(.follow(v.token), now: now) { _ in }
        }
        let contact = v.point(on: item)
        guard now - checked < 0.22,
            let screen = NSScreen.screens.first(where: { $0.visibleFrame.contains(contact) })?.visibleFrame,
            let scene = Scene.frame(
                v, mark: item, now: now, screen: screen, size: item.kind.points ? 92 : 74,
                stage: stage, reduced: reduced, inside: 4)
        else { return nil }
        return (scene, screen)
    }
}

#endif
