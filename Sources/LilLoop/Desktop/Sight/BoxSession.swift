import AppKit
import LoopCore
@preconcurrency import ScreenCaptureKit

/// The screen recording grant allows the automatic reader to follow windows
/// without opening a picker. The optional single-window path never broadens
/// a selection. Keep a small set of geometry maps, not frames or text.
@available(macOS 15.2, *)
@MainActor final class BoxSession {
    private typealias Box = WindowStack.Box
    private struct Target {
        let box: Box
        let exposure: WindowExposure
        var id: CGWindowID { box.number }
        var pane: Pane { Pane(number: id, source: box.owner, frame: box.frame) }
    }

    private weak var director: Director?
    private var selected: SCContentFilter?
    private var samples = [CGWindowID: ScreenSample]()
    private var maps = [CGWindowID: Landmarks]()
    private var retry = [CGWindowID: Double]()
    private var requested: CGWindowID?
    private var worker: Task<Void, Never>?
    private var preview: Task<Void, Never>?
    private var reading: CGWindowID?
    private var sequence = 0
    private var nextSurvey = 0.0
    private var lastCheck = -100.0
    private var allowed = false
    private var lastFocus: CGWindowID?
    private var cursor: CGPoint?
    private var staleFocus: CGWindowID?
    /// How the last survey read windows; a change starts over.
    private var reader: PlatformReader?
    /// Apps already asked to build their accessibility tree.
    private var woken = Set<pid_t>()
    private var patient = false
    #if DEBUG
    private var testNumber: CGWindowID?
    var simulateDeniedAccess = false
    var showingPreview: Bool {
        NSApp.windows.contains { $0.isVisible && $0.ignoresMouseEvents && $0.contentView is ElementOverlay }
    }
    private(set) var reads = 0
    private(set) var lastError: String?
    var count: Int { maps.values.reduce(0) { $0 + $1.count } }
    var cached: [CGWindowID: Landmarks] { maps }
    #endif

    init(_ director: Director) {
        self.director = director
        director.imagePlatforms = { [weak self] order, window, held in
            self?.current(order, focus: window, carrying: held) ?? [:]
        }
        director.pollPlatforms = { [weak self] in self?.poll() }
        director.waitingForBoxes = { [weak self] in self?.waiting ?? false }
        director.forgetBoxes = { [weak self] in self?.forgetGrip() }
        director.stopPlatforms = { [weak self] in self?.stop() }
    }

    private var waiting: Bool {
        guard let requested else { return false }
        return (maps[requested] == nil || staleFocus == requested) && retry[requested] == nil
            && (selected != nil || allowed)
    }
    /// 사용자 결정(2026-12-20): automatic reading asks each app through
    /// Accessibility unless 화면 기록 was chosen. A window picked in the
    /// system's sharing picker is always captured.
    private var asksApps: Bool { selected == nil && director?.model.privacy.reader != .screen }
    private func cancelRead() {
        sequence &+= 1
        worker?.cancel()
        worker = nil
        reading = nil
    }
    private func reset() {
        cancelRead()
        samples.removeAll(); maps.removeAll(); retry.removeAll()
        staleFocus = nil
        requested = nil; lastFocus = nil; nextSurvey = 0; cursor = nil
        director?.model.detectedWindows = 0
        director?.model.detectedElements = 0
    }
    private func forgetGrip() {
        requested = nil
        // Landing on the desktop must not discard all the other windows.
        if selected != nil { reset() }
    }

    func reveal() {
        preview?.cancel()
        poll(force: true)
        preview = Task { @MainActor [weak self] in
            let overlay = ElementOverlay()
            defer { overlay.dismiss() }
            for _ in 0..<20 {
                guard let self, let d = self.director, !Task.isCancelled, let yard = d.field,
                    d.model.hasBoxes, !d.model.privacy.paused, !d.model.needsRecording,
                    d.model.prefs.showCompanion, d.options.usesPlatforms, d.model.setup == nil
                else { return }
                let order = d.visibleWindows()
                if let number = self.selected?.includedWindows.first?.windowID {
                    _ = self.current(order, focus: order.first { $0.number == number }, carrying: false)
                } else {
                    self.poll()
                }
                let world = WindowStack.combine(
                    order, own: d.model.ownMap?(), access: d.accessByWindow, visual: self.maps)
                overlay.show(world, in: yard.visible)
                try? await Task.sleep(for: .milliseconds(160))
            }
        }
    }

