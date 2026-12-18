import CoreGraphics

extension Repertoire {
    /// Each turn has its own contact rhythm and support leg in SoccerCast.
    static let soccer = Repertoire(
        [
            Antic("keepups", title: "양발로 공을 차올리는 중", seconds: 5.4...6.2, weight: 1.4, room: 0.95, headroom: 1.3),
            Antic("thigh", title: "허벅지로 공을 받아 넘기는 중", seconds: 4.7...5.3, room: 1.0, headroom: 1.45),
            Antic("sole", title: "발바닥으로 공을 굴리는 중", seconds: 4.6...5.2, weight: 1.15, room: 1.1, headroom: 1.1),
            Antic("chip", title: "칩슛을 띄워 부드럽게 받는 중", seconds: 4.1...4.5, room: 1.9, headroom: 1.65, energy: 0.4...1),
            Antic("balance", title: "발등 위의 공으로 균형 잡는 중", seconds: 4.8...5.4, room: 1.1, headroom: 1.2, energy: 0.15...1),
            Antic("around", title: "공 주위로 발을 한 바퀴 돌리는 중", seconds: 3.7...4.1, weight: 0.8, room: 1.2, headroom: 1.3, energy: 0.5...1),
            Antic("goal", title: "무릎 슬라이딩으로 골을 기뻐하는 중", seconds: 4.5...5.1, weight: 0.7, room: 1.8, headroom: 1.4, energy: 0.5...1),
            Antic("salute", title: "가슴에 손을 얹고 인사하는 중", seconds: 3.2...3.7, occasion: .poked, facesViewer: true, room: 0.9, headroom: 1.2, energy: 0...1),
            Antic("wave", title: "공을 톡 차올리고 손을 흔드는 중", seconds: 3.4...3.9, occasion: .poked, facesViewer: true, room: 1.1, headroom: 1.35, energy: 0.15...1),
            Antic("breather", title: "공을 발밑에 두고 숨을 고르는 중", seconds: 5.5...6.3, weight: 1.5, room: 0.9, headroom: 1.2, energy: 0...0.5),
        ], eagerness: 0.72, lull: 5...12, answers: 0.86)
}
