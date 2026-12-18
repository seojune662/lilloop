import Foundation
import Testing
@testable import LoopCore

/// 사용자 결정(2026-12-18): 캐릭터 하나 1,100원, 고른 다섯 4,900원, 전부 13,000원, 치즈 고양이와
/// 아기는 무료. What was bought is kept apart from what was free, so that a
/// refund takes back exactly what it paid for.
@Suite struct LicenceTests {
    private let day0 = Date(timeIntervalSince1970: 1_700_000_000)
    private func started(_ starter: DesktopActor = .tabby) -> Game {
        var game = Game(now: day0)
        game.begin(name: "서준", with: starter, look: .first, at: day0, firstLaunch: true)
        return game
    }
    private var open: Storefront {
        let price = { Storefront.Price(amount: $0, currency: "KRW", label: $1) }
        return Storefront(
            prices: [.single: price("1100", "₩1,100"), .five: price("4900", "₩4,900"), .all: price("13000", "₩13,000")],
            selling: Set(DesktopActor.allCases))
    }

    @Test func whatWasBoughtIsOwnedAndKeptApartFromWhatWasFree() {
        var game = started()
        let changed = game.license([.robot, .fox, .fox])
        #expect(changed)
        #expect(game.licensed == [.fox, .robot])
        #expect(game.owned == [.tabby, .fox, .robot])
        #expect(game.free == [.tabby] && game.collection == [.tabby])
        let again = game.license([.fox, .robot])
        #expect(!again)
        // Wearing it, getting a free one and starting again write nothing
        // of it into what was free.
        let worn = game.use(.fox)
        #expect(worn && game.actor == .fox && game.collection == [.tabby])
        game.acquire(.original)
        #expect(game.collection.map(Set.init) == [.original, .tabby])
        game.begin(name: "서준", with: .tabby, look: .first, at: day0, firstLaunch: false)
        #expect(game.collection == [.original, .tabby] && game.licensed == [.fox, .robot])
    }

    @Test func aRefundTakesTheCharacterBackAndPutsAFreeOneOnTheDesktop() {
        var game = started()
        game.license([.fox, .robot])
        game.use(.fox)
        // One of the two is refunded, and it is the one in use.
        game.license([.robot])
        #expect(game.owned == [.tabby, .robot] && !game.owns(.fox))
        #expect(game.actor == .tabby)
        let refused = game.use(.fox)
        #expect(!refused)
        // The other was not in use: nothing on the desktop changes.
        game.use(.robot)
        game.acquire(.original)
        game.use(.original)
        game.license([])
        #expect(game.licensed == nil && game.owned == [.original, .tabby] && game.actor == .original)
        // With both starters and a bought one in use, the cat comes first.
        game.license([.panda])
        game.use(.panda)
        game.license([])
        #expect(game.actor == .tabby)
    }

    @Test func anEarlierSaveDoesNotTakeABoughtCharacterForAFreeOne() {
        // Before the store: what it has is worked out from what it wears.
        var game = Game(now: day0)
        game.preferences.desktop.character = .football
        #expect(game.collection == nil && game.owned == [.original, .football])
        game.license([.fox])
        #expect(game.collection == [.original, .football])
        // Even set on the desktop without going through `use`.
        game.preferences.desktop.character = .fox
        #expect(game.free == [.original, .football])
        game.license([])
        #expect(game.owned == [.original, .football] && game.actor == .original)
    }

    @Test func aBoughtCharacterThatWasAlsoFreeStaysAfterARefund() {
        // 0.3.0 gave every character away. Whoever took one keeps it.
        var game = started()
        game.acquire(.fox)
        game.license([.fox, .robot])
        game.use(.fox)
        game.license([])
        #expect(game.owned == [.tabby, .fox] && game.actor == .fox)
    }

    @Test func whereTheStoreChargesNothingButTheStartersIsFree() {
        for front in [open, Storefront.closed] {
            var game = started()
            let refused = game.acquire(.robot, in: front)
            #expect(!refused && game.owned == [.tabby])
            let starter = game.acquire(.original, in: front)
            #expect(starter && game.owned == [.original, .tabby])
            // What was bought is there already.
            game.license([.robot])
            let have = game.acquire(.robot, in: front)
            #expect(have && game.free == [.original, .tabby] && game.collection?.count == 2)
        }
        // Without a storefront nothing has a price, as in 0.3.0.
        var game = started()
        let free = game.acquire(.robot)
        #expect(free && game.owned == [.tabby, .robot] && game.licensed == nil)
        #expect(DesktopActor.allCases.allSatisfy { $0.price == nil })
    }

