import AppKit
import LoopCore

@available(macOS 15.2, *)
@MainActor extension Coordinator {
    func enableBoxControls() {
        let session = BoxSession(director)
        model.onBoxes = { [weak self] in self?.toggleDetection(session) }
        model.onBoxDetails = { [weak self] in
            guard let self, self.model.hasBoxes, !self.model.privacy.paused else { return }
            self.closeForBoxPicker()
            if self.model.needsRecording {
                if self.model.readsScreen {
                    if CGPreflightScreenCaptureAccess() {
                        session.poll(force: true)
                    } else if let url = URL(
                        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
                    {
                        NSWorkspace.shared.open(url)
                    }
                } else if AXIsProcessTrusted() {
                    session.poll(force: true)
                } else {
                    self.model.requestTrust?()
                }
                return
            }
            self.enablePlatforms()
            session.reveal()
        }
        // A narrower grant remains available under Privacy only. It is
        // never a prerequisite for automatic mode or a fallback prompt.
        model.onSingleWindow = { [weak self] in
            guard let self, !self.model.hasBoxes, self.canReadPlatforms else { return }
            self.closeForBoxPicker()
            self.enablePlatforms()
            self.director.study.present(useCLI: false, connecting: session)
        }
    }

    private var canReadPlatforms: Bool {
        model.windowStudyStatus == nil && model.setup == nil && !model.privacy.paused
            && model.prefs.showCompanion && director.field != nil
    }

    private func enablePlatforms() {
        if !model.space.usesPlatforms {
            model.update {
                var space = $0.preferences.desktop
                space.draggable = true
                space.snap = true
                if space.usesWholeFloor { space.floorEdgeOnly = true }
                $0.preferences.desktop = space
            }
        }
    }

    private func toggleDetection(_ session: BoxSession) {
        if model.hasBoxes {
            session.stop()
            if model.privacy.automaticPlatforms == true { model.set(\Monitoring.automaticPlatforms, nil) }
            director.follow(force: true)
            return
        }
        guard canReadPlatforms else {
            model.notify("감지를 재개하고 캐릭터를 표시한 뒤 다시 시도하세요.")
            return
        }
        enablePlatforms()
        // Save the user's choice *before* macOS can ask to quit/reopen.
        // Background polls only check access and never trigger a prompt.
        model.set(\Monitoring.automaticPlatforms, true)
        if model.privacy.reader == .screen {
            if !CGPreflightScreenCaptureAccess() {
                closeForBoxPicker()
                _ = CGRequestScreenCaptureAccess()
            }
        } else if !AXIsProcessTrusted() {
            closeForBoxPicker()
            model.requestTrust?()
        }
        session.poll(force: true)
    }
}
