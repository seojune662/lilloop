import CoreGraphics

/// Silk's small circus: every title is also the Korean activity caption.
extension Repertoire {
    static let silk = Repertoire([
        Antic("pendulum", title: "밧줄을 잡고 그네처럼 흔들리는 중", seconds: 5.8...6.5,
              weight: 1.3, room: 1.45, headroom: 1.6, energy: 0.4...1),
        Antic("handclimb", title: "밧줄을 번갈아 잡으며 오르는 중", seconds: 5.1...5.8,
              room: 0.85, headroom: 1.75, energy: 0.5...1),
        Antic("flag", title: "밧줄 옆으로 몸을 펼치는 중", seconds: 4.8...5.5,
              room: 1.65, headroom: 1.55, energy: 0.6...1),
        Antic("inversion", title: "밧줄에 거꾸로 매달려 인사하는 중", seconds: 5.6...6.2,
              room: 1.15, headroom: 1.65, energy: 0.55...1),
        Antic("ribbon", title: "사프란 리본을 펼쳐 회전하는 중", seconds: 4.4...5.1,
              facesViewer: true, room: 1.15, headroom: 1.3),
        Antic("chalk", title: "손바닥에 초크를 바르고 털어내는 중", seconds: 4.1...4.8,
              weight: 1.2, room: 0.8, headroom: 1.2, energy: 0...1),
        Antic("knot", title: "밧줄 매듭과 고리를 확인하는 중", seconds: 4.8...5.6,
              room: 0.8, headroom: 1.2, energy: 0...0.8),
        Antic("curtain", title: "곡예사의 인사를 건네는 중", seconds: 3.2...3.8,
              occasion: .poked, facesViewer: true, room: 1, headroom: 1.3, energy: 0...1),
        Antic("ribbonwink", title: "리본을 들어 윙크로 답하는 중", seconds: 3.8...4.4,
              occasion: .poked, facesViewer: true, room: 0.95, headroom: 1.3, energy: 0...1),
        Antic("breath", title: "손목과 어깨를 천천히 풀며 쉬는 중", seconds: 5.4...6.4,
              weight: 1.4, room: 0.75, headroom: 1.2, energy: 0...0.4),
    ], eagerness: 0.76, lull: 5.5...12, answers: 0.9)
}
