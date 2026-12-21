import Foundation
import LoopArt
import QuartzCore

extension GamstVoice {
    /// The app's: his lines at half volume (Artwork/Cast/GamstVoice.swift).
    /// LILLOOP_GAMST_VOICE_LOG=file, in a debug build: each line started or
    /// stopped, and half a second after a start whether it is playing and how
    /// far it has got, so that a run shows the lines were heard when due.
    static func app() -> GamstVoice {
        #if DEBUG
        if let path = ProcessInfo.processInfo.environment["LILLOOP_GAMST_VOICE_LOG"], !path.isEmpty,
            FileManager.default.createFile(atPath: path, contents: nil),
            let file = FileHandle(forWritingAtPath: path)
        {
            return GamstVoice(note: { text in
                file.write(Data((String(format: "%.3f ", CACurrentMediaTime()) + text + "\n").utf8))
            })
        }
        #endif
        return GamstVoice()
    }
}
