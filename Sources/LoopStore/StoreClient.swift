import Foundation
import LoopCore

package enum StoreError: Error, Equatable, Sendable {
    // The server's own words.
    case unauthorized, invalidRequest, alreadyOwned, tooManyRequests, salesDisabled, providerUnavailable
    /// Of a code: there is none like it; it was stopped or taken back; it is
    /// in use on as many Macs as it is good for.
    case codeUnknown, codeClosed, codeUsed
    /// The server could not be reached.
    case offline
    /// It refused with something this version does not know.
    case rejected(Int)
    /// It answered, and not with what was agreed.
    case malformed
    /// The checkout address is not a page of the store's own site.
    case untrustedLink
    /// `purchases.json` is there and cannot be read or written.
    case unreadableRecord
    /// The files of a received character could not be kept on this Mac.
    case unwritable
}

/// One request and its answer. The app's is the network; a test's is a list
/// of prepared answers.
package protocol StoreTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

/// No cookies, no cache, no redirects: the secret goes to the address it was
/// written for and nowhere else.
package struct NetworkTransport: StoreTransport {
    private final class Direct: NSObject, URLSessionTaskDelegate, Sendable {
        func urlSession(
            _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest
        ) async -> URLRequest? { nil }
    }
    private let session: URLSession

    /// `longest` is how long one answer may take in all. The files of a
    /// received character take longer than the store's few words.
    package init(longest: TimeInterval = 30) {
        let setup = URLSessionConfiguration.ephemeral
        setup.httpCookieStorage = nil
        setup.httpShouldSetCookies = false
        setup.urlCache = nil
        setup.requestCachePolicy = .reloadIgnoringLocalCacheData
        setup.timeoutIntervalForRequest = 15
        setup.timeoutIntervalForResource = longest
        session = URLSession(configuration: setup)
    }

    package func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request, delegate: Direct())
        guard let http = response as? HTTPURLResponse else { throw StoreError.malformed }
        return (data, http)
    }
}

/// A checkout the server opened: where to pay, and what to wait for.
package struct Checkout: Equatable, Sendable {
    package let transaction: String
    package let url: URL
}

/// The server's word on what this copy has bought.
package struct Entitlements: Equatable, Sendable {
    package enum Status: String, Sendable { case pending, paid, refunded, disputed, canceled }
    package struct Receipt: Equatable, Sendable {
        package let id: String
        package let status: Status
        package let offer: Storefront.Offer?
        package let actors: [DesktopActor]
    }
    /// Every bought character that is still the buyer's, in the store's order.
    package let actors: [DesktopActor]
    package let orders: [Receipt]
    /// Checkouts the server knows of that are not paid yet.
    package let pending: Set<String>
    /// Characters received with a code. Nil when the server did not say:
    /// then nothing is known to have been taken back.
    package var characters: [Gift]?
}

