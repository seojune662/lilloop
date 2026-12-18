import CoreGraphics

extension Repertoire {
    static let jet = Repertoire([
        Antic("hover", title: "쌍발 터빈으로 가볍게 떠오르는 중", seconds: 5.1...5.9,
              weight: 1.2, room: 1.1, headroom: 1.65, energy: 0.35...1),
        Antic("calibrate", title: "좌우 추진기의 균형을 맞추는 중", seconds: 5.5...6.3,
              room: 1.3, headroom: 1.45, energy: 0.3...1),
        Antic("repair", title: "작은 터빈을 분해해 고치는 중", seconds: 6.2...7.3,
              weight: 1.4, room: 1.1, headroom: 1.25, energy: 0...1),
        Antic("wrench", title: "렌치를 돌려 던졌다가 받는 중", seconds: 4...4.7,
              room: 0.95, headroom: 1.4, energy: 0.3...1),
        Antic("goggles", title: "고글을 닦고 다시 쓰는 중", seconds: 4.6...5.4,
              facesViewer: true, room: 0.8, headroom: 1.2, energy: 0...1),
        Antic("blueprint", title: "접이식 설계도를 펴서 살펴보는 중", seconds: 5.2...6.1,
              facesViewer: true, room: 1.05, headroom: 1.25, energy: 0...0.8),
        Antic("ignition", title: "시동이 걸린 추진기에 깜짝 놀라는 중", seconds: 4.4...5,
              room: 1.25, headroom: 1.55, energy: 0.2...1),
        Antic("salute", title: "공구를 들어 반갑게 인사하는 중", seconds: 3...3.7,
              occasion: .poked, facesViewer: true, room: 0.9, headroom: 1.35, energy: 0...1),
        Antic("listen", title: "작은 터빈을 귀에 대고 소리를 듣는 중", seconds: 4.2...4.9,
              occasion: .poked, facesViewer: true, room: 0.9, headroom: 1.3, energy: 0...1),
        Antic("cooldown", title: "터빈을 식히며 이마의 땀을 닦는 중", seconds: 5.6...6.5,
              weight: 1.7, room: 0.8, headroom: 1.2, energy: 0...0.45),
    ], eagerness: 0.72, lull: 6...12.5, answers: 0.9)
}
