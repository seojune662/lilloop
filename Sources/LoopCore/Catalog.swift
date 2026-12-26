import Foundation

/// Something the player does to the character on screen. The words differ
/// from one character to the next; the body answers in one of a few ways.
package struct ActorAction: Identifiable, Equatable, Sendable {
    package enum Effect: Sendable {
        /// A hand pressing down: the body gives and settles.
        case pat
        /// A push at the shoulders: it sways and catches its balance.
        case nudge
        /// It gets excited and leaves the ground.
        case cheer
        /// It turns to the player.
        case call
        /// A few typed words. Only someone old enough to answer.
        case talk
    }
    package let title: String
    package let symbol: String
    package let effect: Effect
    package var id: String { title }
    package init(_ title: String, _ symbol: String, _ effect: Effect) {
        self.title = title; self.symbol = symbol; self.effect = effect
    }
    /// The response the rest of the game already knows how to act out.
    package var response: Conversation {
        switch effect {
        case .pat: .cuddle
        case .nudge: .tease
        case .cheer: .play
        case .call, .talk: .hello
        }
    }
}

package extension DesktopActor {
    /// How the store groups what it offers.
    enum Shelf: String, CaseIterable, Sendable {
        case cats = "고양이", animals = "동물", birds = "새", sports = "스포츠", people = "사람과 로봇"
    }

    /// 사용자 결정(2026-12-18): 처음에는 고양이와 아기 중 하나를 무료로 골라 시작한다.
    static let starters: [DesktopActor] = [.tabby, .original]
    var isStarter: Bool { Self.starters.contains(self) }

    var shelf: Shelf {
        if isCat { return .cats }
        if isBird { return .birds }
        if playsBall { return .sports }
        if self == .original || wearsGear { return .people }
        return .animals
    }

    /// In won. Nothing is priced yet: the store shows 받기 until this
    /// answers with a number, and a priced character stays locked until
    /// there is a way to pay for it.
    var price: Int? { nil }

    /// Three things to do, in the character's own terms.
    func actions(stage: Stage = .baby) -> [ActorAction] {
        typealias A = ActorAction
        switch self {
        case .original:
            if stage == .baby {
                return [A("토닥이기", "hand.tap", .pat), A("까꿍 하기", "hands.clap", .cheer), A("이름 부르기", "hand.wave", .call)]
            }
            return [A("토닥이기", "hand.tap", .pat), A("놀아 주기", "figure.play", .cheer), A("말 걸기", "text.bubble", .talk)]
        case .tabby, .tuxedo, .siamese:
            return [A("쓰다듬기", "hand.tap", .pat), A("놀아 주기", "figure.play", .cheer), A("부르기", "hand.wave", .call)]
        case .corgi:
            return [A("쓰다듬기", "hand.tap", .pat), A("놀아 주기", "figure.play", .cheer), A("이리 와", "hand.wave", .call)]
        case .fox, .rabbit, .raccoon:
            return [A("쓰다듬기", "hand.tap", .pat), A("놀아 주기", "figure.play", .cheer), A("부르기", "hand.wave", .call)]
        case .panda:
            return [A("쓰다듬기", "hand.tap", .pat), A("간지럽히기", "hand.point.up.left", .nudge), A("부르기", "hand.wave", .call)]
        case .penguin, .chick, .mallard, .owl, .parrot, .puffin:
            return [A("쓰다듬기", "hand.tap", .pat), A("놀아 주기", "figure.play", .cheer), A("휘파람 불기", "wind", .call)]
        case .football:
            return [
                A("어깨 부딪치기", "figure.american.football", .nudge), A("응원하기", "hands.clap", .cheer),
                A("부르기", "hand.wave", .call),
            ]
        case .soccer:
            return [A("하이파이브", "hand.raised", .pat), A("골 응원하기", "soccerball", .cheer), A("패스 요청", "hand.wave", .call)]
        case .silk:
            return [A("균형 흔들기", "arrow.left.and.right", .nudge), A("박수 치기", "hands.clap", .cheer), A("손짓하기", "hand.wave", .call)]
        case .jet:
            return [A("고글 두드리기", "hand.tap", .pat), A("출발 신호", "wind", .cheer), A("무전하기", "antenna.radiowaves.left.and.right", .call)]
        case .astronaut:
            return [A("헬멧 두드리기", "hand.tap", .pat), A("툭 밀기", "hand.point.right", .nudge), A("호출하기", "dot.radiowaves.left.and.right", .call)]
        case .robot:
            return [A("머리 두드리기", "hand.tap", .pat), A("흔들어 보기", "arrow.left.and.right", .nudge), A("호출하기", "dot.radiowaves.left.and.right", .call)]
        case .knight:
            return [A("투구 두드리기", "hand.tap", .pat), A("응원하기", "hands.clap", .cheer), A("부르기", "hand.wave", .call)]
        case .ninja:
            return [A("어깨 두드리기", "hand.tap", .pat), A("기습하기", "bolt", .nudge), A("부르기", "hand.wave", .call)]
        case .firefighter:
            return [A("헬멧 두드리기", "hand.tap", .pat), A("응원하기", "hands.clap", .cheer), A("부르기", "hand.wave", .call)]
        case .gamst:
            return [A("헬멧 두드리기", "hand.tap", .pat), A("빵빵 응원하기", "hands.clap", .cheer), A("길 물어보기", "map", .call)]
        }
    }
}

package extension Game {
    /// What the player got without paying, in the store's order. A save from
    /// before the store has the person it was made for and whatever it was
    /// wearing.
    var free: [DesktopActor] {
        let have = Set(collection ?? [.original, preferences.desktop.own])
        return DesktopActor.allCases.filter(have.contains)
    }

    /// What the player has: what was free and what was bought. The two are
    /// kept apart, so that a refund takes back exactly what it paid for.
    var owned: [DesktopActor] {
        guard let licensed, !licensed.isEmpty else { return free }
        let have = Set(free).union(licensed)
        return DesktopActor.allCases.filter(have.contains)
    }
    func owns(_ actor: DesktopActor) -> Bool { owned.contains(actor) }
    /// Everyone the store shows this player: one that comes with a code is
    /// there once the player has it.
    var shown: [DesktopActor] {
        let have = Set(owned)
        return DesktopActor.allCases.filter { $0.code == nil || have.contains($0) }
    }

    /// Free while nothing has a price. Where a storefront is in force,
    /// whatever it charges for has to be bought.
    @discardableResult
    mutating func acquire(_ actor: DesktopActor, in storefront: Storefront? = nil) -> Bool {
        guard !owns(actor) else { return true }
        guard actor.price == nil, storefront?.charges(for: actor) != true else { return false }
        collection = free + [actor]
        return true
    }

    /// Only a character the player has can go on the desktop.
    @discardableResult
    mutating func use(_ actor: DesktopActor) -> Bool {
        guard owns(actor) else { return false }
        // An earlier save works out what it has from what it wears. What
        // was bought is not written down with it.
        collection = free
        preferences.desktop.character = actor
        return true
    }
}
