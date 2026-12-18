import Foundation
import LoopCore
import LoopStore

// 사용자 결정(2026-12-18): 캐릭터 하나, 고른 다섯, 전부를 판다. 결제는 브라우저의
// lilloop.app에서 하고, 앱은 서버가 확인한 것만 받는다. All of this is idle in a
// build that does not sell: `purchases` is nil and no request is ever made.

/// The part of buying that the screen does not show.
struct Till {
    /// Hands the checkout page to the browser.
    var open: ((URL) -> Void)?
    /// One checkout is being opened: a second click waits for it.
    var starting = false
    /// The look every few seconds while a checkout is open.
    var watch: Task<Void, Never>?
    var routine: Task<Void, Never>?
}

extension Model {
    /// Launch. What was bought is read again, and from then on once a day,
    /// so that a refund reaches an app that is never quit.
    func startStore() {
        guard purchases != nil, till.routine == nil else { return }
        refreshPurchases(.launch)
        till.routine = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(3600)) } catch { return }
                guard let self else { return }
                self.refreshPurchases(.routine)
            }
        }
    }

    /// The store page came up: prices are read, and what was bought.
    func openStore() {
        guard let purchases else { return }
        Task { [weak self] in
            let front = await purchases.storefront()
            guard let self else { return }
            if self.storefront != front { self.storefront = front }
        }
        refreshPurchases(.visit)
    }

    /// Opens the checkout for one character, five, or all of them. Nothing
    /// is given here. The character arrives when the server has confirmed
    /// the payment.
    func buy(_ offer: Storefront.Offer, _ actors: [DesktopActor] = []) {
        guard let purchases, let storefront, setup == nil, !till.starting else { return }
        let order: Order
        do { order = try game.order(offer, actors, in: storefront) } catch { return notify(Self.words(for: error)) }
        till.starting = true
        Task { [weak self] in
            do {
                let checkout = try await purchases.begin(order)
                guard let self else { return }
                self.till.starting = false
                self.till.open?(checkout.url)
                self.awaitingPayment = true
                self.notify("브라우저에서 결제를 진행해 주십시오.")
                self.watchPurchases()
            } catch {
                guard let self else { return }
                self.till.starting = false
                if error as? StoreError == .salesDisabled {
                    await purchases.forgetStorefront()
                    self.storefront = .closed
                }
                self.notify(Self.words(for: error))
                // The server has it as bought: what is held here is behind.
                if error as? StoreError == .alreadyOwned { self.refreshPurchases(.manual) }
            }
        }
    }

    /// The checkout page sent the buyer back. That is a reason to ask the
    /// server, not a payment.
    func returnedFromCheckout() { refreshPurchases(.link) }

    func refreshPurchases(_ occasion: RefreshPolicy.Occasion) {
        guard purchases != nil else { return }
        Task { [weak self] in
            if await self?.readPurchases(occasion) == true { self?.watchPurchases() }
        }
    }

    private func watchPurchases() {
        guard purchases != nil, till.watch == nil else { return }
        till.watch = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(RefreshPolicy.interval)) } catch { break }
                guard await self?.readPurchases(.timer) == true else { break }
            }
            self?.till.watch = nil
        }
    }

    /// Answers whether a checkout is recent enough to look again shortly.
    private func readPurchases(_ occasion: RefreshPolicy.Occasion) async -> Bool {
        guard let purchases else { return false }
        do {
            if let standing = try await purchases.refresh(on: occasion) {
                take(standing)
                return standing.watching
            }
        } catch {
            // Nothing is taken away because the server could not be asked.
            if occasion == .manual || occasion == .link { notify(Self.words(for: error, reading: true)) }
        }
        let open = await purchases.open()
        if awaitingPayment != open.watching { awaitingPayment = open.watching }
        return open.watching
    }

    private func take(_ standing: Purchases.Standing) {
        let before = Set(game.licensed ?? [])
        // The first screen has no character yet; the next look applies it.
        if setup != .firstMeeting, Set(standing.actors) != before {
            update { $0.license(standing.actors) }
            let after = Set(game.licensed ?? [])
            let gained = DesktopActor.allCases.filter { after.contains($0) && !before.contains($0) }
            if gained.count == 1 {
                notify("\(gained[0].title.object) 구입했습니다.")
            } else if gained.count > 1 {
                notify("캐릭터 \(gained.count)개를 구입했습니다.")
            } else if after.count < before.count {
                notify("환불된 캐릭터를 목록에서 뺐습니다.")
            }
        }
        // Shown for as long as it is looked for every few seconds. A page
        // left open longer is still found on coming back to the app.
        if awaitingPayment != standing.watching { awaitingPayment = standing.watching }
    }

    static func words(for error: any Error, reading: Bool = false) -> String {
        switch error {
        case let problem as OrderProblem:
            switch problem {
            case .closed: "구입은 아직 준비 중입니다."
            case .count: "캐릭터 5개를 골라 주십시오."
            case .repeated: "같은 캐릭터를 두 번 고를 수 없습니다."
            case .notForSale: "판매하지 않는 캐릭터입니다."
            case .owned: "이미 가진 캐릭터가 들어 있습니다."
            case .nothingLeft: "이미 모든 캐릭터를 가지고 있습니다."
            }
        case let failure as StoreError:
            switch failure {
            case .salesDisabled: "구입은 아직 준비 중입니다."
            case .alreadyOwned: "이미 구입한 캐릭터입니다."
            case .tooManyRequests: "요청이 많습니다. 잠시 후 다시 시도하십시오."
            case .offline: "서버에 연결할 수 없습니다. 네트워크 연결을 확인하십시오."
            case .providerUnavailable: "결제 서비스에 연결할 수 없습니다. 잠시 후 다시 시도하십시오."
            case .unreadableRecord: "구매 정보 파일을 읽거나 쓸 수 없습니다."
            default: reading ? "구매 내역을 확인할 수 없습니다." : "결제를 시작할 수 없습니다."
            }
        default: reading ? "구매 내역을 확인할 수 없습니다." : "결제를 시작할 수 없습니다."
        }
    }
}
