import CoreGraphics

/// The raccoon's turns: what it does with a moment to itself, and how often.
/// How each one looks is in Artwork/Cast/Raccoon.swift. See Antics.swift.
extension Repertoire {
    static let raccoon = Repertoire(
        [
            Antic(
                "inspectPoke", title: "돋보기를 들어 빤히 살피는 중", seconds: 4.8...5.8, occasion: .poked, facesViewer: true,
                room: 1.4, headroom: 1.1, energy: 0...1),
            Antic(
                "balance", title: "작은 저울로 도토리 무게를 재는 중", seconds: 7.2...8.4, room: 1.9, headroom: 1.1, energy: 0.15...1),
            Antic(
                "tailComb", title: "빗으로 줄무늬 꼬리를 고르는 중", seconds: 6.8...8.0, room: 1.7, headroom: 1.1, energy: 0.1...0.8),
            Antic(
                "stash", title: "반짝이는 보물을 주머니에 감추는 중", seconds: 4.8...5.6, occasion: .poked, room: 1.5, headroom: 1.05,
                energy: 0...1),
            Antic(
                "treasurePolish", title: "헝겊으로 보물을 닦아 반짝이는 중", seconds: 6.8...8.0, room: 1.4, headroom: 1.05,
                energy: 0...0.45),
            Antic("rinse", title: "도토리를 물에 씻고 살피는 중", seconds: 7.0...8.0, room: 1.8, headroom: 1.05, energy: 0.1...1),
            Antic("lockbox", title: "보물 상자 걸쇠를 여는 중", seconds: 7.4...8.4, room: 1.8, headroom: 1.1, energy: 0.2...1),
            // From the cast sandbox. Each headroom is what the turn was measured to
            // reach above the soles, ears, paws and props included, and a little over.
            // Sitting up, rubbing its paws together over some plan, with a look over each shoulder.
            Antic("scheme", title: "두 손을 비비며 궁리하는 중", seconds: 4.6...6.2, facesViewer: true, room: 1.5, headroom: 1.2),
            // Up on its hind legs, a paw shading its eyes, for a fresh body.
            Antic("scout", title: "일어서서 멀리 살피는 중", seconds: 5.2...6.8, room: 1.5, headroom: 1.42, energy: 0.5...1),
            // An acorn from behind its back, nibbled down in four goes, and the fingers licked.
            Antic("nibble", title: "도토리를 갉아 먹는 중", seconds: 6.4...7.8, room: 1.5, headroom: 1.15),
            // For a tired body: a wide yawn, then down with its chin on its paws and its tail round it.
            Antic("nap", title: "하품하고 엎드려 조는 중", seconds: 8.0...11.0, weight: 1.5, room: 1.5, headroom: 1.0, energy: 0...0.45),
            // Poked, and rude: thumb to the nose, fingers going, tongue out.
            Antic(
                "raspberry", title: "코에 손을 대고 혀를 내미는 중", seconds: 3.0...3.8, weight: 0.8, occasion: .poked, room: 1.5,
                headroom: 1.12, cheeky: true),
            // Poked: both paws up, frozen, and the gem it was holding falls and rocks still.
            Antic(
                "caught", title: "들켜서 두 손을 들고 굳은 중", seconds: 3.6...4.4, weight: 1.2, occasion: .poked, facesViewer: true,
                room: 1.5, headroom: 1.12),
        ], eagerness: 0.7, lull: 6...12, answers: 0.8)
}
