import Foundation
import LoopArt
import LoopCore
import LoopStore

// 사용자 요청(2026-12-22): 개인을 위해 만든 캐릭터는 코드로 준다. 코드를 입력한 사람의
// 앱에만 나타난다. The server says which characters this copy has been given.
// Their files are kept in the save folder (LoopStore/CharacterShelf.swift) and
// drawn from there (GuestMedia in LoopArt), so that a character stays without a
// connection. 감스트 is in the app already: his code is known here, no server is
// asked, and he is the player's own from then on (DesktopActor.code).

/// One of those the player can put on the desktop: one of their own, or one
/// received with a code.
struct Member: Identifiable, Hashable {
    /// Itself, or for a received one the body it is drawn on.
    let actor: DesktopActor
    var guest: Guest?
    let title: String
    var id: String { guest.map { "@" + $0.id } ?? actor.rawValue }
    /// Whether it talks when sounds are on: 감스트's recorded lines.
    var talks: Bool { guest == nil && actor == .gamst }
    static func == (a: Member, b: Member) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// A code on its way, as the sheet shows it (Interface/CodeSheet.swift).
enum Reception: Equatable {
    case asking
    case refused(String)
    case checking
    case fetching(title: String, share: Double)
    case arrived(Member)
    var isBusy: Bool {
        switch self {
        case .checking, .fetching: true
        case .asking, .refused, .arrived: false
        }
    }
}

extension Model {
    // MARK: Who there is

    /// The player's own, then those received with a code.
    var members: [Member] { owned.map(member) + received.map(Self.member) }
    /// The one on the desktop.
    var member: Member {
        if let id = space.guest?.id, let item = received.first(where: { $0.id == id }) { return Self.member(item) }
        return member(actor)
    }
    private func member(_ actor: DesktopActor) -> Member { Member(actor: actor, title: title(of: actor)) }
    private static func member(_ item: CharacterShelf.Item) -> Member {
        Member(actor: item.guest.body, guest: item.guest, title: item.title)
    }
    /// Whether one of the player's own is on the desktop, and it is `actor`.
    func isOut(_ actor: DesktopActor) -> Bool { space.guest == nil && self.actor == actor }

    func use(_ member: Member) {
        guard let guest = member.guest else { return use(member.actor) }
        guard received.contains(where: { $0.guest == guest }) else { return }
        update { game in
            game.use(guest)
            game.preferences.showCompanion = true
        }
        inspect(guest)
    }

    // MARK: What is here at launch

    /// Reads what was received earlier, says where its files are before
    /// anything is drawn, and makes sure that the one on the desktop is
    /// among it, with the body it has now.
    static func unpack(_ shelf: CharacterShelf?, for game: inout Game) -> [CharacterShelf.Item] {
        shelf?.tidy()
        let items = shelf?.items() ?? []
        for item in items { GuestMedia.keep(item.id, in: item.folder) }
        if let out = game.preferences.desktop.guest {
            if let here = items.first(where: { $0.id == out.id })?.guest {
                if here != out { game.use(here) }
            } else {
                game.dismiss(out.id)
            }
        }
        return items
    }

    /// Files that were whole when they came may have been damaged since. A
    /// character that cannot be drawn is not left on the desktop.
    func inspect(_ guest: Guest) {
        Task { [weak self] in
            guard await !Self.draws(guest), let self, self.space.guest == guest else { return }
            let title = self.member.title
            self.update { $0.dismiss(guest.id) }
            self.notify("‘\(title)’의 파일을 읽을 수 없습니다. 코드를 다시 입력하십시오.")
        }
    }

    /// Reads its files, away from the main thread.
    nonisolated private static func draws(_ guest: Guest) async -> Bool {
        await Task.detached(priority: .userInitiated) { GuestMedia.canDraw(guest) }.value
    }

    // MARK: A code

    func enterCode() {
        guard setup == nil else { return }
        if !reception.isBusy { reception = .asking }
        showWindow?()
        sheet = .code
    }

