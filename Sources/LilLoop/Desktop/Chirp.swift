import AVFoundation
import LoopCore

/// Original, locally synthesized pickup calls and landing pluck.
/// No microphone, voice service, volume change or downloaded sound bank.
@MainActor
final class Chirp {
    private var player: AVAudioPlayer?
    private lazy var squeak = Self.wave(rising: true)
    private lazy var pop = Self.wave(rising: false)
    /// Each character's own call (PickupCall), made once and kept.
    private var calls: [DesktopActor: Data] = [:]
    /// Make the call ahead of the first grab, off the main thread.
    func prepare(_ actor: DesktopActor) {
        guard actor != .original, calls[actor] == nil else { return }
        Task.detached(priority: .utility) { [weak self] in
            guard let data = PickupCall.wave(for: actor) else { return }
            await MainActor.run { self?.calls[actor] = data }
        }
    }
    /// The baby keeps the original vowel glide; everyone else has a call.
    func up(_ actor: DesktopActor) {
        guard actor != .original else { return play(squeak) }
        if calls[actor] == nil { calls[actor] = PickupCall.wave(for: actor) }
        play(calls[actor] ?? squeak)
    }
    func down() { play(pop) }
    func stop() { player?.stop(); player = nil }
    private func play(_ data: Data) {
        do {
            stop()
            let p = try AVAudioPlayer(data: data)
            p.volume = 0.38
            player = p
            p.play()
        } catch { player = nil }
    }
    static func wave(rising: Bool) -> Data {
        let rate = 32000, n = rising ? 21328 : 5860
        var result = Data()
        func bytes(_ text: String) { result.append(contentsOf: text.utf8) }
        func word(_ x: UInt16) {
            result.append(UInt8(truncatingIfNeeded: x)); result.append(UInt8(truncatingIfNeeded: x >> 8))
        }
        func value(_ x: Int) { word(UInt16(truncatingIfNeeded: x)); word(UInt16(truncatingIfNeeded: x >> 16)) }
        bytes("RIFF"); value(36 + n * 2); bytes("WAVEfmt "); value(16); word(1); word(1)
        value(rate); value(rate * 2); word(2); word(16); bytes("data"); value(n * 2)
        var phase = 0.0
        for i in 0..<n {
            let u = Double(i) / Double(n), t = Double(i) / Double(rate)
            let pi = Double.pi
            let f = rising ? 342 + 255 * sin(pi * pow(u, 0.64)) + 28 * sin(t * 33) : 240 + 340 * exp(-u * 8)
            phase += 2 * pi * f / Double(rate)
            let amp =
                rising
                ? min(1, u * 22) * min(1, (1 - u) * 4.3) * (0.87 + 0.13 * cos(t * 30)) : min(1, u * 29) * exp(-u * 5)
            let vowel = min(1, u * 4.8)
            var sample = sin(phase)
            if rising {
                for h in 2...7 {
                    let freq = Double(h) * f
                    let f1 = exp(-pow((freq - (520 + 435 * vowel)) / 325, 2))
                    let f2 = exp(-pow((freq - 1570) / 400, 2))
                    sample += sin(phase * Double(h)) * (0.61 * f1 + 0.33 * f2 + 0.021)
                }
            } else {
                sample += 0.21 * sin(2.02 * phase)
            }
            word(UInt16(bitPattern: Int16(amp * 15000 * tanh(sample))))
        }
        return result
    }
}