package struct StoreClient: Sendable {
    package let site: StoreSite
    private let transport: any StoreTransport
    private let files: any StoreTransport

    /// `transport` alone does everything, as in tests; without one it is
    /// the network.
    package init(site: StoreSite, transport: (any StoreTransport)? = nil) {
        self.site = site
        self.transport = transport ?? NetworkTransport()
        files = transport ?? NetworkTransport(longest: 300)
    }

    // MARK: What is on sale

    private struct ConfigBody: Decodable {
        struct Price: Decodable {
            let amount: String
            let currency: String
            let label: String
        }
        let environment: String
        let enabled: Bool
        let offers: [String: Price]?
        let actors: [String]?
    }

    package func storefront() async throws(StoreError) -> Storefront {
        let body = try decode(ConfigBody.self, from: await call(request("config")))
        guard body.enabled else { return .closed }
        guard let offers = body.offers, let actors = body.actors else { throw .malformed }
        var prices = [Storefront.Offer: Storefront.Price]()
        for (name, price) in offers {
            // An offer this version does not know is not shown.
            guard let offer = Storefront.Offer(rawValue: name) else { continue }
            let label = price.label.trimmingCharacters(in: .whitespacesAndNewlines)
            guard (1...12).contains(price.amount.utf8.count),
                price.amount.utf8.allSatisfy({ (0x30...0x39).contains($0) }),
                price.currency.utf8.count == 3, price.currency.utf8.allSatisfy({ (0x41...0x5A).contains($0) }),
                (1...24).contains(label.count),
                !label.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
            else { throw .malformed }
            prices[offer] = Storefront.Price(amount: price.amount, currency: price.currency, label: label)
        }
        return Storefront(prices: prices, selling: Set(Self.sold(actors)))
    }

    // MARK: Opening a checkout

    private struct OrderBody: Encodable {
        let offer: String
        let actors: [String]?
    }
    private struct CheckoutBody: Decodable {
        let transaction: String
        let url: String
    }

    package func checkout(_ order: Order, secret: InstallSecret) async throws(StoreError) -> Checkout {
        var asking = request("checkout", secret: secret)
        asking.httpMethod = "POST"
        asking.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let named = order.offer.count == nil ? nil : order.actors.map(\.rawValue)
        guard let body = try? encoder.encode(OrderBody(offer: order.offer.rawValue, actors: named)) else {
            throw .invalidRequest
        }
        asking.httpBody = body
        let answer = try decode(CheckoutBody.self, from: await call(asking), sided: false)
        guard Identifier.isTransaction(answer.transaction) else { throw .malformed }
        // The page that takes the money is the store's own, and it is the
        // page for this order.
        guard let url = URL(string: answer.url), site.trusts(url),
            URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
                .filter({ $0.name == "_ptxn" }).map(\.value) == [answer.transaction]
        else { throw .untrustedLink }
        return Checkout(transaction: answer.transaction, url: url)
    }

    // MARK: What was bought

    private struct EntitlementsBody: Decodable {
        struct Receipt: Decodable {
            let id: String
            let status: String
            let offer: String?
            let actors: [String]?
        }
        let environment: String
        let actors: [String]
        let orders: [Receipt]?
        let pending: [String]?
        /// Read apart from the rest: what was bought counts even if this
        /// cannot be understood.
        let characters: Loose<[Gift]>?
    }
    private struct Loose<Value: Decodable>: Decodable {
        let value: Value?
        init(from decoder: any Decoder) { value = try? Value(from: decoder) }
    }

    package func entitlements(secret: InstallSecret) async throws(StoreError) -> Entitlements {
        let body = try decode(EntitlementsBody.self, from: await call(request("entitlements", secret: secret)))
        let orders = (body.orders ?? []).compactMap { row -> Entitlements.Receipt? in
            guard Identifier.isTransaction(row.id), let status = Entitlements.Status(rawValue: row.status) else {
                return nil
            }
            return Entitlements.Receipt(
                id: row.id, status: status, offer: row.offer.flatMap(Storefront.Offer.init),
                actors: Self.sold(row.actors ?? []))
        }
        let characters = body.characters?.value.flatMap { $0.allSatisfy(\.isSound) ? $0 : nil }
        return Entitlements(
            actors: Self.sold(body.actors), orders: orders,
            pending: Set((body.pending ?? []).filter(Identifier.isTransaction)), characters: characters)
    }

    // MARK: Characters made for someone

    private struct CodeBody: Encodable { let code: String }
    private struct GiftBody: Decodable { let character: Gift }

    /// Uses a code on this copy. It is sent as it was typed: how a code may
    /// be written is the server's to know.
    package func redeem(_ code: String, secret: InstallSecret) async throws(StoreError) -> Gift {
        let typed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty, typed.utf16.count <= 200 else { throw .codeUnknown }
        var asking = request("redeem", secret: secret)
        asking.httpMethod = "POST"
        asking.setValue("application/json", forHTTPHeaderField: "Content-Type")
        guard let body = try? JSONEncoder().encode(CodeBody(code: typed)) else { throw .invalidRequest }
        asking.httpBody = body
        let gift = try decode(GiftBody.self, from: await call(asking)).character
        guard gift.isSound else { throw .malformed }
        return gift
    }

    /// One piece of a file. Its address is the hash of what is in the file,
    /// which only those who used a code are told, and the secret does not go
    /// with it: an answer without one is kept near the reader.
    package func piece(_ index: Int, of file: Gift.File) async throws(StoreError) -> Data {
        var asking = request("file")
        asking.url?.append(queryItems: [URLQueryItem(name: "h", value: file.sha256), URLQueryItem(name: "p", value: "\(index)")])
        asking.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
        return try await call(asking, over: files, limit: Gift.limit.part)
    }

    // MARK: The wire

    /// Names this version knows, without the two that are free, in the
    /// store's order. A character added to the store later is not an error.
    private static func sold(_ names: [String]) -> [DesktopActor] {
        let known = Set(names.compactMap(DesktopActor.init(rawValue:)).filter { !$0.isStarter })
        return DesktopActor.allCases.filter(known.contains)
    }

    private func request(_ name: String, secret: InstallSecret? = nil) -> URLRequest {
        var request = URLRequest(url: site.endpoint(name))
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.httpShouldHandleCookies = false
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let secret { request.setValue("Bearer \(secret.value)", forHTTPHeaderField: "Authorization") }
        return request
    }

    private struct Refusal: Decodable { let error: String }
    private struct Side: Decodable { let environment: String }

    private func call(
        _ request: URLRequest, over route: (any StoreTransport)? = nil, limit: Int = 262_144
    ) async throws(StoreError) -> Data {
        let data: Data, response: HTTPURLResponse
        do {
            (data, response) = try await (route ?? transport).send(request)
        } catch let error as StoreError {
            throw error
        } catch {
            throw .offline
        }
        guard data.count <= limit else { throw .malformed }
        guard response.statusCode == 200 else {
            switch (try? JSONDecoder().decode(Refusal.self, from: data))?.error {
            case "unauthorized": throw .unauthorized
            case "invalid_request": throw .invalidRequest
            case "already_owned": throw .alreadyOwned
            case "too_many_requests": throw .tooManyRequests
            case "sales_disabled": throw .salesDisabled
            case "provider_unavailable": throw .providerUnavailable
            case "code_unknown": throw .codeUnknown
            case "code_closed": throw .codeClosed
            case "code_used": throw .codeUsed
            default: throw .rejected(response.statusCode)
            }
        }
        return data
    }

    /// What is on sale and what was bought say which side of the store
    /// they are from. An answer from the other side is not an answer:
    /// sandbox purchases must never count where real money is asked for.
    private func decode<Body: Decodable>(
        _ type: Body.Type, from data: Data, sided: Bool = true
    ) throws(StoreError) -> Body {
        if sided {
            guard let side = try? JSONDecoder().decode(Side.self, from: data),
                side.environment == site.environment.rawValue
            else { throw .malformed }
        }
        guard let body = try? JSONDecoder().decode(type, from: data) else { throw .malformed }
        return body
    }
}