    @Test func aStorefrontNeverSellsTheStartersAndAClosedOneSellsNothing() {
        #expect(open.isOpen && open.selling.count == DesktopActor.allCases.count - 2)
        #expect(!open.sells(.tabby) && !open.sells(.original) && open.sells(.fox))
        #expect(!open.charges(for: .tabby) && !open.charges(for: .original) && open.charges(for: .fox))
        #expect(open.label(.single) == "₩1,100" && open.label(.five) == "₩4,900" && open.label(.all) == "₩13,000")
        let closed = Storefront.closed
        #expect(!closed.isOpen && !closed.sells(.fox) && closed.charges(for: .fox) && closed.label(.single) == nil)
        // Prices without anything to sell, or the other way about, are closed.
        #expect(Storefront(prices: open.prices, selling: [.tabby]) == closed)
        #expect(Storefront(prices: [:], selling: [.fox]) == closed)
        #expect(Storefront.Offer.single.count == 1 && Storefront.Offer.five.count == 5 && Storefront.Offer.all.count == nil)
    }

    @Test func anOrderIsCheckedAgainstWhatIsOwnedAndWhatIsSold() throws {
        var game = started()
        let one = try game.order(.single, [.fox], in: open)
        #expect(one == Order(offer: .single, actors: [.fox]))
        let five = try game.order(.five, [.robot, .fox, .owl, .panda, .corgi], in: open)
        #expect(five.actors == [.corgi, .fox, .panda, .robot, .owl])
        let all = try game.order(.all, in: open)
        #expect(all == Order(offer: .all, actors: []))

        #expect(throws: OrderProblem.count) { try game.order(.single, [], in: open) }
        #expect(throws: OrderProblem.count) { try game.order(.single, [.fox, .owl], in: open) }
        #expect(throws: OrderProblem.count) { try game.order(.five, [.fox, .owl, .panda, .corgi], in: open) }
        #expect(throws: OrderProblem.repeated) { try game.order(.five, [.fox, .fox, .owl, .panda, .corgi], in: open) }
        #expect(throws: OrderProblem.notForSale(.tabby)) { try game.order(.single, [.tabby], in: open) }
        #expect(throws: OrderProblem.notForSale(.original)) {
            try game.order(.five, [.original, .fox, .owl, .panda, .corgi], in: open)
        }
        #expect(throws: OrderProblem.closed) { try game.order(.single, [.fox], in: .closed) }
        #expect(throws: OrderProblem.closed) { try game.order(.all, in: .closed) }
        let onlyAll = Storefront(prices: [.all: open.prices[.all]!], selling: open.selling)
        #expect(throws: OrderProblem.closed) { try game.order(.single, [.fox], in: onlyAll) }
        let few = Storefront(prices: open.prices, selling: [.fox, .owl])
        #expect(throws: OrderProblem.notForSale(.panda)) { try game.order(.single, [.panda], in: few) }

        // Bought or taken while it was free: either way it is not sold twice.
        game.license([.fox])
        game.acquire(.owl)
        #expect(throws: OrderProblem.owned(.fox)) { try game.order(.single, [.fox], in: open) }
        #expect(throws: OrderProblem.owned(.owl)) {
            try game.order(.five, [.owl, .robot, .panda, .corgi, .rabbit], in: open)
        }
        #expect(game.missing(in: open).count == DesktopActor.allCases.count - 4)
        #expect(throws: OrderProblem.nothingLeft) { try game.order(.all, in: few) }
        game.license(DesktopActor.allCases)
        #expect(game.missing(in: open).isEmpty)
        #expect(throws: OrderProblem.nothingLeft) { try game.order(.all, in: open) }
    }

    @Test func whatWasBoughtIsSavedAndASaveWithoutItIsUnchanged() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("LilLoop-test-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LocalStore(directory: directory)
        var game = started()
        try store.save(game)
        let plain = try String(contentsOf: store.file, encoding: .utf8)
        #expect(!plain.contains("licensed"))
        game.license([.fox, .robot])
        game.use(.robot)
        try store.save(game)
        let read = try store.load(now: day0)
        #expect(read == game && read.licensed == [.fox, .robot] && read.owned == [.tabby, .fox, .robot])
        // Refunded: the key goes away again.
        game.license([])
        try store.save(game)
        #expect(try !String(contentsOf: store.file, encoding: .utf8).contains("licensed"))
        // A list that names one twice was not written by the app.
        game.licensed = [.fox, .fox]
        try store.save(game)
        #expect(throws: LocalStore.Failure.self) { try store.load(now: day0) }
        // A save from before any of this reads as it did.
        let old = try JSONDecoder().decode(Game.self, from: JSONEncoder().encode(Game(now: day0)))
        #expect(old.licensed == nil && old.owned == [.original])
    }
}
