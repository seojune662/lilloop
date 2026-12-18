#if DEBUG
import AppKit
import ApplicationServices
import PlayKit

/// Entirely separate, disposable process. No user application is selected,
/// enumerated or consulted. Only our child PID can reach the probe below.
@MainActor extension Controller {
    func runFixture() {
        let checkbox = NSButton(checkboxWithTitle: "확인", target: nil, action: nil)
        checkbox.frame = CGRect(x: 43, y: 82, width: 107, height: 35)
        let password = NSSecureTextField(frame: CGRect(x: 40, y: 148, width: 115, height: 30))
        let icon = NSImageView(frame: CGRect(x: 114, y: 208, width: 60, height: 46))
        icon.image = NSImage(systemSymbolName: "moon.fill", accessibilityDescription: "달")
        for v in [checkbox, password, icon] { desk.addSubview(v) }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        desk.resetScroll()
        let first = desk.mark(1)!.rect
        let f = desk.mark(0)!.rect
        func emit(_ event: String) {
            let payload = [String(getpid()), String(Double(f.minX)), String(Double(f.minY)), event]
            print(payload.joined(separator: ","))
            fflush(nil)
        }
        // The parent sends single-byte commands only to this fixture.
        Task {
            try? await Task.sleep(for: .milliseconds(180))
            emit("ready")
            for _ in 0..<150 {
                let byte = await Task.detached { try? FileHandle.standardInput.read(upToCount: 1)?.first }.value
                switch byte {
                case 109:
                    self.window.setFrameOrigin(CGPoint(x: f.minX + 76, y: f.minY - 42))
                    let next = self.desk.mark(1)!.rect
                    print(Double(next.minX - first.minX), Double(next.minY - first.minY), separator: ",")
                case 115:
                    self.desk.resetScroll(80)
                    print("scrolled")
                case 107:
                    self.desk.rail.doubleValue = 0.5 + 0.46 * sin(self.desk.rail.doubleValue * 8.5)
                    print(Double(self.desk.mark(2)!.rect.midX))
                case 104:
                    self.desk.stamp.isHidden = true
                    print("hidden")
                default:
                    NSApp.terminate(nil)
                    return
                }
                fflush(nil)
            }
            NSApp.terminate(nil)
        }
        Task {
            try? await Task.sleep(for: .seconds(10))
            NSApp.terminate(nil)
        }
    }

