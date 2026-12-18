import AppKit
import CryptoKit
import LoopCore
import Observation
import Security

/// 사용자 요청(2026-12-19): 앱이 스스로 업데이트한다.
///
/// The newest release on the project's GitHub page is asked for now and
/// then. A newer one is downloaded, its disk image checked against the
/// digest GitHub lists, the app inside copied out and its signature checked:
/// same bundle, Developer ID, and the same team as the copy that is running.
/// The swap happens when the app quits, or right away with "다시 시작해
/// 설치". A copy that is not signed by that team (a debug or local build)
/// never updates itself, and neither does one that cannot replace itself
/// where it is (a read-only volume, an app run from the download, a folder
/// the person cannot write); that one points to the release page instead.
@MainActor @Observable
final class Updater {
    static let shared = Updater()

    enum State: Equatable {
        case idle
        case checking
        case current
        case downloading(AppVersion, Double)
        case ready(AppVersion)
        /// A newer version that has to be installed by hand, and why.
        case manual(AppVersion, String)
        case failed(String)
        case unavailable(String)
    }

    private(set) var state: State = .idle
    private(set) var lastCheck: Date?
    let current: AppVersion?
    /// Whether the checks run by themselves. On unless turned off.
    var automatic: Bool {
        didSet {
            UserDefaults.standard.set(automatic, forKey: Keys.automatic)
            schedule()
        }
    }

    private enum Keys {
        static let automatic = "updateAutomatically"
        static let lastCheck = "updateLastCheck"
        static let failedInstall = "updateFailedInstall"
    }
    /// How often a running app asks, and how soon after it starts.
    private let interval: TimeInterval = 8 * 3600
    private let firstDelay: TimeInterval = 30

    @ObservationIgnored private var requirement: String?
    @ObservationIgnored private var staged: URL?
    @ObservationIgnored private var stagedVersion: AppVersion?
    @ObservationIgnored private var page: URL?
    @ObservationIgnored private var relaunch = false
    @ObservationIgnored private var installed = false
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var work: Task<Void, Never>?

    private init() {
        let defaults = UserDefaults.standard
        automatic = defaults.object(forKey: Keys.automatic) as? Bool ?? true
        lastCheck = defaults.object(forKey: Keys.lastCheck) as? Date
        current = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
            .flatMap(AppVersion.init)
        requirement = Self.ownRequirement()
        if !Background.packaged || current == nil {
            state = .unavailable("배포된 LIL LOOP.app에서만 업데이트를 확인합니다.")
        } else if requirement == nil {
            state = .unavailable("이 빌드는 배포판 서명이 없어 스스로 업데이트하지 않습니다.")
        }
    }

    var available: Bool {
        if case .unavailable = state { return false }
        return true
    }

    var busy: Bool {
        switch state {
        case .checking, .downloading: true
        default: false
        }
    }

    /// A downloaded version waiting for the app to quit.
    var readyVersion: AppVersion? { staged == nil ? nil : stagedVersion }

    // MARK: Checking

    /// Called once the app has launched.
    func start() {
        guard available else { return }
        schedule()
    }

    private func schedule() {
        timer?.invalidate()
        timer = nil
        guard available, automatic else { return }
        let first = Timer(timeInterval: firstDelay, repeats: false) { _ in
            MainActor.assumeIsolated { Updater.shared.tick() }
        }
        RunLoop.main.add(first, forMode: .common)
        let hourly = Timer(timeInterval: 3600, repeats: true) { _ in
            MainActor.assumeIsolated { Updater.shared.tick() }
        }
        hourly.tolerance = 600
        RunLoop.main.add(hourly, forMode: .common)
        timer = hourly
    }

    private func tick() {
        guard automatic, !busy, UpdateFeed.due(last: lastCheck, now: Date(), every: interval) else { return }
        check()
    }

    /// Ask now. A check started by hand also runs with the automatic checks off.
    func check() {
        guard available, !busy, let current, let requirement else { return }
        state = .checking
        work = Task {
            do {
                let found = try await Self.latest(current: current)
                let now = Date()
                lastCheck = now
                UserDefaults.standard.set(now, forKey: Keys.lastCheck)
                guard let release = found, current < release.version else {
                    state = staged == nil ? .current : .ready(stagedVersion!)
                    return
                }
                page = release.page ?? release.download
                if let ready = readyVersion, ready == release.version {
                    state = .ready(ready)
                    return
                }
                if let reason = Self.cannotReplace(Bundle.main.bundleURL)
                    ?? (UserDefaults.standard.string(forKey: Keys.failedInstall) == release.version.description
                        ? "지난번에 바꿔 넣지 못했습니다." : nil)
                {
                    state = .manual(release.version, reason)
                    return
                }
                state = .downloading(release.version, 0)
                let app = try await download(release, requirement: requirement)
                discardStaged()
                staged = app
                stagedVersion = release.version
                state = .ready(release.version)
            } catch {
                if let ready = readyVersion {
                    state = .ready(ready)
                } else if error is CancellationError {
                    state = .idle
                } else {
                    state = .failed((error as? UpdateProblem)?.text ?? "네트워크에 연결할 수 없습니다.")
                }
            }
        }
    }

