import Foundation
import Testing

@testable import LoopCore
@testable import LoopStore

/// 사용자 요청(2026-12-22): 개인을 위해 만든 캐릭터를 코드로 준다. The app's side of
/// it: a code goes to the server, the character's files come back in pieces
/// and are kept in the save folder.
///
/// A small server of characters: it knows some codes, and hands out files by
/// their hash the way Site/api/_lib/gifts.js does.
final class GiftServer: StoreTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var seen: [URLRequest] = []
    private var codes: [String: Gift] = [:]
    private var bytes: [String: Data] = [:]
    /// What it changes in a piece before it is sent.
    var spoils: (@Sendable (Data) -> Data)?
    var part = 1000

    var requests: [URLRequest] { lock.withLock { seen } }
    /// The files that were asked for, a line for each piece.
    var pieces: [String] {
        requests.filter { $0.url?.lastPathComponent == "file" }.compactMap { $0.url?.query }
    }

    func put(_ code: String, _ id: String, version: Int = 1, title: String = "보리", body: String = "corgi", needs: Int = 1, _ files: [String: Data]) -> Gift {
        let gift = Gift(
            id: id, version: version, title: title, body: body, needs: needs, part: part,
            files: files.sorted { $0.key < $1.key }.map { .init(name: $0.key, sha256: Gift.hash($0.value), bytes: $0.value.count) })
        lock.withLock {
            codes[code] = gift
            for data in files.values { bytes[Gift.hash(data)] = data }
        }
        return gift
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        lock.withLock { seen.append(request) }
        let (status, data) = lock.withLock { answer(request) }
        return (data, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }

    private func answer(_ request: URLRequest) -> (Int, Data) {
        func said(_ status: Int, _ text: String) -> (Int, Data) { (status, Data(text.utf8)) }
        switch request.url?.lastPathComponent {
        case "redeem":
            let typed = request.httpBody.flatMap { try? JSONDecoder().decode([String: String].self, from: $0) }?["code"]
            guard let gift = typed.flatMap({ codes[$0] }), let text = try? JSONEncoder().encode(gift) else {
                return said(404, #"{"error":"code_unknown"}"#)
            }
            return said(200, #"{"environment":"sandbox","character":\#(String(decoding: text, as: UTF8.self))}"#)
        case "entitlements":
            let all = codes.values.sorted { $0.id < $1.id }.compactMap { try? JSONEncoder().encode($0) }
                .map { String(decoding: $0, as: UTF8.self) }
            return said(200, #"{"environment":"sandbox","actors":[],"characters":[\#(all.joined(separator: ","))]}"#)
        case "file":
            let asked = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
            guard request.bearer == nil, asked.map(\.name) == ["h", "p"], let hash = asked[0].value,
                let index = asked[1].value.flatMap(Int.init), let data = bytes[hash], index * part < data.count
            else { return said(404, #"{"error":"not_found"}"#) }
            let piece = data.subdata(in: index * part..<min(data.count, (index + 1) * part))
            return (200, spoils?(piece) ?? piece)
        default:
            return said(404, #"{"error":"not_found"}"#)
        }
    }
}

@Suite struct GiftTests {
    private func gift(_ change: (inout [String: Any]) -> Void = { _ in }) throws -> Gift {
        var body: [String: Any] = [
            "id": "bori", "version": 1, "title": "보리", "body": "corgi", "needs": 1, "part": 3_145_728,
            "files": [["name": "model.glb", "sha256": String(repeating: "a1", count: 32), "bytes": 900_000]],
        ]
        change(&body)
        return try JSONDecoder().decode(Gift.self, from: JSONSerialization.data(withJSONObject: body))
    }
    private func file(_ name: String = "model.glb", _ hash: String = String(repeating: "a1", count: 32), _ bytes: Int = 10) -> [String: Any] {
        ["name": name, "sha256": hash, "bytes": bytes]
    }

    @Test func onlyWhatWasAgreedIsTaken() throws {
        #expect(try gift().isSound)
        #expect(try gift { $0["files"] = (0..<64).map { file("a\($0).m4a") } }.isSound)
        #expect(try gift { $0["title"] = "초코 2세" }.isSound)
        for (name, value) in [
            ("id", ""), ("id", "Bori"), ("id", "../bori"), ("id", String(repeating: "a", count: 33)), ("title", ""), ("title", "  "),
            ("title", "보\n리"), ("title", String(repeating: "가", count: 61)), ("version", 0), ("needs", 0), ("part", 0), ("part", 5_000_000),
        ] as [(String, Any)] {
            #expect(try !gift { $0[name] = value }.isSound, "\(name): \(value)")
        }
        for name in ["", ".model.glb", "../model.glb", "a/b.glb", "모델.glb", "a b.glb", "model.glb\n", "-a", String(repeating: "a", count: 65)] {
            #expect(try !gift { $0["files"] = [file(name)] }.isSound, "\(name)")
        }
        for files in [
            [], (0..<65).map { file("a\($0).m4a") }, [file(), file()], [file("model.glb"), file("Model.GLB")],
            [file("a.glb", String(repeating: "A1", count: 32))], [file("a.glb", "a1")], [file("a.glb", bytes: 0)],
            [file("a.glb", bytes: 24 * 1_048_576 + 1)], (0..<3).map { file("a\($0).glb", bytes: 22 * 1_048_576) },
        ] {
            #expect(try !gift { $0["files"] = files }.isSound)
        }
    }
    private func file(_ name: String, bytes: Int) -> [String: Any] { file(name, String(repeating: "a1", count: 32), bytes) }

    @Test func aBodyOrANeedOfALaterVersionWaitsForAnUpdate() throws {
        #expect(try gift().guest == Guest(id: "bori", body: .corgi))
        // Sound, so that the app can say why it is not shown.
        for later in [try gift { $0["body"] = "dragon" }, try gift { $0["needs"] = 2 }] {
            #expect(later.isSound && later.guest == nil)
        }
        #expect(try gift { $0["body"] = "tabby" }.guest == nil && gift { $0["body"] = "gamst" }.guest == nil)
    }

    @Test func aFileIsCutIntoPieces() {
        func pieces(_ bytes: Int) -> [Int] { Gift.File(name: "a", sha256: "", bytes: bytes).pieces(of: 100) }
        #expect(pieces(1) == [1] && pieces(100) == [100] && pieces(101) == [100, 1] && pieces(250) == [100, 100, 50])
    }

    @Test func theSameFilesHaveOneNameInAnyOrder() throws {
        let one = try gift { $0["files"] = [file("a"), file("b")] }, other = try gift { $0["files"] = [file("b"), file("a")]; $0["version"] = 7 }
        #expect(one.contents == other.contents && one.contents.wholeMatch(of: /[a-f0-9]{32}/) != nil)
        #expect(try one.contents != gift { $0["files"] = [file("a"), file("c")] }.contents)
        #expect(try one.contents != gift { $0["files"] = [file("a"), file("b", bytes: 11)] }.contents)
    }
}

@Suite struct CodeTests {
    private let model = Data((0..<2500).map { UInt8($0 % 251) })

    @Test func aCodeIsUsedOnThisCopy() async throws {
        let directory = Fixture.scratch(), server = GiftServer()
        defer { try? FileManager.default.removeItem(at: directory) }
        let bori = server.put("BORI-2026", "bori", ["model.glb": model])
        let purchases = Purchases(site: Fixture.site, directory: directory, transport: server)
        #expect(try await purchases.redeem("  BORI-2026\n") == bori)
        let asked = try #require(server.requests.first)
        #expect(asked.url?.absoluteString == "https://shop.example/api/sandbox/redeem" && asked.httpMethod == "POST")
        #expect(asked.text == #"{"code":"BORI-2026"}"# && asked.value(forHTTPHeaderField: "Content-Type") == "application/json")
        // The secret it was used with is this copy's, on disk, and the one
        // a purchase is made with.
        let kept = try PurchaseFile(directory: directory, environment: .sandbox).load()
        #expect(asked.bearer == "Bearer \(try #require(kept.key).value)" && kept.pending.isEmpty)
        #expect(try await purchases.redeem("BORI-2026") == bori)
        let standing = try #require(try await purchases.refresh(on: .launch))
        #expect(standing.characters == [bori] && standing.actors.isEmpty && !standing.waiting)
        #expect(Set(server.requests.map(\.bearer)).count == 1)
    }

    @Test func aCodeThatDoesNotWorkSaysWhy() async throws {
        let directory = Fixture.scratch(), stub = Stub()
        defer { try? FileManager.default.removeItem(at: directory) }
        let purchases = Purchases(site: Fixture.site, directory: directory, transport: stub)
        for (status, word, error) in [
            (404, "code_unknown", StoreError.codeUnknown), (410, "code_closed", .codeClosed), (409, "code_used", .codeUsed),
            (429, "too_many_requests", .tooManyRequests), (500, "server_error", .rejected(500)),
        ] {
            stub.then(status, #"{"error":"\#(word)"}"#)
            await #expect(throws: error) { try await purchases.redeem("BORI") }
        }
        // A site from before there were codes.
        stub.then(404, "<!doctype html>")
        await #expect(throws: StoreError.rejected(404)) { try await purchases.redeem("BORI") }
        await #expect(throws: StoreError.offline) { try await purchases.redeem("BORI") }
        // Nothing that could be a code is not sent.
        let asked = stub.requests.count
        for text in ["", " \n", String(repeating: "a", count: 201)] {
            await #expect(throws: StoreError.codeUnknown) { try await purchases.redeem(text) }
        }
        #expect(stub.requests.count == asked)
        // The other side of the store, and what no one agreed to.
        let good = #"{"id":"bori","version":1,"title":"보리","body":"corgi","needs":1,"part":100,"files":[{"name":"model.glb","sha256":"\#(String(repeating: "a", count: 64))","bytes":10}]}"#
        stub.then(200, #"{"environment":"live","character":\#(good)}"#)
        stub.then(200, #"{"environment":"sandbox","character":\#(good.replacingOccurrences(of: "model.glb", with: "../model.glb"))}"#)
        stub.then(200, #"{"environment":"sandbox"}"#)
        for _ in 0..<3 { await #expect(throws: StoreError.malformed) { try await purchases.redeem("BORI") } }
    }

    @Test func whatWasBoughtCountsWhateverIsSaidOfTheRest() async throws {
        let good = #"{"id":"bori","version":1,"title":"보리","body":"corgi","needs":1,"part":100,"files":[{"name":"model.glb","sha256":"\#(String(repeating: "a", count: 64))","bytes":10}]}"#
        func held(_ characters: String) async throws -> Entitlements {
            let stub = Stub(200, #"{"environment":"sandbox","actors":["fox"],"orders":[],"pending":[]\#(characters)}"#)
            return try await StoreClient(site: Fixture.site, transport: stub).entitlements(secret: Fixture.secret)
        }
        // Not said, or not understood: nothing is known to be gone.
        for said in ["", #","characters":null"#, #","characters":"none""#, #","characters":[\#(good),{"id":"choco"}]"#, #","characters":[\#(good.replacingOccurrences(of: "\"part\":100", with: "\"part\":0"))]"#] {
            let answer = try await held(said)
            #expect(answer.actors == [.fox] && answer.characters == nil, "\(said)")
        }
        #expect(try await held(#","characters":[]"#).characters == [])
        #expect(try await held(#","characters":[\#(good)]"#).characters?.map(\.id) == ["bori"])
    }

    @Test func aPieceIsAskedForWithoutTheSecret() async throws {
        let server = GiftServer()
        let bori = server.put("BORI", "bori", ["model.glb": model])
        let client = StoreClient(site: Fixture.site, transport: server)
        let pieces = [try await client.piece(0, of: bori.files[0]), try await client.piece(2, of: bori.files[0])]
        #expect(pieces == [model.prefix(1000), model.suffix(500)])
        #expect(server.requests.map { $0.url?.absoluteString } == [0, 2].map { "https://shop.example/api/sandbox/file?h=\(bori.files[0].sha256)&p=\($0)" })
        #expect(server.requests.allSatisfy { $0.bearer == nil && $0.httpMethod == "GET" })
        await #expect(throws: StoreError.rejected(404)) { try await client.piece(3, of: bori.files[0]) }
    }
}

@Suite struct CharacterShelfTests {
    private let model = Data((0..<2500).map { UInt8($0 % 251) }), voice = Data(repeating: 7, count: 300)
    private final class Told: @unchecked Sendable {
        private let lock = NSLock()
        private var all: [Double] = []
        var shares: [Double] { lock.withLock { all } }
        func hear(_ share: Double) { lock.withLock { all.append(share) } }
    }
    private func names(_ url: URL) -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []).sorted() }
    private func mode(_ url: URL) -> Int? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.posixPermissions] as? Int
    }

    @Test func whatACodeBringsIsKeptWhole() async throws {
        let directory = Fixture.scratch(), server = GiftServer(), told = Told()
        defer { try? FileManager.default.removeItem(at: directory) }
        let purchases = Purchases(site: Fixture.site, directory: directory, transport: server)
        let shelf = purchases.shelf
        #expect(shelf.items().isEmpty && shelf.ids().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: directory.path))

        let bori = server.put("BORI", "bori", ["model.glb": model, "bark.m4a": voice])
        let item = try await purchases.fetch(bori) { told.hear($0) }
        #expect(item.guest == Guest(id: "bori", body: .corgi) && item.title == "보리" && item.id == "bori")
        #expect(names(item.folder) == ["bark.m4a", "model.glb"])
        #expect(try Data(contentsOf: item.folder.appendingPathComponent("model.glb")) == model)
        #expect(try Data(contentsOf: item.folder.appendingPathComponent("bark.m4a")) == voice)
        #expect(server.pieces.count == 4)
        #expect(told.shares.first == 0 && told.shares.last == 1 && told.shares == told.shares.sorted() && Set(told.shares).count == 5)
        // Only the person whose Mac it is can look at it.
        #expect(mode(shelf.folder) == 0o700 && mode(item.folder) == 0o700)
        #expect(mode(item.folder.appendingPathComponent("model.glb")) == 0o600)
        #expect(names(shelf.folder) == ["bori"] && names(shelf.folder.appendingPathComponent("bori")) == [item.folder.lastPathComponent, "character.json"].sorted())
        // It is here at the next launch, without asking anyone, and is not
        // fetched a second time.
        #expect(CharacterShelf(directory: directory).items() == [item])
        #expect(try await purchases.fetch(bori) == item && server.pieces.count == 4)
    }

    @Test func onlyWhatChangedIsFetchedAgain() async throws {
        let directory = Fixture.scratch(), server = GiftServer()
        defer { try? FileManager.default.removeItem(at: directory) }
        let purchases = Purchases(site: Fixture.site, directory: directory, transport: server)
        let shelf = purchases.shelf
        let first = try await purchases.fetch(server.put("BORI", "bori", ["model.glb": model, "bark.m4a": voice]))
        #expect(server.pieces.count == 4)
        // Another name for the same files.
        let named = try await purchases.fetch(server.put("BORI", "bori", title: "보리 (겨울)", ["model.glb": model, "bark.m4a": voice]))
        #expect(named.title == "보리 (겨울)" && named.folder == first.folder && server.pieces.count == 4)
        #expect(shelf.items() == [named])
        // Another voice: the model is taken from what is here.
        let louder = Data(repeating: 9, count: 400)
        let second = try await purchases.fetch(server.put("BORI", "bori", version: 2, ["model.glb": model, "bark.m4a": louder]))
        #expect(server.pieces.count == 5 && second.folder != first.folder && shelf.items() == [second])
        #expect(try Data(contentsOf: second.folder.appendingPathComponent("model.glb")) == model)
        #expect(try Data(contentsOf: second.folder.appendingPathComponent("bark.m4a")) == louder)
        // The last one stays while it may be in use, and goes at the next launch.
        #expect(names(first.folder) == ["bark.m4a", "model.glb"])
        let kept = shelf.folder.appendingPathComponent("bori")
        try FileManager.default.createDirectory(at: kept.appendingPathComponent(".\(UUID().uuidString)"), withIntermediateDirectories: false)
        try Data().write(to: kept.appendingPathComponent("notes.txt"))
        shelf.tidy()
        #expect(names(kept) == [second.folder.lastPathComponent, "character.json", "notes.txt"].sorted())
        #expect(shelf.items() == [second])
    }

    @Test func whatDoesNotArriveWholeIsNotKept() async throws {
        let directory = Fixture.scratch(), server = GiftServer()
        defer { try? FileManager.default.removeItem(at: directory) }
        let purchases = Purchases(site: Fixture.site, directory: directory, transport: server)
        let shelf = purchases.shelf
        let bori = server.put("BORI", "bori", ["model.glb": model])
        for spoil in [{ @Sendable in $0.dropLast() + [0] }, { @Sendable in $0.dropLast() }, { @Sendable in $0 + [0] }, { @Sendable _ in Data() }] as [@Sendable (Data) -> Data] {
            server.spoils = spoil
            await #expect(throws: StoreError.malformed) { try await purchases.fetch(bori) }
            #expect(shelf.items().isEmpty && names(shelf.folder).isEmpty)
        }
        server.spoils = nil
        // One the owner took down between the code and the files.
        let gone = Gift(id: "choco", version: 1, title: "초코", body: "fox", needs: 1, part: 1000, files: [.init(name: "model.glb", sha256: String(repeating: "0", count: 64), bytes: 10)])
        await #expect(throws: StoreError.rejected(404)) { try await purchases.fetch(gone) }
        #expect(shelf.items().isEmpty && shelf.ids().isEmpty)
        // It works when it is tried again, and a file that was lost since
        // then is fetched again.
        let item = try await purchases.fetch(bori), file = item.folder.appendingPathComponent("model.glb")
        try FileManager.default.removeItem(at: file)
        #expect(shelf.items().isEmpty)
        #expect(try await purchases.fetch(bori) == item && Data(contentsOf: file) == model)
        try Data([1, 2, 3]).write(to: file)
        #expect(shelf.items().isEmpty)
        #expect(try await purchases.fetch(bori) == item && Data(contentsOf: file) == model)
        // So is everything when the note on it cannot be read.
        try Data("{".utf8).write(to: shelf.folder.appendingPathComponent("bori/character.json"))
        #expect(shelf.items().isEmpty && shelf.ids() == ["bori"])
        shelf.tidy()
        let before = server.pieces.count
        #expect(try await purchases.fetch(bori) == item && shelf.items() == [item] && server.pieces.count == before)
    }

    @Test func whatIsTakenBackIsGone() async throws {
        let directory = Fixture.scratch(), server = GiftServer()
        defer { try? FileManager.default.removeItem(at: directory) }
        let purchases = Purchases(site: Fixture.site, directory: directory, transport: server)
        let shelf = purchases.shelf
        _ = try await purchases.fetch(server.put("BORI", "bori", ["model.glb": model]))
        let duri = try await purchases.fetch(server.put("DURI", "duri", title: "두리", body: "owl", ["model.glb": voice]))
        #expect(shelf.items().map(\.id) == ["duri", "bori"] && shelf.ids() == ["bori", "duri"])
        for other in ["", ".", "..", "../bori", "Bori"] { shelf.remove(other) }
        #expect(shelf.ids() == ["bori", "duri"])
        shelf.remove("bori")
        #expect(shelf.items() == [duri] && names(shelf.folder) == ["duri"])
    }

    @Test func oneForALaterVersionIsNotTaken() async throws {
        let directory = Fixture.scratch(), server = GiftServer()
        defer { try? FileManager.default.removeItem(at: directory) }
        let purchases = Purchases(site: Fixture.site, directory: directory, transport: server)
        let first = try await purchases.fetch(server.put("BORI", "bori", ["model.glb": model]))
        for later in [server.put("BORI", "bori", version: 2, needs: 2, ["model.glb": voice]), server.put("BORI", "bori", version: 2, body: "dragon", ["model.glb": voice])] {
            await #expect(throws: StoreError.malformed) { try await purchases.fetch(later) }
        }
        // The one that is here can still be shown.
        #expect(purchases.shelf.items() == [first] && server.pieces.count == 3)
    }

    @Test func aFolderThatCannotBeWrittenToSaysSo() async throws {
        let directory = Fixture.scratch(), server = GiftServer()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data().write(to: directory.appendingPathComponent("Characters"))
        let purchases = Purchases(site: Fixture.site, directory: directory, transport: server)
        await #expect(throws: StoreError.unwritable) { try await purchases.fetch(server.put("BORI", "bori", ["model.glb": model])) }
        #expect(server.pieces.isEmpty && purchases.shelf.items().isEmpty)
    }
}
