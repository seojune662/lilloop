import AppKit
import ApplicationServices
import LoopCore

/// Geometry and site classification are separately authorized. These bounded,
/// cancellable queries have no API that can write to another app.
private enum AXReader {
    private static func read(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        guard !Task.isCancelled else { return nil }
        AXUIElementSetMessagingTimeout(element, 0.07)
        var item: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &item) == .success ? item : nil
    }

    private static func bounds(_ element: AXUIElement) -> CGRect? {
        guard let p = read(element, kAXPositionAttribute), CFGetTypeID(p) == AXValueGetTypeID(),
            let s = read(element, kAXSizeAttribute), CFGetTypeID(s) == AXValueGetTypeID()
        else { return nil }
        var point = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(p as! AXValue, .cgPoint, &point),
            AXValueGetValue(s as! AXValue, .cgSize, &size),
            point.x.isFinite, point.y.isFinite, size.width.isFinite, size.height.isFinite,
            size.width > 0, size.height > 0
        else { return nil }
        return CGRect(origin: point, size: size)
    }

    private static func children(_ element: AXUIElement) -> [AXUIElement] {
        guard !Task.isCancelled else { return [] }
        var values: CFArray?
        AXUIElementSetMessagingTimeout(element, 0.07)
        guard AXUIElementCopyAttributeValues(element, kAXChildrenAttribute as CFString, 0, 24, &values) == .success
        else { return [] }
        return values as? [AXUIElement] ?? []
    }

    /// Only the resolved category leaves this worker. No address-bar values,
    /// titles, text fields, links or document contents are ever requested.
    static func site(pid: pid_t, rules: [SiteRule]) -> ActivityKind? {
        guard !rules.isEmpty, !Task.isCancelled, AXIsProcessTrusted() else { return nil }
        func classify(_ object: CFTypeRef) -> ActivityKind? {
            if let address = object as? URL { return SiteRule.classify(address, rules: rules) }
            if let string = object as? String, let address = URL(string: string) {
                return SiteRule.classify(address, rules: rules)
            }
            return nil
        }
        let deadline = ProcessInfo.processInfo.systemUptime + 0.22
        let app = AXUIElementCreateApplication(pid)
        guard let focus = read(app, kAXFocusedWindowAttribute),
            CFGetTypeID(focus) == AXUIElementGetTypeID()
        else { return nil }
        let window = focus as! AXUIElement
        if let address = read(window, kAXDocumentAttribute), address is URL || (address as? String)?.isEmpty == false {
            return classify(address)
        }
        // Some browsers expose only the web area's URL. Move upwards from
        // focus, never into page content or the children of a web area.
        guard let start = read(app, kAXFocusedUIElementAttribute),
            CFGetTypeID(start) == AXUIElementGetTypeID()
        else { return nil }
        var cursor = start as! AXUIElement
        var foundWebArea: AXUIElement?
        for _ in 0..<20 {
            if Task.isCancelled || ProcessInfo.processInfo.systemUptime > deadline { return nil }
            if CFEqual(cursor, window) {
                guard let foundWebArea, let address = read(foundWebArea, kAXURLAttribute) else { return nil }
                return classify(address)
            }
            if read(cursor, kAXRoleAttribute) as? String == "AXWebArea" { foundWebArea = cursor }
            guard let parent = read(cursor, kAXParentAttribute),
                CFGetTypeID(parent) == AXUIElementGetTypeID()
            else { return nil }
            cursor = parent as! AXUIElement
        }
        return nil
    }

    /// One window the window server shows, in AX's top-left coordinates.
    struct Target: Sendable {
        let number: UInt32
        let frame: CGRect
    }
    /// Where the character is held or seated, for one bounded hit test.
    enum Aim: Sendable {
        case screen(CGPoint)
        case inside(UInt32, CGPoint)
    }

    /// Pair the app's own windows with the visible ones by frame, then read
    /// each pair. A minimized or unlisted window is never opened, and no
    /// window is asked for its title.
    static func survey(pid: pid_t, targets: [Target], aim: Aim?) -> [Landmarks] {
        guard !targets.isEmpty, !Task.isCancelled, AXIsProcessTrusted() else { return [] }
        let app = AXUIElementCreateApplication(pid)
        var listed: CFArray?
        AXUIElementSetMessagingTimeout(app, 0.07)
        guard AXUIElementCopyAttributeValues(app, kAXWindowsAttribute as CFString, 0, 24, &listed) == .success,
            let windows = listed as? [AXUIElement]
        else { return [] }
        let limit = ProcessInfo.processInfo.systemUptime + 0.3
        var open = targets
        var pairs = [(UInt32, AXUIElement, CGRect)]()
        for window in windows {
            guard !open.isEmpty, !Task.isCancelled, ProcessInfo.processInfo.systemUptime < limit else { break }
            guard let frame = bounds(window),
                let index = open.firstIndex(where: {
                    abs($0.frame.minX - frame.minX) < 3 && abs($0.frame.minY - frame.minY) < 3
                        && abs($0.frame.width - frame.width) < 4 && abs($0.frame.height - frame.height) < 4
                }),
                read(window, kAXMinimizedAttribute) as? Bool != true
            else { continue }
            pairs.append((open.remove(at: index).number, window, frame))
        }
        var held: UInt32?
        if case .screen(let point)? = aim { held = targets.first { $0.frame.contains(point) }?.number }
        var maps = [Landmarks]()
        for target in targets {
            guard !Task.isCancelled, let (number, window, frame) = pairs.first(where: { $0.0 == target.number })
            else { continue }
            var point: CGPoint?
            switch aim {
            case .screen(let p)? where held == number: point = p
            case .inside(number, let p)?: point = CGPoint(x: frame.minX + p.x, y: frame.minY + p.y)
            default: break
            }
            if let map = inspect(window, of: app, pid: pid, number: number, frame: frame, aim: point) {
                maps.append(map)
            }
        }
        return maps
    }

    /// Another window of the same app can lie over the point. Its elements
    /// say nothing about what is under the character in this window.
    private static func belongs(_ element: AXUIElement?, to window: AXUIElement) -> Bool {
        guard let element else { return false }
        if CFEqual(element, window) { return true }
        guard let owner = read(element, kAXWindowAttribute), CFGetTypeID(owner) == AXUIElementGetTypeID()
        else { return true }
        return CFEqual(owner, window)
    }

    private static func inspect(
        _ window: AXUIElement, of app: AXUIElement, pid: pid_t, number: UInt32, frame: CGRect, aim: CGPoint?
    ) -> Landmarks? {
        guard !Task.isCancelled else { return nil }
        let deadline = ProcessInfo.processInfo.systemUptime + 0.25
        var boxes = [CGRect]()
        var blocked = [CGRect]()
        let surfaces: Set<String> = [
            kAXTableRole, kAXListRole, kAXOutlineRole, kAXImageRole, kAXRowRole, "AXGrid", "AXCell", "AXSection",
        ]
        // Never request a title, value, selection, document or help text.
        // Role and bounds distinguish real controls from their inner labels.
        var details = [ScreenElement]()
        var uprights = [CGRect]()
        var buttons = [CGRect]()
        let roles: [String: VisibleObject.Kind] = [
            kAXTextFieldRole: .field, kAXTextAreaRole: .field, kAXComboBoxRole: .field, "AXSearchField": .field,
            kAXButtonRole: .button, kAXCheckBoxRole: .button, kAXRadioButtonRole: .button,
            kAXPopUpButtonRole: .button, "AXMenuButton": .button, "AXSwitch": .button,
            "AXTab": .button, "AXDisclosureTriangle": .button, "AXLink": .text,
            kAXStaticTextRole: .text, kAXSliderRole: .slider, "AXProgressIndicator": .slider,
            "AXSplitter": .separator, "AXSeparator": .separator, kAXImageRole: .icon,
        ]
        let controls: Set<String> = [
            kAXMenuRole, kAXMenuItemRole, kAXScrollBarRole, "AXSecureTextField", kAXToolbarRole,
        ]
        let forbidden: Set<String> = [
            kAXCloseButtonSubrole, kAXMinimizeButtonSubrole, kAXZoomButtonSubrole,
            kAXFullScreenButtonSubrole, "AXSecureTextField",
        ]
        func record(_ node: AXUIElement, _ role: String) {
            guard let rect = bounds(node), rect.intersects(frame) else { return }
            if roles[role] == .separator && rect.height > rect.width {
                if uprights.count < 96 { uprights.append(rect.intersection(frame)) }
                return
            }
            if role != kAXImageRole, blocked.count < 128, !blocked.contains(rect) {
                blocked.append(rect.intersection(frame))
            }
            guard let kind = roles[role], frame.insetBy(dx: -1, dy: -1).contains(rect),
                rect.width < frame.width * 0.98 || rect.height < frame.height * 0.50
            else { return }
            if kind == .button || kind == .field {
                if let subrole = read(node, kAXSubroleAttribute) as? String, forbidden.contains(subrole) { return }
            }
            if role == kAXButtonRole && buttons.count < 24 && !buttons.contains(rect) { buttons.append(rect) }
            if role == kAXImageRole && rect.width >= 45 && rect.height >= 18 {
                consider(rect, role)
                return
            }
            let detail = ScreenElement(kind, rect)
            if detail.usable && !details.contains(detail) && details.count < 128 { details.append(detail) }
        }
        func consider(_ rect: CGRect, _ role: String) {
            guard surfaces.contains(role), rect.width >= 45, rect.height >= 18,
                frame.insetBy(dx: -1, dy: -1).contains(rect), !boxes.contains(rect), boxes.count < 32,
                rect.width < frame.width * 0.97 || rect.height < frame.height * 0.83
            else { return }
            boxes.append(rect)
        }
        // A hit test is scoped to the opted-in process. Only roles and bounds
        // of a short chain of parents under the held character are requested.
        if let point = aim, frame.contains(point) {
            var element: AXUIElement?
            AXUIElementSetMessagingTimeout(app, 0.06)
            if AXUIElementCopyElementAtPosition(app, Float(point.x), Float(point.y), &element) == .success,
                belongs(element, to: window)
            {
                var local = [(CGRect, String)]()
                for _ in 0..<15 {
                    guard let node = element, !Task.isCancelled, ProcessInfo.processInfo.systemUptime < deadline else {
                        break
                    }
                    var owner: pid_t = 0
                    guard AXUIElementGetPid(node, &owner) == .success, owner == pid else { break }
                    if CFEqual(node, window) {
                        for (rect, role) in local { consider(rect, role) }
                        break
                    }
                    guard let role = read(node, kAXRoleAttribute) as? String else { break }
                    if roles[role] != nil || controls.contains(role) {
                        record(node, role)
                        if role != kAXStaticTextRole && role != kAXImageRole { break }
                    } else if surfaces.contains(role), let rect = bounds(node) {
                        local.append((rect, role))
                    }
                    guard let parent = read(node, kAXParentAttribute), CFGetTypeID(parent) == AXUIElementGetTypeID()
                    else { break }
                    element = (parent as! AXUIElement)
                }
            }
        }
        var pending = children(window).map { ($0, 1) }
        var checked = 0
        let containers: Set<String> = [
            kAXGroupRole, kAXToolbarRole, kAXSplitGroupRole, kAXScrollAreaRole,
            kAXTabGroupRole, kAXRadioGroupRole, "AXWebArea", "AXSection", "AXHeading",
            kAXListRole, kAXTableRole, kAXRowRole, "AXCell", "AXGrid",
        ]
        while !pending.isEmpty, !Task.isCancelled, checked < 112,
            ProcessInfo.processInfo.systemUptime < deadline
        {
            let (element, depth) = pending.removeFirst()
            checked += 1
            guard let role = read(element, kAXRoleAttribute) as? String else { continue }
            if roles[role] != nil || controls.contains(role) {
                record(element, role)
            } else if surfaces.contains(role), let rect = bounds(element) {
                consider(rect, role)
            }
            if depth < 8 && containers.contains(role) && pending.count < 120 {
                pending += children(element).map { ($0, depth + 1) }
            }
        }
        return Task.isCancelled
            ? nil
            : Landmarks(
                window: frame, buttons: buttons, boxes: boxes, blocked: blocked, source: pid, number: number,
                elements: details, uprights: uprights)
    }
}

