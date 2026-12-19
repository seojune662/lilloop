import Foundation
import LoopCore
import Testing

@testable import LoopArt

/// Strips of the football player's dances, drawn straight to files by the
/// cast sheet, for whoever works on them. Nothing here opens a window. It
/// runs only when FOOTBALL_DANCE names a folder to write into.
///
///     FOOTBALL_DANCE=<dir> swift test --filter FootballDanceTests
///     DANCE_ACTS=griddy,dougie   which (every dance if not said)
///     DANCE_FRAMES=14 DANCE_PIXELS=190 DANCE_LEFT=1
///     DANCE_AT=0.8,1.6           single large frames at these seconds
///     DANCE_AUDIT=1              the whole repertoire measured, as --audit
@Suite(.serialized) struct FootballDanceTests {
    static let dances = [
        "griddy", "dougie", "backflip", "cartwheel", "dab", "floss", "ickey", "robot", "naenae", "cabbage",
        "highstep", "horse", "runningman", "sprinkler",
    ]

    @Test func everyDanceIsListed() {
        let names = Set(Repertoire.of(.football).antics.map(\.name))
        for dance in Self.dances { #expect(names.contains(dance), "\(dance) is not in the list") }
    }

    @Test func strips() throws {
        let env = ProcessInfo.processInfo.environment
        guard let folder = env["FOOTBALL_DANCE"] else { return }
        let out = URL(fileURLWithPath: folder)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let acts = env["DANCE_ACTS"].map { $0.split(separator: ",").map(String.init) } ?? Self.dances
        let frames = env["DANCE_FRAMES"] ?? "14", pixels = env["DANCE_PIXELS"] ?? "190"
        let side = env["DANCE_LEFT"] != nil ? ["--left"] : []
        let tag = env["DANCE_LEFT"] != nil ? "-left" : ""
        for act in acts {
            if let at = env["DANCE_AT"] {
                for moment in at.split(separator: ",") {
                    _ = CastSheet.run(["football", "--act", act, "--at", String(moment), "--pixels", env["DANCE_PIXELS"] ?? "460",
                                       "--out", out.appendingPathComponent("\(act)\(tag)-\(moment).png").path] + side)
                }
            } else {
                _ = CastSheet.run(["football", "--act", act, "--frames", frames, "--pixels", pixels,
                                   "--out", out.appendingPathComponent("\(act)\(tag).png").path] + side)
            }
        }
        if env["DANCE_AUDIT"] != nil {
            // The audit nests deeper than a test thread's stack allows.
            final class Result: @unchecked Sendable { var code: Int32 = -1 }
            let result = Result(), done = DispatchSemaphore(value: 0)
            let thread = Thread {
                result.code = CastSheet.run(["football", "--audit"])
                done.signal()
            }
            thread.stackSize = 256 << 20
            thread.start()
            done.wait()
            print("audit result:", result.code)
        }
    }
}
