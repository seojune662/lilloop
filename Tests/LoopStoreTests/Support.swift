import Foundation
@testable import LoopCore
@testable import LoopStore

/// A server made of prepared answers. It keeps what it was asked.
final class Stub: StoreTransport, @unchecked Sendable {
    typealias Answer = @Sendable (URLRequest) throws -> (Int, String)
    private let lock = NSLock()
    private var answers: [Answer]
    private var seen: [URLRequest] = []

    init(_ answers: [Answer] = []) { self.answers = answers }
    convenience init(_ status: Int, _ body: String) { self.init([{ _ in (status, body) }]) }

    var requests: [URLRequest] { lock.withLock { seen } }
    func then(_ status: Int, _ body: String) { lock.withLock { answers.append({ _ in (status, body) }) } }
    func then(_ answer: @escaping Answer) { lock.withLock { answers.append(answer) } }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let next: Answer? = lock.withLock {
            seen.append(request)
            return answers.isEmpty ? nil : answers.removeFirst()
        }
        guard let next else { throw URLError(.notConnectedToInternet) }
        let (status, body) = try next(request)
        return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
    }
}

enum Fixture {
    static let site = StoreSite(origin: "https://shop.example", environment: .sandbox)!
    static let txn = "txn_01kc8d9v4f6g7h8j9k0m1n2p3q"
    static let other = "txn_01kc8d9v4f6g7h8j9k0m1n2p3r"
    static let secret = InstallSecret(String(repeating: "A", count: 43))!
    static let config = """
        {"environment":"sandbox","enabled":true,"offers":{"single":{"amount":"1100","currency":"KRW","label":"₩1,100"},\
        "five":{"amount":"4900","currency":"KRW","label":"₩4,900"},"all":{"amount":"13000","currency":"KRW","label":"₩13,000"}},\
        "actors":["tuxedo","siamese","corgi","fox","rabbit","panda","raccoon","football","soccer","silk","jet","astronaut",\
        "robot","knight","ninja","firefighter","penguin","chick","mallard","owl","parrot","puffin"]}
        """
    static func checkout(_ transaction: String = txn, host: String = "shop.example") -> String {
        #"{"transaction":"\#(transaction)","url":"https://\#(host)/pay/sandbox/?_ptxn=\#(transaction)"}"#
    }
    static func entitlements(_ actors: [String], orders: String = "[]", pending: [String] = []) -> String {
        let quoted = { (names: [String]) in names.map { "\"\($0)\"" }.joined(separator: ",") }
        return #"{"environment":"sandbox","actors":[\#(quoted(actors))],"orders":\#(orders),"pending":[\#(quoted(pending))]}"#
    }
    static func scratch() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("LilLoop-store-" + UUID().uuidString, isDirectory: true)
    }
}

extension URLRequest {
    var bearer: String? { value(forHTTPHeaderField: "Authorization") }
    var text: String? { httpBody.map { String(decoding: $0, as: UTF8.self) } }
}