@MainActor
final class ActivityObserver {
    private let model: Model
    private var meter = ActivityMeter()
    private var probe: Task<[Landmarks], Never>?
    private var probeIsAimed = false
    private var classification: Task<ActivityKind?, Never>?
    private var siteTicket = 0
    private var request = 0
    private var foreground: pid_t?
    private var atlas = AccessAtlas()
    private let watch = AccessWatch()
    private var wake: Task<Void, Never>?
    private var wakeAt = Double.infinity
    private var lastLook = 0.0
    private var lastAim = -1.0
    private var suspended = false
    private var activation: NSObjectProtocol?
    /// What was read inside permitted windows, frontmost first.
    var onLandmarks: (([Landmarks]) -> Void)?
    /// The window server's list for the character's display, front to back.
    var windows: (() -> [WindowStack.Box])?
    #if DEBUG
    private(set) var reads = 0
    func listening(to pid: pid_t) -> Bool { watch.listening(to: pid) }
    #endif

    init(model: Model) {
        self.model = model
        model.onPermissionChanged = { [weak self] in self?.reset() }
        model.requestTrust = { [weak self] in self?.askForTrust() }
        model.refreshTrust = { [weak self] in self?.checkTrust() }
        model.probeAt = { [weak self] p in self?.requestPlacement(at: p) }
        watch.onChange = { [weak self] pid, moved in self?.changed(pid, moved: moved) }
        // Bringing an app forward reorders the stack without moving a window.
        activation = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.wantsGeometry, self.model.trusted, !self.suspended else { return }
                self.kick(after: 0.2)
            }
        }
    }

    /// Called only by the user-facing permission button after explanation.
    private func askForTrust() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        model.trusted = AXIsProcessTrustedWithOptions(options)
        if !model.trusted,
            let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        {
            NSWorkspace.shared.open(url)
        }
    }

    func checkTrust() {
        let trust = AXIsProcessTrusted()
        if model.trusted != trust {
            model.trusted = trust
            if !trust { reset() }
        }
    }

    func suspend(_ value: Bool) {
        suspended = value
        reset()
    }

    func preferencesChanged() {
        if model.setup != nil {
            reset()
        } else if !wantsGeometry {
            clearGeometry()
        }
    }

    func reset() {
        resetMeter()
        clearGeometry()
    }

    /// Time accounting follows the app in front. Window geometry does not.
    private func resetMeter() {
        classification?.cancel()
        classification = nil
        siteTicket += 1
        meter.reset()
        foreground = nil
        model.privacyStatus = ""
    }

    private func clearGeometry() {
        probe?.cancel()
        probe = nil
        probeIsAimed = false
        request += 1
        wake?.cancel()
        wake = nil
        wakeAt = .infinity
        lastLook = 0
        atlas = AccessAtlas()
        watch.follow([])
        model.hasLandmarks = false
        onLandmarks?([])
    }

    private var wantsGeometry: Bool {
        model.privacy.wantsGeometry && model.prefs.showCompanion && model.space.usesPlatforms
    }

    func poll() {
        let policy = model.privacy
        guard model.setup == nil, !suspended, !policy.paused else { return }
        if wantsGeometry || (Feature.journal && policy.wantsSites) { checkTrust() }
        look()
        // The record has no page while the journal is put away, so nothing
        // is added to it either.
        guard Feature.journal, policy.wantsAppTime || (policy.wantsSites && model.trusted) else {
            if foreground != nil { resetMeter() }
            return
        }

        // No enumeration of running apps. Unrecognized IDs are discarded immediately.
        guard let app = NSWorkspace.shared.frontmostApplication,
            app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
            let id = app.bundleIdentifier,
            let p = policy.permission(for: id, trusted: model.trusted, visible: false)
        else {
            if foreground != nil { resetMeter() }
            return
        }
        if app.processIdentifier != foreground {
            resetMeter()
            foreground = app.processIdentifier
        }
        let time = ProcessInfo.processInfo.systemUptime
        if p.category != nil || !p.sites.isEmpty {
            // Only elapsed seconds, never a key code, text or a cursor position.
            let idle =
                p.includeIdle
                ? 0
                : [
                    CGEventType.keyDown, .mouseMoved, .leftMouseDown, .rightMouseDown, .scrollWheel,
                    .leftMouseDragged,
                ].map {
                    CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0)
                }.min() ?? .infinity
            if !p.sites.isEmpty {
                if p.accepts(idleSeconds: idle) {
                    matchSite(p, pid: app.processIdentifier, time: time, idle: idle)
                } else {
                    meter.reset()
                    model.privacyStatus = "입력 대기 중"
                }
            } else {
                if let sample = meter.observe(p, day: Day(Date()), uptime: time, idleSeconds: idle) {
                    model.recordSample(sample)
                }
                model.privacyStatus =
                    p.accepts(idleSeconds: idle) ? "\(p.name) · \(p.category?.title ?? "")" : "입력 대기 중"
            }
        } else {
            meter.reset()
            model.privacyStatus = ""
        }
    }

    // MARK: Windows of permitted apps

    private var uptime: Double { ProcessInfo.processInfo.systemUptime }

    /// The player allowed positions for this exact app, and it still runs.
    private func permits(_ pid: pid_t) -> Bool {
        guard pid != ProcessInfo.processInfo.processIdentifier,
            let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated,
            let id = app.bundleIdentifier
        else { return false }
        return model.privacy.permission(for: id, trusted: true, visible: true)?.geometry == true
    }

    private func pane(_ box: WindowStack.Box) -> Pane {
        Pane(number: box.number, source: box.owner, frame: box.frame)
    }

    /// Front to back, without windows that another one hides entirely.
    /// Decided again on every pass, so a revoked or quit app drops out.
    private func readable(_ boxes: [WindowStack.Box]) -> [Pane] {
        var allowed = [pid_t: Bool]()
        var covers = [CGRect]()
        var result = [Pane]()
        for box in boxes {
            defer { covers.append(box.frame) }
            guard box.usable, !covers.contains(where: { $0.contains(box.frame) }) else { continue }
            if allowed[box.owner] == nil { allowed[box.owner] = permits(box.owner) }
            guard allowed[box.owner] == true else { continue }
            result.append(pane(box))
            if result.count == 8 { break }
        }
        return result
    }

    /// One pass: follow the window list, then start at most one read. It
    /// runs on the one-second pulse, after a window notification settles
    /// and when a read finishes. With nothing due, no other app is asked.
    private func look() {
        guard model.setup == nil, !suspended, wantsGeometry, model.trusted,
            let top = NSScreen.screens.first?.frame.maxY
        else {
            if probe != nil || wake != nil || !atlas.isEmpty || !watch.isEmpty || model.hasLandmarks {
                clearGeometry()
            }
            return
        }
        let now = uptime
        let boxes = windows?() ?? []
        let targets = readable(boxes)
        watch.follow(Set(targets.map(\.source)))
        atlas.sync(boxes.map(pane), now: now)
        noticeInput(since: lastLook, now: now, boxes: boxes, targets: targets)
        lastLook = now
        let seat = model.attachment?()
        if let number = seat?.number { atlas.hasten(number, within: AccessAtlas.seated, now: now) }
        let maps = atlas.maps(for: targets)
        if model.hasLandmarks == maps.isEmpty { model.hasLandmarks = !maps.isEmpty }
        onLandmarks?(maps)
        guard probe == nil else { return }
        if let job = atlas.next(targets, now: now) {
            var aim: AXReader.Aim?
            if let seat, !seat.isWindow, let number = seat.number, job.panes.contains(where: { $0.number == number }) {
                // Just under the rim the character sits on, from the window's top-left corner.
                aim = .inside(
                    number,
                    CGPoint(
                        x: seat.foot.x - seat.window.minX,
                        y: seat.window.maxY - seat.frame.maxY + min(8, seat.frame.height / 2)))
            }
            start(job, aim: aim, top: top, now: now)
        } else if let time = atlas.soonest(targets, now: now), time - now < 1 {
            kick(after: time - now)
        }
    }

    /// Only how long ago the last event of each kind was. A scroll can
    /// reach a window behind the front one, so it counts for the window
    /// under the pointer; typing and clicks count for the app in front.
    private func noticeInput(since last: Double, now: Double, boxes: [WindowStack.Box], targets: [Pane]) {
        let span = now - last
        guard last > 0, span > 0, span < 5 else { return }
        func recent(_ type: CGEventType) -> Bool {
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: type) <= span
        }
        if recent(.scrollWheel), let under = WindowStack.under(NSEvent.mouseLocation, in: boxes) {
            atlas.touch(under.number, now: now)
        }
        if [CGEventType.keyDown, .leftMouseDown, .rightMouseDown, .leftMouseDragged].contains(where: recent),
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier,
            let active = targets.first(where: { $0.source == front })
        {
            atlas.touch(active.number, now: now)
        }
    }

    private func changed(_ pid: pid_t, moved: Bool) {
        guard wantsGeometry, model.trusted, !suspended else { return }
        // A move keeps the layout, so the remembered rectangles ride along
        // and one read after the drag is enough.
        let settle = moved ? 0.4 : 0.25
        atlas.note(pid, now: uptime, settle: settle)
        kick(after: settle + 0.02)
    }

    private func kick(after delay: Double) {
        let pause = max(0.02, delay)
        let time = uptime + pause
        guard wake == nil || time < wakeAt - 0.01 else { return }
        wake?.cancel()
        wakeAt = time
        wake = Task { [weak self] in
            try? await Task.sleep(for: .seconds(pause))
            guard let self, !Task.isCancelled else { return }
            self.wake = nil
            self.wakeAt = .infinity
            self.look()
        }
    }

    /// The hand is over a window. Read that one now, ahead of a regular pass.
    private func requestPlacement(at point: CGPoint) {
        let time = uptime
        guard time - lastAim > 0.14, !(probe != nil && probeIsAimed), model.setup == nil, !suspended,
            wantsGeometry, model.space.snap, model.space.draggable, model.trusted, AXIsProcessTrusted(),
            let top = NSScreen.screens.first?.frame.maxY
        else { return }
        let boxes = windows?() ?? []
        guard let box = WindowStack.under(point, in: boxes), permits(box.owner) else { return }
        if probe != nil {
            probe?.cancel()
            probe = nil
            request += 1
        }
        // Picked up after a pause: it can now be dropped on any window.
        if time - lastAim > 1 { atlas.expedite(readable(boxes), now: time) }
        lastAim = time
        start(
            AccessAtlas.Job(source: box.owner, panes: [pane(box)]),
            aim: .screen(CGPoint(x: point.x, y: top - point.y)), top: top, now: time, aimed: true)
    }

    private func start(_ job: AccessAtlas.Job, aim: AXReader.Aim?, top: CGFloat, now: Double, aimed: Bool = false) {
        atlas.begin(job, now: now, paced: !aimed)
        let pid = job.source
        let ticket = request
        let targets = job.panes.map {
            AXReader.Target(
                number: $0.number,
                frame: CGRect(x: $0.frame.minX, y: top - $0.frame.maxY, width: $0.frame.width, height: $0.frame.height))
        }
        let worker = Task.detached(priority: .utility) { AXReader.survey(pid: pid, targets: targets, aim: aim) }
        probe = worker
        probeIsAimed = aimed
        #if DEBUG
        reads += 1
        #endif
        Task { [weak self] in
            let raw = await worker.value
            guard let self, ticket == self.request else { return }
            self.probe = nil
            self.probeIsAimed = false
            // A permission can be withdrawn while the other app answers.
            guard self.wantsGeometry, self.model.setup == nil, !self.suspended, AXIsProcessTrusted() else {
                self.clearGeometry()
                return
            }
            if self.permits(pid), NSScreen.screens.first?.frame.maxY == top {
                self.atlas.store(raw.map { $0.inAppKit(primaryTop: top) }, for: job, now: self.uptime)
            }
            self.look()
        }
    }

    private func matchSite(_ permission: Permission, pid: pid_t, time: Double, idle: Double) {
        guard classification == nil else { return }
        let ticket = siteTicket
        let day = Day(Date())
        let worker = Task.detached(priority: .utility) { AXReader.site(pid: pid, rules: permission.sites) }
        classification = worker
        Task { [weak self] in
            let kind = await worker.value
            guard let self, ticket == self.siteTicket else { return }
            self.classification = nil
            guard !self.suspended, self.model.privacy.wantsSites, AXIsProcessTrusted(),
                NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                self.model.privacy.permission(for: permission.id, trusted: true, visible: false)?.sites
                    == permission.sites,
                let result = permission.matched(kind)
            else {
                self.meter.reset()
                self.model.privacyStatus = ""
                return
            }
            if let sample = self.meter.observe(result, day: day, uptime: time, idleSeconds: idle) {
                self.model.recordSample(sample)
            }
            self.model.privacyStatus = "\(result.name) · \(kind?.title ?? "")"
        }
    }
}
