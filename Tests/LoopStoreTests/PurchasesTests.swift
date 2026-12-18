import Foundation
import Testing
@testable import LoopCore
@testable import LoopStore

@Suite struct InstallSecretTests {
    @Test func aSecretIs32BytesAsBase64URLWithoutPadding() {
        var seen = Set<String>()
        for _ in 0..<200 {
            let secret = InstallSecret.make()
            #expect(secret.value.range(of: "^[A-Za-z0-9_-]{43}$", options: .regularExpression) != nil)
            let padded = secret.value.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/") + "="
            #expect(Data(base64Encoded: padded)?.count == 32)
            seen.insert(secret.value)
        }
        #expect(seen.count == 200)
        // Every byte value comes through, also the two that base64 spells differently.
        struct Ones: RandomNumberGenerator { mutating func next() -> UInt64 { .max } }
        var ones = Ones()
        #expect(InstallSecret.make(using: &ones).value == String(repeating: "_", count: 42) + "8")
    }

    @Test func onlyAWellFormedSecretIsOne() {
        #expect(InstallSecret(String(repeating: "a", count: 43)) != nil)
        for bad in [
            "", String(repeating: "a", count: 42), String(repeating: "a", count: 44), String(repeating: "a", count: 42) + "=",
            String(repeating: "a", count: 42) + "+", String(repeating: "a", count: 42) + " ", String(repeating: "가", count: 43),
        ] {
            #expect(InstallSecret(bad) == nil, "\(bad)")
        }
    }

    @Test func aSecretIsNeverWrittenOut() {
        let secret = InstallSecret.make()
        var dumped = ""
        dump(secret, to: &dumped)
        for text in ["\(secret)", String(describing: secret), String(reflecting: secret), dumped, "\([secret])", "\(Optional(secret) as Any)"] {
            #expect(!text.contains(secret.value), "\(text)")
        }
    }
}

@Suite struct PurchaseFileTests {
    @Test func theFileIsTheOwnersAloneAndAMissingOneIsEmpty() throws {
        let directory = Fixture.scratch()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = PurchaseFile(directory: directory, environment: .live)
        #expect(try file.load() == PurchaseRecord())
        #expect(!FileManager.default.fileExists(atPath: file.url.path))
        var record = PurchaseRecord()
        record.secret = Fixture.secret.value
        record.pending = [.init(transaction: Fixture.txn, opened: Date(timeIntervalSince1970: 1_800_000_000))]
        record.checked = Date(timeIntervalSince1970: 1_800_000_100)
        try file.save(record)
        #expect(try file.load() == record)
        let attributes = try FileManager.default.attributesOfItem(atPath: file.url.path)
        #expect(attributes[.posixPermissions] as? Int == 0o600)
        let folder = try FileManager.default.attributesOfItem(atPath: directory.path)
        #expect(folder[.posixPermissions] as? Int == 0o700)
        // Written again over itself, and nothing else is left in the folder.
        record.pending = []
        try file.save(record)
        #expect(try file.load() == record)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["purchases.json"])
        #expect(try FileManager.default.attributesOfItem(atPath: file.url.path)[.posixPermissions] as? Int == 0o600)
    }

    @Test func aFileThatCannotBeReadIsLeftAsItIs() throws {
        let directory = Fixture.scratch()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = PurchaseFile(directory: directory, environment: .sandbox)
        for broken in [
            "", "{", #"{"version":2,"pending":[]}"#, #"{"version":1,"pending":[],"secret":"short"}"#,
            #"{"version":1,"pending":[{"transaction":"x","opened":0}]}"#, #"{"version":1}"#,
        ] {
            try Data(broken.utf8).write(to: file.url)
            #expect(throws: StoreError.unreadableRecord, "\(broken)") { try file.load() }
        }
    }
}

@Suite struct PurchasesTests {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private func shop(_ stub: Stub, in directory: URL) -> Purchases {
        Purchases(site: Fixture.site, directory: directory, transport: stub)
    }
    private func record(in directory: URL) throws -> PurchaseRecord {
        try PurchaseFile(directory: directory, environment: .sandbox).load()
    }

    @Test func aCopyThatNeverOpenedACheckoutAsksNothing() async throws {
        let directory = Fixture.scratch()
        defer { try? FileManager.default.removeItem(at: directory) }
        let stub = Stub()
        let purchases = shop(stub, in: directory)
        for occasion: RefreshPolicy.Occasion in [.launch, .timer, .activation, .link, .visit, .manual, .routine] {
            #expect(try await purchases.refresh(on: occasion, now: t0) == nil)
        }
        #expect(stub.requests.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: directory.path))
        let open = await purchases.open(now: t0)
        #expect(!open.waiting && !open.watching)
    }

