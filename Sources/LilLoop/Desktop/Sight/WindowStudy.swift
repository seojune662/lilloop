import AppKit
import LoopArt
import LoopCore
@preconcurrency import ScreenCaptureKit

/// A deliberate one-window sample. Reuse the existing automatic grant or
/// accept one filter from the system picker if automatic mode is off.
/// No screenshots are written, passed to a CLI or kept for later use.
@available(macOS 15.2, *)
@MainActor final class WindowStudy: NSObject, SCContentSharingPickerObserver {
    private weak var director: Director?
    private var running: Task<Void, Never>?
    private var generation = 0
    private var pickerVisible = false
    private var consulting = false
    private weak var connecting: BoxSession?
    private var picker: SCContentSharingPicker { .shared }
    private let excluded = Array(WindowStack.excluded)
    init(director: Director) { self.director = director }

    /// Pin the exact front window *before* displaying the optional CLI
    /// choice. Never switch apps or fall through an excluded front window.
    func frontWindow() -> WindowStack.Box? {
        guard let d = director, let yard = d.field, d.model.privacy.automaticPlatforms == true,
            d.model.privacy.reader == .screen,
            !d.model.privacy.paused, d.model.prefs.showCompanion, d.model.setup == nil,
            CGPreflightScreenCaptureAccess()
        else { return nil }
        let active = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let order = d.windows.read(
            in: yard.visible, policy: d.model.privacy, ignoring: d.panel.windowNumber, force: true)
        guard
            let index = order.firstIndex(where: {
                $0.owner != getpid() && $0.frame.width >= 100 && $0.frame.height >= 90
            })
        else { return nil }
        let target = order[index]
        guard target.usable, active == target.owner || active == getpid(),
            WindowStack.allowed(target.owner, policy: d.model.privacy),
            WindowExposure(frame: target.frame, display: yard.visible, covers: order[..<index].map(\.frame)) != nil
        else { return nil }
        return target
    }

    func presentFront(_ target: WindowStack.Box, useCLI: Bool) {
        stop()
        let ticket = generation
        director?.model.lastWindowStudy = nil
        director?.model.windowStudyStatus = "현재 창 확인 중"
        running = Task { [weak self] in
            guard let self, let director = self.director else { return }
            do {
                guard self.frontWindow()?.number == target.number else { throw Failure.changed }
                let filter = try await Self.filter(for: target)
                guard self.generation == ticket, !Task.isCancelled else { return }
                guard self.frontWindow()?.number == target.number, let window = filter.includedWindows.first,
                    let app = window.owningApplication, app.processID == target.owner
                else { throw Failure.changed }
                self.analyze(
                    filter, window: window, app: app, director: director,
                    selector: useCLI ? CodexSceneSelector() : nil)
            } catch {
                guard self.generation == ticket, !Task.isCancelled else { return }
                self.finish("현재 창이 바뀌었거나 화면을 읽을 수 없습니다.")
            }
        }
    }