    func stop() {
        preview?.cancel()
        preview = nil
        reset()
        lastCheck = -100; allowed = false
        if selected != nil {
            selected = nil
            SCContentSharingPicker.shared.isActive = false
        }
        director?.model.linkedWindow = false
        director?.model.boxStatus = nil
        director?.model.needsRecording = false
    }

    func connect(_ selection: SCContentFilter) {
        guard let d = director, d.options.usesPlatforms, !d.model.privacy.paused,
            selection.style == .window, selection.includedWindows.count == 1,
            let window = selection.includedWindows.first, let app = window.owningApplication,
            permits(app.processID, number: window.windowID, policy: d.model.privacy)
        else { stop(); return }
        reset()
        selected = selection
        d.model.linkedWindow = true
        d.model.boxStatus = "선택한 창에서 글줄과 버튼 위에 놓을 수 있습니다."
    }

    #if DEBUG
    func attachOwnWindow(_ filter: SCContentFilter) {
        guard filter.includedWindows.count == 1, let window = filter.includedWindows.first,
            window.owningApplication?.processID == getpid()
        else { return }
        testNumber = window.windowID
        connect(filter)
    }
    func waitForSample() async { await worker?.value }
    #endif

    private func permits(_ owner: pid_t, number: CGWindowID, policy: Monitoring) -> Bool {
        guard !policy.paused else { return false }
        #if DEBUG
        if owner == getpid() && testNumber == number { return true }
        #endif
        return owner != getpid() && WindowStack.allowed(owner, policy: policy)
    }
    private func authorized(_ box: Box) -> Bool {
        guard let d = director, d.field != nil, d.model.setup == nil, d.model.prefs.showCompanion,
            d.options.usesPlatforms, box.usable, box.frame.width >= 100, box.frame.height >= 90,
            permits(box.owner, number: box.number, policy: d.model.privacy)
        else { return false }
        if let selected {
            guard let window = selected.includedWindows.first else { return false }
            return window.windowID == box.number && window.owningApplication?.processID == box.owner
        }
        return d.model.privacy.automaticPlatforms == true
    }

    /// Called by the app's existing one-second pulse, even when the
    /// character isn't being dragged. Never request permission from a timer.
    func poll(force: Bool = false) {
        guard selected == nil else { return }
        guard let d = director, d.model.privacy.automaticPlatforms == true,
            d.windows.enabled, d.options.usesPlatforms, d.field != nil, !d.model.privacy.paused,
            d.model.setup == nil, d.model.prefs.showCompanion
        else {
            if !samples.isEmpty || worker != nil || allowed { stop() }
            return
        }
        if force { nextSurvey = 0; lastCheck = -100 }
        let order = d.visibleWindows()
        let pointer = d.grip?.pointer ?? d.pendingDrop?.0
        let focus =
            pointer.flatMap { WindowStack.under($0, in: order) }
            ?? order.first(where: { $0.number == d.landing?.number && d.landing?.isWindow == false })
        _ = current(order, focus: focus, carrying: pointer != nil)
    }

    private func permission(_ now: Double) -> Bool {
        if selected != nil { return true }
        if now - lastCheck >= 1 {
            lastCheck = now
            allowed = asksApps ? AXIsProcessTrusted() : CGPreflightScreenCaptureAccess()
            #if DEBUG
            if simulateDeniedAccess { allowed = false }
            #endif
            if director?.model.needsRecording == allowed { director?.model.needsRecording = !allowed }
            if !allowed {
                if !maps.isEmpty || worker != nil { reset() }
                let message =
                    asksApps
                    ? "손쉬운 사용에서 LIL LOOP을 허용하세요. 이미 켜져 있다면 목록에서 지우고 다시 추가하세요."
                    : "화면 기록에서 LIL LOOP을 허용하세요. 이미 켜져 있다면 현재 앱을 다시 추가하세요."
                if director?.model.boxStatus != message { director?.model.boxStatus = message }
            }
        }
        return allowed
    }

