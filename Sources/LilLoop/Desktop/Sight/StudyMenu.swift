import AppKit
import LoopCore

@MainActor extension Coordinator {
    func requestStudy() {
        guard model.windowStudyStatus == nil else {
            director.stopStudy()
            return
        }
        guard #available(macOS 15.2, *) else { return }
        guard model.setup == nil, model.prefs.showCompanion, !model.privacy.paused, director.field != nil else {
            model.notify("데스크톱 표시와 감지 상태를 확인하세요.")
            return
        }
        if popover.isShown { popover.performClose(nil) }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(180))
            guard let self else { return }
            let previous = NSWorkspace.shared.frontmostApplication
            // Without 화면 기록 chosen, the one window is picked in the system's picker.
            let automatic = self.model.privacy.automaticPlatforms == true && self.model.privacy.reader == .screen
            let target = automatic ? self.director.study.frontWindow() : nil
            if automatic && target == nil {
                self.model.lastWindowStudy =
                    self.model.needsRecording
                    ? "먼저 화면 기록을 허용하세요." : "감지할 앱을 맨 앞으로 가져온 뒤 다시 시도하세요."
                self.model.notify(self.model.lastWindowStudy ?? "")
                return
            }
            let subject = automatic ? "현재 맨 앞에 있는 창을 사용합니다." : "작업 중인 창 하나를 선택하세요."
            let alert = NSAlert()
            alert.messageText = "창에서 자리 찾기"
            let installed = CodexSceneSelector.executable != nil
            let photos = self.director.personal ? " 이 동작에는 내 사진 대신 프로필에서 고른 기본 모습을 씁니다." : ""
            alert.informativeText = """
                \(subject) 이 Mac에서 그 창을 최대 두 번 확인해 글자를 피해 앉거나 손을 뻗을 곳을 찾습니다. 화면 이미지는 저장하거나 전송하지 않습니다.\(photos)

                \(installed ? "Codex CLI를 선택하면 후보 번호와 동작, 대상 종류와 대략적인 크기, 포인터가 가까운지를 OpenAI에 보냅니다. 로그인한 계정의 사용량이 차감될 수 있습니다." : "이 Mac에서 Codex CLI를 찾을 수 없어 기기에서만 분석합니다.")
                """
            alert.addButton(withTitle: "이 Mac에서 찾기")
            if installed { alert.addButton(withTitle: "Codex CLI로 선택") }
            let cancel = alert.addButton(withTitle: "취소")
            cancel.keyEquivalent = "\u{1b}"
            NSApp.activate(ignoringOtherApps: true)
            let answer = alert.runModal()
            if let previous, previous.processIdentifier != getpid(), !previous.isTerminated { previous.activate() }
            guard answer == .alertFirstButtonReturn || (installed && answer == .alertSecondButtonReturn) else { return }
            if let target {
                self.director.study.presentFront(target, useCLI: answer == .alertSecondButtonReturn)
            } else {
                self.director.study.present(useCLI: answer == .alertSecondButtonReturn)
            }
        }
    }
}
