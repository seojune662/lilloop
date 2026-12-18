import Foundation

package struct LocalStore: Sendable {
    package enum Failure: LocalizedError {
        case unknownVersion
        case invalid
        package var errorDescription: String? {
            switch self {
            case .unknownVersion: "더 새로운 버전에서 만든 기록입니다."
            case .invalid: "기록 일부를 읽을 수 없습니다."
            }
        }
    }
    package let directory: URL
    package var file: URL { directory.appendingPathComponent("state.json") }
    package static var live: LocalStore {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return LocalStore(directory: support.appendingPathComponent("LilLoop", isDirectory: true))
    }
    package init(directory: URL) { self.directory = directory }

    package func load(now: Date) throws -> Game {
        let bytes: Data
        do {
            bytes = try Data(contentsOf: file)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return Game(now: now)
        }
        let decoder = JSONDecoder()
        struct Envelope: Decodable { let version: Int }
        guard try decoder.decode(Envelope.self, from: bytes).version == 1 else { throw Failure.unknownVersion }
        var game = try decoder.decode(Game.self, from: bytes)
        try validate(game)
        game.trimActivities(today: Day(now))
        game.companion.advance(to: now)
        game.resolveTimer(at: now)
        return game
    }

    /// Reject inconsistent consent or progress instead of guessing defaults
    /// and persisting a replacement on launch. A missing file is a new game.
    private func validate(_ game: Game) throws {
        guard Set(game.goals.map(\.id)).count == game.goals.count,
            Set(game.activities.map(\.id)).count == game.activities.count,
            Set(game.monitoring.rules.map(\.id)).count == game.monitoring.rules.count,
            Set(game.care.map(\.day)).count == game.care.count,
            game.care.allSatisfy({ (0...3).contains($0.interactions) }),
            game.goals.allSatisfy({
                (0...180).contains($0.minutes) && !$0.title.isEmpty && Set($0.completed).count == $0.completed.count
            }),
            (0...1_440).contains(game.monitoring.allowanceMinutes),
            (0...100).contains(game.companion.clock.base),
            Preferences.readableSizes.contains(game.preferences.size),
            game.activities.allSatisfy({ (0...86_400).contains($0.seconds) })
        else { throw Failure.invalid }
        if let scene = game.scene { guard scene.isValid, !scene.isEmpty else { throw Failure.invalid } }
        if let have = game.collection { guard !have.isEmpty, Set(have).count == have.count else { throw Failure.invalid } }
        if let bought = game.licensed { guard Set(bought).count == bought.count else { throw Failure.invalid } }
        if let photos = game.portraits {
            guard Set(photos.fileIDs).count == photos.fileIDs.count else { throw Failure.invalid }
        }
        for person in game.ancestors + [game.companion] {
            if let identity = person.identity, identity != CharacterIdentity(look: identity.look, roots: identity.roots, features: identity.features)
            {
                throw Failure.invalid
            }
        }
        for rule in game.monitoring.rules {
            guard !rule.id.isEmpty, !rule.name.isEmpty else { throw Failure.invalid }
            guard let sites = rule.sites else { continue }
            guard rule.supportsSites, rule.category == nil, sites.contains(where: { $0.category != nil }),
                Set(sites.map(\.domain)).count == sites.count,
                sites.allSatisfy({ SiteRule($0.domain, category: $0.category) == $0 })
            else { throw Failure.invalid }
        }
        if let timer = game.timer {
            guard let goal = game.goals.first(where: { $0.id == timer.goalID && !$0.archived }),
                goal.minutes > 0, timer.total == Double(goal.minutes * 60),
                (0...timer.total).contains(timer.remaining(.distantPast))
            else { throw Failure.invalid }
        }
    }

    package func save(_ game: Game) throws {
        let fm = FileManager.default
        try fm.createDirectory(
            at: directory, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(game)
        try data.write(to: file, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}
