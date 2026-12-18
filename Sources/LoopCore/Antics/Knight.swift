import CoreGraphics

/// The knight's turns: what it does with a moment to itself, and how often.
/// How each one looks is in Artwork/Cast/Knight.swift. See Antics.swift.
extension Repertoire {
    static let knight = Repertoire(
        [
            Antic(
                "whetstone", title: "숫돌에 검날을 갈아 손질하는 중", seconds: 7.4...8.4, room: 1.5, headroom: 1.2, energy: 0.15...1),
            // The point of the sword goes a body length and a half up.
            Antic(
                "victory", title: "검을 높이 치켜드는 중", seconds: 3.8...4.6, room: 0.8, headroom: 1.7,
                energy: 0.55...1),
            Antic(
                "salute", title: "검을 뽑아 경례하는 중", seconds: 5.2...5.8, facesViewer: true, room: 1.0,
                headroom: 1.45),
            Antic(
                "visor", title: "투구 면갑을 들어 올리는 중", seconds: 5.7...6.0, facesViewer: true, room: 0.7,
                headroom: 1.3),
            Antic(
                "bell", title: "울리는 투구를 붙잡는 중", seconds: 3.0...3.5, occasion: .poked, room: 0.8,
                headroom: 1.35),
            Antic(
                "polish", title: "흉갑을 닦아 광을 내는 중", seconds: 6.1...6.5, facesViewer: true, room: 0.7,
                headroom: 1.25),
            // Only a tired knight leans on his sword.
            Antic(
                "doze", title: "검에 기대어 조는 중", seconds: 8.2...9.6, weight: 1.6, room: 1.2, headroom: 1.55,
                energy: 0...0.45),
            Antic(
                "guard", title: "방패를 들어 막는 중", seconds: 3.6...4.1, occasion: .poked, room: 0.9,
                headroom: 1.6),
            Antic("kneel", title: "한쪽 무릎을 꿇고 맹세하는 중", seconds: 6.8...7.6, room: 1.1, headroom: 1.4),
            // The point of the sword goes a body length ahead of the feet.
            Antic(
                "fence", title: "보이지 않는 적과 검을 겨루는 중", seconds: 5.5...6.0, weight: 1.3, room: 1.3,
                headroom: 1.45, energy: 0.5...1),
            Antic(
                "thumb", title: "엄지를 깨물어 보이는 중", seconds: 3.5...3.9, weight: 0.8, occasion: .poked,
                facesViewer: true, room: 0.7, headroom: 1.3, cheeky: true),
        ], eagerness: 0.6, lull: 6...13, answers: 0.75)
}
