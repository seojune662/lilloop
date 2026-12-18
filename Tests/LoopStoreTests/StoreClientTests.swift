import Foundation
import Testing
@testable import LoopCore
@testable import LoopStore

@Suite struct StoreClientTests {
    private func client(_ stub: Stub) -> StoreClient { StoreClient(site: Fixture.site, transport: stub) }

    // MARK: What is on sale

    @Test func thePricesAreAskedForWithoutSayingWhoAsks() async throws {
        let stub = Stub(200, Fixture.config)
        let front = try await client(stub).storefront()
        let asked = try #require(stub.requests.first)
        #expect(stub.requests.count == 1)
        #expect(asked.url?.absoluteString == "https://shop.example/api/sandbox/config")
        #expect((asked.httpMethod ?? "GET") == "GET" && asked.bearer == nil && asked.httpBody == nil)
        #expect(front.isOpen && front.selling.count == 22 && front.sells(.fox) && !front.sells(.tabby))
        #expect(front.label(.single) == "₩1,100" && front.label(.five) == "₩4,900" && front.label(.all) == "₩13,000")
        #expect(front.prices[.single] == Storefront.Price(amount: "1100", currency: "KRW", label: "₩1,100"))
    }

    @Test func aStoreThatIsSwitchedOffIsClosed() async throws {
        for body in [
            #"{"environment":"sandbox","enabled":false,"offers":null,"actors":["fox"]}"#,
            #"{"environment":"sandbox","enabled":false}"#,
        ] {
            #expect(try await client(Stub(200, body)).storefront() == .closed)
        }
    }

    @Test func namesThisVersionDoesNotKnowAreLeftOutAndTheStartersAreNeverSold() async throws {
        let body = """
            {"environment":"sandbox","enabled":true,"offers":{"single":{"amount":"1100","currency":"KRW","label":" ₩1,100 "},\
            "weekly":{"amount":"1","currency":"KRW","label":"x"}},"actors":["fox","dragon","tabby","original","owl"]}
            """
        let front = try await client(Stub(200, body)).storefront()
        #expect(front.selling == [.fox, .owl])
        #expect(front.prices.keys.map(\.rawValue) == ["single"] && front.label(.single) == "₩1,100")
    }