    private func current(_ order: [Box], focus box: Box?, carrying: Bool) -> [CGWindowID: Landmarks] {
        guard let d = director, let yard = d.field, !d.model.privacy.paused,
            d.model.prefs.showCompanion, d.model.setup == nil, d.options.usesPlatforms,
            selected != nil || d.model.privacy.automaticPlatforms == true
        else { if !samples.isEmpty || worker != nil { reset() }; return [:] }
        let now = CACurrentMediaTime()
        let mode = d.model.privacy.reader
        if mode != reader {
            // Footholds found one way are not mixed with the other's.
            if reader != nil { reset(); lastCheck = -100 }
            reader = mode
        }
        guard permission(now) else { return [:] }
        var focus = box.flatMap { authorized($0) ? $0.number : nil }
        // Keep the one window selected by the user in view while an
        // autonomous companion is between ledges. Authorization and the
        // same exposure / occlusion filters still apply on every survey.
        if !carrying, d.free != nil, let selection = selected?.includedWindows.first {
            focus = order.first { $0.number == selection.windowID && authorized($0) }?.number
        }
        if selected != nil && focus == nil {
            if carrying || (d.flight == nil && d.panel.life.toss == nil && d.landing?.isWindow != false) {
                if !samples.isEmpty || worker != nil { reset() }
                return [:]
            }
            return maps
        }
        requested = carrying ? focus : nil
        let fastRelease = carrying && d.grip == nil && d.pendingDrop == nil
        guard now >= nextSurvey || focus != lastFocus || fastRelease else { return maps }
        lastFocus = focus
        nextSurvey = now + (carrying ? 0.08 : 0.22)
        var targets = [Target]()
        var covers = [CGRect]()
        for candidate in order {
            defer { covers.append(candidate.frame) }
            guard targets.count < 8 || candidate.number == focus,
                candidate.usable, (selected == nil || candidate.number == focus), authorized(candidate),
                let exposure = WindowExposure(frame: candidate.frame, display: yard.visible, covers: covers)
            else { continue }
            targets.append(Target(box: candidate, exposure: exposure))
        }
        if targets.count > 8 { targets.remove(at: 7) }
        let ids = Set(targets.map(\.id))
        if let reading, !ids.contains(reading) { cancelRead() }
        samples = samples.filter { id, s in targets.contains(where: { $0.id == id && s.valid(for: $0.pane) }) }
        maps = samples.mapValues(\.map)
        retry = retry.filter { ids.contains($0.key) && $0.value > now }
        if let requested, !ids.contains(requested) { self.requested = nil }
        staleFocus = targets.first(where: { $0.id == focus && samples[$0.id]?.exposure != $0.exposure })?.id
        publish()
        let location = NSEvent.mouseLocation
        let under = WindowStack.under(location, in: order)?.number
        let moved = cursor.map { hypot($0.x - location.x, $0.y - location.y) > 6 } ?? false
        cursor = location
        // Check elapsed times only. No event monitor, key or typed content.
        let front = targets.first?.id
        let active = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let pending = targets.compactMap { t -> (Int, Double, Target)? in
            guard retry[t.id] == nil else { return nil }
            let held = carrying && focus == t.id
            let seated = d.landing?.number == t.id && d.landing?.isWindow == false
            let first = t.id == front
            guard let s = samples[t.id] else {
                return (held ? 0 : (seated ? 1 : (first || under == t.id ? 2 : 3)), 0, t)
            }
            let touched =
                !carrying
                && ((under == t.id && moved)
                    || ((active == t.box.owner || under == t.id || seated) && WindowVisit.inputDuring(now - s.time)))
            guard s.due(at: now, exposure: t.exposure, held: held, seated: seated, touched: touched, front: first)
            else { return nil }
            return (held ? 0 : (seated ? 1 : (touched ? 4 : 5)), s.time, t)
        }
        if let next = pending.min(by: { ($0.0, $0.1) < ($1.0, $1.1) }) {
            if next.0 == 0 && reading != nil && reading != next.2.id && samples[next.2.id] == nil { cancelRead() }
            if worker == nil { start(next.2) }
        }
        return maps
    }

    private func publish() {
        guard let model = director?.model else { return }
        let count = maps.values.reduce(0) { $0 + $1.count }
        if model.detectedWindows != maps.count { model.detectedWindows = maps.count }
        if model.detectedElements != count { model.detectedElements = count }
        let status: String
        if maps.isEmpty {
            if !retry.isEmpty {
                status =
                    asksApps
                    ? "보이는 창이 버튼과 글 위치를 알려 주지 않습니다."
                    : "화면을 읽을 수 없습니다. 화면 기록 권한을 확인하세요."
            } else {
                status = selected == nil ? "보이는 창을 찾고 있습니다." : "창 하나를 연결했습니다."
            }
        } else {
            let text = maps.values.reduce(0) { n, m in n + m.elements.filter { $0.kind == .text }.count }
            status = "창 \(maps.count)개 · 요소 \(count)개 · 글줄 \(text)개"
        }
        if model.boxStatus != status { model.boxStatus = status }
    }

