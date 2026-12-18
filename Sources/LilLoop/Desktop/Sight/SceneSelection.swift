import Foundation
import LoopArt
import LoopCore

extension ScreenLayout.Body {
    static func portrait(_ stage: Stage, look: Look) -> Self {
        let pose = PortraitPose(stage, .wall, .reach)
        let reach = Art.photo(pose, look: look)
        return .init(
            sitting: Art.photo(.init(stage, .wall, .sit), look: look)?.rect,
            pointing: reach?.rect, fingertip: reach?.pointingTip(for: pose),
            waiting: Art.photo(.init(stage, .wall, .still), look: look)?.rect)
    }
}

/// This is the entire boundary of a future recommendation service. It has
/// no coordinates, arbitrary strings, process identity, paths or pixels.
struct ChoiceCard: Codable, Sendable {
    enum Action: String, Codable { case reach, sit }
    enum Scale: String, Codable { case small, medium, large }
    let id: Int
    let action: Action
    let subject: VisibleObject.Kind
    let support: VisibleObject.Kind
    let nearPointer: Bool
    let scale: Scale
    init(_ visit: ScreenLayout.Visit, id: Int) {
        self.id = id
        action = visit.contact == nil ? .sit : .reach
        subject = visit.focus.kind
        support = visit.support.kind
        nearPointer = visit.nearPointer
        scale = visit.focus.rect.width < 128 ? .small : (visit.focus.rect.width < 420 ? .medium : .large)
    }
}

protocol SceneSelector: Sendable {
    func pick(_ options: [ChoiceCard]) throws -> Int
}

struct CodexSceneSelector: SceneSelector {
    enum Failure: Error { case unavailable, invalid, expired, cancelled }
    static var executable: URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let cli = [
            home.appendingPathComponent(".local/bin/codex"),
            URL(fileURLWithPath: "/opt/homebrew/bin/codex"), URL(fileURLWithPath: "/usr/local/bin/codex"),
            URL(fileURLWithPath: "/Applications/Codex.app/Contents/Resources/codex"),
        ]
        return cli.first(where: { FileManager.default.isExecutableFile(atPath: $0.path) })
    }
    static func parse(_ data: Data, count: Int) throws -> Int {
        guard data.count < 128, let row = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            row.count == 1, let n = row["id"] as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
            n.doubleValue == Double(n.intValue), (0...count).contains(n.intValue)
        else { throw Failure.invalid }
        return n.intValue
    }
    /// Called only for an explicit, single selection on a background task.
    /// stdin contains hand-built enums. No OCR, tool execution, or app input.
    func pick(_ options: [ChoiceCard]) throws -> Int {
        guard !options.isEmpty, options.count <= 8, let cli = Self.executable else { throw Failure.unavailable }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(
            "loop-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: dir) }
        let schema: [String: Any] = [
            "type": "object", "additionalProperties": false,
            "properties": ["id": ["type": "integer", "enum": Array(0...options.count)]], "required": ["id"],
        ]
        try JSONSerialization.data(withJSONObject: schema).write(to: dir.appendingPathComponent("schema.json"))
        let request = """
            Select a single candidate for a silent character on a desktop. These candidates are physically
            supported and do not cover any detected text. Prefer reaching toward a nearby picture from
            a supporting card, then a nearby ledge. Avoid obstructing controls. Choose 0 to abstain.
            These JSON objects are all the available data. Return just the chosen id. No tools or actions.
            """
        var data = Data((request + "\n").utf8)
        data.append(try JSONEncoder().encode(options))
        let child = Process(), input = Pipe()
        child.currentDirectoryURL = dir
        child.executableURL = cli
        child.environment = ProcessInfo.processInfo.environment.filter {
            ["HOME", "USER", "LANG", "TMPDIR"].contains($0.key)
        }
        child.environment?["PATH"] = "/usr/bin:/bin:/opt/homebrew/bin:/usr/local/bin"
        child.arguments = [
            "exec", "--ignore-user-config", "--sandbox", "read-only", "--skip-git-repo-check", "--ephemeral",
            "--disable", "shell_tool", "--disable", "hooks", "--disable", "apps", "--disable", "plugins",
            "--disable", "multi_agent", "--disable", "browser_use", "--disable", "in_app_browser",
            "-c", "web_search=\"disabled\"", "-c", "model_reasoning_effort=\"low\"",
            "--output-schema", "schema.json", "-o", "choice.json", "--color", "never", "-",
        ]
        child.standardInput = input
        child.standardOutput = FileHandle.nullDevice
        child.standardError = FileHandle.nullDevice
        let done = DispatchSemaphore(value: 0)
        child.terminationHandler = { _ in done.signal() }
        try Task.checkCancellation()
        try child.run()
        defer { if child.isRunning { child.terminate() } }
        try input.fileHandleForWriting.write(contentsOf: data)
        try input.fileHandleForWriting.close()
        let until = ContinuousClock.now + .seconds(16)
        while done.wait(timeout: .now() + 0.08) == .timedOut {
            if Task.isCancelled { throw Failure.cancelled }
            if ContinuousClock.now > until { throw Failure.expired }
        }
        guard child.terminationStatus == 0 else { throw Failure.unavailable }
        return try Self.parse(Data(contentsOf: dir.appendingPathComponent("choice.json")), count: options.count)
    }
}

extension Array where Element == ScreenLayout.Visit {
    func choose(using selector: (any SceneSelector)?) -> (index: Int?, source: String) {
        guard !isEmpty else { return (nil, "empty") }
        guard let selector else { return (0, "local") }
        do {
            let id = try selector.pick(enumerated().map { ChoiceCard($0.element, id: $0.offset + 1) })
            if id == 0 { return (nil, "abstain") }
            guard id > 0, id <= count else { return (0, "fallback") }
            return (id - 1, "codex")
        } catch { return (0, "fallback") }
    }
}
