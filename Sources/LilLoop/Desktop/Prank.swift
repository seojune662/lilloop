import AppKit
import ApplicationServices
import LoopCore
@preconcurrency import ScreenCaptureKit

// 사용자 결정(2026-12-18): 장난 모드. 캐릭터가 옆에 있는 스크롤 막대를 잡고 끌면 실제로
// 스크롤된다. 치명적이지 않은 것만 고른다: 누르기, 선택, 입력, 값 바꾸기는 하지 않는다.
//
// This is the only file in the app that changes anything in another app,
// and the one thing it changes is how far something is scrolled. There are
// two ways, and both are addressed to one scroll bar of one window:
//
//  1. An app that reports its scroll bars through Accessibility is told the
//     bar's new position. Nothing else about the app is written or asked.
//  2. An app that does not (Electron, Chrome, web pages) has its knob found
//     in a picture of the window, by shape, and is handed scroll steps for
//     that window at the place of that knob. If the knob then does not
//     move the way it was pulled, it was not a scroll bar: the pull stops
//     and that place is left alone.
//
// Neither way presses, selects, types or moves the pointer.

/// One scroll bar of another app's window, found through Accessibility.
/// Rectangles are in Accessibility's coordinates: the origin is the top
/// left of the main display and y grows downwards.
private struct FoundBar: @unchecked Sendable {
    let bar: AXUIElement
    let upright: Bool
    let knob: CGRect
    let track: CGRect
}