    @Test func theSecretIsOnDiskBeforeItIsSentAndIsUsedFromThenOn() async throws {
        let directory = Fixture.scratch()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = PurchaseFile(directory: directory, environment: .sandbox)
        let stub = Stub([
            { request in
                // What the server is told is what the file already holds.
                let kept = try file.load()
                guard let secret = kept.secret, request.bearer == "Bearer " + secret, kept.pending.isEmpty else {
                    throw URLError(.userAuthenticationRequired)
                }
                return (200, Fixture.checkout())
            }
        ])
        let purchases = shop(stub, in: directory)
        let opened = try await purchases.begin(Order(offer: .single, actors: [.fox]), now: t0)
        #expect(opened.transaction == Fixture.txn)
        let first = try record(in: directory)
        let secret = try #require(first.secret)
        #expect(InstallSecret(secret) != nil)
        #expect(first.pending == [.init(transaction: Fixture.txn, opened: t0)])
        #expect(try FileManager.default.attributesOfItem(atPath: file.url.path)[.posixPermissions] as? Int == 0o600)

        // A second checkout, and the question afterwards, are the same buyer.
        stub.then(200, Fixture.checkout(Fixture.other))
        stub.then(200, Fixture.entitlements([], pending: [Fixture.txn, Fixture.other]))
        _ = try await purchases.begin(Order(offer: .all, actors: []), now: t0.addingTimeInterval(5))
        let standing = try #require(try await purchases.refresh(on: .timer, now: t0.addingTimeInterval(8)))
        #expect(stub.requests.map(\.bearer) == Array(repeating: "Bearer " + secret, count: 3))
        #expect(standing == .init(actors: [], settled: [], waiting: true, watching: true))
        #expect(try record(in: directory).pending.map(\.transaction) == [Fixture.txn, Fixture.other])
        // The same checkout opened again is one checkout.
        stub.then(200, Fixture.checkout())
        _ = try await purchases.begin(Order(offer: .single, actors: [.fox]), now: t0.addingTimeInterval(9))
        #expect(try record(in: directory).pending.count == 2)
    }

