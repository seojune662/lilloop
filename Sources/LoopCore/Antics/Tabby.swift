import CoreGraphics

/// The ginger tabby cat's turns: what it does with a moment to itself, and how often.
/// How each one looks is in Artwork/Cast/Tabby.swift. See Antics.swift.
extension Repertoire {
    static let tabby = Repertoire(
        [
            Antic("yarn", title: "실뭉치를 굴리고 실을 낚는 중", seconds: 6.4...7.4, room: 2.0, headroom: 1.15, energy: 0.3...1),
            // A bowl a little ahead of it, and crumbs to either side of that. It eats however tired it is.
            Antic(
                "feast", title: "밥그릇을 비우는 중", seconds: 6.4...7.6, weight: 1.3, room: 1.45, headroom: 1.15,
                energy: 0...1),
            // A cushion under its forepaws.
            Antic("knead", title: "방석을 주무르는 중", seconds: 5.4...6.6, room: 1.2, headroom: 1.15, energy: 0...0.8),
            // Round and round on the spot, and over onto its side.
            Antic("chase", title: "제 꼬리를 쫓아 도는 중", seconds: 5.8...6.6, room: 1.4, headroom: 1.1, energy: 0.5...1),
            Antic(
                "loaf", title: "식빵 자세로 조는 중", seconds: 7...9.5, weight: 0.9, room: 1.1, headroom: 1.25,
                energy: 0...0.45),
            Antic(
                "stretch", title: "기지개를 켜며 하품하는 중", seconds: 4.8...5.6, room: 1.3, headroom: 1.15,
                energy: 0...0.5),
            Antic(
                "wash", title: "앞발로 세수하는 중", seconds: 5.2...6.6, weight: 0.7, facesViewer: true, room: 0.9,
                headroom: 1.1),
            // What it does when it is touched: asks for food, shows its belly, takes fright.
            Antic(
                "beg", title: "밥을 달라고 앞발을 흔드는 중", seconds: 3.8...4.6, weight: 1.2, occasion: .poked,
                facesViewer: true, room: 0.9, headroom: 1.1, energy: 0...1),
            Antic(
                "flop", title: "드러누워 배를 보이는 중", seconds: 4.2...5.4, weight: 1.1, occasion: .poked, room: 1.1,
                headroom: 1.0, energy: 0...1),
            // The first leap takes the end of its tail a body and a quarter above the ground.
            Antic(
                "puff", title: "털을 세우고 놀라는 중", seconds: 2.8...3.4, weight: 0.9, occasion: .poked, room: 0.9,
                headroom: 1.45, energy: 0...1),
            // Its back to whoever touched it, and its tail straight up.
            Antic(
                "snub", title: "등을 돌리고 외면하는 중", seconds: 3.8...4.6, occasion: .poked, room: 0.9, headroom: 1.2,
                energy: 0...1, cheeky: true),
        ], eagerness: 0.65, lull: 6...13, answers: 0.8)
}