    /// Ask for one matching owner and number. Retain no titles or catalog
    /// of applications between samples.
    static func filter(for target: WindowStack.Box) async throws -> SCContentFilter {
        let windows = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true).windows
        try Task.checkCancellation()
        guard
            let window = windows.first(where: {
                $0.isOnScreen && $0.windowID == target.number && $0.owningApplication?.processID == target.owner
            })
        else { throw Failure.changed }
        return SCContentFilter(desktopIndependentWindow: window)
    }

    func present(useCLI: Bool, connecting: BoxSession? = nil) {
        stop()
        guard let director, director.model.setup == nil, director.model.prefs.showCompanion,
            !director.model.privacy.paused, director.field != nil
        else { return }
        self.connecting = connecting
        consulting = useCLI
        var config = SCContentSharingPickerConfiguration()
        config.allowedPickerModes = [.singleWindow]
        config.allowsChangingSelectedContent = false
        let disabled = director.model.privacy.rules.filter { $0.excluded }.map { $0.id }
        config.excludedBundleIDs = Array(
            Set(excluded + disabled + [Bundle.main.bundleIdentifier ?? "studio.lilloop.companion"]))
        picker.defaultConfiguration = config
        picker.add(self)
        picker.isActive = true
        pickerVisible = true
        director.model.lastWindowStudy = nil
        director.model.windowStudyStatus = "창 선택 중"
        picker.present(using: .window)
    }

    func stop() {
        generation &+= 1
        running?.cancel()
        running = nil
        connecting = nil
        if pickerVisible {
            picker.remove(self)
            picker.isActive = director?.model.linkedWindow == true
            pickerVisible = false
        }
        director?.model.windowStudyStatus = nil
        director?.windowVisit = nil
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        Task { @MainActor [weak self] in
            guard let self, self.pickerVisible else { return }
            self.stop()
        }
    }
    nonisolated func contentSharingPickerStartDidFailWithError(_ error: any Error) {
        Task { @MainActor [weak self] in
            guard let self, self.pickerVisible else { return }
            self.finish("창 선택기를 열 수 없습니다.")
        }
    }
    nonisolated func contentSharingPicker(
        _ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for stream: SCStream?
    ) {
        Task { @MainActor [weak self] in self?.selected(filter) }
    }

    private func finish(_ message: String?) {
        stop()
        director?.model.lastWindowStudy = message
    }

    static func scan(_ filter: SCContentFilter, rect: CGRect, platforms: Bool = false, exposure: WindowExposure? = nil)
        async throws -> ScreenLayout
    {
        let configuration = SCStreamConfiguration()
        configuration.showsCursor = false
        configuration.includeChildWindows = false
        configuration.ignoreShadowsSingleWindow = true
        configuration.capturesAudio = false
        let k = min(1, 1600 / max(rect.width, rect.height))
        configuration.width = Int((rect.width * k).rounded())
        configuration.height = Int((rect.height * k).rounded())
        guard configuration.width >= 60, configuration.height >= 60 else { throw Failure.changed }
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
        try Task.checkCancellation()
        guard image.width == configuration.width, image.height == configuration.height else { throw Failure.changed }
        let detector = Task.detached(priority: .userInitiated) {
            try SurfaceDetector.read(image, bounds: rect, platforms: platforms, exposure: exposure)
        }
        return try await withTaskCancellationHandler {
            try await detector.value
        } onCancel: {
            detector.cancel()
        }
    }

    private func selected(_ filter: SCContentFilter) {
        guard pickerVisible, running == nil else { return }
        guard filter.style == .window, filter.includedWindows.count == 1,
            let window = filter.includedWindows.first, let app = window.owningApplication,
            app.processID != getpid(), !app.bundleIdentifier.isEmpty, !excluded.contains(app.bundleIdentifier),
            let director,
            director.model.privacy.rules.first(where: { $0.id == app.bundleIdentifier })?.excluded != true
        else { finish("이 창은 분석할 수 없습니다."); return }
        if let session = connecting {
            picker.remove(self)
            pickerVisible = false
            stop()
            session.connect(filter)
            if !director.model.linkedWindow { picker.isActive = false }
            return
        }
        analyze(filter, window: window, app: app, director: director, selector: consulting ? CodexSceneSelector() : nil)
    }

    #if DEBUG
    /// Same path after selection, limited to a filter whose sole window is
    /// owned by the test process. Does not activate the system picker.
    func testOwnWindow(_ filter: SCContentFilter, selector: (any SceneSelector)? = nil) async {
        guard filter.style == .window, filter.includedWindows.count == 1,
            let window = filter.includedWindows.first, let app = window.owningApplication,
            app.processID == getpid(), let director, director.model.setup == nil
        else { return }
        stop()
        analyze(filter, window: window, app: app, director: director, selector: selector)
        await running?.value
    }
    #endif

    private func analyze(
        _ filter: SCContentFilter, window: SCWindow, app: SCRunningApplication,
        director: Director, selector: (any SceneSelector)?
    ) {
        let ticket = generation, number = window.windowID, pid = app.processID
        let size = director.height, stage = director.model.stage, look = director.model.look
        let body = ScreenLayout.Body.portrait(stage, look: look)
        director.model.windowStudyStatus = "화면 확인 중"
        running = Task { [weak self, weak director] in
            guard let self, let director else { return }
            do {
                // The picker can return focus to our menu app. The chosen
                // window must still be visible under each proposed contact.
                for _ in 0..<20 {
                    try await Task.sleep(for: .milliseconds(80))
                    guard ticket == self.generation else { return }
                    if WindowVisit.canShow(over: pid) { break }
                }
                guard WindowVisit.canShow(over: pid) else {
                    self.finish("작업 중인 앱을 맨 앞으로 가져온 뒤 다시 시도하세요.")
                    return
                }
                guard let rect = WindowVisit.currentBounds(number: number, pid: pid),
                    let screen = NSScreen.screens.max(by: { a, b in
                        func area(_ s: NSScreen) -> CGFloat {
                            let part = s.visibleFrame.intersection(rect)
                            return part.isNull ? 0 : part.width * part.height
                        }
                        return area(a) < area(b)
                    })
                else { throw Failure.changed }
                let visible = screen.visibleFrame
                let began = CACurrentMediaTime()
                @MainActor func current() -> Bool {
                    !Task.isCancelled && self.generation == ticket && director.model.stage == stage
                        && director.model.look == look && director.field != nil && director.grip == nil
                        && director.model.setup == nil && !director.model.privacy.paused
                        && director.model.prefs.showCompanion
                        && director.model.privacy.rules.first(where: { $0.id == app.bundleIdentifier })?.excluded
                            != true
                        && WindowVisit.canShow(over: pid) && !WindowVisit.inputDuring(CACurrentMediaTime() - began)
                        && WindowVisit.matches(WindowVisit.currentBounds(number: number, pid: pid), rect)
                }
                @MainActor func visit(at choice: ScreenLayout.Visit) -> WindowVisit {
                    WindowVisit(
                        choice: choice, started: CACurrentMediaTime(), stage: stage, screen: visible,
                        scale: screen.backingScaleFactor, owner: pid, number: number, window: rect)
                }
                @MainActor func find() async throws -> [ScreenLayout.Visit] {
                    guard current() else { throw Failure.changed }
                    let layout = try await WindowStudy.scan(filter, rect: rect)
                    guard current() else { throw Failure.changed }
                    return layout.visits(body: body, size: size, screen: visible, pointer: NSEvent.mouseLocation)
                        .filter { visit(at: $0).exposed() }
                }
                let choices = try await find()
                guard current() else { throw Failure.changed }
                guard !choices.isEmpty else { self.finish("가리지 않고 앉을 자리가 없습니다."); return }
                var selection = choices[0]
                var source = "local"
                if let selector {
                    director.model.windowStudyStatus = "Codex CLI로 후보 선택 중"
                    let chooser = Task.detached(priority: .userInitiated) { choices.choose(using: selector) }
                    let result = await withTaskCancellationHandler {
                        await chooser.value
                    } onCancel: {
                        chooser.cancel()
                    }
                    guard current() else { throw Failure.changed }
                    guard let id = result.index else { self.finish("이번에는 자리를 옮기지 않습니다."); return }
                    selection = choices[id]
                    source = result.source
                }
                guard current() else { throw Failure.changed }
                let again = try await find()
                guard current(), let choice = again.first(where: { selection.corresponds(to: $0) }) else {
                    throw Failure.changed
                }
                let result = visit(at: choice)
                guard result.valid(at: CACurrentMediaTime(), pointer: NSEvent.mouseLocation) else {
                    throw Failure.changed
                }
                self.stop()
                director.showVisit(result)
                let via = source == "codex" ? "Codex CLI" : (source == "fallback" ? "CLI 연결 실패 · 기기에서 선택" : "이 Mac")
                director.model.lastWindowStudy = via + (choice.contact == nil ? " · 가장자리에 앉기" : " · 손 뻗기")
            } catch {
                guard ticket == self.generation, !Task.isCancelled else { return }
                self.finish(error is Failure ? "입력이 감지되거나 선택한 창이 바뀌어 중지했습니다." : "창의 화면을 읽을 수 없습니다.")
            }
        }
    }
    private enum Failure: Error { case changed }
}