    @Test func aCheckoutThatCouldNotBeOpenedLeavesNothingWaiting() async throws {
        let directory = Fixture.scratch()
        defer { try? FileManager.default.removeItem(at: directory) }
        let stub = Stub(503, #"{"error":"sales_disabled"}"#)
        let purchases = shop(stub, in: directory)
        await #expect(throws: StoreError.salesDisabled) {
            try await purchases.begin(Order(offer: .single, actors: [.fox]), now: t0)
        }
        stub.then(200, Fixture.checkout(host: "evil.example"))
        await #expect(throws: StoreError.untrustedLink) {
            try await purchases.begin(Order(offer: .single, actors: [.fox]), now: t0)
        }
        let kept = try record(in: directory)
        #expect(kept.secret != nil && kept.pending.isEmpty)
        let open = await purchases.open(now: t0)
        #expect(!open.waiting && !open.watching)
    }

    @Test func aPaymentIsFollowedUntilTheServerConfirmsIt() async throws {
        let directory = Fixture.scratch()
        defer { try? FileManager.default.removeItem(at: directory) }
        let stub = Stub(200, Fixture.checkout())
        let purchases = shop(stub, in: directory)
        _ = try await purchases.begin(Order(offer: .single, actors: [.fox]), now: t0)

        // The page is open and nothing is paid: keep looking, grant nothing.
        let unpaid = #"[{"id":"\#(Fixture.txn)","offer":"single","actors":["fox"],"status":"pending"}]"#
        stub.then(200, Fixture.entitlements([], orders: unpaid, pending: [Fixture.txn]))
        let waiting = try #require(try await purchases.refresh(on: .timer, now: t0.addingTimeInterval(3)))
        #expect(waiting == .init(actors: [], settled: [], waiting: true, watching: true))

        // The server could not be reached: nothing changes and nothing is lost.
        await #expect(throws: StoreError.offline) { try await purchases.refresh(on: .timer, now: t0.addingTimeInterval(6)) }
        stub.then(500, "oops")
        await #expect(throws: StoreError.rejected(500)) { try await purchases.refresh(on: .timer, now: t0.addingTimeInterval(9)) }
        stub.then(200, #"{"environment":"live","actors":["fox"]}"#)
        await #expect(throws: StoreError.malformed) { try await purchases.refresh(on: .timer, now: t0.addingTimeInterval(12)) }
        #expect(try record(in: directory).pending.count == 1)
        #expect(try record(in: directory).checked == t0.addingTimeInterval(3))
        let open = await purchases.open(now: t0.addingTimeInterval(12))
        #expect(open.waiting && open.watching)

        // Paid: the character is the server's to give, and the looking stops.
        let paid = #"[{"id":"\#(Fixture.txn)","offer":"single","actors":["fox"],"status":"paid"}]"#
        stub.then(200, Fixture.entitlements(["fox"], orders: paid))
        let done = try #require(try await purchases.refresh(on: .timer, now: t0.addingTimeInterval(15)))
        #expect(done.actors == [.fox] && !done.waiting && !done.watching)
        #expect(done.settled == [.init(id: Fixture.txn, status: .paid, offer: .single, actors: [.fox])])
        #expect(try record(in: directory).pending.isEmpty)
        let asked = stub.requests.count
        #expect(try await purchases.refresh(on: .timer, now: t0.addingTimeInterval(18)) == nil)
        #expect(try await purchases.refresh(on: .activation, now: t0.addingTimeInterval(60)) == nil)
        #expect(stub.requests.count == asked)

        // Refunded later: the daily look brings an empty list.
        stub.then(200, Fixture.entitlements([], orders: paid.replacingOccurrences(of: "paid", with: "refunded")))
        #expect(try await purchases.refresh(on: .routine, now: t0.addingTimeInterval(3600)) == nil)
        let refunded = try #require(try await purchases.refresh(on: .routine, now: t0.addingTimeInterval(90_000)))
        #expect(refunded == .init(actors: [], settled: [], waiting: false, watching: false))
    }

    @Test func aCheckoutLeftOpenIsWatchedForTenMinutesAndKeptForThreeDays() async throws {
        let directory = Fixture.scratch()
        defer { try? FileManager.default.removeItem(at: directory) }
        let stub = Stub(200, Fixture.checkout())
        let purchases = shop(stub, in: directory)
        _ = try await purchases.begin(Order(offer: .single, actors: [.fox]), now: t0)
        var open = await purchases.open(now: t0.addingTimeInterval(599))
        #expect(open.waiting && open.watching)
        open = await purchases.open(now: t0.addingTimeInterval(601))
        #expect(open.waiting && !open.watching)
        // The timer has stopped; coming back to the app still asks.
        #expect(try await purchases.refresh(on: .timer, now: t0.addingTimeInterval(601)) == nil)
        stub.then(200, Fixture.entitlements([], pending: [Fixture.txn]))
        let later = try #require(try await purchases.refresh(on: .activation, now: t0.addingTimeInterval(3600)))
        #expect(later.waiting && !later.watching)
        // Canceled on the server: settled, with nothing bought.
        let canceled = #"[{"id":"\#(Fixture.txn)","offer":"single","actors":["fox"],"status":"canceled"}]"#
        stub.then(200, Fixture.entitlements([], orders: canceled))
        let ended = try #require(try await purchases.refresh(on: .link, now: t0.addingTimeInterval(7200)))
        #expect(ended.actors.isEmpty && !ended.waiting && ended.settled.map(\.status) == [.canceled])

        // One the server never mentions is forgotten after three days.
        stub.then(200, Fixture.checkout(Fixture.other))
        _ = try await purchases.begin(Order(offer: .single, actors: [.owl]), now: t0)
        stub.then(200, Fixture.entitlements([]))
        let kept = try #require(try await purchases.refresh(on: .launch, now: t0.addingTimeInterval(2 * 86_400)))
        #expect(kept.waiting)
        open = await purchases.open(now: t0.addingTimeInterval(3 * 86_400 + 1))
        #expect(!open.waiting)
        stub.then(200, Fixture.entitlements([]))
        let dropped = try #require(try await purchases.refresh(on: .launch, now: t0.addingTimeInterval(3 * 86_400 + 1)))
        #expect(!dropped.waiting && dropped.settled.isEmpty)
        #expect(try record(in: directory).pending.isEmpty)
    }

    @Test func aRecordThatCannotBeReadStopsEverythingAndIsNotReplaced() async throws {
        let directory = Fixture.scratch()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = PurchaseFile(directory: directory, environment: .sandbox)
        try Data("damaged".utf8).write(to: file.url)
        let stub = Stub(200, Fixture.checkout())
        let purchases = shop(stub, in: directory)
        await #expect(throws: StoreError.unreadableRecord) {
            try await purchases.begin(Order(offer: .single, actors: [.fox]), now: t0)
        }
        await #expect(throws: StoreError.unreadableRecord) { try await purchases.refresh(on: .manual, now: t0) }
        #expect(stub.requests.isEmpty)
        #expect(try Data(contentsOf: file.url) == Data("damaged".utf8))
    }

    @Test func thePricesAreKeptForAWhileAndAClosedStoreIsAskedAgainSoon() async {
        let directory = Fixture.scratch()
        let stub = Stub(200, Fixture.config)
        let purchases = shop(stub, in: directory)
        var front = await purchases.storefront(now: t0)
        #expect(front.isOpen)
        front = await purchases.storefront(now: t0.addingTimeInterval(299))
        #expect(front.isOpen && stub.requests.count == 1)
        // Unreachable: closed, never free.
        front = await purchases.storefront(now: t0.addingTimeInterval(301))
        #expect(front == .closed && stub.requests.count == 2)
        front = await purchases.storefront(now: t0.addingTimeInterval(310))
        #expect(front == .closed && stub.requests.count == 2)
        stub.then(200, Fixture.config)
        front = await purchases.storefront(now: t0.addingTimeInterval(317))
        #expect(front.isOpen && stub.requests.count == 3)
        await purchases.forgetStorefront()
        stub.then(200, #"{"environment":"sandbox","enabled":false}"#)
        front = await purchases.storefront(now: t0.addingTimeInterval(318))
        #expect(front == .closed && stub.requests.count == 4)
        #expect(stub.requests.allSatisfy { $0.bearer == nil })
        #expect(!FileManager.default.fileExists(atPath: directory.path))
    }
}