    private enum Missing: Error {
        case permission, window
        /// The app was asked for its tree just now and has not built it yet.
        case waking
    }
    private func resolve(_ box: Box) async throws -> SCContentFilter {
        if let selected { return selected }
        guard CGPreflightScreenCaptureAccess() else { throw Missing.permission }
        return try await WindowStudy.filter(for: box)
    }

    private func start(_ target: Target) {
        let box = target.box
        let ticket = sequence
        reading = box.number
        worker = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.sequence == ticket {
                    self.worker = nil; self.reading = nil; self.nextSurvey = 0
                    self.publish()
                    if self.selected == nil { self.poll() }
                }
            }
            do {
                let current: CGRect
                let map: Landmarks
                if self.asksApps {
                    guard self.sequence == ticket, self.authorized(box),
                        let bounds = WindowVisit.currentBounds(number: box.number, pid: box.owner),
                        WindowVisit.matches(bounds, box.frame), let top = NSScreen.screens.first?.frame.maxY
                    else { throw Missing.window }
                    current = bounds
                    let wake = self.woken.insert(box.owner).inserted
                    if !self.patient {
                        self.patient = true
                        AccessCensus.bePatient()
                    }
                    #if DEBUG
                    self.reads += 1
                    #endif
                    let (pid, number, exposure) = (box.owner, box.number, target.exposure)
                    map = try await Task.detached(priority: .utility) {
                        try AccessCensus.read(
                            pid: pid, number: number, frame: bounds, exposure: exposure, top: top, wake: wake)
                    }.value
                    if wake && map.count < 2 { throw Missing.waking }
                } else {
                    let filter = try await self.resolve(box)
                    try Task.checkCancellation()
                    guard self.sequence == ticket, self.authorized(box), filter.style == .window,
                        filter.includedWindows.count == 1, let window = filter.includedWindows.first,
                        window.windowID == box.number, window.owningApplication?.processID == box.owner,
                        let bounds = WindowVisit.currentBounds(number: box.number, pid: box.owner),
                        WindowVisit.matches(bounds, box.frame)
                    else { throw Missing.window }
                    current = bounds
                    #if DEBUG
                    self.reads += 1
                    #endif
                    // One capture at the display's resolution, read by the
                    // contrast detector and by the census, then joined.
                    let geometry = try await WindowCensus.scan(filter, rect: current, exposure: target.exposure)
                    map = geometry.landmarks(source: box.owner, number: box.number)
                }
                try Task.checkCancellation()
                guard ticket == self.sequence, self.authorized(box),
                    let actual = WindowVisit.currentBounds(number: box.number, pid: box.owner),
                    abs(actual.width - current.width) <= 1.5, abs(actual.height - current.height) <= 1.5
                else { throw Missing.window }
                self.samples[box.number] = ScreenSample(map: map, exposure: target.exposure, time: CACurrentMediaTime())
                self.maps[box.number] = map
                if self.staleFocus == box.number { self.staleFocus = nil }
                self.retry[box.number] = nil
            } catch {
                guard ticket == self.sequence, !Task.isCancelled else { return }
                #if DEBUG
                self.lastError = String(describing: error)
                #endif
                if case Missing.permission = error {
                    self.lastCheck = -100
                } else if case AccessCensus.Failure.untrusted = error {
                    self.lastCheck = -100
                } else if case Missing.window = error {
                    self.retry[box.number] = CACurrentMediaTime() + 0.24
                } else if case Missing.waking = error {
                    self.retry[box.number] = CACurrentMediaTime() + 1.2
                } else if case AccessCensus.Failure.unlisted = error {
                    // A window its app does not list (a game, a remote
                    // screen) is asked again now and then, not every pass.
                    self.samples.removeValue(forKey: box.number)
                    self.maps.removeValue(forKey: box.number)
                    self.retry[box.number] = CACurrentMediaTime() + 6
                } else {
                    self.samples.removeValue(forKey: box.number)
                    self.maps.removeValue(forKey: box.number)
                    self.retry[box.number] = CACurrentMediaTime() + 1.8
                }
            }
        }
    }
}
