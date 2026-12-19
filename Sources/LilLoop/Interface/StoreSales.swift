import SwiftUI
import LoopCore

// The store's buttons where it charges. In a build that does not sell,
// `model.storefront` is nil and the store looks as it always did.

/// Beside a character's name: take it, or buy it where it has a price.
struct AcquireButton: View {
    @Environment(Model.self) private var model
    let actor: DesktopActor
    var body: some View {
        if let shop = model.storefront, shop.charges(for: actor) {
            if shop.sells(actor), let price = shop.label(.single) {
                Button("\(price) 구매") { model.buy(.single, [actor]) }
                    .buttonStyle(.borderedProminent)
                    .help("결제 창을 엽니다.")
            } else {
                Button("구매") {}
                    .buttonStyle(.borderedProminent)
                    .disabled(true)
                    .help("구입은 아직 준비 중입니다.")
            }
        } else {
            Button(StoreLabel.price(actor) ?? "받기") { model.acquire(actor) }
                .buttonStyle(.borderedProminent)
                .disabled(actor.price != nil)
                .help(actor.price == nil ? "내 캐릭터에 추가" : "구입은 아직 준비 중입니다.")
        }
    }
}

extension StoreLabel {
    /// Under a character in the grid.
    static func status(_ actor: DesktopActor, owned: Bool, in shop: Storefront?) -> String {
        if owned { return "보유" }
        guard let shop, shop.charges(for: actor) else { return price(actor) ?? "받기" }
        return shop.sells(actor) ? shop.label(.single) ?? "준비 중" : "준비 중"
    }

    /// After the shelf's name, under the title. Nil where nothing is charged.
    static func note(_ actor: DesktopActor, in shop: Storefront?) -> String? {
        guard let shop, shop.charges(for: actor) else { return nil }
        return shop.sells(actor) ? shop.label(.single) ?? "구입 준비 중" : "구입 준비 중"
    }
}

/// Five of the buyer's choice, the whole store, and a checkout that is
/// still open.
struct StoreSalesBar: View {
    @Environment(Model.self) private var model
    @State private var picking = false
    @State private var confirming = false
    var body: some View {
        if let shop = model.storefront, shop.isOpen || model.awaitingPayment {
            let missing = model.game.missing(in: shop)
            HStack(spacing: 8) {
                if let price = shop.label(.five), missing.count >= 5 {
                    Button("5개 고르기 · \(price)") { picking = true }
                        .popover(isPresented: $picking, arrowEdge: .bottom) {
                            FivePicker(choices: missing, price: price) { picked in
                                picking = false
                                model.buy(.five, picked)
                            }
                            .environment(model)
                        }
                        .help("원하는 캐릭터 5개를 골라 한 번에 구매합니다.")
                }
                if let price = shop.label(.all), !missing.isEmpty {
                    Button("전체 · \(price)") { confirming = true }
                        .confirmationDialog("스토어의 모든 캐릭터를 \(price)에 구매합니다.", isPresented: $confirming) {
                            Button("구매") { model.buy(.all) }
                            Button("취소", role: .cancel) {}
                        } message: {
                            if missing.count < shop.selling.count {
                                Text("이미 가진 캐릭터가 있어도 가격은 같습니다.")
                            }
                        }
                        .help("스토어의 모든 캐릭터를 한 번에 구매합니다.")
                }
                Spacer(minLength: 4)
                if model.awaitingPayment {
                    ProgressView().controlSize(.small)
                    Text("결제 확인 중…").font(.callout).foregroundStyle(.secondary)
                    if model.checkoutPage != nil && !model.showingCheckout {
                        Button("결제 창 열기") { model.reopenCheckout() }
                            .help("진행 중인 결제 창을 다시 엽니다.")
                    }
                    Button("새로고침") { model.refreshPurchases(.manual) }
                        .help("결제가 끝났는지 다시 확인합니다.")
                }
            }
            .controlSize(.small)
        }
    }
}

private struct FivePicker: View {
    @Environment(Model.self) private var model
    let choices: [DesktopActor]
    let price: String
    let buy: ([DesktopActor]) -> Void
    @State private var picked: [DesktopActor] = []
    private let columns = Array(repeating: GridItem(.fixed(84), spacing: 6), count: 6)
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("캐릭터 5개 고르기").font(.headline)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                ForEach(choices) { choice in
                    let on = picked.contains(choice)
                    Button {
                        if on { picked.removeAll { $0 == choice } } else if picked.count < 5 { picked.append(choice) }
                    } label: {
                        ActorTile(actor: choice, selected: on)
                    }
                    .buttonStyle(.plain)
                    .disabled(!on && picked.count == 5)
                    .accessibilityLabel(choice.title)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            HStack {
                Text("\(picked.count)/5 선택").monospacedDigit().foregroundStyle(.secondary)
                Spacer()
                Button("\(price) 구매") { buy(picked) }
                    .buttonStyle(.borderedProminent)
                    .disabled(picked.count != 5)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(14)
        .frame(width: 6 * 84 + 5 * 6 + 28)
    }
}