    @Test func anAnswerThatIsNotWhatWasAgreedIsNotUsed() async {
        let price = { (amount: String, currency: String, label: String) in
            #"{"environment":"sandbox","enabled":true,"offers":{"single":{"amount":"\#(amount)","currency":"\#(currency)","label":"\#(label)"}},"actors":["fox"]}"#
        }
        let bad = [
            "", "not json", "[]", #"{"enabled":true}"#,
            // The other side of the store.
            Fixture.config.replacingOccurrences(of: #""environment":"sandbox""#, with: #""environment":"live""#),
            #"{"environment":"sandbox","enabled":"yes"}"#,
            #"{"environment":"sandbox","enabled":true}"#,
            #"{"environment":"sandbox","enabled":true,"offers":{},"actors":null}"#,
            #"{"environment":"sandbox","enabled":true,"offers":{"single":{"amount":1100,"currency":"KRW","label":"x"}},"actors":["fox"]}"#,
            price("11.00", "KRW", "₩1,100"), price("", "KRW", "₩1,100"), price("1100", "krw", "₩1,100"),
            price("1100", "WON!", "₩1,100"), price("1100", "KRW", ""), price("1100", "KRW", "   "),
            price("1100", "KRW", String(repeating: "9", count: 25)), price("1100", "KRW", #"a\nb"#),
        ]
        for body in bad {
            await #expect(throws: StoreError.malformed, "\(body.prefix(60))") {
                try await client(Stub(200, body)).storefront()
            }
        }
        let huge = #"{"environment":"sandbox","enabled":false,"pad":""# + String(repeating: "x", count: 300_000) + #""}"#
        await #expect(throws: StoreError.malformed) { try await client(Stub(200, huge)).storefront() }
    }

    // MARK: Opening a checkout

    @Test func aCheckoutNamesTheOfferAndCarriesTheSecret() async throws {
        let stub = Stub(200, Fixture.checkout())
        let opened = try await client(stub).checkout(Order(offer: .single, actors: [.fox]), secret: Fixture.secret)
        let asked = try #require(stub.requests.first)
        #expect(asked.url?.absoluteString == "https://shop.example/api/sandbox/checkout")
        #expect(asked.httpMethod == "POST")
        #expect(asked.bearer == "Bearer " + String(repeating: "A", count: 43))
        #expect(asked.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(asked.text == #"{"actors":["fox"],"offer":"single"}"#)
        #expect(opened.transaction == Fixture.txn)
        #expect(opened.url.absoluteString == "https://shop.example/pay/sandbox/?_ptxn=\(Fixture.txn)")

        let five = Stub(200, Fixture.checkout())
        _ = try await client(five).checkout(
            Order(offer: .five, actors: [.corgi, .fox, .panda, .robot, .owl]), secret: Fixture.secret)
        #expect(five.requests[0].text == #"{"actors":["corgi","fox","panda","robot","owl"],"offer":"five"}"#)
        // The whole store names no one.
        let all = Stub(200, Fixture.checkout())
        _ = try await client(all).checkout(Order(offer: .all, actors: []), secret: Fixture.secret)
        #expect(all.requests[0].text == #"{"offer":"all"}"#)
    }

    @Test func onlyTheStoresOwnPageForThatOrderIsOpened() async {
        let link = { (url: String) in #"{"transaction":"\#(Fixture.txn)","url":"\#(url)"}"# }
        let untrusted = [
            Fixture.checkout(host: "evil.example"),
            Fixture.checkout(host: "shop.example.evil.example"),
            Fixture.checkout(host: "shop.example:8443"),
            link("http://shop.example/pay/?_ptxn=\(Fixture.txn)"),
            link("https://shop.example@evil.example/pay/?_ptxn=\(Fixture.txn)"),
            link("lilloop://purchase?_ptxn=\(Fixture.txn)"),
            link("file:///Applications/Calculator.app"),
            // The store's page, for somebody else's order or for none.
            link("https://shop.example/pay/?_ptxn=\(Fixture.other)"),
            link("https://shop.example/pay/?_ptxn=\(Fixture.txn)&_ptxn=\(Fixture.other)"),
            link("https://shop.example/pay/"),
            link(""),
        ]
        for body in untrusted {
            await #expect(throws: StoreError.untrustedLink, "\(body)") {
                try await client(Stub(200, body)).checkout(Order(offer: .single, actors: [.fox]), secret: Fixture.secret)
            }
        }
        for body in [
            Fixture.checkout("txn_short"), Fixture.checkout("sub_01kc8d9v4f6g7h8j9k0m1n2p3q"),
            Fixture.checkout("txn_01KC8D9V4F6G7H8J9K0M1N2P3Q"), #"{"transaction":"\#(Fixture.txn)"}"#,
            #"{"url":"https://shop.example/pay/?_ptxn=\#(Fixture.txn)"}"#,
        ] {
            // Not a transaction, or half an answer.
            await #expect(throws: StoreError.malformed, "\(body)") {
                try await client(Stub(200, body)).checkout(Order(offer: .single, actors: [.fox]), secret: Fixture.secret)
            }
        }
    }