private enum BarReader {
    private static func read(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        guard !Task.isCancelled else { return nil }
        AXUIElementSetMessagingTimeout(element, 0.06)
        var item: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &item) == .success ? item : nil
    }

    private static func frame(_ element: AXUIElement) -> CGRect? {
        guard let p = read(element, kAXPositionAttribute), CFGetTypeID(p) == AXValueGetTypeID(),
            let s = read(element, kAXSizeAttribute), CFGetTypeID(s) == AXValueGetTypeID()
        else { return nil }
        var point = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(p as! AXValue, .cgPoint, &point), AXValueGetValue(s as! AXValue, .cgSize, &size),
            point.x.isFinite, point.y.isFinite, size.width.isFinite, size.height.isFinite
        else { return nil }
        return CGRect(origin: point, size: size)
    }

    private static func element(_ value: CFTypeRef?) -> AXUIElement? {
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    /// The knob and where it can go. Roles and frames only.
    private static func measure(_ bar: AXUIElement, upright: Bool, inside window: CGRect) -> FoundBar? {
        var settable: DarwinBoolean = false
        guard read(bar, kAXRoleAttribute) as? String == kAXScrollBarRole,
            read(bar, kAXEnabledAttribute) as? Bool != false,
            AXUIElementIsAttributeSettable(bar, kAXValueAttribute as CFString, &settable) == .success,
            settable.boolValue, let whole = frame(bar), window.insetBy(dx: -2, dy: -2).contains(whole)
        else { return nil }
        var parts: CFArray?
        AXUIElementSetMessagingTimeout(bar, 0.06)
        guard AXUIElementCopyAttributeValues(bar, kAXChildrenAttribute as CFString, 0, 8, &parts) == .success,
            let children = parts as? [AXUIElement]
        else { return nil }
        var knob: CGRect?
        var track = CGRect.null
        for child in children {
            guard let role = read(child, kAXRoleAttribute) as? String, let rect = frame(child) else { continue }
            if role == kAXValueIndicatorRole {
                knob = rect
                track = track.union(rect)
            } else if let part = read(child, kAXSubroleAttribute) as? String,
                part == kAXIncrementPageSubrole as String || part == kAXDecrementPageSubrole as String,
                rect.width > 0 || rect.height > 0
            {
                // The empty parts of the track on either side of the knob.
                track = track.union(rect)
            }
        }
        guard let knob, knob.width > 0, knob.height > 0, !track.isNull, whole.insetBy(dx: -2, dy: -2).contains(knob)
        else { return nil }
        return FoundBar(bar: bar, upright: upright, knob: knob, track: track)
    }

    /// The scroll bars of whatever scrolls under each point. A short walk
    /// up from one hit test per point, inside one process.
    static func bars(pid: pid_t, window: CGRect, points: [CGPoint]) -> [FoundBar] {
        guard AXIsProcessTrusted(), !Task.isCancelled else { return [] }
        let app = AXUIElementCreateApplication(pid)
        let deadline = ProcessInfo.processInfo.systemUptime + 0.3
        var areas = [AXUIElement]()
        var found = [FoundBar]()
        for point in points where window.contains(point) {
            var hit: AXUIElement?
            AXUIElementSetMessagingTimeout(app, 0.06)
            guard AXUIElementCopyElementAtPosition(app, Float(point.x), Float(point.y), &hit) == .success else {
                continue
            }
            var node = hit
            for _ in 0..<14 {
                guard let current = node, !Task.isCancelled, ProcessInfo.processInfo.systemUptime < deadline else {
                    break
                }
                var owner: pid_t = 0
                guard AXUIElementGetPid(current, &owner) == .success, owner == pid,
                    let role = read(current, kAXRoleAttribute) as? String
                else { break }
                if role == kAXScrollAreaRole {
                    guard !areas.contains(where: { CFEqual($0, current) }) else { break }
                    areas.append(current)
                    if let bar = element(read(current, kAXVerticalScrollBarAttribute)),
                        let one = measure(bar, upright: true, inside: window)
                    {
                        found.append(one)
                    }
                    if let bar = element(read(current, kAXHorizontalScrollBarAttribute)),
                        let one = measure(bar, upright: false, inside: window)
                    {
                        found.append(one)
                    }
                    break
                }
                if role == kAXWindowRole || role == kAXApplicationRole { break }
                node = element(read(current, kAXParentAttribute))
            }
        }
        return found
    }

    /// Whether the app says the thing at a point is a control whose value a
    /// scroll step could change, or anything else that is not a page. An
    /// app that cannot answer is not refused here; the shape and what the
    /// knob does when pulled decide.
    static func refuses(pid: pid_t, at point: CGPoint) -> Bool {
        guard AXIsProcessTrusted() else { return true }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.06)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(app, Float(point.x), Float(point.y), &hit) == .success else {
            return false
        }
        let controls: Set<String> = [
            kAXSliderRole, kAXIncrementorRole, "AXLevelIndicator", kAXProgressIndicatorRole, kAXPopUpButtonRole,
            kAXComboBoxRole, "AXDateField", "AXTimeField", kAXColorWellRole, kAXSplitterRole, kAXTextFieldRole,
            kAXMenuRole, kAXMenuItemRole, kAXMenuBarRole, kAXMenuBarItemRole, kAXButtonRole, kAXCheckBoxRole,
            kAXRadioButtonRole, kAXRulerRole, kAXHandleRole, "AXSecureTextField", "AXTab", kAXMenuButtonRole,
            kAXDisclosureTriangleRole, "AXSwitch", "AXStepper", kAXDockItemRole,
        ]
        var node = hit
        for _ in 0..<2 {
            guard let current = node, let role = read(current, kAXRoleAttribute) as? String else { break }
            if controls.contains(role) { return true }
            node = element(read(current, kAXParentAttribute))
        }
        return false
    }

    /// Way 1: how far a bar is scrolled.
    static func scroll(_ bar: FoundBar, to value: Double) {
        AXUIElementSetMessagingTimeout(bar.bar, 0.1)
        AXUIElementSetAttributeValue(bar.bar, kAXValueAttribute as CFString, NSNumber(value: min(1, max(0, value))))
    }
}

/// Way 2: a scroll step handed to one window of one process, at one place
/// in it. It does not pass through the pointer: the pointer stays where it
/// is, and no other window or app receives anything. The two things macOS
/// needs for that (which window, and where in it) have no public name, so
/// when either is missing this way is simply not used.
private enum Wheel {
    private typealias Place = @convention(c) (CGEvent, CGPoint) -> Void
    private static let place: Place? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGEventSetWindowLocation") else { return nil }
        return unsafeBitCast(symbol, to: Place.self)
    }()
    private static let windowField = CGEventField(rawValue: 51)

    enum Phase: Int64 { case began = 1, changed = 2, ended = 4 }

    static var available: Bool { place != nil && windowField != nil && CGPreflightPostEventAccess() }

    /// `point` is on the screen and `local` in the window, both from the
    /// top left. Positive `up` shows what is above; positive `left` what
    /// is to the left. In page points.
    static func post(
        to pid: pid_t, window: CGWindowID, at point: CGPoint, local: CGPoint, up: Int32, left: Int32, phase: Phase
    ) {
        guard let place, let windowField,
            let event = CGEvent(
                scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: up, wheel2: left, wheel3: 0)
        else { return }
        event.location = point
        // Never with a modifier the player happens to hold: that would zoom.
        event.flags = []
        event.setIntegerValueField(windowField, value: Int64(window))
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        event.setIntegerValueField(.scrollWheelEventScrollPhase, value: phase.rawValue)
        place(event, local)
        event.postToPid(pid)
    }
}

