import Foundation
import LoopCore
import Testing

@Suite struct PickupCallTests {
    private static let cast = DesktopActor.allCases.filter { $0 != .original }
    private static let rate = Double(PickupCall.rate)

    @Test func everyCharacterButTheBabyHasItsOwnCall() throws {
        #expect(PickupCall.samples(for: .original) == nil)
        for actor in Self.cast {
            let s = try #require(PickupCall.samples(for: actor), "\(actor)")
            let seconds = Double(s.count) / Self.rate
            #expect(seconds > 0.15 && seconds < 0.9, "\(actor) lasts \(seconds)s")
            #expect(s.allSatisfy { abs($0) <= 1 }, "\(actor) clips")
            #expect(abs(s[0]) < 0.01 && abs(s[s.count - 1]) < 0.01, "\(actor) starts or ends with a click")
            let loud = Self.loudness(s)
            #expect(loud > 0.03 && loud < 0.3, "\(actor) loudness \(loud)")
        }
    }

    @Test func noTwoCharactersSoundAlike() {
        // Length and brightness (zero crossings) together tell every call apart.
        var seen: [String: DesktopActor] = [:]
        for actor in Self.cast {
            guard let s = PickupCall.samples(for: actor) else { continue }
            let crossings = zip(s, s.dropFirst()).filter { ($0 < 0) != ($1 < 0) }.count
            let brightness = Double(crossings) / (Double(s.count) / Self.rate)
            let key = "\(Int(Double(s.count) / Self.rate * 50))-\(Int(brightness / 150))"
            #expect(seen[key] == nil, "\(actor) sounds like \(String(describing: seen[key]))")
            seen[key] = actor
        }
    }

    @Test func callsAreTheSameEveryTime() {
        // One of each kind of source: voice, struck metal, crackling static, chitter.
        for actor in [DesktopActor.football, .knight, .astronaut, .raccoon] {
            #expect(PickupCall.samples(for: actor) == PickupCall.samples(for: actor))
        }
    }

    @Test func theFootballPlayerBreathesBeforeShoutingHey() throws {
        let s = try #require(PickupCall.samples(for: .football))
        func span(_ a: Double, _ b: Double) -> ArraySlice<Float> { s[Int(a * Self.rate)..<Int(b * Self.rate)] }
        func crossings(_ x: ArraySlice<Float>) -> Double {
            Double(zip(x, x.dropFirst()).filter { ($0 < 0) != ($1 < 0) }.count) / Double(x.count)
        }
        func power(_ x: ArraySlice<Float>) -> Double { x.reduce(0) { $0 + Double($1 * $1) } / Double(x.count) }
        let h = span(0.02, 0.065), vowel = span(0.15, 0.25)
        // A breathy "h" first: noisier than the vowel and well below it.
        #expect(crossings(h) > 2 * crossings(vowel))
        let drop = 10 * log10(power(h) / power(vowel))
        #expect(drop < -8 && drop > -25, "h sits \(drop) dB under the vowel")
    }

    @Test func theFileIsAPlainWave() throws {
        let data = try #require(PickupCall.wave(for: .mallard))
        let samples = try #require(PickupCall.samples(for: .mallard))
        #expect(String(decoding: data[0..<4], as: UTF8.self) == "RIFF")
        #expect(String(decoding: data[8..<16], as: UTF8.self) == "WAVEfmt ")
        let rate = data[24..<28].enumerated().reduce(0) { $0 | Int($1.element) << (8 * $1.offset) }
        #expect(rate == PickupCall.rate)
        #expect(data.count == 44 + samples.count * 2)
    }

    private static func loudness(_ s: [Float]) -> Double {
        let block = Int(rate * 0.01)
        let energy = stride(from: 0, to: s.count, by: block).map { start in
            s[start..<min(s.count, start + block)].reduce(0.0) { $0 + Double($1 * $1) } / Double(block)
        }
        let top = energy.max() ?? 0
        let sounding = energy.filter { $0 >= top * 0.03 }
        return sqrt(sounding.reduce(0, +) / Double(max(1, sounding.count)))
    }
}