@Suite struct RefreshPolicyTests {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private func asks(
        _ occasion: RefreshPolicy.Occasion, secret: Bool = true, opened: [TimeInterval] = [], checked: TimeInterval? = nil
    ) -> Bool {
        RefreshPolicy.asks(
            on: occasion, hasSecret: secret, opened: opened.map { t0.addingTimeInterval(-$0) },
            checked: checked.map { t0.addingTimeInterval(-$0) }, now: t0)
    }

    @Test func withoutASecretNothingIsEverAsked() {
        for occasion: RefreshPolicy.Occasion in [.launch, .timer, .activation, .link, .visit, .manual, .routine] {
            #expect(!asks(occasion, secret: false, opened: [1]))
        }
    }

    @Test func eachOccasionAsksWhenItShould() {
        #expect(RefreshPolicy.interval == 3 && RefreshPolicy.watch == 600)
        // Starting, coming back from the checkout page and the button always ask.
        for occasion: RefreshPolicy.Occasion in [.launch, .link, .manual] {
            #expect(asks(occasion) && asks(occasion, checked: 0))
        }
        // Every three seconds, for ten minutes after a checkout was opened.
        #expect(asks(.timer, opened: [1]) && asks(.timer, opened: [599]) && asks(.timer, opened: [9000, 30]))
        #expect(!asks(.timer) && !asks(.timer, opened: [600]) && !asks(.timer, opened: [86_400]))
        // Coming to the front, while something is unsettled.
        #expect(asks(.activation, opened: [3000]) && asks(.activation, opened: [3000], checked: 5))
        #expect(!asks(.activation) && !asks(.activation, opened: [3000], checked: 4))
        // Opening the store: at most once a minute, sooner while waiting.
        #expect(asks(.visit) && asks(.visit, checked: 60) && !asks(.visit, checked: 59))
        #expect(asks(.visit, opened: [20], checked: 5) && !asks(.visit, opened: [20], checked: 4))
        // Once a day in an app that is never quit.
        #expect(asks(.routine) && asks(.routine, checked: 86_400) && !asks(.routine, checked: 86_399))
    }

    @Test func watchingAndKeeping() {
        #expect(!RefreshPolicy.watching([], now: t0))
        #expect(RefreshPolicy.watching([t0.addingTimeInterval(-700), t0.addingTimeInterval(-10)], now: t0))
        #expect(!RefreshPolicy.watching([t0.addingTimeInterval(-600)], now: t0))
        #expect(RefreshPolicy.keeps(t0.addingTimeInterval(-3 * 86_400 + 1), now: t0))
        #expect(!RefreshPolicy.keeps(t0.addingTimeInterval(-3 * 86_400), now: t0))
    }
}