    /// Uses a code. A character that is in the app is the player's own at
    /// once and for nothing. Any other is fetched, which goes on when the
    /// sheet is closed; a build without a store has no server to ask.
    func receive(_ code: String) {
        guard setup == nil, !reception.isBusy else { return }
        if let actor = DesktopActor(code: code) {
            update { $0.acquire(actor) }
            reception = .arrived(member(actor))
            return
        }
        guard let purchases else {
            reception = .refused(Self.refusal(for: StoreError.codeUnknown))
            return
        }
        reception = .checking
        Task { [weak self] in
            do {
                let gift = try await purchases.redeem(code)
                guard gift.guest != nil else { throw Unfit.later }
                self?.reception = .fetching(title: gift.title, share: 0)
                let item = try await purchases.fetch(gift) { [weak self] share in
                    Task { @MainActor [weak self] in self?.fetched(share) }
                }
                guard await self?.welcome(item) == true else { throw Unfit.undrawn }
                self?.reception = .arrived(Self.member(item))
                if self?.sheet?.id != Sheet.code.id { self?.notify("‘\(item.title)’ 캐릭터를 받았습니다.") }
            } catch {
                self?.reception = .refused(Self.refusal(for: error))
            }
        }
    }

    private enum Unfit: Error { case later, undrawn }

    /// How much of its files is here. Word of it may come out of turn.
    private func fetched(_ share: Double) {
        guard case .fetching(let title, let before) = reception, share > before else { return }
        reception = .fetching(title: title, share: share)
    }

    /// Adds a character whose files are here, or takes its new files into
    /// use. Answers whether it can be drawn.
    @discardableResult
    private func welcome(_ item: CharacterShelf.Item) async -> Bool {
        let before = received.first { $0.id == item.id }
        guard before != item else { return true }
        GuestMedia.keep(item.id, in: item.folder)
        guard await Self.draws(item.guest) else {
            GuestMedia.keep(item.id, in: before?.folder)
            return false
        }
        received = shelf?.items() ?? received
        if space.guest?.id == item.id {
            if space.guest != item.guest { update { $0.use(item.guest) } } else { onPreferencesChanged?() }
        }
        return true
    }

    // MARK: What the server says

    /// Every character this copy has been given. The files of what is new or
    /// has changed are fetched, and what was taken back goes.
    func settle(_ gifts: [Gift]) {
        guard let purchases, let shelf else { return }
        let given = Set(gifts.map(\.id))
        for id in Set(shelf.ids() + received.map(\.id)) where !given.contains(id) { giveBack(id) }
        guard !gifts.isEmpty, !unpacking else { return }
        unpacking = true
        Task { [weak self] in
            for gift in gifts where gift.guest != nil {
                // One that cannot be fetched now is asked for again at the
                // next check.
                guard let item = try? await purchases.fetch(gift), let self else { continue }
                let new = !self.received.contains { $0.id == item.id }
                if await self.welcome(item), new, !self.reception.isBusy { self.notify("‘\(item.title)’ 캐릭터를 받았습니다.") }
            }
            self?.unpacking = false
        }
    }

    private func giveBack(_ id: String) {
        let title = received.first { $0.id == id }?.title
        received.removeAll { $0.id == id }
        if space.guest?.id == id { update { $0.dismiss(id) } }
        GuestMedia.keep(id, in: nil)
        shelf?.remove(id)
        if let title { notify("‘\(title)’ 캐릭터를 더 이상 쓸 수 없어 목록에서 뺐습니다.") }
    }

    private static func refusal(for error: any Error) -> String {
        switch error {
        case Unfit.later: "이 캐릭터를 쓰려면 LIL LOOP를 업데이트해야 합니다. 업데이트하면 자동으로 추가됩니다."
        case Unfit.undrawn: "받은 파일을 읽을 수 없습니다. 코드를 준 사람에게 문의하십시오."
        case let failure as StoreError:
            switch failure {
            case .codeUnknown: "없는 코드입니다. 받은 코드를 그대로 입력했는지 확인하십시오."
            case .codeClosed: "더 이상 쓸 수 없는 코드입니다."
            case .codeUsed: "이 코드로 받을 수 있는 Mac의 수를 모두 채웠습니다. 코드를 준 사람에게 문의하십시오."
            case .tooManyRequests: "맞지 않는 코드를 여러 번 입력했습니다. 한 시간 뒤에 다시 시도하십시오."
            case .offline: "서버에 연결할 수 없습니다. 네트워크 연결을 확인하십시오."
            case .unwritable: "캐릭터 파일을 저장할 수 없습니다. 디스크에 남은 공간을 확인하십시오."
            case .unreadableRecord: "저장 폴더의 구매 정보 파일을 읽거나 쓸 수 없습니다."
            default: "캐릭터를 받을 수 없습니다. 잠시 후 다시 시도하십시오."
            }
        default: "캐릭터를 받을 수 없습니다. 잠시 후 다시 시도하십시오."
        }
    }
}