/// The knobs the character can get at, and the pull on the one it holds.
/// Everything here is forgotten when the play session ends.
@MainActor final class Prank {
    private enum Drive {
        case bar(FoundBar)
        case wheel
    }
    /// Where a bar is in its window. The same bar keeps its name while
    /// its window moves.
    private struct Key: Hashable {
        let window: CGWindowID
        let upright: Bool
        let x: Int
        let y: Int
    }
    /// A knob as the character sees it, in desktop points, with what it
    /// takes to move the real one.
    private struct Scroller {
        var handle: Handle
        let drive: Drive
        let window: CGWindowID
        let pid: pid_t
        let key: Key
        var seen: Double
        /// Page points to a point of knob travel. Only for way 2.
        var gain: CGFloat = 1
    }
    private struct Hold {
        let handle: Int
        let grip: Int
        /// Where the knob was when the hand closed on it.
        let start: CGFloat
        /// The same, moved by what a picture has shown since.
        var from: CGFloat
        /// How far the hand has asked the knob to go, in all.
        var rolled: CGFloat = 0
        /// Page points not sent yet, less than one.
        var owed: CGFloat = 0
        var rolling = false
        /// Where on the desktop the steps are addressed.
        var target = CGPoint.zero
        var began: Double
        var misses = 0
        var failed = false
    }
    private var scrollers = [Int: Scroller]()
    private var names = [Key: Int]()
    private var lastName = 0
    private var search: Task<Void, Never>?
    private var searched = -Double.infinity
    private var ticket = 0
    private var hold: Hold?
    private var sending = false
    private var waiting: (bar: FoundBar, value: Double)?
    private var trustChecked = -Double.infinity
    private var chromium = [pid_t: Bool]()
    /// When each window was last looked at in a picture.
    private var pictured = [CGWindowID: Double]()
    /// Places that turned out not to be scroll bars, and until when.
    private var duds = [Key: Double]()
    private var filters = [CGWindowID: (filter: SCContentFilter, at: Double)]()
    private var measuring: Task<Void, Never>?
    private var measureID = 0
    private var measured = -Double.infinity
    #if DEBUG
    private(set) var searches = 0
    private(set) var writes = 0
    private(set) var pictures = 0
    private(set) var steps = 0
    private(set) var refused = 0
    var kinds: [String] { scrollers.values.map { if case .wheel = $0.drive { "wheel" } else { "bar" } } }
    var gains: [CGFloat] { scrollers.values.map(\.gain) }
    var dudCount: Int { duds.count }
    #endif

    func forget(_ director: Director? = nil) {
        release(director)
        ticket += 1
        search?.cancel()
        search = nil
        measuring?.cancel()
        measuring = nil
        measureID += 1
        scrollers = [:]
        names = [:]
        waiting = nil
        filters = [:]
        pictured = [:]
    }

