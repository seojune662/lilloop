import CoreGraphics

/// The panda's turns: what it does with a moment to itself, and how often.
/// How each one looks is in Artwork/Cast/Panda.swift. See Antics.swift.
extension Repertoire {
    static let panda = Repertoire(
        [
            Antic(
                "basketGuard", title: "대나무 바구니를 품에 안고 지키는 중", seconds: 5.4...6.4, occasion: .poked, facesViewer: true,
                room: 1.6, headroom: 1.15, energy: 0...1),
            Antic(
                "pawPrint", title: "먹을 묻힌 앞발로 발도장을 찍는 중", seconds: 6.6...7.6, room: 1.8, headroom: 1.1, energy: 0.15...1
            ),
            Antic(
                "bambooFlute", title: "대나무 피리를 연습하는 중", seconds: 7.0...8.4, room: 1.9, headroom: 1.25,
                energy: 0.05...0.8),
            Antic(
                "noseTickle", title: "대나무 잎으로 간지러운 코를 문지르는 중", seconds: 4.8...5.6, occasion: .poked, room: 1.5,
                headroom: 1.1, energy: 0...1),
            Antic(
                "leafSort", title: "앉아서 대나무 잎을 고르는 중", seconds: 7.0...8.4, room: 1.6, headroom: 1.15, energy: 0...0.45),
            Antic("bamboo", title: "대나무 껍질을 벗겨 씹는 중", seconds: 7.2...8.2, room: 1.7, headroom: 1.1, energy: 0...1),
            Antic(
                "logroll", title: "대나무 통을 앞발로 굴리는 중", seconds: 6.0...7.0, room: 1.7, headroom: 1.05, energy: 0.35...1),
            // Sat facing the viewer, one paw raised beside the head and swung slowly.
            Antic("wave", title: "앉아서 손을 흔드는 중", seconds: 4...4.8, facesViewer: true, room: 1.6, headroom: 1.3),
            // A yawn, then the head sinks twice and each time it starts awake.
            Antic("doze", title: "앉은 채로 조는 중", seconds: 8...9.2, weight: 1.3, room: 1.6, headroom: 1.4, energy: 0...0.45),
            // Over forward to end sitting, wide-eyed, then over backward again to where it began.
            Antic("roll", title: "앞구르기를 하는 중", seconds: 5.2...5.8, room: 2.5, headroom: 1.35, energy: 0.5...1),
            // Onto its back sideways, the back rubbed on the ground with all four paws in the air.
            Antic("scratch", title: "바닥에 등을 비비는 중", seconds: 5.4...6.4, room: 1.7, headroom: 1.0),
            // Knocked onto its back, where it holds its hind paws and rocks before getting up.
            Antic(
                "topple", title: "뒤로 넘어져 발을 잡고 노는 중", seconds: 5.2...6, occasion: .poked, room: 1.6, headroom: 1.4,
                energy: 0...1),
            // A slow look round at the viewer, a huff, and the head turned pointedly away.
            Antic(
                "glare", title: "못마땅하게 쳐다보는 중", seconds: 3.3...3.9, occasion: .poked, room: 1.7, headroom: 1.1,
                energy: 0...1),
        ], eagerness: 0.7, lull: 6...12, answers: 0.8)
}
