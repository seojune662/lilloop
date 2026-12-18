import Foundation
import Testing
import LoopCore

@Suite struct StorageTests {
    private let now = Day(Date()).noon
    private func isolated(_ run: (LocalStore) throws -> Void) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            "LilLoop-test-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try run(LocalStore(directory: directory))
    }

    @Test func persistenceAndFileMode() throws {
        try isolated { store in
            var game = try store.load(now: now)
            let day = Day(now)
            game.companion.name = "솜"
            game.companion.changePace(.daily, at: now)
            game.monitoring.rules.append(AppRule(id: "org.test", name: "테스트", category: .focus))
            game.monitoring.recordTime = true
            game.monitoring.paused = true
            game.interact(day)
            game.record(Activity(day: day, label: "산책", seconds: 2200, category: .rest))
            let goal = Goal(title: "책 한 장 읽기", habit: .study, minutes: 1, created: day)
            game.saveGoal(goal)
            game.startTimer(for: goal.id, at: now)
            try store.save(game)
            let read = try store.load(now: now)
            #expect(read == game)
            let permissions = try FileManager.default.attributesOfItem(atPath: store.file.path)
            #expect(permissions[.posixPermissions] as? Int == 0o600)
            let folder = try FileManager.default.attributesOfItem(atPath: store.directory.path)
            #expect(folder[.posixPermissions] as? Int == 0o700)
            let later = now.addingTimeInterval(90 * 86400)
            let old = try store.load(now: later)
            #expect(old.companion.name == "솜")
            #expect(old.monitoring.paused)
            #expect(old.companion.has(.grandchild))
            #expect(old.companion.memories.count == 11)
            #expect(old.timer == nil)
            #expect(old.goals[0].completed == [day])
            #expect(old.activities.isEmpty)
            try store.save(old)
            let second = try store.load(now: later)
            #expect(second == old)
        }
    }

    @Test func homeFixturesAreOptionalAndRoundTrip() throws {
        try isolated { store in
            var game = Game(now: now)
            #expect(game.home.isEmpty && game.scene == nil)
            try store.save(game)
            let legacy = try String(contentsOf: store.file, encoding: .utf8)
            #expect(!legacy.contains("scene") && !legacy.contains("alerts"))
            game.home.place(Fixture(.house, x: 3, scale: 0))
            game.home.place(Fixture(.house, x: 0.2))
            #expect(game.home.fixtures.count == 1 && game.home.fixtures[0].x == 0.2)
            game.preferences.alerts = true
            try store.save(game)
            let read = try store.load(now: now)
            #expect(read == game && read.home.has(.house) && read.preferences.alerts == true)
            game.home.remove(.house)
            #expect(game.scene == nil)
        }
    }

    @Test func invalidAndNewerFormatsNeverOverwrittenOnOpen() throws {
        try isolated { store in
            try store.save(Game(now: now))
            for data in [Data("incomplete".utf8), Data(#"{"version":123}"#.utf8)] {
                try data.write(to: store.file)
                #expect(throws: (any Error).self) { try store.load(now: now) }
                #expect(try Data(contentsOf: store.file) == data)
            }
        }
    }

    @Test func deletingHistoryRemovesLabelsFromDisk() throws {
        try isolated { store in
            var game = Game(now: now)
            let marker = UUID().uuidString
            game.record(Activity(day: Day(now), label: marker, seconds: 900, category: .leisure))
            try store.save(game)
            game.eraseActivities()
            try store.save(game)
            let string = try String(contentsOf: store.file, encoding: .utf8)
            #expect(!string.contains(marker))
            #expect(try FileManager.default.contentsOfDirectory(atPath: store.directory.path) == ["state.json"])
        }
    }

    @Test func invalidRulesNeverWidenAccessOnRelaunch() throws {
        try isolated { store in
            var game = Game(now: now)
            game.monitoring.recordTime = true
            var rule = AppRule(id: "com.apple.Safari", name: "Safari")
            rule.sites = [SiteRule("video.example.org", category: .leisure)!]
            game.monitoring.rules = [rule]
            try store.save(game)
            #expect(try store.load(now: now) == game)
            game.monitoring.rules[0].category = .leisure
            try store.save(game)
            let bad = try Data(contentsOf: store.file)
            #expect(throws: LocalStore.Failure.self) { try store.load(now: now) }
            #expect(try Data(contentsOf: store.file) == bad)
            game.monitoring.rules[0].sites = []
            try store.save(game)
            #expect(throws: LocalStore.Failure.self) { try store.load(now: now) }
        }
    }
}