    /// The player's own hands come first: while they scroll, drag or type
    /// in the app in front, nothing is offered to the character.
    private func playerIsBusy(in pid: pid_t?) -> Bool {
        func since(_ type: CGEventType) -> Double {
            CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: type)
        }
        if NSEvent.pressedMouseButtons != 0 || since(.scrollWheel) < 1.5 { return true }
        if let pid, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid, since(.keyDown) < 4 { return true }
        return false
    }

    /// What makes the hand let go of a knob it already holds.
    private func playerTakesOver(in pid: pid_t) -> Bool {
        func since(_ type: CGEventType) -> Double {
            CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: type)
        }
        if NSEvent.pressedMouseButtons != 0 || since(.scrollWheel) < 0.6 { return true }
        // Typing into the app whose page is being pulled.
        return NSWorkspace.shared.frontmostApplication?.processIdentifier == pid && since(.keyDown) < 0.6
    }

    /// Electron and Chrome report no scroll bars, and asking them wakes a
    /// part of them that costs their user speed. They are never asked.
    private func isChromium(_ pid: pid_t) -> Bool {
        if let known = chromium[pid] { return known }
        var answer = false
        if let folder = NSRunningApplication(processIdentifier: pid)?.bundleURL?
            .appendingPathComponent("Contents/Frameworks").path,
            let inside = try? FileManager.default.contentsOfDirectory(atPath: folder)
        {
            answer = inside.contains { $0.hasSuffix(" Framework.framework") }
        }
        if chromium.count > 64 { chromium.removeAll() }
        chromium[pid] = answer
        return answer
    }

    /// What the character may take hold of just now. Starts a new look
    /// round the body when the last one is old.
    func handles(for director: Director, at time: Double) -> [Handle] {
        let model = director.model
        guard model.space.meddles, !model.privacy.paused, model.setup == nil, let yard = director.field,
            !WindowStack.screenLocked
        else {
            if !scrollers.isEmpty || search != nil || hold != nil { forget(director) }
            return []
        }
        if time - trustChecked > 2 {
            trustChecked = time
            model.refreshTrust?()
        }
        guard model.trusted else {
            if !scrollers.isEmpty || search != nil || hold != nil { forget(director) }
            return []
        }
        // A knob that was not seen again has gone, or is covered.
        for (name, scroller) in scrollers where hold?.handle != name {
            var life = 2.6
            if case .wheel = scroller.drive { life = 4.5 }
            if time - scroller.seen > life { scrollers[name] = nil }
        }
        if search == nil, hold == nil, time - searched > 0.8 { look(for: director, in: yard, at: time) }
        // Let go at once when the player scrolls, presses the mouse or
        // types there. What it does not hold yet waits until their hands
        // are still.
        return scrollers.values.compactMap { scroller in
            if hold?.handle == scroller.handle.id {
                return hold?.failed == true || playerTakesOver(in: scroller.pid) ? nil : scroller.handle
            }
            return playerIsBusy(in: scroller.pid) ? nil : scroller.handle
        }
    }

    private func name(for key: Key) -> Int {
        if let known = names[key] { return known }
        lastName += 1
        names[key] = lastName
        return lastName
    }

    private func look(for director: Director, in yard: Playground, at time: Double) {
        guard let top = NSScreen.screens.first?.frame.maxY else { return }
        searched = time
        let policy = director.model.privacy
        let boxes = director.visibleWindows()
        let foot = director.foot, h = yard.height
        // Beside the body, on both sides, where a hand could get to.
        let spots = [0, -0.55, 0.55, -1.2, 1.2].map { CGPoint(x: foot.x + $0 * h, y: foot.y + 0.45 * h) }
        var targets = [(box: WindowStack.Box, points: [CGPoint])]()
        for spot in spots {
            // Only the window that is really seen at that place.
            guard let index = boxes.firstIndex(where: { $0.frame.contains(spot) }) else { continue }
            let box = boxes[index]
            guard box.usable, box.owner != getpid(), WindowStack.allowed(box.owner, policy: policy) else { continue }
            let point = CGPoint(x: spot.x, y: top - spot.y)
            if let known = targets.firstIndex(where: { $0.box.number == box.number }) {
                targets[known].points.append(point)
            } else if targets.count < 2 {
                targets.append((box, [point]))
            }
        }
        guard !targets.isEmpty else { return }
        let now = ticket
        #if DEBUG
        searches += 1
        #endif
        let asked = targets.filter { !isChromium($0.box.owner) }.map { target in
            (
                pid: target.box.owner, number: target.box.number, points: target.points,
                window: CGRect(
                    x: target.box.frame.minX, y: top - target.box.frame.maxY, width: target.box.frame.width,
                    height: target.box.frame.height)
            )
        }
        // Pictures only for a player who lets the app look at windows, and
        // only with a way to scroll what is found in them. Reading windows
        // through Accessibility (the default) takes no pictures here either.
        let sight =
            director.model.privacy.automaticPlatforms == true && director.model.privacy.reader == .screen
            && CGPreflightScreenCaptureAccess() && Wheel.available
        let boxesToPicture = targets.map(\.box)
        let worker = Task.detached(priority: .utility) {
            asked.map { job in (job.number, job.pid, BarReader.bars(pid: job.pid, window: job.window, points: job.points)) }
        }
        search = Task { [weak self, weak director] in
            let results = await worker.value
            guard let self, now == self.ticket else { return }
            defer { if now == self.ticket { self.search = nil } }
            guard let director, director.model.space.meddles, director.model.trusted,
                NSScreen.screens.first?.frame.maxY == top
            else { return }
            var reported = Set<CGWindowID>()
            let order = director.visibleWindows()
            let seen = CACurrentMediaTime()
            for (number, pid, bars) in results {
                guard let place = order.firstIndex(where: { $0.number == number && $0.owner == pid }) else { continue }
                let window = order[place].frame
                for bar in bars {
                    func flip(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: top - r.maxY, width: r.width, height: r.height) }
                    let knob = flip(bar.knob), track = flip(bar.track)
                    reported.insert(number)
                    // Never one that another window lies over.
                    guard !order[..<place].contains(where: { $0.frame.intersects(track) }) else { continue }
                    let key = Key(
                        window: number, upright: bar.upright, x: Int((track.minX - window.minX).rounded()),
                        y: Int((window.maxY - track.maxY).rounded()))
                    let name = self.name(for: key)
                    var handle = Handle(id: name, axis: bar.upright ? .vertical : .horizontal, knob: knob, track: track)
                    // While it is held the knob is where the hand has put
                    // it. The app catches up a frame or two later.
                    if self.hold?.handle == name, let known = self.scrollers[name] { handle.knob = known.handle.knob }
                    guard handle.usable else {
                        if self.hold?.handle != name { self.scrollers[name] = nil }
                        continue
                    }
                    self.scrollers[name] = Scroller(
                        handle: handle, drive: .bar(bar), window: number, pid: pid, key: key, seen: seen)
                }
            }
            guard sight, #available(macOS 15.2, *) else { return }
            for box in boxesToPicture where !reported.contains(box.number) {
                guard now == self.ticket, self.hold == nil, seen - (self.pictured[box.number] ?? -100) > 1.5 else { continue }
                self.pictured[box.number] = seen
                await self.study(box, for: director, ticket: now)
            }
        }
    }

    // MARK: Way 2: knobs in a picture

    @available(macOS 15.2, *)
    private func filter(for box: WindowStack.Box) async throws -> SCContentFilter {
        let now = CACurrentMediaTime()
        if let known = filters[box.number], now - known.at < 20 { return known.filter }
        let made = try await PrankSight.filter(for: box)
        if filters.count > 8 { filters.removeAll() }
        filters[box.number] = (made, now)
        return made
    }

    /// One picture of the window the character is in, read for knobs near it.
    @available(macOS 15.2, *)
    private func study(_ box: WindowStack.Box, for director: Director, ticket now: Int) async {
        guard let yard = director.field, let top = NSScreen.screens.first?.frame.maxY else { return }
        let frame = box.frame, foot = director.foot, h = yard.height
        // In the picture: points from the window's top-left corner.
        let upright = CGRect(
            x: foot.x - 3 * h - frame.minX, y: frame.maxY - (foot.y + 1.0 * h), width: 6 * h, height: 0.95 * h)
        let picture: Bitmap
        do {
            let filter = try await filter(for: box)
            guard now == ticket, WindowVisit.matches(WindowVisit.currentBounds(number: box.number, pid: box.owner), frame)
            else { return }
            picture = try await PrankSight.picture(filter, size: frame.size)
        } catch {
            filters[box.number] = nil
            return
        }
        #if DEBUG
        pictures += 1
        #endif
        let pid = box.owner, asks = !isChromium(pid)
        let origin = CGPoint(x: frame.minX, y: top - frame.maxY)
        let found = await Task.detached(priority: .utility) { () -> ([Thumb], Int) in
            // Upright ones only. Drawn lying down, a meter or a slider is
            // too much like a knob, and there is nobody to ask which it is.
            let thumbs = ThumbFinder.find(.vertical, in: picture, near: upright)
            guard asks else { return (thumbs, 0) }
            // An app that can say what is there is asked, so that a
            // slider is never taken for a knob.
            let kept = thumbs.filter {
                !BarReader.refuses(pid: pid, at: CGPoint(x: origin.x + $0.knob.midX, y: origin.y + $0.knob.midY))
            }
            return (kept, thumbs.count - kept.count)
        }.value
        guard now == ticket, hold == nil, director.model.space.meddles,
            let place = director.visibleWindows().firstIndex(where: { $0.number == box.number && $0.owner == pid }),
            WindowVisit.matches(director.visibleWindows()[place].frame, frame)
        else { return }
        #if DEBUG
        refused += found.1
        #endif
        let order = director.visibleWindows()
        let seen = CACurrentMediaTime()
        duds = duds.filter { $0.value > seen }
        for thumb in found.0 {
            func desktop(_ r: CGRect) -> CGRect {
                CGRect(x: frame.minX + r.minX, y: frame.maxY - r.maxY, width: r.width, height: r.height)
            }
            let knob = desktop(thumb.knob), track = desktop(thumb.track)
            guard !order[..<place].contains(where: { $0.frame.intersects(track) }) else { continue }
            let key = Key(
                window: box.number, upright: thumb.axis == .vertical, x: Int(thumb.track.minX.rounded()),
                y: Int(thumb.track.minY.rounded()))
            guard duds[key] == nil else { continue }
            let name = name(for: key)
            let handle = Handle(id: name, axis: thumb.axis, knob: knob, track: track)
            guard handle.usable else {
                scrollers[name] = nil
                continue
            }
            var scroller = Scroller(handle: handle, drive: .wheel, window: box.number, pid: pid, key: key, seen: seen)
            // The knob is as much of its lane as the window is of the page.
            let length = thumb.axis == .vertical ? track.height : track.width
            scroller.gain = scrollers[name]?.gain ?? min(60, max(1, length / max(1, handle.length)))
            scrollers[name] = scroller
        }
    }

    private enum Seen {
        /// The knob's place along its axis, on the desktop.
        case at(CGFloat)
        case nowhere
        /// No picture could be taken, or the window has moved.
        case unknown
    }

    /// Where the real knob is, from a picture of its lane alone.
    @available(macOS 15.2, *)
    private func find(_ scroller: Scroller, for director: Director) async -> Seen {
        guard
            let box = director.visibleWindows().first(where: { $0.number == scroller.window && $0.owner == scroller.pid })
        else { return .unknown }
        let handle = scroller.handle, frame = box.frame
        let knob = handle.knob, track = handle.track
        // The lane with room on the near side and, on the far side, the
        // edge the finder wants to see.
        let strip =
            handle.axis == .vertical
            ? CGRect(x: knob.minX - 7, y: track.minY - 6, width: knob.width + 24, height: track.height + 12)
            : CGRect(x: track.minX - 6, y: knob.minY - 17, width: track.width + 12, height: knob.height + 24)
        let part = CGRect(
            x: strip.minX - frame.minX, y: frame.maxY - strip.maxY, width: strip.width, height: strip.height
        ).intersection(CGRect(origin: .zero, size: frame.size))
        let found: [Thumb]
        do {
            let filter = try await filter(for: box)
            let picture = try await PrankSight.picture(filter, size: frame.size, part: part)
            #if DEBUG
            pictures += 1
            #endif
            let whole = CGRect(x: 0, y: 0, width: part.width, height: part.height)
            found = await Task.detached(priority: .userInitiated) {
                ThumbFinder.find(handle.axis, in: picture, near: whole)
            }.value
        } catch {
            filters[box.number] = nil
            return .unknown
        }
        guard WindowVisit.matches(WindowVisit.currentBounds(number: box.number, pid: box.owner), frame) else {
            return .unknown
        }
        // Back to the desktop: the strip's corner in the window, the
        // window's on the desktop.
        let places = found.map { thumb -> CGRect in
            CGRect(
                x: frame.minX + part.minX + thumb.knob.minX, y: frame.maxY - part.minY - thumb.knob.maxY,
                width: thumb.knob.width, height: thumb.knob.height)
        }
        let across = handle.axis == .vertical ? knob.midX : knob.midY
        guard let real = places.first(where: { abs((handle.axis == .vertical ? $0.midX : $0.midY) - across) < 3 }) else {
            return .nowhere
        }
        return .at(handle.axis == .vertical ? real.minY : real.minX)
    }

    /// A knob that was asked to go `rolled` points and went `went`: it
    /// did not come along.
    private static func balked(_ went: CGFloat, of rolled: CGFloat) -> Bool {
        abs(rolled) >= 6 && went * (rolled < 0 ? -1 : 1) < 0.2 * abs(rolled)
    }

    /// While it is held: the knob in the hand is kept where the real one is.
    @available(macOS 15.2, *)
    private func watch(_ name: Int, for director: Director) {
        let now = CACurrentMediaTime()
        guard measuring == nil, now - measured > 0.09, let grip = hold, !grip.failed, let scroller = scrollers[name]
        else { return }
        measured = now
        measureID += 1
        let rolled = grip.rolled, modelled = scroller.handle.place, number = grip.grip, id = measureID
        measuring = Task { [weak self, weak director] in
            guard let self else { return }
            defer { if self.measureID == id { self.measuring = nil } }
            guard let director else { return }
            let seen = await self.find(scroller, for: director)
            guard var grip = self.hold, grip.grip == number, grip.handle == name, var scroller = self.scrollers[name]
            else { return }
            let late = CACurrentMediaTime() - grip.began > 0.35
            switch seen {
            case .unknown:
                return
            case .nowhere:
                // It is not there any more, or never was a knob.
                grip.misses += 1
                if grip.misses >= 3, late { self.fail(&grip, &scroller, at: nil, director) }
            case .at(let place):
                grip.misses = 0
                let went = place - grip.start
                if late, Self.balked(went, of: rolled) {
                    // It was pulled and did not come. Not a scroll bar, or
                    // one at its end.
                    self.fail(&grip, &scroller, at: place, director)
                    break
                }
                // The picture shows the knob as it was somewhere between
                // asking for it and getting it. Only a long pull says
                // anything about how far a step takes it.
                let asked = (rolled + grip.rolled) / 2
                if abs(asked) >= 14, abs(went) >= 6, went * asked > 0 {
                    let ratio = min(1.6, max(0.62, asked / went))
                    scroller.gain = min(150, max(0.5, scroller.gain * pow(ratio, 0.4)))
                }
                // The hand is drawn where the knob really is.
                let off = place - modelled
                if abs(off) > 0.5 {
                    scroller.handle = scroller.handle.moved(by: off)
                    grip.from += off
                }
            }
            self.hold = grip
            self.scrollers[name] = scroller
        }
    }

    /// After the hand has let go: where the knob really ended up. One
    /// that was pulled and stayed put was not a scroll bar, whoever let go.
    @available(macOS 15.2, *)
    private func settle(_ grip: Hold, for director: Director) {
        let name = grip.handle, now = ticket
        Task { [weak self, weak director] in
            // What was sent last has been drawn by then.
            try? await Task.sleep(for: .milliseconds(140))
            guard let self, let director, now == self.ticket, self.hold?.handle != name, let model = self.scrollers[name]
            else { return }
            let seen = await self.find(model, for: director)
            guard now == self.ticket, self.hold?.handle != name, var scroller = self.scrollers[name] else { return }
            switch seen {
            case .unknown:
                break
            case .nowhere:
                self.scrollers[name] = nil
            case .at(let place):
                if Self.balked(place - grip.start, of: grip.rolled) {
                    self.duds[scroller.key] = CACurrentMediaTime() + 120
                    self.scrollers[name] = nil
                } else {
                    scroller.handle = scroller.handle.moved(by: place - scroller.handle.place)
                    self.scrollers[name] = scroller
                }
            }
        }
    }

    private func fail(_ grip: inout Hold, _ scroller: inout Scroller, at place: CGFloat?, _ director: Director) {
        grip.failed = true
        duds[scroller.key] = CACurrentMediaTime() + 120
        if let place { scroller.handle = scroller.handle.moved(by: place - scroller.handle.place) }
        if grip.rolling {
            post(0, to: scroller, grip: &grip, phase: .ended, director)
            grip.rolling = false
        }
    }

    private func post(_ amount: Int32, to scroller: Scroller, grip: inout Hold, phase: Wheel.Phase, _ director: Director) {
        guard let top = NSScreen.screens.first?.frame.maxY,
            let box = director.visibleWindows().first(where: { $0.number == scroller.window && $0.owner == scroller.pid })
        else {
            grip.failed = true
            return
        }
        let at = grip.target
        // Pulling the knob up shows what is above; to the right, what is
        // to the right.
        let upright = scroller.handle.axis == .vertical
        Wheel.post(
            to: scroller.pid, window: scroller.window, at: CGPoint(x: at.x, y: top - at.y),
            local: CGPoint(x: at.x - box.frame.minX, y: box.frame.maxY - at.y), up: upright ? amount : 0,
            left: upright ? 0 : -amount, phase: phase)
        #if DEBUG
        steps += 1
        #endif
    }

    // MARK: The pull

    /// Lets go of whatever is held.
    private func release(_ director: Director?) {
        guard var grip = hold else { return }
        hold = nil
        if grip.rolling, let director, let scroller = scrollers[grip.handle] {
            post(0, to: scroller, grip: &grip, phase: .ended, director)
        }
        // What turned out not to be a scroll bar is not offered again.
        if grip.failed {
            scrollers[grip.handle] = nil
        } else if let director, grip.rolled != 0, case .wheel? = scrollers[grip.handle]?.drive, #available(macOS 15.2, *) {
            settle(grip, for: director)
        }
    }

    /// Moves the knob the hand holds to where the hand has taken it.
    func apply(_ tug: Tug?, for director: Director) {
        guard let tug, var scroller = scrollers[tug.handle] else {
            release(director)
            return
        }
        if hold?.handle != tug.handle || hold?.grip != tug.grip {
            release(director)
            let knob = scroller.handle.knob
            hold = Hold(
                handle: tug.handle, grip: tug.grip, start: scroller.handle.place, from: scroller.handle.place,
                target: CGPoint(x: knob.midX, y: knob.midY), began: CACurrentMediaTime())
        }
        guard var grip = hold, !grip.failed else { return }
        let before = scroller.handle
        let room = before.room
        let step = min(room.forward, max(-room.back, grip.from + tug.travel - before.place))
        scroller.seen = CACurrentMediaTime()
        if abs(step) > 0.02 {
            scroller.handle = before.moved(by: step)
            grip.rolled += step
            switch scroller.drive {
            case .bar(let bar):
                // An upright bar is at nought with its knob at the top.
                let after = scroller.handle
                let span = after.room.forward + after.room.back
                if span > 0 {
                    send(bar, Double(after.axis == .vertical ? after.room.forward / span : after.room.back / span))
                }
            case .wheel:
                grip.owed += step * scroller.gain
                let whole = max(-400, min(400, grip.owed.rounded(.towardZero)))
                if whole != 0 {
                    grip.owed -= whole
                    post(Int32(whole), to: scroller, grip: &grip, phase: grip.rolling ? .changed : .began, director)
                    grip.rolling = true
                }
            }
        }
        hold = grip
        scrollers[tug.handle] = scroller
        if case .wheel = scroller.drive, #available(macOS 15.2, *) { watch(tug.handle, for: director) }
    }

    /// The newest position wins. One write at a time is on its way to the
    /// other app, off the main thread.
    private func send(_ bar: FoundBar, _ value: Double) {
        guard !sending else {
            waiting = (bar, value)
            return
        }
        sending = true
        #if DEBUG
        writes += 1
        #endif
        Task { [weak self] in
            await Task.detached(priority: .userInitiated) { BarReader.scroll(bar, to: value) }.value
            guard let self else { return }
            self.sending = false
            if let next = self.waiting {
                self.waiting = nil
                self.send(next.bar, next.value)
            }
        }
    }
}

extension Model {
    /// Why the mischief switch does nothing just now. Nil when it works or is off.
    var mischiefNote: String? {
        guard space.meddles else { return nil }
        if !trusted { return "손쉬운 사용 권한이 필요합니다." }
        if privacy.paused { return "화면 인식을 일시 정지한 동안에는 쉽니다." }
        if !roams { return "돌아다니기가 켜져 있을 때만 합니다." }
        if !explores { return "창 위를 돌아다니는 동안에만 합니다." }
        return nil
    }

    /// What is still out of reach while the switch works: scroll bars an
    /// app draws itself are only found in a picture of its window.
    var mischiefSightNote: String? {
        guard space.meddles, trusted else { return nil }
        guard #available(macOS 15.2, *) else {
            return "Chrome이나 Electron 앱처럼 스크롤 막대를 직접 그리는 앱은 macOS 15.2부터 잡습니다."
        }
        if privacy.automaticPlatforms != true || !CGPreflightScreenCaptureAccess() {
            return "Chrome이나 Electron 앱처럼 스크롤 막대를 직접 그리는 앱은 ‘창 안의 글자와 버튼도 밟기’가 켜져 있을 때만 잡습니다."
        }
        return nil
    }
}