    @Test func theServersRefusalsAreToldApart() async {
        let cases: [(Int, String, StoreError)] = [
            (401, #"{"error":"unauthorized"}"#, .unauthorized),
            (400, #"{"error":"invalid_request"}"#, .invalidRequest),
            (409, #"{"error":"already_owned"}"#, .alreadyOwned),
            (429, #"{"error":"too_many_requests"}"#, .tooManyRequests),
            (503, #"{"error":"sales_disabled"}"#, .salesDisabled),
            (503, #"{"error":"provider_unavailable"}"#, .providerUnavailable),
            (500, #"{"error":"something_new"}"#, .rejected(500)),
            (502, "<html>Bad gateway</html>", .rejected(502)),
            (404, "", .rejected(404)),
            // A redirect is not followed and a 201 was not agreed.
            (308, "", .rejected(308)),
            (201, Fixture.checkout(), .rejected(201)),
        ]
        for (status, body, expected) in cases {
            await #expect(throws: expected, "\(status) \(body)") {
                try await client(Stub(status, body)).checkout(Order(offer: .single, actors: [.fox]), secret: Fixture.secret)
            }
        }
        // No answer at all.
        await #expect(throws: StoreError.offline) {
            try await client(Stub()).checkout(Order(offer: .single, actors: [.fox]), secret: Fixture.secret)
        }
        await #expect(throws: StoreError.offline) { try await client(Stub()).storefront() }
        await #expect(throws: StoreError.offline) { try await client(Stub()).entitlements(secret: Fixture.secret) }
    }

    // MARK: What was bought

    @Test func whatWasBoughtIsReadWithTheSecret() async throws {
        let orders = """
            [{"id":"\(Fixture.txn)","offer":"single","actors":["fox"],"status":"paid"},\
            {"id":"\(Fixture.other)","offer":"five","actors":["owl","robot","dragon","panda","corgi"],"status":"refunded"}]
            """
        let stub = Stub(200, Fixture.entitlements(["robot", "fox"], orders: orders, pending: [Fixture.other, "nonsense"]))
        let answer = try await client(stub).entitlements(secret: Fixture.secret)
        let asked = try #require(stub.requests.first)
        #expect(asked.url?.absoluteString == "https://shop.example/api/sandbox/entitlements")
        #expect((asked.httpMethod ?? "GET") == "GET" && asked.bearer == "Bearer " + String(repeating: "A", count: 43))
        #expect(answer.actors == [.fox, .robot])
        #expect(answer.orders.count == 2)
        #expect(answer.orders[0] == .init(id: Fixture.txn, status: .paid, offer: .single, actors: [.fox]))
        #expect(answer.orders[1].status == .refunded && answer.orders[1].actors == [.corgi, .panda, .robot, .owl])
        #expect(answer.pending == [Fixture.other])
    }

    @Test func whatThisVersionDoesNotKnowIsLeftOutOfWhatWasBought() async throws {
        let orders = """
            [{"id":"\(Fixture.txn)","offer":"lifetime","status":"paid"},\
            {"id":"\(Fixture.other)","offer":"single","actors":["fox"],"status":"on_hold"},\
            {"id":"order-7","offer":"single","actors":["fox"],"status":"paid"}]
            """
        let body = Fixture.entitlements(["dragon", "fox", "tabby", "original", "fox"], orders: orders)
        let answer = try await client(Stub(200, body)).entitlements(secret: Fixture.secret)
        #expect(answer.actors == [.fox])
        #expect(answer.orders == [.init(id: Fixture.txn, status: .paid, offer: nil, actors: [])])
        #expect(answer.pending.isEmpty)
        // Orders and pending may be absent.
        let bare = try await client(Stub(200, #"{"environment":"sandbox","actors":[]}"#)).entitlements(secret: Fixture.secret)
        #expect(bare == Entitlements(actors: [], orders: [], pending: []))
    }

    @Test func anAnswerFromTheOtherSideGrantsNothing() async {
        for body in [
            #"{"environment":"live","actors":["fox"]}"#, #"{"actors":["fox"]}"#, #"{"environment":"sandbox"}"#,
            #"{"environment":"sandbox","actors":"fox"}"#, #"{"environment":"sandbox","actors":[1,2]}"#, "",
        ] {
            await #expect(throws: StoreError.malformed, "\(body)") {
                try await client(Stub(200, body)).entitlements(secret: Fixture.secret)
            }
        }
    }
}
