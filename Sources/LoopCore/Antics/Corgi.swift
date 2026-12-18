import CoreGraphics

/// The Welsh corgi's turns: what it does with a moment to itself, and how often.
/// How each one looks is in Artwork/Cast/Corgi.swift. See Antics.swift.
extension Repertoire {
    static let corgi = Repertoire(
        [
            Antic(
                "slipperGuard", title: "슬리퍼를 앞발로 덮고 지키는 중", seconds: 4.6...5.4, occasion: .poked, facesViewer: true,
                room: 1.5, headroom: 1.05, energy: 0...1),
            Antic(
                "cheekBrush", title: "털빗 기둥에 뺨을 비비는 중", seconds: 6.0...7.2, room: 1.7, headroom: 1.05, energy: 0.1...0.8
            ),
            Antic(
                "scentTrail", title: "낙엽 냄새를 따라 코를 움직이는 중", seconds: 6.6...7.6, room: 1.8, headroom: 1.05,
                energy: 0.25...1),
            Antic(
                "shakePaw", title: "앞발을 내밀어 악수하는 중", seconds: 3.8...4.6,
                occasion: .poked, room: 1.5, headroom: 1.0, energy: 0...1),
            Antic(
                "chinRest", title: "접은 담요에 턱을 괴고 쉬는 중", seconds: 7.0...8.2,
                room: 1.6, headroom: 1.0, energy: 0...0.45),
            Antic("tug", title: "매듭 밧줄을 물고 당기는 중", seconds: 6.0...6.8, room: 1.9, headroom: 1.0, energy: 0.4...1),
            Antic("herd", title: "공 세 개를 코로 모는 중", seconds: 6.6...7.4, room: 1.9, headroom: 1.0, energy: 0.3...1),
            // From the cast sandbox. Up on its haunches, forepaws hanging, asking.
            Antic("beg", title: "앞발을 들고 조르는 중", seconds: 3.6...4.8, facesViewer: true, room: 0.9, headroom: 1.3),
            // Flat on its belly with the hind legs straight out behind, then asleep.
            Antic(
                "sploot", title: "배를 깔고 엎드려 조는 중", seconds: 7.5...10, room: 1.5, headroom: 1.15,
                energy: 0...0.45),
            // Round and round after its own stump of a tail, until it is giddy.
            Antic("chase", title: "제 꼬리를 쫓아 도는 중", seconds: 4.4...5.4, room: 1.4, headroom: 1.0, energy: 0.5...1),
            // Forepaws going like a machine, earth flying out behind.
            Antic("dig", title: "땅을 파헤치는 중", seconds: 4.2...5.4, room: 1.8, headroom: 1.0),
            // A ball comes in from ahead; it leaps, takes it out of the air, and lets it bounce away.
            Antic("catch", title: "날아온 공을 물어 채는 중", seconds: 3.8...4.4, room: 2.0, headroom: 1.85, energy: 0.45...1),
            // From nose to tail, ears flying.
            Antic("shake", title: "온몸을 털어 내는 중", seconds: 2.6...3.2, weight: 0.8, room: 0.9, headroom: 1.0),
            // A play bow, the rump going, and a few barks.
            Antic("bark", title: "엉덩이를 흔들며 짖는 중", seconds: 3.4...4.0, occasion: .poked, room: 1.1, headroom: 1.0),
            // Over onto its back, paws in the air, and on round onto its feet.
            Antic("rollover", title: "배를 보이며 뒹구는 중", seconds: 4.6...5.6, occasion: .poked, room: 1.4, headroom: 1.0),
            // Sits and puts its head on one side, then the other; an ear flops.
            Antic(
                "tilt", title: "고개를 갸웃거리는 중", seconds: 3.2...4.2, occasion: .poked, facesViewer: true, room: 0.8,
                headroom: 1.0, energy: 0...1),
        ], eagerness: 0.7, lull: 6...12, answers: 0.8)
}