    func runProbe() async throws {
        guard AXIsProcessTrusted(), let top = NSScreen.screens.first?.frame.maxY else {
            print("No existing AX permission. Skipping this optional test without prompting.")
            return
        }
        let child = Process(), output = Pipe(), commands = Pipe()
        child.executableURL = Bundle.main.executableURL
        child.arguments = ["--fixture"]
        child.standardOutput = output
        child.standardInput = commands
        try child.run()
        let pid = child.processIdentifier
        func command(_ c: String) { try? commands.fileHandleForWriting.write(contentsOf: Data(c.utf8)) }
        defer { command("q"); try? commands.fileHandleForWriting.close() }
        let text = output.fileHandleForReading.bytes.lines
        var lines = text.makeAsyncIterator()
        let row = try await lines.next()?.split(separator: ",") ?? []
        guard child.isRunning, row.count == 4, Int32(row[0]) == pid, row[3] == "ready",
            let x = Double(row[1]), let y = Double(row[2])
        else {
            throw Failure.noReply
        }
        let reader = GeometryReader(pid: pid)
        let space = DesktopSpace(primaryTop: top)
        func hit(_ u: CGFloat, _ v: CGFloat, _ action: Action = .hover) async -> Mark? {
            guard child.isRunning else { return nil }
            return await reader.measure(.hit(CGPoint(x: x + u, y: y + v), action), space: space)
        }
        var elapsed = [Double]()
        var sample: Mark?
        for _ in 0..<100 {
            let start = CACurrentMediaTime()
            guard let m = await hit(369, 297), m.kind == .button else { break }
            sample = m
            elapsed.append((CACurrentMediaTime() - start) * 1000)
        }
        print("Button samples", elapsed.count)
        guard let sample, elapsed.count == 100 else { throw Failure.noTarget }
        elapsed.sort()
        print(
            "Hit latency (ms) median", elapsed[elapsed.count / 2], "P95", elapsed[Int(Double(elapsed.count) * 0.95)],
            "max", elapsed.last!)
        print("AX vs colored edge (pt)", sample.rect.minX - (x + 289), sample.rect.midY - (y + 297))
        command("m")
        let moved = try await lines.next()?.split(separator: ",").compactMap { Double($0) } ?? []
        guard moved.count == 2, child.isRunning else { throw Failure.noReply }
        let translated = await reader.measure(.follow(sample.token), space: space)
        let a = moved[0], b = moved[1]
        guard let translated, translated.token == sample.token,
            translated.rect == sample.rect.offsetBy(dx: a, dy: b)
        else { throw Failure.noTarget }
        print("Matched window displacement", moved)

        guard await hit(a + 64, b + 99)?.kind == .check, await hit(a + 70, b + 162) == nil,
            await hit(a + 144, b + 230)?.kind == .thumbnail, await hit(a + 180, b + 412) == nil,
            await hit(a + 17, b + 612) == nil
        else { throw Failure.wrongRole }
        print("Matched checkbox and image. Ignored secure field, empty background and window controls.")
        guard let rail = await hit(a + 320, b + 122, .slide), rail.kind == .thumb else { throw Failure.noTarget }
        var errors = [Double](), delay = [Double]()
        for _ in 0..<100 {
            command("k")
            guard let line = try await lines.next(), let x = Double(line), child.isRunning else {
                throw Failure.noReply
            }
            let start = CACurrentMediaTime()
            guard let next = await reader.measure(.follow(rail.token), space: space) else { throw Failure.noTarget }
            delay.append((CACurrentMediaTime() - start) * 1000)
            errors.append(abs(next.rect.midX - x))
        }
        delay.sort()
        print(
            "Thumb updates", errors.count, "max X error (pt)", errors.max()!, "median ms", delay[50], "P95 ms",
            delay[95])
        guard errors.max()! <= 1 else { throw Failure.noTarget }
        guard let card = await hit(a + 719, b + 267) else { throw Failure.noTarget }
        command("s")
        guard try await lines.next() == "scrolled", child.isRunning,
            let next = await reader.measure(.follow(card.token), space: space),
            abs(next.rect.minY - card.rect.minY - 80) < 0.1, next.token == card.token
        else { throw Failure.noTarget }
        print("Tracked same object by", next.rect.minY - card.rect.minY, "pt")
        guard await hit(a + 714, b + 205, .scroll)?.kind == .scroll,
            let stamp = await hit(a + 369, b + 297)
        else { throw Failure.noTarget }
        // Exercise the same async event-to-scene path as the opt-in session
        // using only test positions. We deliberately do not register a global
        // mouse monitor or send any events to the desktop in this test.
        let button = CGPoint(x: x + a + 376, y: y + b + 302)
        let field = CGPoint(x: x + a + 75, y: y + b + 162)
        let box = CGPoint(x: x + a + 60, y: y + b + 99)
        let track = CGPoint(x: x + a + 318, y: y + b + 122)
        let pane = CGPoint(x: x + a + 714, y: y + b + 205)
        final class TestPointer {
            var p = CGPoint.zero
        }
        let cursor = TestPointer()
        guard let trial = RemoteSession(fixture: child, pointer: { cursor.p }), trial.permitted else {
            throw Failure.noFocus
        }
        defer { trial.stop() }
        func send(_ type: NSEvent.EventType, _ point: CGPoint) async {
            cursor.p = point
            trial.receive(type, at: point)
            await trial.settle()
        }
        func scene() -> Scene? { trial.frame(at: CACurrentMediaTime(), stage: .baby, reduced: false)?.0 }
        await send(.leftMouseDown, button)
        await send(.leftMouseUp, button)
        guard let click = scene(), click.action == .click, click.points, click.source.distance(to: button) < 0.01,
            abs(click.contact.point.x - (x + a + 289)) < 0.01 || abs(click.contact.point.x - (x + a + 449)) < 0.01
        else { throw Failure.noClick }
        print("Confirmed click origin and painted button contact in the controller.")
        await send(.leftMouseDown, field)
        await send(.leftMouseUp, field)
        guard scene() == nil else { throw Failure.unwanted }
        await send(.leftMouseDown, box)
        await send(.leftMouseUp, box)
        guard let check = scene(), check.action == .click, check.points else { throw Failure.noClick }
        await send(.leftMouseDown, track)
        command("k")
        guard let value = try await lines.next(), let expectedX = Double(value), child.isRunning
        else { throw Failure.noReply }
        await send(.leftMouseDragged, CGPoint(x: track.x + 89, y: track.y))
        guard let ride = scene(), ride.action == .slide, abs(ride.contact.point.x - expectedX) < 1 else {
            throw Failure.noRide
        }
        await send(.leftMouseUp, CGPoint(x: track.x + 89, y: track.y))
        await send(.scrollWheel, pane)
        guard let scroll = scene(), scroll.action == .scroll else { throw Failure.noScroll }
        print("Controller followed the AX thumb, reacted to a checkbox, rode the pane and skipped a password field.")
        cursor.p = button
        trial.receive(.leftMouseDown, at: button)
        trial.invalidate()
        await trial.settle()
        guard scene() == nil else { throw Failure.unwanted }
        trial.stop()
        guard !trial.live, trial.expired, !trial.permitted, scene() == nil else { throw Failure.unwanted }
        print("Dropped a cancelled request and stopped the fixture session.")
        command("h")
        guard try await lines.next() == "hidden", child.isRunning,
            await reader.measure(.follow(stamp.token), space: space) == nil
        else { throw Failure.wrongRole }
        print("Hidden button dropped. Cross-process checks passed.")
    }

    private enum Failure: Error { case noTarget, wrongRole, noReply, noFocus, noClick, noRide, noScroll, unwanted }
}
#endif