    private nonisolated static func latest(current: AppVersion) async throws -> UpdateRelease? {
        var request = URLRequest(url: UpdateFeed.latest, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("LIL-LOOP/\(current)", forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        // No release published yet.
        if status == 404 { return nil }
        guard status == 200 else { throw UpdateProblem("GitHub가 응답하지 않습니다(\(status)).") }
        return try UpdateFeed.release(from: data)
    }

    // MARK: Downloading

    private func download(_ release: UpdateRelease, requirement: String) async throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("LIL LOOP Update \(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let image = folder.appendingPathComponent("Update.dmg")

        var request = URLRequest(url: release.download, timeoutInterval: 60)
        request.setValue("LIL-LOOP/\(current?.description ?? "")", forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let fetch = Fetch()
        let task = session.downloadTask(with: request) { file, response, error in
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if let file, status == 200, (try? FileManager.default.moveItem(at: file, to: image)) != nil {
                fetch.finish(.success(()))
            } else if let error {
                fetch.finish(.failure(error))
            } else {
                fetch.finish(.failure(UpdateProblem("새 버전을 받지 못했습니다(\(status)).")))
            }
        }
        let progress = Timer(timeInterval: 0.5, repeats: true) { _ in
            MainActor.assumeIsolated {
                let total = max(Int64(release.size), task.countOfBytesExpectedToReceive)
                guard total > 0 else { return }
                let done = Double(task.countOfBytesReceived) / Double(total)
                Updater.shared.state = .downloading(release.version, min(1, max(0, done)))
            }
        }
        RunLoop.main.add(progress, forMode: .common)
        defer { progress.invalidate() }
        try await withTaskCancellationHandler {
            try await fetch.wait(task)
        } onCancel: {
            task.cancel()
        }
        state = .downloading(release.version, 1)
        let destination = try FileManager.default.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: Bundle.main.bundleURL, create: true)
        let name = Bundle.main.bundleURL.lastPathComponent
        let bundle = Bundle.main.bundleIdentifier ?? ""
        do {
            return try await Task.detached(priority: .utility) {
                try Self.unpack(
                    image, release: release, into: destination, named: name, bundle: bundle, requirement: requirement)
            }.value
        } catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }

    /// Checks the image, copies the app out of it and checks the copy.
    private nonisolated static func unpack(
        _ image: URL, release: UpdateRelease, into destination: URL, named name: String, bundle: String,
        requirement: String
    ) throws -> URL {
        if let expected = release.sha256, try sha256(of: image) != expected {
            throw UpdateProblem("받은 파일이 게시된 파일과 다릅니다.")
        }
        let mount = image.deletingLastPathComponent().appendingPathComponent("Volume", isDirectory: true)
        try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: true)
        guard
            run(
                "/usr/bin/hdiutil",
                ["attach", "-nobrowse", "-readonly", "-noautoopen", "-noverify", "-mountpoint", mount.path, image.path])
        else { throw UpdateProblem("받은 디스크 이미지를 열지 못했습니다.") }
        defer { _ = run("/usr/bin/hdiutil", ["detach", mount.path, "-force"]) }
        let inside = (try? FileManager.default.contentsOfDirectory(at: mount, includingPropertiesForKeys: nil)) ?? []
        guard
            let source = inside.first(where: {
                $0.pathExtension == "app" && Bundle(url: $0)?.bundleIdentifier == bundle
            })
        else { throw UpdateProblem("디스크 이미지에 LIL LOOP가 없습니다.") }
        let app = destination.appendingPathComponent(name, isDirectory: true)
        guard run("/usr/bin/ditto", [source.path, app.path]) else {
            throw UpdateProblem("새 버전을 복사하지 못했습니다.")
        }
        let info = Bundle(url: app)?.infoDictionary
        guard info?["CFBundleIdentifier"] as? String == bundle,
            (info?["CFBundleShortVersionString"] as? String).flatMap(AppVersion.init) == release.version
        else { throw UpdateProblem("디스크 이미지의 앱이 이 릴리스가 아닙니다.") }
        guard signed(app, requirement) else { throw UpdateProblem("새 버전의 서명을 확인하지 못했습니다.") }
        return app
    }

    // MARK: Installing

    /// Restart with the downloaded version.
    func restart() {
        guard staged != nil else { return }
        relaunch = true
        NSApp.terminate(nil)
    }

    /// The last thing the app does before it exits: put the downloaded copy
    /// where the running one is, and open it again when asked.
    func installIfReady() {
        guard !installed, let staged, let version = stagedVersion,
            FileManager.default.fileExists(atPath: staged.path)
        else { return }
        installed = true
        let target = Bundle.main.bundleURL
        do {
            _ = try FileManager.default.replaceItemAt(
                target, withItemAt: staged, backupItemName: nil, options: [.usingNewMetadataOnly])
            UserDefaults.standard.removeObject(forKey: Keys.failedInstall)
        } catch {
            UserDefaults.standard.set(version.description, forKey: Keys.failedInstall)
            discardStaged()
            return
        }
        try? FileManager.default.removeItem(at: staged.deletingLastPathComponent())
        guard relaunch else { return }
        // Only one copy may run: open the new one after this process is gone.
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        helper.arguments = [
            "-c", "while /bin/kill -0 \"$1\" 2>/dev/null; do /bin/sleep 0.2; done; /usr/bin/open \"$2\"",
            "sh", String(ProcessInfo.processInfo.processIdentifier), target.path,
        ]
        helper.standardOutput = FileHandle.nullDevice
        helper.standardError = FileHandle.nullDevice
        try? helper.run()
    }

    func openReleasePage() {
        NSWorkspace.shared.open(page ?? URL(string: "https://github.com/\(UpdateFeed.owner)/\(UpdateFeed.repository)/releases/latest")!)
    }

    private func discardStaged() {
        if let staged { try? FileManager.default.removeItem(at: staged.deletingLastPathComponent()) }
        staged = nil
        stagedVersion = nil
    }

    // MARK: Checks

    /// Why the app cannot swap itself where it is, or nil when it can.
    private static func cannotReplace(_ app: URL) -> String? {
        let path = app.path
        if path.contains("/AppTranslocation/") { return "다운로드한 위치에서 실행 중입니다." }
        let values = try? app.resourceValues(forKeys: [.volumeIsReadOnlyKey])
        if values?.volumeIsReadOnly == true { return "읽기 전용 디스크에서 실행 중입니다." }
        let files = FileManager.default
        if !files.isWritableFile(atPath: path) || !files.isWritableFile(atPath: app.deletingLastPathComponent().path) {
            return "이 폴더에 쓸 수 없습니다."
        }
        return nil
    }

    /// The designated requirement any update has to meet: this bundle,
    /// signed with Developer ID by the team that signed the running copy.
    /// Nil when the running copy is not such a build.
    private static func ownRequirement() -> String? {
        guard let bundle = Bundle.main.bundleIdentifier, bundle.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" })
        else { return nil }
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return nil }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return nil }
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
            let team = (info as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String,
            team.count == 10, team.allSatisfy({ $0.isASCII && ($0.isUppercase || $0.isNumber) })
        else { return nil }
        let text =
            "identifier \"\(bundle)\" and anchor apple generic"
            + " and certificate 1[field.1.2.840.113635.100.6.2.6] exists"
            + " and certificate leaf[field.1.2.840.113635.100.6.1.13] exists"
            + " and certificate leaf[subject.OU] = \"\(team)\""
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess, let requirement,
            SecCodeCheckValidity(code, [], requirement) == errSecSuccess
        else { return nil }
        return text
    }

