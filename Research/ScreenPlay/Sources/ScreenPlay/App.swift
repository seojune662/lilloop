import AppKit

/// Only test fixtures. The desktop companion is built from Sources/LilLoop.
@main enum Entry {
    @MainActor static func main() {
        #if DEBUG
        let args = CommandLine.arguments
        let fixture = args.contains("--fixture") || args.contains("--web-fixture")
        guard fixture || args.contains("--probe") || args.contains("--photos") else {
            print("ScreenPlay: --probe [--web] or ./audit-art.sh")
            return
        }
        let app = NSApplication.shared
        app.setActivationPolicy(fixture ? .regular : .prohibited)
        let controller = Controller()
        app.delegate = controller
        withExtendedLifetime(controller) { app.run() }
        #else
        print("Fixture checks require a debug build.")
        #endif
    }
}

#if DEBUG
@MainActor final class Controller: NSObject, NSApplicationDelegate {
    let desk = Desk()
    let window = NSWindow(
        contentRect: CGRect(origin: .zero, size: Desk.dimensions),
        styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = CommandLine.arguments
        window.contentView = desk
        window.title = "LIL LOOP · 좌표 검사"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.backgroundColor = .windowBackgroundColor
        window.isReleasedWhenClosed = false
        window.center()
        if args.contains("--web-fixture") { runWebFixture(); return }
        if args.contains("--fixture") { runFixture(); return }
        Task {
            do {
                if args.contains("--photos") {
                    let out = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(
                        ".build/review")
                    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
                    try photoCheck(in: out)
                } else if args.contains("--web") {
                    try await runWebProbe()
                } else {
                    try await runProbe()
                }
            } catch { print("Fixture check failed", error); exit(1) }
            NSApp.terminate(nil)
        }
    }
}
#endif
