import Foundation
import Testing

@testable import LilLoop
@testable import LoopArt
@testable import LoopCore
@testable import LoopStore

/// 사용자 요청(2026-12-22): 코드를 입력해야 캐릭터가 나타난다. What the app does with a
/// code from the sheet to the desktop (Support/Received.swift), against a
/// server in memory and with a save folder of its own. Nothing is put on the
/// screen: there is a model here and no window.
private final class Giver: StoreTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var gifts: [String: Gift] = [:], used: Set<String> = [], bytes: [String: Data] = [:]
    private static let part = 3 << 20
    /// No connection.
    var isAway = false
    /// Answers as the server did before there were codes.
    var isOld = false
    /// Says what this copy has, and does not let the answer through yet.
    var isLate = false
    private(set) var pieces = 0, questions = 0
    /// Every request of any kind.
    private(set) var requests = 0

    @discardableResult
    func put(
        _ code: String, _ id: String, version: Int = 1, title: String = "보리", body: String = "corgi", needs: Int = 1,
        _ files: [String: Data]
    ) -> Gift {
        let gift = Gift(
            id: id, version: version, title: title, body: body, needs: needs, part: Self.part,
            files: files.sorted { $0.key < $1.key }.map { .init(name: $0.key, sha256: Gift.hash($0.value), bytes: $0.value.count) })
        lock.withLock {
            gifts[code] = gift
            for data in files.values { bytes[Gift.hash(data)] = data }
        }
        return gift
    }
    func revoke(_ code: String) { lock.withLock { gifts[code] = nil } }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        lock.withLock { requests += 1 }
        if isAway { throw URLError(.notConnectedToInternet) }
        let (status, data) = lock.withLock { answer(request) }
        while isLate, request.url?.lastPathComponent == "entitlements" { try await Task.sleep(for: .milliseconds(5)) }
        return (data, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }

    private func answer(_ request: URLRequest) -> (Int, Data) {
        func said(_ status: Int, _ text: String) -> (Int, Data) { (status, Data(text.utf8)) }
        func text(_ gift: Gift) -> String { (try? JSONEncoder().encode(gift)).map { String(decoding: $0, as: UTF8.self) } ?? "" }
        switch request.url?.lastPathComponent {
        case "redeem":
            let typed = request.httpBody.flatMap { try? JSONDecoder().decode([String: String].self, from: $0) }?["code"] ?? ""
            guard let gift = gifts[typed] else { return said(404, #"{"error":"code_unknown"}"#) }
            used.insert(typed)
            return said(200, #"{"environment":"sandbox","character":\#(text(gift))}"#)
        case "entitlements":
            questions += 1
            if isOld { return said(200, #"{"environment":"sandbox","actors":[]}"#) }
            let all = used.compactMap { gifts[$0] }.sorted { $0.id < $1.id }.map(text).joined(separator: ",")
            return said(200, #"{"environment":"sandbox","actors":[],"characters":[\#(all)]}"#)
        case "file":
            pieces += 1
            let asked = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
            guard asked.map(\.name) == ["h", "p"], let data = asked[0].value.flatMap({ bytes[$0] }),
                let from = asked[1].value.flatMap(Int.init).map({ $0 * Self.part }), from < data.count
            else { return said(404, #"{"error":"not_found"}"#) }
            return (200, data.subdata(in: from..<min(data.count, from + Self.part)))
        case "config": return said(200, #"{"environment":"sandbox","enabled":false}"#)
        default: return said(404, "{}")
        }
    }
}

/// The app's own characters stand in for the made ones, on another's body.
private let media = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().appendingPathComponent("Artwork/Media")
private func model(_ name: String) throws -> Data { try Data(contentsOf: media.appendingPathComponent("Cast/\(name).glb")) }

@MainActor @Suite(.serialized) struct ReceivedTests {
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("lilloop-received-\(UUID().uuidString)")
    private let giver = Giver()
    private func tidy() { try? FileManager.default.removeItem(at: folder) }

    /// The app at launch, with what is in the folder.
    private func launch(selling: Bool = true) throws -> Model {
        let store = LocalStore(directory: folder), game = try store.load(now: Date())
        let site = try #require(StoreSite(origin: "https://store.test", environment: .sandbox))
        let app = Model(
            game: game, now: Date(), store: store, setup: game.isSetUp ? nil : .firstMeeting,
            purchases: selling ? Purchases(site: site, directory: folder, transport: giver) : nil)
        if !game.isSetUp { app.begin(name: "솔", with: .tabby, look: .first) }
        return app
    }

    private func wait(_ what: Comment, until done: () -> Bool) async throws {
        let end = Date().addingTimeInterval(25)
        while !done() {
            try #require(Date() < end, what)
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    /// Enters a code and waits for what comes of it.
    private func enter(_ code: String, in app: Model) async throws -> Reception {
        app.receive(code)
        #expect(app.reception == .checking)
        try await wait("an answer to \(code)") { !app.reception.isBusy }
        return app.reception
    }
    /// The character that a code brought, with its files.
    @discardableResult
    private func arrived(_ code: String, in app: Model) async throws -> CharacterShelf.Item {
        let end = try await enter(code, in: app)
        guard case .arrived(let member) = end else {
            Issue.record("\(code): \(end)")
            throw CancellationError()
        }
        #expect(app.members.contains(member) && !member.talks)
        return try #require(app.received.first { $0.guest == member.guest && $0.title == member.title })
    }
    private func refusal(_ code: String, in app: Model) async throws -> String {
        let end = try await enter(code, in: app)
        guard case .refused(let why) = end else {
            Issue.record("\(code): \(end)")
            throw CancellationError()
        }
        return why
    }

    @Test func aCharacterAppearsOnceItsCodeIsEntered() async throws {
        defer { tidy() }
        giver.put("BORI", "bori", ["model.glb": try model("raccoon")])
        let app = try launch()
        #expect(app.members.map(\.title) == ["치즈 고양이"])
        app.enterCode()
        #expect(app.sheet?.id == Sheet.code.id && app.reception == .asking)

        #expect(try await refusal("BORY", in: app).hasPrefix("없는 코드입니다"))
        #expect(app.members.count == 1)

        let item = try await arrived("BORI", in: app)
        #expect(item.title == "보리")
        #expect(app.members.map(\.id) == ["tabby", "@bori"])
        // It is not put on the desktop unasked.
        #expect(app.member.id == "tabby" && app.isOut(.tabby))

        app.use(app.members[1])
        #expect(app.member.id == "@bori" && app.kind == "보리" && app.actor == .corgi)
        #expect(app.prefs.showCompanion && !app.isOut(.corgi) && !app.isOut(.tabby))
        #expect(app.prefs.attire(for: .corgi).guest == "bori")
    }

    @Test func itStaysWithoutAConnection() async throws {
        defer { tidy() }
        giver.put("NURI", "nuri", title: "누리", ["model.glb": try model("raccoon")])
        let app = try launch()
        _ = try await arrived("NURI", in: app)
        app.use(app.members[1])

        giver.isAway = true
        let offline = try launch()
        #expect(offline.setup == nil && offline.members.map(\.title) == ["치즈 고양이", "누리"] && offline.member.id == "@nuri")
        offline.refreshPurchases(.manual)
        try await Task.sleep(for: .milliseconds(200))
        #expect(offline.member.id == "@nuri")
        // A build without a store has no one to ask, and shows what is there.
        let quiet = try launch(selling: false)
        #expect(quiet.member.id == "@nuri")
        quiet.receive("NURI")
        #expect(quiet.reception != .checking && quiet.members.count == 2)
        guard case .refused(let why) = quiet.reception, why.hasPrefix("없는 코드입니다") else {
            Issue.record("\(quiet.reception)")
            return
        }

        // The player's own is one click away, and is what is left when the
        // files are gone.
        quiet.use(.tabby)
        #expect(quiet.space.guest == nil && quiet.actor == .tabby)
        quiet.use(quiet.members[1])
        try FileManager.default.removeItem(at: folder.appendingPathComponent("Characters"))
        let bare = try launch(selling: false)
        #expect(bare.members.map(\.id) == ["tabby"] && bare.member.id == "tabby" && bare.space.guest == nil)
    }

    @Test func whatIsTakenBackGoes() async throws {
        defer { tidy() }
        giver.put("DURI", "duri", title: "두리", ["model.glb": try model("raccoon")])
        giver.put("CHOCO", "choco", title: "초코", body: "siamese", ["model.glb": try model("fox")])
        let app = try launch()
        let duri = try await arrived("DURI", in: app)
        _ = try await arrived("CHOCO", in: app)
        app.use(try #require(app.members.first { $0.id == "@duri" }))

        // An answer that says nothing of characters takes none away.
        giver.isOld = true
        app.refreshPurchases(.manual)
        try await Task.sleep(for: .milliseconds(200))
        #expect(app.member.id == "@duri" && app.received.count == 2)

        giver.isOld = false
        giver.revoke("DURI")
        app.refreshPurchases(.manual)
        try await wait("the character to go") { app.received.count == 1 }
        #expect(app.members.map(\.title) == ["치즈 고양이", "초코"] && app.member.id == "tabby")
        #expect(app.message?.contains("‘두리’") == true)
        #expect(!FileManager.default.fileExists(atPath: duri.folder.path))
        #expect(GuestMedia.file("model.glb", of: "duri") == nil && GuestMedia.file("model.glb", of: "choco") != nil)
    }

    @Test func aNewModelTakesThePlaceOfTheLast() async throws {
        defer { tidy() }
        giver.put("MARU", "maru", title: "마루", ["model.glb": try model("raccoon")])
        let app = try launch()
        let first = try await arrived("MARU", in: app)
        app.use(app.members[1])
        func picture() -> Data? {
            Kinetic.shared.load(.corgi, stage: .adult, look: .first, kit: app.prefs.attire(for: .corgi))?
                .draw(LiveMotion(), pixels: 160)?.image.dataProvider?.data as Data?
        }
        let before = try #require(picture())

        giver.put("MARU", "maru", version: 2, title: "마루", ["model.glb": try model("fox")])
        app.refreshPurchases(.manual)
        try await wait("the new model") { app.received.first?.folder != first.folder }
        #expect(app.member.id == "@maru")
        #expect(try #require(picture()) != before)

        // Another name, then another body: the same files, not fetched again.
        let pieces = giver.pieces
        giver.put("MARU", "maru", version: 2, title: "마루 2", ["model.glb": try model("fox")])
        app.refreshPurchases(.manual)
        try await wait("the new name") { app.kind == "마루 2" }
        giver.put("MARU", "maru", version: 3, title: "마루 2", body: "siamese", ["model.glb": try model("fox")])
        app.refreshPurchases(.manual)
        try await wait("the new body") { app.actor == .siamese }
        #expect(app.space.guest == Guest(id: "maru", body: .siamese) && giver.pieces == pieces)

        // The first files go at the next launch, when nothing draws them.
        #expect(FileManager.default.fileExists(atPath: first.folder.path))
        let again = try launch()
        #expect(!FileManager.default.fileExists(atPath: first.folder.path) && again.actor == .siamese)
    }

    @Test func whatCannotBeShownSaysWhy() async throws {
        defer { tidy() }
        giver.put("LATER", "later", needs: Guest.understood + 1, ["model.glb": Data([1])])
        giver.put("BROKEN", "broken", ["model.glb": Data(repeating: 1, count: 100)])
        let app = try launch()
        #expect(try await refusal("LATER", in: app).contains("업데이트"))
        #expect(giver.pieces == 0)
        #expect(try await refusal("BROKEN", in: app).contains("읽을 수 없습니다"))
        giver.isAway = true
        #expect(try await refusal("LATER", in: app).contains("연결할 수 없습니다"))
        #expect(app.members.map(\.id) == ["tabby"])
    }

    /// The server said what this copy has before a code was entered, and its
    /// answer comes after the character: it takes nothing away.
    @Test func anAnswerFromBeforeTheCodeTakesNothing() async throws {
        defer { tidy() }
        giver.put("SORI", "sori", title: "소리", ["model.glb": try model("raccoon")])
        giver.put("HARU", "haru", title: "하루", body: "siamese", ["model.glb": try model("fox")])
        let app = try launch()
        _ = try await arrived("SORI", in: app)
        giver.isLate = true
        app.refreshPurchases(.manual)
        try await wait("the question") { giver.questions == 1 }
        _ = try await arrived("HARU", in: app)
        giver.isLate = false
        try await Task.sleep(for: .milliseconds(300))
        #expect(Set(app.received.map(\.id)) == ["sori", "haru"])
        // The next one knows of both.
        giver.revoke("SORI")
        app.refreshPurchases(.manual)
        try await wait("the other to go") { app.received.map(\.id) == ["haru"] }
    }

    /// 사용자 결정(2026-12-22): 감스트는 앱에 들어 있고, 코드 GAMST를 입력하면 나타난다.
    /// No server is asked, so his code also works without a connection and
    /// in a build without a store.
    @Test(arguments: [(true, false), (true, true), (false, false)])
    func gamstIsInTheAppAndComesWithHisCode(_ selling: Bool, _ away: Bool) async throws {
        defer { tidy() }
        giver.isAway = away
        let app = try launch(selling: selling)
        let before = giver.requests
        #expect(app.members.map(\.id) == ["tabby"] && !app.game.shown.contains(.gamst) && app.storefront == (selling ? .closed : nil))
        app.enterCode()
        #expect(app.sheet?.id == Sheet.code.id && app.reception == .asking)

        app.receive(" gam-st ")
        let him = try #require(app.members.last)
        #expect(app.reception == .arrived(him) && him.id == "gamst" && him.title == "감스트" && him.guest == nil && him.talks)
        // His own from now on, for nothing, and among what the store shows.
        #expect(app.members.map(\.id) == ["tabby", "gamst"] && app.owned == [.tabby, .gamst] && app.game.shown.contains(.gamst))
        // Not on the desktop unasked, and silent until sounds are turned on.
        #expect(app.isOut(.tabby) && !app.space.sounds)
        app.use(him)
        #expect(app.isOut(.gamst) && app.member == him && app.kind == "감스트" && app.prefs.showCompanion)
        // Typed again, he is still one.
        app.receive("GAMST")
        #expect(app.reception == .arrived(him) && app.members.count == 2)
        #expect(giver.requests == before && app.received.isEmpty)
        // Nothing is asked, so there is no key to ask with either.
        #expect(try !FileManager.default.contentsOfDirectory(atPath: folder.path).contains { $0.hasPrefix("purchases") })

        let again = try launch(selling: selling)
        #expect(again.isOut(.gamst) && again.members.map(\.id) == ["tabby", "gamst"])
        if selling, !away {
            // What the server knows of this copy takes nothing from him.
            giver.put("PORI", "pori", title: "포리", ["model.glb": try model("raccoon")])
            try await arrived("PORI", in: again)
            again.refreshPurchases(.manual)
            try await wait("the question") { giver.questions > 0 }
            try await Task.sleep(for: .milliseconds(200))
            #expect(again.members.map(\.id) == ["tabby", "gamst", "@pori"] && again.isOut(.gamst))
        }
    }

    /// The first screen has no character to add one to.
    @Test func noCodeIsTakenBeforeTheFirstCharacter() throws {
        defer { tidy() }
        let app = Model(game: Game(now: Date()), now: Date(), store: LocalStore(directory: folder), setup: .firstMeeting)
        app.enterCode()
        app.receive("GAMST")
        #expect(app.sheet == nil && app.reception == .asking && !app.game.owns(.gamst))
    }
}