    private nonisolated static func signed(_ app: URL, _ text: String) -> Bool {
        var code: SecStaticCode?
        var requirement: SecRequirement?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
            SecRequirementCreateWithString(text as CFString, [], &requirement) == errSecSuccess, let requirement
        else { return false }
        let flags = SecCSFlags(
            rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        return SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess
    }

    private nonisolated static func sha256(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hash = SHA256()
        while let chunk = try handle.read(upToCount: 4 << 20), !chunk.isEmpty {
            hash.update(data: chunk)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private nonisolated static func run(_ tool: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }
}

private struct UpdateProblem: Error {
    let text: String
    init(_ text: String) { self.text = text }
}

/// Bridges a download task's completion handler to async code.
private final class Fetch: @unchecked Sendable {
    private let lock = NSLock()
    private var result: Result<Void, Error>?
    private var waiter: CheckedContinuation<Void, Error>?

    func finish(_ value: Result<Void, Error>) {
        lock.lock()
        if let waiter {
            self.waiter = nil
            lock.unlock()
            waiter.resume(with: value)
        } else {
            result = value
            lock.unlock()
        }
    }

    func wait(_ task: URLSessionDownloadTask) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            lock.lock()
            if let result {
                lock.unlock()
                continuation.resume(with: result)
            } else {
                waiter = continuation
                lock.unlock()
                task.resume()
            }
        }
    }
}
