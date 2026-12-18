import AppKit
import ServiceManagement
import UserNotifications

/// Login items and system notifications belong to the packaged application.
/// A debug binary, a test run or a UI review never touches either.
@MainActor
enum Background {
    static var packaged: Bool {
        Bundle.main.bundleIdentifier == "studio.lilloop.companion" && Bundle.main.bundleURL.pathExtension == "app"
            && !ProcessInfo.processInfo.arguments.contains("--inspect-ui")
    }

    static var opensAtLogin: Bool { packaged && SMAppService.mainApp.status == .enabled }

    static func setOpensAtLogin(_ on: Bool) throws {
        guard packaged else { return }
        if on {
            if SMAppService.mainApp.status != .enabled { try SMAppService.mainApp.register() }
        } else if SMAppService.mainApp.status != .notRegistered {
            try SMAppService.mainApp.unregister()
        }
    }

    static func openLoginItems() { SMAppService.openSystemSettingsLoginItems() }

    static func requestAlerts() async -> Bool {
        guard packaged else { return false }
        return (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func post(title: String, body: String) {
        guard packaged else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }
}
